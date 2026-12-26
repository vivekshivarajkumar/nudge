package com.fastapps.nudge

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the app connected to the chat server while its screen is closed. The
 * messages themselves are received, decrypted and announced by the Dart code.
 */
class ConnectionService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0
        ServiceCompat.startForeground(this, 1, notification(), type)
        AppEngine.get(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_STICKY

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("connection", "Connection", NotificationManager.IMPORTANCE_MIN)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, "connection")
            .setSmallIcon(R.drawable.ic_stat_heart)
            .setContentTitle("Ready for nudges")
            .setContentIntent(open)
            .setOngoing(true)
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .build()
    }

    companion object {
        private fun prefs(c: Context) = c.getSharedPreferences("connection", Context.MODE_PRIVATE)

        fun set(c: Context, on: Boolean) {
            prefs(c).edit().putBoolean("on", on).apply()
            if (on) start(c) else c.stopService(Intent(c, ConnectionService::class.java))
        }

        fun startIfWanted(c: Context) {
            if (prefs(c).getBoolean("on", false)) start(c)
        }

        private fun start(c: Context) =
            ContextCompat.startForegroundService(c, Intent(c, ConnectionService::class.java))
    }
}

/** Reconnects after the phone restarts or the app is updated. */
class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) ConnectionService.startIfWanted(context)
    }
}
