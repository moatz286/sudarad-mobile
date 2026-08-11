package io.sudarad.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.IOException
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Minimal DICOM SCP (C-STORE receiver) — Flutter plugin.
 *
 * Implements just enough of the DICOM upper-layer protocol (PS3.8) and
 * command/data-set framing (PS3.7 / PS3.5) to accept a C-STORE association
 * from any real DICOM sender (scanner console, storescu, etc.), accept every
 * proposed presentation context, receive one or more files, and reply with
 * success status codes. Runs entirely on a background thread pool — never
 * blocks the Flutter UI thread.
 */
class DicomListenerPlugin(private val context: Context) :
    FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val TAG = "DicomListenerPlugin"
        private const val METHOD_CHANNEL = "io.sudarad/dicom_listener"
        private const val EVENT_CHANNEL = "io.sudarad/dicom_events"

        // PDU types (PS3.8 table 9-11)
        private const val PDU_ASSOCIATE_RQ = 0x01
        private const val PDU_ASSOCIATE_AC = 0x02
        private const val PDU_ASSOCIATE_RJ = 0x03
        private const val PDU_DATA_TF = 0x04
        private const val PDU_RELEASE_RQ = 0x05
        private const val PDU_RELEASE_RP = 0x06
        private const val PDU_ABORT = 0x07

        private const val ITEM_APPLICATION_CONTEXT = 0x10
        private const val ITEM_PRESENTATION_CONTEXT_RQ = 0x20
        private const val ITEM_PRESENTATION_CONTEXT_AC = 0x21
        private const val ITEM_TRANSFER_SYNTAX = 0x40
        private const val ITEM_USER_INFO = 0x50
        private const val ITEM_MAX_LENGTH = 0x51
        private const val ITEM_IMPLEMENTATION_UID = 0x52

        private const val APPLICATION_CONTEXT_NAME = "1.2.840.10008.3.1.1.1"
        private const val IMPLEMENTATION_CLASS_UID = "1.2.826.0.1.3680043.9.9999.1"
        private const val VERIFICATION_SOP_CLASS = "1.2.840.10008.1.1" // C-ECHO

        private const val TAG_STUDY_INSTANCE_UID = 0x0020000D
    }

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private var serverSocket: ServerSocket? = null
    private var executor: ExecutorService? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val connectionCount = AtomicInteger(0)
    @Volatile private var isListening = false
    @Volatile private var currentPort = 0
    @Volatile private var currentAeTitle = "SUDARAD_TABLET"

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel?.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel?.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stopServer()
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startListening" -> {
                val port = (call.argument<Int>("port")) ?: 11112
                val aeTitle = (call.argument<String>("aeTitle")) ?: "SUDARAD_TABLET"
                val started = startServer(port, aeTitle)
                result.success(mapOf("success" to started, "port" to port))
            }
            "stopListening" -> {
                stopServer()
                result.success(null)
            }
            "getStatus" -> {
                result.success(
                    mapOf(
                        "listening" to isListening,
                        "port" to currentPort,
                        "aeTitle" to currentAeTitle,
                        "connectionsCount" to connectionCount.get()
                    )
                )
            }
            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------------------
    // Server lifecycle
    // ------------------------------------------------------------------

    private fun startServer(port: Int, aeTitle: String): Boolean {
        if (isListening) return true
        return try {
            serverSocket = ServerSocket(port)
            currentPort = port
            currentAeTitle = aeTitle
            isListening = true
            executor = Executors.newCachedThreadPool()
            acquireWakeLock()
            DicomForegroundService.start(context)

            executor?.execute {
                while (isListening) {
                    try {
                        val socket = serverSocket?.accept() ?: break
                        connectionCount.incrementAndGet()
                        executor?.execute { handleConnection(socket) }
                    } catch (e: IOException) {
                        if (isListening) {
                            Log.w(TAG, "Accept loop error: ${e.message}")
                        }
                    }
                }
            }
            true
        } catch (e: IOException) {
            Log.e(TAG, "Failed to start server on port $port", e)
            emitEvent("ERROR", mapOf("message" to "Failed to bind port $port: ${e.message}"))
            false
        }
    }

    private fun stopServer() {
        isListening = false
        try {
            serverSocket?.close()
        } catch (_: IOException) {
        }
        serverSocket = null
        executor?.shutdownNow()
        executor = null
        connectionCount.set(0)
        releaseWakeLock()
        DicomForegroundService.stop(context)
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sudarad:dicom_listener")
        wakeLock?.acquire(12 * 60 * 60 * 1000L) // 12h safety timeout
    }

    private fun releaseWakeLock() {
        if (wakeLock?.isHeld == true) wakeLock?.release()
        wakeLock = null
    }

    // ------------------------------------------------------------------
    // Per-connection DIMSE handling
    // ------------------------------------------------------------------

    private fun handleConnection(socket: Socket) {
        val callingAE: String
        var studyUID: String? = null
        var fileCount = 0
        val presentationContexts = mutableMapOf<Int, String>() // ctxId -> transferSyntax

        try {
            socket.soTimeout = 60_000
            val input = DataInputStream(socket.getInputStream())
            val output = DataOutputStream(socket.getOutputStream())

            // --- A-ASSOCIATE-RQ ---
            val (rqType, rqBody) = readPdu(input)
            if (rqType != PDU_ASSOCIATE_RQ) {
                sendAbort(output)
                return
            }
            val assoc = parseAssociateRq(rqBody)
            callingAE = assoc.callingAe
            presentationContexts.putAll(assoc.acceptedTransferSyntaxes)

            emitEvent("ASSOCIATION_OPENED", mapOf("callingAE" to callingAE))

            sendAssociateAc(output, assoc)

            // --- P-DATA-TF loop until A-RELEASE-RQ / A-ABORT ---
            loop@ while (true) {
                val (pduType, body) = readPdu(input)
                when (pduType) {
                    PDU_DATA_TF -> {
                        val pdvResult = handlePDataTf(body, presentationContexts)
                        if (pdvResult != null) {
                            val (sopClassUid, sopInstanceUid, dataset, transferSyntax) = pdvResult
                            if (sopClassUid == VERIFICATION_SOP_CLASS) {
                                // C-ECHO-RQ: reply immediately, no dataset/file involved.
                                sendCEchoRsp(output, pdvResult.presentationContextId, msgId = pdvResult.messageId)
                            } else {
                                val uid = extractTag(dataset, TAG_STUDY_INSTANCE_UID, transferSyntax)
                                    ?: sopInstanceUid
                                studyUID = uid
                                val savedFile = saveDicomFile(uid, sopInstanceUid, sopClassUid, transferSyntax, dataset)
                                fileCount++
                                emitEvent(
                                    "FILE_RECEIVED",
                                    mapOf(
                                        "studyUID" to uid,
                                        "sopUID" to sopInstanceUid,
                                        "filePath" to savedFile.absolutePath,
                                        "fileName" to savedFile.name,
                                        "fileSize" to savedFile.length().toInt(),
                                        "transferNumber" to fileCount
                                    )
                                )
                                DicomForegroundService.updateText("Receiving study — $fileCount files so far")
                                sendCStoreRsp(
                                    output,
                                    pdvResult.presentationContextId,
                                    sopClassUid,
                                    sopInstanceUid,
                                    msgId = pdvResult.messageId
                                )
                            }
                        }
                    }
                    PDU_RELEASE_RQ -> {
                        sendReleaseRp(output)
                        break@loop
                    }
                    PDU_ABORT -> {
                        break@loop
                    }
                    else -> {
                        Log.w(TAG, "Unexpected PDU type $pduType — aborting")
                        break@loop
                    }
                }
            }

            if (studyUID != null) {
                emitEvent("TRANSFER_COMPLETE", mapOf("studyUID" to studyUID, "fileCount" to fileCount))
                DicomForegroundService.updateText("Received $fileCount files — waiting for scanner...")
            }
            emitEvent("ASSOCIATION_CLOSED", mapOf("callingAE" to callingAE, "fileCount" to fileCount))
        } catch (e: Exception) {
            Log.e(TAG, "Connection error: ${e.message}", e)
            emitEvent("ERROR", mapOf("message" to (e.message ?: "Unknown DICOM connection error")))
        } finally {
            connectionCount.decrementAndGet()
            try {
                socket.close()
            } catch (_: IOException) {
            }
        }
    }

    // ------------------------------------------------------------------
    // PDU-level read/write helpers
    // ------------------------------------------------------------------

    private fun readPdu(input: DataInputStream): Pair<Int, ByteArray> {
        val type = input.readUnsignedByte()
        input.readUnsignedByte() // reserved
        val length = input.readInt()
        val body = ByteArray(length)
        input.readFully(body)
        return type to body
    }

    private class AssociateInfo(
        val calledAe: String,
        val callingAe: String,
        val acceptedTransferSyntaxes: Map<Int, String>, // presentationContextId -> transferSyntaxUid
        val maxPduLength: Int
    )

    private fun parseAssociateRq(body: ByteArray): AssociateInfo {
        var offset = 0
        offset += 2 // protocol version
        offset += 2 // reserved
        val calledAe = String(body, offset, 16, Charsets.US_ASCII).trim()
        offset += 16
        val callingAe = String(body, offset, 16, Charsets.US_ASCII).trim()
        offset += 16
        offset += 32 // reserved

        val transferSyntaxes = mutableMapOf<Int, String>()
        var maxPduLength = 16384

        while (offset < body.size) {
            val itemType = body[offset].toInt() and 0xFF
            val itemLength = readUInt16Be(body, offset + 2)
            val itemStart = offset + 4

            when (itemType) {
                ITEM_PRESENTATION_CONTEXT_RQ -> {
                    val contextId = body[itemStart].toInt() and 0xFF
                    var subOffset = itemStart + 4 // skip ctxId + 3 reserved bytes
                    val subEnd = itemStart + itemLength
                    var firstTransferSyntax: String? = null
                    while (subOffset < subEnd) {
                        val subType = body[subOffset].toInt() and 0xFF
                        val subLength = readUInt16Be(body, subOffset + 2)
                        val subValueStart = subOffset + 4
                        if (subType == ITEM_TRANSFER_SYNTAX && firstTransferSyntax == null) {
                            firstTransferSyntax =
                                String(body, subValueStart, subLength, Charsets.US_ASCII).trim { it == ' ' || it.isWhitespace() }
                        }
                        subOffset = subValueStart + subLength
                    }
                    transferSyntaxes[contextId] = firstTransferSyntax ?: "1.2.840.10008.1.2"
                }
                ITEM_USER_INFO -> {
                    var subOffset = itemStart
                    val subEnd = itemStart + itemLength
                    while (subOffset < subEnd) {
                        val subType = body[subOffset].toInt() and 0xFF
                        val subLength = readUInt16Be(body, subOffset + 2)
                        val subValueStart = subOffset + 4
                        if (subType == ITEM_MAX_LENGTH && subLength == 4) {
                            maxPduLength = readUInt32Be(body, subValueStart)
                        }
                        subOffset = subValueStart + subLength
                    }
                }
            }
            offset = itemStart + itemLength
        }

        return AssociateInfo(calledAe, callingAe, transferSyntaxes, maxPduLength)
    }

    private fun sendAssociateAc(output: DataOutputStream, assoc: AssociateInfo) {
        val body = ByteArrayOutputStream()
        writeUInt16Be(body, 1) // protocol version
        body.write(byteArrayOf(0, 0)) // reserved
        // PS3.8 9.3.3: both AE title fields in the AC PDU are reserved and
        // "shall be sent with a value identical to the value received in
        // the same field of the A-ASSOCIATE-RQ PDU" — echo back what the
        // scanner sent, not our own configured AE title (which most SCUs
        // ignore here, but strict/certified equipment may validate).
        writeFixedString(body, assoc.calledAe, 16)
        writeFixedString(body, assoc.callingAe, 16)
        body.write(ByteArray(32)) // reserved

        // Application context item
        writeItem(body, ITEM_APPLICATION_CONTEXT, APPLICATION_CONTEXT_NAME.toByteArray(Charsets.US_ASCII))

        // Accept every proposed presentation context
        for ((ctxId, transferSyntax) in assoc.acceptedTransferSyntaxes) {
            val pcBody = ByteArrayOutputStream()
            pcBody.write(ctxId)
            pcBody.write(0) // reserved
            pcBody.write(0) // result: 0 = acceptance
            pcBody.write(0) // reserved
            writeItem(pcBody, ITEM_TRANSFER_SYNTAX, transferSyntax.toByteArray(Charsets.US_ASCII))
            writeItem(body, ITEM_PRESENTATION_CONTEXT_AC, pcBody.toByteArray())
        }

        // User information item (max length + implementation UID)
        val userInfo = ByteArrayOutputStream()
        val maxLenBody = ByteArrayOutputStream()
        writeUInt32Be(maxLenBody, 16384)
        writeItem(userInfo, ITEM_MAX_LENGTH, maxLenBody.toByteArray())
        writeItem(userInfo, ITEM_IMPLEMENTATION_UID, IMPLEMENTATION_CLASS_UID.toByteArray(Charsets.US_ASCII))
        writeItem(body, ITEM_USER_INFO, userInfo.toByteArray())

        writePdu(output, PDU_ASSOCIATE_AC, body.toByteArray())
    }

    private fun sendReleaseRp(output: DataOutputStream) {
        writePdu(output, PDU_RELEASE_RP, ByteArray(4))
    }

    private fun sendAbort(output: DataOutputStream) {
        writePdu(output, PDU_ABORT, byteArrayOf(0, 0, 0, 0))
    }

    // ------------------------------------------------------------------
    // P-DATA-TF / command+dataset handling
    // ------------------------------------------------------------------

    private class PdvResult(
        val sopClassUid: String,
        val sopInstanceUid: String,
        val dataset: ByteArray,
        val transferSyntax: String,
        val messageId: Int,
        val presentationContextId: Int
    ) {
        operator fun component1() = sopClassUid
        operator fun component2() = sopInstanceUid
        operator fun component3() = dataset
        operator fun component4() = transferSyntax
    }

    /**
     * Reads all PDVs inside one P-DATA-TF body. A real association may split
     * a single C-STORE across multiple P-DATA-TF PDUs; this simplified
     * handler assumes (as virtually every real sender does for file sizes
     * seen from CT/MR consoles) command and dataset each arrive within a
     * bounded number of PDUs before the "last fragment" bit is set, and
     * accumulates fragments until that bit appears.
     */
    private val commandBuffer = ByteArrayOutputStream()
    private val datasetBuffer = ByteArrayOutputStream()
    private var pendingMessageId = 0
    private var pendingSopClass = ""
    private var pendingSopInstance = ""

    private fun handlePDataTf(body: ByteArray, contexts: Map<Int, String>): PdvResult? {
        var offset = 0
        var completedDataset: PdvResult? = null

        while (offset < body.size) {
            val pdvLength = readUInt32Be(body, offset)
            val pdvStart = offset + 4
            val contextId = body[pdvStart].toInt() and 0xFF
            val controlHeader = body[pdvStart + 1].toInt() and 0xFF
            val isCommand = (controlHeader and 0x01) != 0
            val isLast = (controlHeader and 0x02) != 0
            val valueStart = pdvStart + 2
            val valueLength = pdvLength - 2
            val value = body.copyOfRange(valueStart, valueStart + valueLength)

            if (isCommand) {
                commandBuffer.write(value)
                if (isLast) {
                    val cmd = commandBuffer.toByteArray()
                    pendingMessageId = (extractTagInt(cmd, 0x00000110, "1.2.840.10008.1.2") ?: 0)
                    pendingSopClass = extractTag(cmd, 0x00000002, "1.2.840.10008.1.2") ?: ""
                    pendingSopInstance = extractTag(cmd, 0x00001000, "1.2.840.10008.1.2") ?: ""
                    val commandField = extractTagInt(cmd, 0x00000100, "1.2.840.10008.1.2") ?: 0
                    commandBuffer.reset()
                    if (commandField == 0x0030) {
                        // C-ECHO-RQ — no dataset follows; caller should reply immediately.
                        // Handled by returning a zero-length dataset result with sop class
                        // set to the verification SOP class so the caller can special-case it.
                        return PdvResult(
                            VERIFICATION_SOP_CLASS, "", ByteArray(0), "1.2.840.10008.1.2",
                            pendingMessageId, contextId
                        )
                    }
                }
            } else {
                datasetBuffer.write(value)
                if (isLast) {
                    val transferSyntax = contexts[contextId] ?: "1.2.840.10008.1.2"
                    completedDataset = PdvResult(
                        pendingSopClass,
                        pendingSopInstance,
                        datasetBuffer.toByteArray(),
                        transferSyntax,
                        pendingMessageId,
                        contextId
                    )
                    datasetBuffer.reset()
                }
            }

            offset = valueStart + valueLength
        }

        return completedDataset
    }

    private fun sendCStoreRsp(output: DataOutputStream, contextId: Int, sopClassUid: String, sopInstanceUid: String, msgId: Int) {
        val cmd = buildCStoreRspCommand(sopClassUid, sopInstanceUid, msgId)

        val pdv = ByteArrayOutputStream()
        val pdvValue = ByteArrayOutputStream()
        pdvValue.write(contextId)
        pdvValue.write(0x03) // command (bit0=1) + last fragment (bit1=1) => 0b11
        pdvValue.write(cmd)
        writeUInt32Be(pdv, pdvValue.size())
        pdv.write(pdvValue.toByteArray())

        writePdu(output, PDU_DATA_TF, pdv.toByteArray())
    }

    /**
     * Builds a minimal Implicit VR Little Endian command dataset for a
     * C-STORE-RSP with Status = Success. Command sets are always encoded
     * Implicit VR Little Endian regardless of the negotiated transfer
     * syntax for the data set (PS3.7 Annex E).
     */
    private fun buildCStoreRspCommand(sopClassUid: String, sopInstanceUid: String, messageId: Int): ByteArray {
        val body = ByteArrayOutputStream()

        fun elemUi(tag: Int, value: String) {
            val bytes = padUid(value).toByteArray(Charsets.US_ASCII)
            writeUInt16Le(body, (tag ushr 16) and 0xFFFF)
            writeUInt16Le(body, tag and 0xFFFF)
            writeUInt32Le(body, bytes.size)
            body.write(bytes)
        }

        fun elemUs(tag: Int, value: Int) {
            writeUInt16Le(body, (tag ushr 16) and 0xFFFF)
            writeUInt16Le(body, tag and 0xFFFF)
            writeUInt32Le(body, 2)
            writeUInt16Le(body, value)
        }

        elemUi(0x00000002, sopClassUid)      // AffectedSOPClassUID
        elemUs(0x00000100, 0x8001)           // CommandField = C-STORE-RSP
        elemUs(0x00000120, messageId)        // MessageIDBeingRespondedTo
        elemUs(0x00000800, 0x0101)           // CommandDataSetType = none
        elemUs(0x00000900, 0x0000)           // Status = success
        elemUi(0x00001000, sopInstanceUid)   // AffectedSOPInstanceUID

        val bodyBytes = body.toByteArray()
        val out = ByteArrayOutputStream()
        writeUInt16Le(out, 0x0000)
        writeUInt16Le(out, 0x0000)
        writeUInt32Le(out, 4)
        writeUInt32Le(out, bodyBytes.size)
        out.write(bodyBytes)
        return out.toByteArray()
    }

    private fun sendCEchoRsp(output: DataOutputStream, contextId: Int, msgId: Int) {
        val cmd = buildCEchoRspCommand(msgId)

        val pdv = ByteArrayOutputStream()
        val pdvValue = ByteArrayOutputStream()
        pdvValue.write(contextId)
        pdvValue.write(0x03) // command (bit0=1) + last fragment (bit1=1) => 0b11
        pdvValue.write(cmd)
        writeUInt32Be(pdv, pdvValue.size())
        pdv.write(pdvValue.toByteArray())

        writePdu(output, PDU_DATA_TF, pdv.toByteArray())
    }

    /**
     * Builds a minimal Implicit VR Little Endian command dataset for a
     * C-ECHO-RSP with Status = Success (PS3.7 9.3.5). Unlike C-STORE-RSP,
     * there's no dataset and no AffectedSOPInstanceUID.
     */
    private fun buildCEchoRspCommand(messageId: Int): ByteArray {
        val body = ByteArrayOutputStream()

        fun elemUi(tag: Int, value: String) {
            val bytes = padUid(value).toByteArray(Charsets.US_ASCII)
            writeUInt16Le(body, (tag ushr 16) and 0xFFFF)
            writeUInt16Le(body, tag and 0xFFFF)
            writeUInt32Le(body, bytes.size)
            body.write(bytes)
        }

        fun elemUs(tag: Int, value: Int) {
            writeUInt16Le(body, (tag ushr 16) and 0xFFFF)
            writeUInt16Le(body, tag and 0xFFFF)
            writeUInt32Le(body, 2)
            writeUInt16Le(body, value)
        }

        elemUi(0x00000002, VERIFICATION_SOP_CLASS) // AffectedSOPClassUID
        elemUs(0x00000100, 0x8030)                 // CommandField = C-ECHO-RSP
        elemUs(0x00000120, messageId)              // MessageIDBeingRespondedTo
        elemUs(0x00000800, 0x0101)                 // CommandDataSetType = none
        elemUs(0x00000900, 0x0000)                 // Status = success

        val bodyBytes = body.toByteArray()
        val out = ByteArrayOutputStream()
        writeUInt16Le(out, 0x0000)
        writeUInt16Le(out, 0x0000)
        writeUInt32Le(out, 4)
        writeUInt32Le(out, bodyBytes.size)
        out.write(bodyBytes)
        return out.toByteArray()
    }

    private fun padUid(uid: String) = if (uid.length % 2 != 0) "$uid " else uid

    // ------------------------------------------------------------------
    // Minimal dataset tag scanner (Implicit/Explicit VR Little Endian)
    // ------------------------------------------------------------------

    /**
     * Scans [dataset] for [tag] and returns its (valueOffset, valueLength)
     * if found. Shared by [extractTag] (text VRs like UI/SH/LO) and
     * [extractTagInt] (binary US VRs like CommandField/MessageID) - the
     * command set's numeric elements are NOT text and must never be routed
     * through string decoding, or they come back mangled (e.g. a
     * CommandField of 0x0030 decodes as ISO-8859-1 text "0\u0000", which
     * fails integer parsing and silently resolves to 0 for every command,
     * not just C-ECHO).
     */
    private fun findTagValue(dataset: ByteArray, tag: Int, transferSyntax: String): Pair<Int, Int>? {
        val implicit = transferSyntax == "1.2.840.10008.1.2"
        var offset = 0
        while (offset + 8 <= dataset.size) {
            val group = readUInt16LeInt(dataset, offset)
            val element = readUInt16LeInt(dataset, offset + 2)
            val currentTag = (group shl 16) or element

            var valueOffset: Int
            var valueLength: Int
            if (implicit) {
                valueLength = readUInt32LeInt(dataset, offset + 4)
                valueOffset = offset + 8
            } else {
                val vr = String(dataset, offset + 4, 2, Charsets.US_ASCII)
                if (isLongVr(vr)) {
                    valueLength = readUInt32LeInt(dataset, offset + 8)
                    valueOffset = offset + 12
                } else {
                    valueLength = readUInt16LeInt(dataset, offset + 6)
                    valueOffset = offset + 8
                }
            }
            if (valueLength < 0 || valueOffset + valueLength > dataset.size) return null
            if (currentTag == tag) return valueOffset to valueLength
            if (currentTag == 0x7FE00010) return null // reached PixelData, stop
            offset = valueOffset + valueLength
        }
        return null
    }

    private fun extractTag(dataset: ByteArray, tag: Int, transferSyntax: String): String? {
        val (valueOffset, valueLength) = findTagValue(dataset, tag, transferSyntax) ?: return null
        return String(dataset, valueOffset, valueLength, Charsets.ISO_8859_1)
            .trim { it == '\u0000' || it.isWhitespace() }
    }

    private fun extractTagInt(dataset: ByteArray, tag: Int, transferSyntax: String): Int? {
        val (valueOffset, valueLength) = findTagValue(dataset, tag, transferSyntax) ?: return null
        if (valueLength < 2) return null
        return readUInt16LeInt(dataset, valueOffset)
    }

    private fun isLongVr(vr: String) = vr in setOf("OB", "OW", "OF", "SQ", "UT", "UN", "OD", "OL", "UC", "UR")

    // ------------------------------------------------------------------
    // File persistence
    // ------------------------------------------------------------------

    private fun saveDicomFile(
        studyUid: String,
        sopInstanceUid: String,
        sopClassUid: String,
        transferSyntax: String,
        dataset: ByteArray
    ): File {
        val safeStudyUid = studyUid.ifBlank { "unknown_study" }
        val safeSopUid = sopInstanceUid.ifBlank { "sop_${System.currentTimeMillis()}" }
        val dir = File(context.filesDir, "dicom_received/$safeStudyUid")
        if (!dir.exists()) dir.mkdirs()
        val file = File(dir, "$safeSopUid.dcm")

        file.outputStream().use { fos ->
            // 128-byte preamble + DICM magic.
            fos.write(ByteArray(128))
            fos.write("DICM".toByteArray(Charsets.US_ASCII))
            fos.write(buildFileMetaGroup(sopClassUid, sopInstanceUid, transferSyntax))
            fos.write(dataset)
        }
        return file
    }

    private fun buildFileMetaGroup(sopClassUid: String, sopInstanceUid: String, transferSyntax: String): ByteArray {
        val body = ByteArrayOutputStream()

        fun writeExplicitElement(tag: Int, vr: String, value: String) {
            val group = (tag ushr 16) and 0xFFFF
            val element = tag and 0xFFFF
            writeUInt16Le(body, group)
            writeUInt16Le(body, element)
            body.write(vr.toByteArray(Charsets.US_ASCII))
            val bytes = padUid(value).toByteArray(Charsets.US_ASCII)
            writeUInt16Le(body, bytes.size)
            body.write(bytes)
        }

        writeExplicitElement(0x00020002, "UI", sopClassUid.ifBlank { "1.2.840.10008.5.1.4.1.1.7" })
        writeExplicitElement(0x00020003, "UI", sopInstanceUid.ifBlank { "1.2.3.${System.currentTimeMillis()}" })
        writeExplicitElement(0x00020010, "UI", transferSyntax)
        writeExplicitElement(0x00020012, "UI", IMPLEMENTATION_CLASS_UID)

        val bodyBytes = body.toByteArray()
        val header = ByteArrayOutputStream()
        writeUInt16Le(header, 0x0002)
        writeUInt16Le(header, 0x0000)
        header.write("UL".toByteArray(Charsets.US_ASCII))
        writeUInt16Le(header, 4)
        writeUInt32Le(header, bodyBytes.size)

        val out = ByteArrayOutputStream()
        out.write(header.toByteArray())
        out.write(bodyBytes)
        return out.toByteArray()
    }

    // ------------------------------------------------------------------
    // Low-level byte helpers
    // ------------------------------------------------------------------

    private fun writePdu(output: DataOutputStream, type: Int, body: ByteArray) {
        output.writeByte(type)
        output.writeByte(0)
        output.writeInt(body.size)
        output.write(body)
        output.flush()
    }

    private fun writeItem(out: ByteArrayOutputStream, type: Int, value: ByteArray) {
        out.write(type)
        out.write(0)
        writeUInt16Be(out, value.size)
        out.write(value)
    }

    private fun writeFixedString(out: ByteArrayOutputStream, value: String, length: Int) {
        val bytes = value.toByteArray(Charsets.US_ASCII)
        val padded = ByteArray(length) { ' '.code.toByte() }
        System.arraycopy(bytes, 0, padded, 0, minOf(bytes.size, length))
        out.write(padded)
    }

    private fun writeUInt16Be(out: ByteArrayOutputStream, value: Int) {
        out.write((value ushr 8) and 0xFF)
        out.write(value and 0xFF)
    }

    private fun writeUInt32Be(out: ByteArrayOutputStream, value: Int) {
        out.write((value ushr 24) and 0xFF)
        out.write((value ushr 16) and 0xFF)
        out.write((value ushr 8) and 0xFF)
        out.write(value and 0xFF)
    }

    private fun writeUInt16Le(out: ByteArrayOutputStream, value: Int) {
        out.write(value and 0xFF)
        out.write((value ushr 8) and 0xFF)
    }

    private fun writeUInt32Le(out: ByteArrayOutputStream, value: Int) {
        out.write(value and 0xFF)
        out.write((value ushr 8) and 0xFF)
        out.write((value ushr 16) and 0xFF)
        out.write((value ushr 24) and 0xFF)
    }

    private fun readUInt16Be(bytes: ByteArray, offset: Int): Int {
        return ((bytes[offset].toInt() and 0xFF) shl 8) or (bytes[offset + 1].toInt() and 0xFF)
    }

    // PDV length fields (PS3.8 9.3.5) are also big-endian, so the same
    // reader is reused there.
    private fun readUInt32Be(bytes: ByteArray, offset: Int): Int {
        return ((bytes[offset].toInt() and 0xFF) shl 24) or
                ((bytes[offset + 1].toInt() and 0xFF) shl 16) or
                ((bytes[offset + 2].toInt() and 0xFF) shl 8) or
                (bytes[offset + 3].toInt() and 0xFF)
    }

    private fun readUInt16LeInt(bytes: ByteArray, offset: Int): Int {
        return (bytes[offset].toInt() and 0xFF) or ((bytes[offset + 1].toInt() and 0xFF) shl 8)
    }

    private fun readUInt32LeInt(bytes: ByteArray, offset: Int): Int {
        return (bytes[offset].toInt() and 0xFF) or
                ((bytes[offset + 1].toInt() and 0xFF) shl 8) or
                ((bytes[offset + 2].toInt() and 0xFF) shl 16) or
                ((bytes[offset + 3].toInt() and 0xFF) shl 24)
    }

    private fun emitEvent(type: String, payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload + mapOf("type" to type))
        }
    }
}
