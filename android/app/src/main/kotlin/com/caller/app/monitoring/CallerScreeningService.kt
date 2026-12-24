package com.caller.app.monitoring

import android.os.Build
import android.telecom.Call
import android.telecom.CallScreeningService
import androidx.annotation.RequiresApi

/**
 * Bound by Android (10+) for each incoming and outgoing call once the user
 * has made Caller the call-screening app. It only reads the number: every
 * call is allowed through, nothing is blocked, silenced or rejected.
 */
@RequiresApi(Build.VERSION_CODES.Q)
class CallerScreeningService : CallScreeningService() {
    override fun onScreenCall(callDetails: Call.Details) {
        // Answer first: Android waits for this before the phone rings or dials.
        respondToCall(callDetails, CallResponse.Builder().build())

        // Null or empty for hidden / private numbers.
        val number = callDetails.handle?.schemeSpecificPart?.takeIf { it.isNotBlank() }
        when (callDetails.callDirection) {
            Call.Details.DIRECTION_INCOMING -> CallTracker.onIncomingNumber(number, "screening")
            Call.Details.DIRECTION_OUTGOING -> CallTracker.onOutgoingNumber(number, "screening")
        }
    }
}
