package com.caller.app.monitoring

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.caller.app.MainActivity
import com.caller.app.R

/**
 * The two notifications that monitoring shows (phase 5c):
 *
 * * **Caller ID**, while the phone is ringing or the call is in progress:
 *   the customer's name, "New caller", or "N customers on this number". It
 *   comes from the server lookup, so it is shown only if that answer arrives
 *   while the call is still active, and it is removed when the call ends.
 * * **Complete the call record**, after the server has saved the ended call
 *   as waiting for its form. Tapping it opens the post-call form
 *   (`/calls/<id>/complete`). It stays until the form is saved, or the user
 *   logs out.
 *
 * Background apps can't open a screen on modern Android, so these
 * notifications are the "popup" (see PROJECT_PLAN.md, Flutter App Design).
 * On the lock screen only a generic text is shown.
 */
object CallNotifier {
    private const val CHANNEL_CALLER_ID = "caller_id"
    private const val CHANNEL_POST_CALL = "post_call"
    private const val ID_CALLER = 2001
    private const val ID_POST_CALL = 2002

    const val ACTION_OPEN_ROUTE = "com.caller.app.OPEN_ROUTE"
    const val EXTRA_ROUTE = "route"

    /** Only these screens can be opened from a notification or the caller card. */
    private val ALLOWED_ROUTE = Regex("^(/calls/[0-9a-fA-F-]{36}(/complete)?|/leads/[0-9]{1,12})$")

    fun isAllowedRoute(route: String?): Boolean = route != null && ALLOWED_ROUTE.matches(route)

    /**
     * Ringing (`caller_identified`) or answered (`caller_details`, with the
     * full customer details): used when the caller card can't be shown.
     */
    fun showCallerId(context: Context, card: CallerCard) {
        val callId = card.callId
        if (CallTracker.activeCallId != callId) return // the call is already over
        val first = card.lines.firstOrNull()?.text ?: "Hidden number"
        val notification = builder(context, CHANNEL_CALLER_ID, card.title, first)
            .setStyle(Notification.BigTextStyle().bigText(card.lines.joinToString("\n") { it.text }.ifEmpty { first }))
            // Tapping opens this call's page, like the caller card's "Open": new
            // caller → enter their details; saved customer → check them and see
            // earlier calls. Filled in during the call, saved once it ends.
            .setContentIntent(openRoute(context, card.openRoute))
            .setCategory(Notification.CATEGORY_STATUS)
            .setOnlyAlertOnce(true)
            .setTimeoutAfter(10 * 60 * 1000L)
            .setPublicVersion(
                publicVersion(
                    context,
                    CHANNEL_CALLER_ID,
                    if (card.callType == "OUTGOING") "Outgoing call identified" else "Incoming call identified",
                ),
            )
            .build()
        manager(context)?.notify(callId, ID_CALLER, notification)
    }

    fun cancelCallerId(context: Context, callId: String) {
        manager(context)?.cancel(callId, ID_CALLER)
    }

    fun showPostCall(context: Context, fields: Map<String, Any?>) {
        val callId = fields["callId"] as? String ?: return
        val who = (fields["customerName"] as? String)
            ?: (fields["number"] as? String)?.takeIf { it.isNotBlank() }
            ?: "a hidden number"
        val outgoing = fields["callType"] == "OUTGOING"
        val message = if (outgoing) {
            val outcome = if (fields["outcome"] == "MISSED") "Outgoing call (no answer)" else "Outgoing call"
            "$outcome to $who. Tap to fill in the form."
        } else {
            val outcome = when (fields["outcome"]) {
                "MISSED" -> "Missed call"
                "REJECTED" -> "Rejected call"
                else -> "Call"
            }
            "$outcome with $who. Tap to fill in the form."
        }
        val notification = builder(context, CHANNEL_POST_CALL, "Complete the call record", message)
            .setContentIntent(openRoute(context, "/calls/$callId/complete"))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setAutoCancel(true)
            .setPublicVersion(publicVersion(context, CHANNEL_POST_CALL, "A call record needs completing"))
            .build()
        val manager = manager(context) ?: return
        manager.cancel(callId, ID_CALLER)
        manager.notify(callId, ID_POST_CALL, notification)
    }

    /** After the form is saved. */
    fun cancelPostCall(context: Context, callId: String) {
        manager(context)?.cancel(callId, ID_POST_CALL)
    }

    /** At logout: nothing of this user's calls stays on the phone's screen. */
    fun cancelAll(context: Context) {
        val manager = manager(context) ?: return
        for (shown in manager.activeNotifications) {
            if (shown.id == ID_CALLER || shown.id == ID_POST_CALL) manager.cancel(shown.tag, shown.id)
        }
    }

    private fun builder(context: Context, channel: String, title: String, text: String): Notification.Builder =
        Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setShowWhen(true)

    private fun publicVersion(context: Context, channel: String, text: String): Notification =
        Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle("Caller")
            .setContentText(text)
            .build()

    private fun openRoute(context: Context, route: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN_ROUTE)
            .putExtra(EXTRA_ROUTE, route)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            route.hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun manager(context: Context): NotificationManager? {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return null
        ensureChannels(manager)
        return manager
    }

    private fun ensureChannels(manager: NotificationManager) {
        if (manager.getNotificationChannel(CHANNEL_CALLER_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_CALLER_ID, "Caller ID", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Who is calling, shown while the phone rings."
                    setSound(null, null) // the ringtone is already playing
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                },
            )
        }
        if (manager.getNotificationChannel(CHANNEL_POST_CALL) == null) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_POST_CALL, "Call records to complete", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "Asks you to fill in the form after a call."
                    lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                },
            )
        }
    }
}
