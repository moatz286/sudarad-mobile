package io.sudarad.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Native foreground service backing the "Waiting for scanner..." persistent
 * notification while [DicomListenerPlugin]'s ServerSocket is open. Declared
 * as foregroundServiceType="connectedDevice" (maintaining a connection to a
 * nearby, network-attached device) rather than "dataSync" — nothing is
 * actually being synced during the idle-listening phase, and dataSync-type
 * foreground time is capped (~6h/24h rolling) on Android 14+, which would
 * otherwise cut off a technician's all-shift listening session.
 *
 * Deliberately a plain native Service (not routed through
 * flutter_foreground_task) because that plugin always starts with
 * ServiceInfo.FOREGROUND_SERVICE_TYPE_MANIFEST, i.e. whatever type(s) are
 * declared for its own service — it has no per-call way to run as
 * connectedDevice-only. flutter_foreground_task remains in place, scoped to
 * the actual upload phase (dataSync), started/stopped from
 * upload_provider.dart.
 */
class DicomForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "sudarad_dicom_connected_device"
        private const val NOTIFICATION_ID = 4201

        const val ACTION_UPDATE_TEXT = "io.sudarad.app.action.UPDATE_TEXT"
        const val EXTRA_TEXT = "text"

        @Volatile
        private var instance: DicomForegroundService? = null

        fun start(context: Context) {
            val intent = Intent(context, DicomForegroundService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, DicomForegroundService::class.java))
        }

        /** Updates the live notification text, if the service is currently running. */
        fun updateText(text: String) {
            instance?.updateNotificationText(text)
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: "Waiting for scanner..."
        val notification = buildNotification(text)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        return START_STICKY
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun updateNotificationText(text: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, buildNotification(text))
    }

    private fun buildNotification(text: String): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = launchIntent?.let {
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Sudarad")
            .setContentText(text)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            "DICOM Listener",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Shows while Sudarad is listening for incoming DICOM studies from a scanner"
        }
        manager.createNotificationChannel(channel)
    }
}
