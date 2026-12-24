package com.caller.app.monitoring

import android.content.Context
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.telephony.TelephonyManager
import java.util.UUID

/**
 * Turns phone-state changes into one record per call (incoming or outgoing):
 * * Incoming: `call_started` → `call_answered` (if picked up) → `call_ended`.
 * * Outgoing: `call_started` (OFFHOOK straight after IDLE) → `call_ended`.
 *   Android does not report when the remote party picks up an outgoing call,
 *   so the call log (if allowed) tells whether it was answered and its duration.
 *
 * The number can come from the call-screening service, the phone-state
 * broadcast or the call log, in any order, so it may arrive after the call
 * started (`number_updated`). Every event says where its data came from,
 * which is what the device test has to establish.
 *
 * All methods are called on the main thread.
 */
object CallTracker {
    /** How long a number reported just before RINGING/OFFHOOK still belongs to it. */
    private const val PENDING_NUMBER_MS = 15_000L

    /** The call log is written shortly after the call ends. */
    private val CALL_LOG_DELAYS_MS = longArrayOf(1_500L, 4_000L)

    private class ActiveCall(
        val id: String,
        val callType: String,
        val startedAt: Long,
        var number: String?,
        var numberSource: String?,
    ) {
        var answeredAt: Long? = null
    }

    private data class PendingNumber(
        val callType: String,
        val number: String?,
        val source: String,
        val at: Long,
    )

    private val main = Handler(Looper.getMainLooper())
    private val worker: Handler by lazy {
        Handler(HandlerThread("CallLogReader").apply { start() }.looper)
    }

    private var appContext: Context? = null
    private var enabled = false
    private var initialized = false
    private var lastState = TelephonyManager.CALL_STATE_IDLE
    private var current: ActiveCall? = null
    private var pendingNumber: PendingNumber? = null

    /** The call ringing or in progress right now, if any. */
    val activeCallId: String?
        get() = current?.id

    fun enable(context: Context) {
        appContext = context.applicationContext
        enabled = true
        initialized = false // the first callback only reports the current state
        current = null
        pendingNumber = null
    }

    fun disable() {
        enabled = false
        current = null
        pendingNumber = null
    }

    /**
     * A number seen for an incoming call. [number] is `null` for a hidden or
     * private number. [source]: `screening`, `phone_state` or `call_log`.
     */
    fun onIncomingNumber(number: String?, source: String) {
        if (!enabled) return
        val call = current
        when {
            call == null -> pendingNumber = PendingNumber("INCOMING", number, source, System.currentTimeMillis())
            call.callType != "INCOMING" || call.answeredAt != null || lastState == TelephonyManager.CALL_STATE_OFFHOOK ->
                // A second call while one is in progress (call waiting).
                if (source == "screening") {
                    CallEventBus.emit(
                        "second_call",
                        mapOf("callId" to call.id, "number" to number, "numberSource" to source),
                    )
                }
            call.number == null && !number.isNullOrBlank() -> updateNumber(call, number, source)
        }
    }

    /**
     * A number dialed for an outgoing call. [source]: `screening`,
     * `phone_state` or `call_log`.
     */
    fun onOutgoingNumber(number: String?, source: String) {
        if (!enabled) return
        val call = current
        when {
            call == null -> pendingNumber = PendingNumber("OUTGOING", number, source, System.currentTimeMillis())
            call.callType == "OUTGOING" && call.number == null && !number.isNullOrBlank() ->
                updateNumber(call, number, source)
        }
    }

    private fun updateNumber(call: ActiveCall, number: String, source: String) {
        call.number = number
        call.numberSource = source
        CallEventBus.emit(
            "number_updated",
            mapOf("callId" to call.id, "callType" to call.callType, "number" to number, "numberSource" to source),
        )
    }

    fun onCallState(state: Int) {
        if (!enabled) return
        if (!initialized) {
            initialized = true
            lastState = state
            if (state != TelephonyManager.CALL_STATE_IDLE) {
                CallEventBus.log("Monitoring started during a call; that call is not tracked.")
            }
            return
        }
        val previous = lastState
        lastState = state
        when (state) {
            TelephonyManager.CALL_STATE_RINGING -> onRinging(previous)
            TelephonyManager.CALL_STATE_OFFHOOK -> onOffHook(previous)
            TelephonyManager.CALL_STATE_IDLE -> onIdle()
        }
    }

