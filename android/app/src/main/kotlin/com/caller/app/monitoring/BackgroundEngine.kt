package com.caller.app.monitoring

import android.content.Context
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * A Flutter engine without UI, owned by [MonitoringService], that runs
 * `monitoringEntrypoint` (lib/main.dart). It sends the calls to the server
 * through the app's Dart API client and outbox, so it works while the app's
 * screens are closed.
 *
 * Channel `caller/monitoring/background`:
 * * native → Dart `event`: a call event (buffered until Dart says `ready`).
 * * Dart → native `ready`, `report` (shown on the Monitoring screen;
 *   `caller_identified` and `caller_details` show the [CallerOverlay] card
 *   or a [CallNotifier] notification, `form_pending` a notification) and `stopMonitoring` (e.g. nobody is signed in).
 *
 * Main thread only.
 */
class BackgroundEngine(context: Context) {
    companion object {
        private const val CHANNEL = "caller/monitoring/background"
        private const val ENTRYPOINT = "monitoringEntrypoint"
        private const val MAX_BUFFER = 100
    }

    private val appContext = context.applicationContext
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private val buffer = ArrayDeque<Map<String, Any?>>()

    fun start() {
        if (engine != null) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(appContext)
        loader.ensureInitializationComplete(appContext, null)

        val newEngine = FlutterEngine(appContext) // registers the plugins (secure storage, sqflite)
        channel = MethodChannel(newEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "ready" -> {
                        ready = true
                        while (buffer.isNotEmpty()) deliver(buffer.removeFirst())
                        result.success(null)
                    }
                    "report" -> {
                        @Suppress("UNCHECKED_CAST")
                        val fields = (call.arguments as? Map<String, Any?>).orEmpty()
                        val type = fields["type"] as? String ?: "log"
                        when (type) {
                            // The card over the call screen; the notification when it can't be shown.
                            "caller_identified", "caller_details" -> CallerCard.from(fields)?.let { card ->
                                if (CallerOverlay.show(appContext, card)) {
                                    CallNotifier.cancelCallerId(appContext, card.callId)
                                } else {
                                    CallNotifier.showCallerId(appContext, card)
                                }
                            }
                            "form_pending" -> CallNotifier.showPostCall(appContext, fields)
                        }
                        CallEventBus.emit(type, fields - "type")
                        result.success(null)
                    }
                    "stopMonitoring" -> {
                        val reason = call.argument<String>("reason") ?: "Monitoring stopped."
                        CallEventBus.emit("error", mapOf("message" to reason))
                        result.success(null)
                        MonitoringService.stop(appContext)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        newEngine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRYPOINT),
        )
        engine = newEngine
        Log.i(CallEventBus.TAG, "Background engine started")
    }

    fun deliver(event: Map<String, Any?>) {
        val target = channel ?: return
        if (!ready) {
            buffer.addLast(event)
            while (buffer.size > MAX_BUFFER) buffer.removeFirst()
            return
        }
        target.invokeMethod("event", event)
    }

    fun destroy() {
        channel?.setMethodCallHandler(null)
        channel = null
        engine?.destroy()
        engine = null
        ready = false
        buffer.clear()
        Log.i(CallEventBus.TAG, "Background engine stopped")
    }
}
