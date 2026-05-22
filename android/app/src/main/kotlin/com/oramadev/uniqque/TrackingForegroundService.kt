package com.oramadev.uniqque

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
import android.util.Log
import androidx.core.app.NotificationCompat

class TrackingForegroundService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                markStopRequested()
                TrackingPlugin.notifyStopTracking()
                stopForegroundAndSelf()
                return START_NOT_STICKY
            }
        }

        return try {
            val title = intent?.getStringExtra(EXTRA_TITLE) ?: DEFAULT_TITLE
            val text = intent?.getStringExtra(EXTRA_TEXT) ?: DEFAULT_TEXT
            val stopLabel = intent?.getStringExtra(EXTRA_STOP_LABEL) ?: DEFAULT_STOP_LABEL

            createChannelIfNeeded()
            val notification = buildNotification(title, text, stopLabel)
            startForegroundWithLocationType(notification)
            isRunning = true
            Log.d(TAG, "Foreground tracking notification started")
            START_STICKY
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start foreground tracking notification", e)
            stopSelf()
            START_NOT_STICKY
        }
    }

    override fun onDestroy() {
        isRunning = false
        super.onDestroy()
    }

    private fun startForegroundWithLocationType(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION,
            )
        } else {
            @Suppress("DEPRECATION")
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun stopForegroundAndSelf() {
        isRunning = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun createChannelIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val existing = manager.getNotificationChannel(CHANNEL_ID)
        if (existing != null && existing.importance >= NotificationManager.IMPORTANCE_DEFAULT) {
            return
        }
        manager.deleteNotificationChannel(CHANNEL_ID)
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Shown while live delivery location is shared"
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(
        title: String,
        text: String,
        stopLabel: String,
    ): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setSmallIcon(resolveSmallIcon())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        if (launchIntent != null) {
            builder.setContentIntent(
                PendingIntent.getActivity(this, 0, launchIntent, pendingFlags),
            )
        }

        val stopIntent = Intent(this, TrackingForegroundService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(this, 1, stopIntent, pendingFlags)
        builder.addAction(
            android.R.drawable.ic_menu_close_clear_cancel,
            stopLabel,
            stopPending,
        )

        return builder.build()
    }

    private fun resolveSmallIcon(): Int {
        val iconId = resources.getIdentifier("ic_notification", "drawable", packageName)
        if (iconId != 0) return iconId
        return android.R.drawable.ic_menu_mylocation
    }

    companion object {
        private const val TAG = "TrackingForegroundSvc"
        private const val PREFS_NAME = "driver_live_tracking"
        private const val KEY_STOP_REQUESTED = "stop_requested"
        const val ACTION_STOP = "com.oramadev.uniqque.ACTION_STOP_TRACKING"
        private const val CHANNEL_ID = "driver_live_tracking"
        private const val CHANNEL_NAME = "Live delivery tracking"
        private const val NOTIFICATION_ID = 75416
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val EXTRA_STOP_LABEL = "stop_label"
        private const val DEFAULT_TITLE = "Driver tracking active"
        private const val DEFAULT_TEXT = "Sharing live location for delivery"
        private const val DEFAULT_STOP_LABEL = "Stop tracking"

        @Volatile
        var isRunning: Boolean = false

        fun start(
            context: Context,
            title: String,
            text: String,
            stopLabel: String,
        ) {
            val intent = Intent(context, TrackingForegroundService::class.java).apply {
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_STOP_LABEL, stopLabel)
            }
            androidx.core.content.ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, TrackingForegroundService::class.java))
        }

        fun consumeStopRequested(context: Context): Boolean {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val requested = prefs.getBoolean(KEY_STOP_REQUESTED, false)
            if (requested) {
                prefs.edit().remove(KEY_STOP_REQUESTED).apply()
            }
            return requested
        }

        private fun markStopRequested() {
            val prefs = instancePrefs ?: return
            prefs.edit().putBoolean(KEY_STOP_REQUESTED, true).apply()
        }

        private var instancePrefs: android.content.SharedPreferences? = null
    }

    override fun onCreate() {
        super.onCreate()
        instancePrefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }
}
