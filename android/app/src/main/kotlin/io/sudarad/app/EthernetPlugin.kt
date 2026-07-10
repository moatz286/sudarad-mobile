package io.sudarad.app

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.InetAddress
import java.net.NetworkInterface
import java.util.Collections
import java.util.concurrent.Executors

/**
 * Detects a USB-C-to-Ethernet adapter (Method 3: DICOM C-STORE -> USB-C
 * Ethernet adapter -> Tablet direct) and reports connectivity/reachability.
 * This is purely a transport-detection helper — once bytes arrive over this
 * link they're handled by the exact same [DicomListenerPlugin].
 */
class EthernetPlugin(private val context: Context) :
    FlutterPlugin, MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        private const val METHOD_CHANNEL = "io.sudarad/ethernet"
        private const val EVENT_CHANNEL = "io.sudarad/ethernet_events"

        // USB-C-to-Ethernet adapters on Android typically surface as one of
        // these interface name prefixes, depending on OEM/kernel.
        private val ETHERNET_INTERFACE_PREFIXES = listOf("eth", "usb", "enp", "rndis")
    }

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newCachedThreadPool()

    private var connectivityManager: ConnectivityManager? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL)
        methodChannel?.setMethodCallHandler(this)
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL)
        eventChannel?.setStreamHandler(this)
        connectivityManager =
            context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        unregisterNetworkCallback()
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        ioExecutor.shutdownNow()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
        registerNetworkCallback()
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        unregisterNetworkCallback()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getEthernetIP" -> ioExecutor.execute {
                val ip = findEthernetAddress()
                mainHandler.post { result.success(ip) }
            }
            "isEthernetConnected" -> ioExecutor.execute {
                val connected = isEthernetActive()
                mainHandler.post { result.success(connected) }
            }
            "pingScanner" -> {
                val host = call.argument<String>("host")
                val timeout = call.argument<Int>("timeout") ?: 2000
                if (host == null) {
                    result.error("INVALID_ARGUMENT", "host is required", null)
                    return
                }
                ioExecutor.execute {
                    val reachable = try {
                        InetAddress.getByName(host).isReachable(timeout)
                    } catch (_: Exception) {
                        false
                    }
                    mainHandler.post { result.success(reachable) }
                }
            }
            "getEthernetDetails" -> ioExecutor.execute {
                val details = ethernetDetails()
                mainHandler.post { result.success(details) }
            }
            "getEthernetMacAddress" -> ioExecutor.execute {
                val mac = ethernetMacAddress()
                mainHandler.post { result.success(mac) }
            }
            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------------------
    // Connectivity detection
    // ------------------------------------------------------------------

    private fun isEthernetActive(): Boolean {
        val cm = connectivityManager ?: return false
        val network = cm.activeNetwork ?: return false
        val caps = cm.getNetworkCapabilities(network) ?: return false
        if (caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) return true
        // Fallback: some USB-C ethernet adapters enumerate as a generic
        // interface rather than being tagged TRANSPORT_ETHERNET.
        return findEthernetInterface() != null
    }

    private fun findEthernetInterface(): NetworkInterface? {
        return try {
            Collections.list(NetworkInterface.getNetworkInterfaces()).firstOrNull { iface ->
                iface.isUp && !iface.isLoopback &&
                    ETHERNET_INTERFACE_PREFIXES.any { prefix -> iface.name.startsWith(prefix) }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun findEthernetAddress(): String? {
        val iface = findEthernetInterface() ?: return null
        return Collections.list(iface.inetAddresses)
            .firstOrNull { !it.isLoopbackAddress && it.hostAddress?.contains(':') == false }
            ?.hostAddress
    }

    private fun ethernetDetails(): Map<String, String> {
        val iface = findEthernetInterface()
            ?: return mapOf("status" to "disconnected")
        val ip = findEthernetAddress() ?: ""
        return mapOf(
            "ip" to ip,
            "interface" to iface.name,
            "status" to if (isEthernetActive()) "connected" else "interface_present",
            "speed" to "unknown",
        )
    }

    private fun ethernetMacAddress(): String? {
        val iface = findEthernetInterface() ?: return null
        return try {
            iface.hardwareAddress?.joinToString(":") { String.format("%02X", it) }
        } catch (_: Exception) {
            null
        }
    }

    // ------------------------------------------------------------------
    // Connectivity events
    // ------------------------------------------------------------------

    private fun registerNetworkCallback() {
        if (networkCallback != null) return
        val cm = connectivityManager ?: return

        val request = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .build()

        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
                if (caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) {
                    val ip = findEthernetAddress()
                    emitEvent("ETHERNET_CONNECTED", mapOf("ip" to (ip ?: ""), "interface" to (findEthernetInterface()?.name ?: "")))
                }
            }

            override fun onLost(network: Network) {
                if (findEthernetInterface() == null) {
                    emitEvent("ETHERNET_DISCONNECTED", emptyMap())
                }
            }
        }
        networkCallback = callback
        cm.registerNetworkCallback(request, callback)
    }

    private fun unregisterNetworkCallback() {
        val callback = networkCallback ?: return
        try {
            connectivityManager?.unregisterNetworkCallback(callback)
        } catch (_: Exception) {
        }
        networkCallback = null
    }

    private fun emitEvent(type: String, payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload + mapOf("type" to type))
        }
    }
}
