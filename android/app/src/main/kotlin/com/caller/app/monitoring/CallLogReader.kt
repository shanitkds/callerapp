package com.caller.app.monitoring

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CallLog
import android.util.Log
import android.telephony.PhoneNumberUtils

/**
 * Reads the system call log after a call (needs READ_CALL_LOG, allowed
 * because the app is a private APK). It tells a missed call from a rejected
 * one and gives the number when no other source did.
 */
object CallLogReader {
    data class Entry(val number: String?, val outcome: String?, val duration: Int?)

    fun canRead(context: Context): Boolean =
        context.checkSelfPermission(Manifest.permission.READ_CALL_LOG) == PackageManager.PERMISSION_GRANTED

    /** The newest entry of [callType] (`INCOMING` or `OUTGOING`) since [since] (ms), preferring [number]. */
    fun find(context: Context, since: Long, number: String?, callType: String = "INCOMING"): Entry? {
        if (!canRead(context)) return null
        val columns = arrayOf(CallLog.Calls.NUMBER, CallLog.Calls.TYPE, CallLog.Calls.DURATION)
        val allowedTypes = if (callType == "OUTGOING") {
            setOf(CallLog.Calls.OUTGOING_TYPE)
        } else {
            setOf(
                CallLog.Calls.INCOMING_TYPE,
                CallLog.Calls.MISSED_TYPE,
                CallLog.Calls.REJECTED_TYPE,
                CallLog.Calls.BLOCKED_TYPE,
                CallLog.Calls.VOICEMAIL_TYPE,
            )
        }
        return try {
            context.contentResolver.query(
                CallLog.Calls.CONTENT_URI,
                columns,
                "${CallLog.Calls.DATE} >= ?",
                // The log's date is when the call started; allow for clock skew.
                arrayOf((since - 10_000L).toString()),
                "${CallLog.Calls.DATE} DESC",
            )?.use { cursor ->
                var first: Entry? = null
                while (cursor.moveToNext()) {
                    val type = cursor.getInt(1)
                    if (type !in allowedTypes) continue
                    val duration = cursor.getInt(2)
                    val entry = Entry(
                        number = cursor.getString(0)?.takeIf { it.isNotBlank() },
                        outcome = outcomeFor(type, duration),
                        duration = duration,
                    )
                    if (number == null || entry.number == null || PhoneNumberUtils.compare(number, entry.number)) {
                        return@use entry
                    }
                    if (first == null) first = entry
                }
                first
            }
        } catch (e: SecurityException) {
            Log.w(CallEventBus.TAG, "Call log not readable", e)
            null
        }
    }

    private fun outcomeFor(type: Int, duration: Int): String? = when (type) {
        CallLog.Calls.INCOMING_TYPE -> "ANSWERED"
        CallLog.Calls.OUTGOING_TYPE -> if (duration > 0) "ANSWERED" else "MISSED"
        CallLog.Calls.MISSED_TYPE, CallLog.Calls.VOICEMAIL_TYPE -> "MISSED"
        CallLog.Calls.REJECTED_TYPE, CallLog.Calls.BLOCKED_TYPE -> "REJECTED"
        else -> null
    }
}
