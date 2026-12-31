package com.girishparmar.transcript

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * Shows a notification while the app records or transcribes, so that Android
 * lets the work continue with the screen off. The work itself runs in Flutter.
 */
class WorkService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        val recording = intent?.getBooleanExtra(RECORDING, false) ?: false
        val notification = buildNotification(intent?.getStringExtra(TEXT) ?: "", recording)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    if (recording) ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                    else ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (error: RuntimeException) {
            // For example, the daily time limit is used up. The work goes on for
            // as long as the app is on screen.
            stopSelf()
            return START_NOT_STICKY
        }
        if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "transcript:work")
                .apply { acquire(MAX_WORK_MS) }
        }
        return START_NOT_STICKY
    }

    // Android 15 and later limit this kind of work to 6 hours a day and close
    // the app if the service does not stop when told to.
    override fun onTimeout(startId: Int, fgsType: Int) = stopSelf()

    // The user swiped the app away, which also ends the work.
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
        super.onDestroy()
    }

    private fun buildNotification(text: String, recording: Boolean): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.work_channel), NotificationManager.IMPORTANCE_LOW),
        )
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return Notification.Builder(this, CHANNEL)
            .setContentTitle(text)
            .setSmallIcon(
                if (recording) android.R.drawable.ic_btn_speak_now
                else android.R.drawable.ic_popup_sync,
            )
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL = "work"
        private const val NOTIFICATION_ID = 1
        private const val STOP = "stop"
        private const val RECORDING = "recording"
        private const val TEXT = "text"
        private const val MAX_WORK_MS = 12 * 60 * 60 * 1000L

        fun start(context: Context, recording: Boolean, text: String) {
            context.startForegroundService(
                Intent(context, WorkService::class.java)
                    .putExtra(RECORDING, recording)
                    .putExtra(TEXT, text),
            )
        }

        fun stop(context: Context) {
            val intent = Intent(context, WorkService::class.java)
            try {
                // Android closes the app if a service is stopped before it has shown
                // its notification. Sending "stop" as a command keeps the order.
                context.startService(Intent(intent).setAction(STOP))
            } catch (error: IllegalStateException) {
                // Not allowed from the background when the service is not running.
                context.stopService(intent)
            }
        }
    }
}
