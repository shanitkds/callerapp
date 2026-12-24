package com.caller.app

import android.app.role.RoleManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import com.caller.app.monitoring.CallEventBus
import com.caller.app.monitoring.CallNotifier
import com.caller.app.monitoring.MonitoringService
import com.caller.app.monitoring.MonitoringStatus
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter UI and the call-monitoring channels:
 *
 * * MethodChannel `caller/monitoring`: status, start, stop,
 *   requestPermissions, requestScreeningRole, requestBatteryExemption,
 *   openAppSettings, requestOverlayPermission, requestAccess, openAccessSettings, recentEvents,
 *   takeRoute, dismissCallNotification, clearCallNotifications. Native → Dart: `openRoute` when a notification
 *   is tapped while the app is open.
 * * EventChannel `caller/monitoring/events`: live monitoring events.
 */
class MainActivity : FlutterActivity() {
    private companion object {
        const val METHODS = "caller/monitoring"
        const val EVENTS = "caller/monitoring/events"
        const val REQUEST_PERMISSIONS = 7101
        const val REQUEST_SCREENING_ROLE = 7102
    }

    private var pendingPermissions: MethodChannel.Result? = null
    private var pendingRole: MethodChannel.Result? = null
    private var methods: MethodChannel? = null

    /** A screen to open, from a tapped notification; taken once by Flutter. */
    private var pendingRoute: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Not when Android recreates the activity: the route was already opened.
        if (savedInstanceState == null) pendingRoute = routeFrom(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val route = routeFrom(intent) ?: return
        val channel = methods
        if (channel == null) {
            pendingRoute = route
        } else {
            channel.invokeMethod("openRoute", route)
        }
    }

    private fun routeFrom(intent: Intent?): String? {
        if (intent?.action != CallNotifier.ACTION_OPEN_ROUTE) return null
        return intent.getStringExtra(CallNotifier.EXTRA_ROUTE)?.takeIf(CallNotifier::isAllowedRoute)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        methods = MethodChannel(messenger, METHODS).apply { setMethodCallHandler(::onMethodCall) }
        EventChannel(messenger, EVENTS).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                CallEventBus.sink = events
            }

