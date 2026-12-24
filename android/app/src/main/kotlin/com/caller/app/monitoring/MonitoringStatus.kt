package com.caller.app.monitoring

import android.Manifest
import android.app.NotificationManager
import android.app.role.RoleManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import android.provider.Settings

/** What the Monitoring screen shows: running state, permissions, device. */
object MonitoringStatus {
    fun read(context: Context): Map<String, Any?> {
        val roleManager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            context.getSystemService(RoleManager::class.java)
        } else {
            null
        }
        val power = context.getSystemService(PowerManager::class.java)
        return mapOf(
            "running" to MonitoringService.isRunning,
            "enabled" to MonitoringService.isEnabled(context),
            "phoneStatePermission" to granted(context, Manifest.permission.READ_PHONE_STATE),
            "callLogPermission" to granted(context, Manifest.permission.READ_CALL_LOG),
            // Also off when the user switched the app's notifications off in settings.
            "notificationPermission" to
                context.getSystemService(NotificationManager::class.java).areNotificationsEnabled(),
            "screeningRoleAvailable" to
                (roleManager?.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) ?: false),
            "screeningRoleHeld" to (roleManager?.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) ?: false),
            "batteryOptimizationIgnored" to power.isIgnoringBatteryOptimizations(context.packageName),
            "overlayPermission" to Settings.canDrawOverlays(context),
            "sdkInt" to Build.VERSION.SDK_INT,
            "androidVersion" to Build.VERSION.RELEASE,
            "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
        )
    }

    /** The runtime permissions monitoring uses on this Android version. */
    fun runtimePermissions(): Array<String> = buildList {
        add(Manifest.permission.READ_PHONE_STATE)
        add(Manifest.permission.READ_CALL_LOG)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) add(Manifest.permission.POST_NOTIFICATIONS)
    }.toTypedArray()

    fun granted(context: Context, permission: String) =
        context.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
}
