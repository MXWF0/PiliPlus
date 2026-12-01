package com.example.piliplus.mx

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import com.example.piliplus.MainActivity

class DownloadProgressService : Service() {
    private lateinit var notifications: NotificationManager

    override fun onCreate() {
        super.onCreate()
        notifications = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "离线缓存", NotificationManager.IMPORTANCE_LOW),
            )
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent != null) {
            startForeground(
                NOTIFICATION_ID,
                notification(intent.getIntExtra(COUNT, 0), intent.getIntExtra(PERCENT, -1)),
            )
            starting = false
            active = this
            if (desiredCount == 0) {
                finish()
            } else {
                update(desiredCount, desiredPercent)
            }
        }
        return START_NOT_STICKY
    }

    internal fun update(count: Int, percent: Int) {
        notifications.notify(NOTIFICATION_ID, notification(count, percent))
    }

    internal fun finish() {
        active = null
        stopSelf()
    }

    private fun notification(count: Int, percent: Int): Notification {
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val pending = PendingIntent.getActivity(
            this, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return builder
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle("离线缓存 · ${count} 个任务")
            .setContentText(if (percent < 0) "正在准备下载" else "已下载 ${percent}%")
            .setProgress(100, percent.coerceAtLeast(0), percent < 0)
            .setContentIntent(pending)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .build()
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        stopSelf(startId)
    }

    override fun onDestroy() {
        if (active === this) active = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        internal const val COUNT = "count"
        internal const val PERCENT = "percent"
        private const val CHANNEL_ID = "mx_downloads"
        private const val NOTIFICATION_ID = 5319
        internal var active: DownloadProgressService? = null
            private set
        internal var starting = false
        internal var desiredCount = 0
        internal var desiredPercent = -1
    }
}