    private fun consumePendingNumber(callType: String, now: Long): PendingNumber? {
        val pending = pendingNumber?.takeIf { it.callType == callType && now - it.at <= PENDING_NUMBER_MS }
        pendingNumber = null
        return pending
    }

    private fun onRinging(previous: Int) {
        if (previous != TelephonyManager.CALL_STATE_IDLE) {
            CallEventBus.log("Another call is ringing during a call; it is not tracked separately.")
            return
        }
        val now = System.currentTimeMillis()
        val pending = consumePendingNumber("INCOMING", now)
        val call = ActiveCall(UUID.randomUUID().toString(), "INCOMING", now, pending?.number, pending?.source)
        current = call
        emitStarted(call)
    }

    private fun onOffHook(previous: Int) {
        val call = current
        if (call == null) {
            if (previous == TelephonyManager.CALL_STATE_IDLE) {
                val now = System.currentTimeMillis()
                val pending = consumePendingNumber("OUTGOING", now)
                val outgoing = ActiveCall(UUID.randomUUID().toString(), "OUTGOING", now, pending?.number, pending?.source)
                current = outgoing
                emitStarted(outgoing)
            }
            return
        }
        if (call.callType == "INCOMING" && previous == TelephonyManager.CALL_STATE_RINGING && call.answeredAt == null) {
            call.answeredAt = System.currentTimeMillis()
            CallEventBus.emit("call_answered", mapOf("callId" to call.id))
        }
    }

    private fun emitStarted(call: ActiveCall) {
        CallEventBus.emit(
            "call_started",
            mapOf(
                "callId" to call.id,
                "callType" to call.callType,
                "number" to call.number,
                "numberSource" to call.numberSource,
            ),
        )
    }

    private fun onIdle() {
        val call = current ?: return
        current = null
        appContext?.let {
            CallNotifier.cancelCallerId(it, call.id)
            CallerOverlay.hide(it, call.id)
        }
        val endedAt = System.currentTimeMillis()
        val answeredAt = call.answeredAt
        val measured = answeredAt?.let { ((endedAt - it) / 1000).toInt() } ?: 0
        val fallbackOutcome = if (answeredAt != null) "ANSWERED" else "MISSED"
        val context = appContext

        if (context == null || !CallLogReader.canRead(context)) {
            emitEnded(call, endedAt, fallbackOutcome, if (answeredAt != null) "phone_state" else "assumed", measured)
            return
        }
        readCallLog(context, call, endedAt, fallbackOutcome, measured, attempt = 0)
    }

    private fun readCallLog(
        context: Context,
        call: ActiveCall,
        endedAt: Long,
        fallbackOutcome: String,
        measured: Int,
        attempt: Int,
    ) {
        worker.postDelayed({
            val entry = CallLogReader.find(context, since = call.startedAt, number = call.number, callType = call.callType)
            main.post {
                when {
                    entry != null -> {
                        if (call.number == null && !entry.number.isNullOrBlank()) {
                            call.number = entry.number
                            call.numberSource = "call_log"
                        }
                        val outcome = entry.outcome ?: fallbackOutcome
                        val source = if (entry.outcome != null) "call_log" else "assumed"
                        val duration = if (outcome == "ANSWERED") entry.duration ?: measured else 0
                        emitEnded(call, endedAt, outcome, source, duration)
                    }
                    attempt + 1 < CALL_LOG_DELAYS_MS.size ->
                        readCallLog(context, call, endedAt, fallbackOutcome, measured, attempt + 1)
                    else -> {
                        CallEventBus.log("No call log entry found for the call.")
                        emitEnded(
                            call, endedAt, fallbackOutcome,
                            if (call.answeredAt != null) "phone_state" else "assumed", measured,
                        )
                    }
                }
            }
        }, CALL_LOG_DELAYS_MS[attempt])
    }

    private fun emitEnded(call: ActiveCall, endedAt: Long, outcome: String, outcomeSource: String, duration: Int) {
        CallEventBus.emit(
            "call_ended",
            mapOf(
                "callId" to call.id,
                "callType" to call.callType,
                "number" to call.number,
                "numberSource" to call.numberSource,
                "outcome" to outcome,
                "outcomeSource" to outcomeSource,
                "duration" to duration,
                "startedAt" to call.startedAt,
                "answeredAt" to call.answeredAt,
                "endedAt" to endedAt,
            ),
        )
    }
}
