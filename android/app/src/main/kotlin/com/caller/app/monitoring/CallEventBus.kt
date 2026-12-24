package com.caller.app.monitoring

import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.EventChannel

/**
 * Carries monitoring events to the Flutter UI (`caller/monitoring/events`),
 * to the background sender ([callListener]) and to Logcat (tag
 * `CallerMonitor`).
 *
 * The last [MAX_RECENT] events are kept in memory so the Monitoring screen
 * can show what happened while it was closed. Everything runs on the main
 * thread.
 */
object CallEventBus {
    const val TAG = "CallerMonitor"
    private const val MAX_RECENT = 50

    /** Events the background sender turns into `/calls/...` requests. */
    private val CALL_EVENTS = setOf("call_started", "number_updated", "call_answered", "call_ended")

    /** Screen updates that are not listed as activity. */
    private val STATUS_ONLY = setOf("sync_status")

    private val main = Handler(Looper.getMainLooper())
    private val recent = ArrayDeque<Map<String, Any?>>()

    /** Set while the Flutter UI is listening. */
    var sink: EventChannel.EventSink? = null

    /** Set by [MonitoringService] while its background engine runs. */
    var callListener: ((Map<String, Any?>) -> Unit)? = null

    fun emit(type: String, fields: Map<String, Any?> = emptyMap()) {
        val event = mapOf("type" to type, "at" to System.currentTimeMillis()) + fields
        Log.i(TAG, "$type ${fields.filterValues { it != null }}")
        main.post {
            if (type !in STATUS_ONLY) {
                recent.addFirst(event)
                while (recent.size > MAX_RECENT) recent.removeLast()
            }
            sink?.success(event)
            if (type in CALL_EVENTS) callListener?.invoke(event)
        }
    }

    fun log(message: String) = emit("log", mapOf("message" to message))

    /** Newest first. */
    fun recent(): List<Map<String, Any?>> = recent.toList()
}
