package com.fastapps.nudge

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.health.HealthStats
import android.os.health.SystemHealthManager
import android.os.health.UidHealthStats
import android.os.Process
import androidx.core.content.pm.PackageInfoCompat

/** What this app has used. Android only tells an app about itself. */
object PowerUse {
    fun now(app: Context): Map<String, Any> {
        val battery = app.getSystemService(BatteryManager::class.java)
        val power = app.getSystemService(PowerManager::class.java)
        fun flag(on: Boolean) = if (on) 1 else 0
        val now = mutableMapOf<String, Any>(
            "level" to battery.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY),
            "charging" to flag(battery.isCharging),
            "screen" to flag(power.isInteractive),
            "dozing" to flag(power.isDeviceIdleMode),
            "exempt" to flag(power.isIgnoringBatteryOptimizations(app.packageName)),
            "network" to network(app),
            "down" to TrafficStats.getUidRxBytes(Process.myUid()),
            "up" to TrafficStats.getUidTxBytes(Process.myUid()),
            "cpu" to Process.getElapsedCpuTime(),
        )
        // Android counts these only while the phone is not charging. Some
        // phones refuse, or leave parts out.
        try {
            val own = app.getSystemService(SystemHealthManager::class.java).takeMyUidSnapshot()
            now["cpuBattery"] = own.value(UidHealthStats.MEASUREMENT_USER_CPU_TIME_MS) +
                own.value(UidHealthStats.MEASUREMENT_SYSTEM_CPU_TIME_MS)
            if (own.hasTimer(UidHealthStats.TIMER_MOBILE_RADIO_ACTIVE))
                now["radio"] = own.getTimerTime(UidHealthStats.TIMER_MOBILE_RADIO_ACTIVE)
            now["cpuPower"] = own.value(UidHealthStats.MEASUREMENT_CPU_POWER_MAMS)
            now["wifiPower"] = own.value(UidHealthStats.MEASUREMENT_WIFI_POWER_MAMS)
            now["mobilePower"] = own.value(UidHealthStats.MEASUREMENT_MOBILE_POWER_MAMS)
        } catch (_: RuntimeException) {
        }
        return now
    }

    private fun HealthStats.value(key: Int) = if (hasMeasurement(key)) getMeasurement(key) else 0L

    private fun network(app: Context): String {
        val net = app.getSystemService(ConnectivityManager::class.java)
        val now = net.getNetworkCapabilities(net.activeNetwork) ?: return "none"
        return when {
            now.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
            now.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
            else -> "other"
        }
    }

    fun about(app: Context): Map<String, Any> {
        val own = app.packageManager.getPackageInfo(app.packageName, 0)
        return linkedMapOf(
            "app" to "${own.versionName} (${PackageInfoCompat.getLongVersionCode(own)})",
            "phone" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "android" to Build.VERSION.SDK_INT,
        )
    }
}
