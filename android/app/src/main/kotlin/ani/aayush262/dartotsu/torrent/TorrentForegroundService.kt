package ani.aayush262.dartotsu.torrent

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Lightweight Android foreground service that keeps the background TorrServer
 * process alive while streaming or paused on modern Android versions
 * (including ColorOS / Android 15+), and stops cleanly on task removal.
 */
class TorrentForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "dartotsu_torrent_stream"
        private const val NOTIFICATION_ID = 41002
        const val METHOD_CHANNEL = "dartotsu/torrent_service"

        fun registerChannel(flutterEngine: FlutterEngine, context: Context) {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
                .setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
                    when (call.method) {
                        "startService" -> {
                            start(context)
                            result.success(true)
                        }
                        "stopService" -> {
                            stop(context)
                            result.success(true)
                        }
                        else -> result.notImplemented()
                    }
                }
        }

        fun start(context: Context) {
            try {
                val intent = Intent(context, TorrentForegroundService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {
                // App may be backgrounded or missing notification permission; do not crash playback.
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, TorrentForegroundService::class.java))
            } catch (_: Throwable) {}
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureNotificationChannel()
        val notification = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (_: Throwable) {
            // Gracefully ignore ForegroundServiceStartNotAllowedException on restricted devices.
        }
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    override fun onDestroy() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "Torrent Streaming",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Keeps peer-to-peer video streaming active"
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val iconRes = applicationInfo.icon.takeIf { it != 0 }
            ?: android.R.drawable.stat_sys_download
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Dartotsu Torrent Stream")
            .setContentText("Streaming video peer-to-peer")
            .setSmallIcon(iconRes)
            .setOngoing(true)
            .setSilent(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .build()
    }
}