            override fun onCancel(arguments: Any?) {
                CallEventBus.sink = null
            }
        })
    }

    override fun onDestroy() {
        CallEventBus.sink = null
        methods = null
        super.onDestroy()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(MonitoringStatus.read(this))
            "start" -> {
                if (!MonitoringStatus.granted(this, android.Manifest.permission.READ_PHONE_STATE)) {
                    result.error("PERMISSION_REQUIRED", "The phone permission is needed to detect calls.", null)
                    return
                }
                try {
                    MonitoringService.start(this)
                    result.success(MonitoringStatus.read(this))
                } catch (e: Exception) {
                    result.error("START_FAILED", e.message ?: e.javaClass.simpleName, null)
                }
            }
            "stop" -> {
                MonitoringService.stop(this)
                result.success(MonitoringStatus.read(this))
            }
            "requestPermissions" -> requestMonitoringPermissions(result)
            "requestAccess" -> requestAccess(call.argument<String>("access"), result)
            "openAccessSettings" -> openAccessSettings(call.argument<String>("access"), result)
            "requestScreeningRole" -> requestScreeningRole(result)
            "requestBatteryExemption" -> {
                // Opens the system dialog; the screen re-reads the status when the app resumes.
                @Suppress("BatteryLife")
                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                    .setData(Uri.parse("package:$packageName"))
                startSafely(intent, result)
            }
            "requestOverlayPermission" -> {
                // "Display over other apps" for the caller card; re-read on resume.
                val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                    .setData(Uri.parse("package:$packageName"))
                startSafely(intent, result)
            }
            "openAppSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                    .setData(Uri.parse("package:$packageName"))
                startSafely(intent, result)
            }
            "recentEvents" -> result.success(CallEventBus.recent())
            "takeRoute" -> {
                result.success(pendingRoute)
                pendingRoute = null
            }
            "dismissCallNotification" -> {
                call.argument<String>("callId")?.let { CallNotifier.cancelPostCall(this, it) }
                result.success(null)
            }
            "clearCallNotifications" -> {
                CallNotifier.cancelAll(this)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun startSafely(intent: Intent, result: MethodChannel.Result) {
        try {
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    /**
     * Switches one item of the Monitoring screen's "Phone access" list on:
     * the permission dialog, the caller-ID role request, or the system screen
     * for the overlay and battery. Answers with the status (re-read on resume
     * after a system screen).
     */
    private fun requestAccess(access: String?, result: MethodChannel.Result) {
        when (access) {
            "phone" -> requestMonitoringPermissions(result, arrayOf(android.Manifest.permission.READ_PHONE_STATE))
            "callLog" -> requestMonitoringPermissions(result, arrayOf(android.Manifest.permission.READ_CALL_LOG))
            "notifications" ->
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    !MonitoringStatus.granted(this, android.Manifest.permission.POST_NOTIFICATIONS)
                ) {
                    requestMonitoringPermissions(result, arrayOf(android.Manifest.permission.POST_NOTIFICATIONS))
                } else {
                    // Granted, or Android 12 and older: only the notification settings switch them back on.
                    openSettings(accessSettingsIntent("notifications"))
                    result.success(MonitoringStatus.read(this))
                }
            "callerId" -> requestScreeningRole(result)
            "overlay", "battery" -> {
                @Suppress("BatteryLife")
                val intent = if (access == "battery") {
                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).setData(Uri.parse("package:$packageName"))
                } else {
                    accessSettingsIntent("overlay")
                }
                openSettings(intent)
                result.success(MonitoringStatus.read(this))
            }
            else -> result.error("UNKNOWN_ACCESS", "Unknown access: $access", null)
        }
    }

    /**
     * Opens the Android settings page of one item, where the user switches
     * it off (an app can't revoke its own access). Falls back to the app's
     * info page when the phone has no such page.
     */
    private fun openAccessSettings(access: String?, result: MethodChannel.Result) {
        result.success(openSettings(accessSettingsIntent(access)))
    }

    private fun accessSettingsIntent(access: String?): Intent = when (access) {
        "notifications" -> Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        "callerId" -> Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS)
        "overlay" -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION).setData(Uri.parse("package:$packageName"))
        "battery" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
        // Phone and call log: Android has no page for one permission; they are under "Permissions".
        else -> appDetailsIntent()
    }

    private fun appDetailsIntent() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(Uri.parse("package:$packageName"))

    /** Starts [intent], or the app's info page if the phone can't open it. */
    private fun openSettings(intent: Intent): Boolean {
        for (candidate in listOf(intent, appDetailsIntent())) {
            try {
                startActivity(candidate)
                return true
            } catch (e: Exception) {
                // Try the next one.
            }
        }
        return false
    }

    private fun requestMonitoringPermissions(
        result: MethodChannel.Result,
        wanted: Array<String> = MonitoringStatus.runtimePermissions(),
    ) {
        if (pendingPermissions != null) {
            result.error("BUSY", "A permission request is already open.", null)
            return
        }
        val missing = wanted.filterNot { MonitoringStatus.granted(this, it) }
        if (missing.isEmpty()) {
            result.success(permissionResult(emptyList()))
            return
        }
        pendingPermissions = result
        requestPermissions(missing.toTypedArray(), REQUEST_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_PERMISSIONS) return
        val result = pendingPermissions ?: return
        pendingPermissions = null
        // Denied without a rationale = "don't ask again": only Settings can grant it now.
        val blocked = permissions.filterIndexed { i, permission ->
            grantResults.getOrNull(i) != android.content.pm.PackageManager.PERMISSION_GRANTED &&
                !shouldShowRequestPermissionRationale(permission)
        }
        result.success(permissionResult(blocked))
    }

    private fun permissionResult(blocked: List<String>) =
        MonitoringStatus.read(this) + mapOf("blockedPermissions" to blocked.map { it.substringAfterLast('.') })

    private fun requestScreeningRole(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.success(MonitoringStatus.read(this))
            return
        }
        val roles = getSystemService(RoleManager::class.java)
        if (!roles.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) || roles.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(MonitoringStatus.read(this))
            return
        }
        if (pendingRole != null) {
            result.error("BUSY", "A role request is already open.", null)
            return
        }
        pendingRole = result
        @Suppress("DEPRECATION")
        startActivityForResult(roles.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING), REQUEST_SCREENING_ROLE)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SCREENING_ROLE) return
        pendingRole?.success(MonitoringStatus.read(this))
        pendingRole = null
    }
}
