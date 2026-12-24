package com.caller.app.monitoring

import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.provider.Settings
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import com.caller.app.MainActivity

/**
 * The caller card drawn over the call screen ("Display over other apps").
 *
 * * While ringing: compact (name or match, number), from `caller_identified`.
 * * Once answered: the customer's full details, from `caller_details`
 *   (pushed over the WebSocket, or fetched over HTTP).
 * * Drag it by the card; "Open" opens this call's page (customer details, notes, earlier calls);
 *   "×" closes it. It is removed when the call ends.
 *
 * [show] returns `false` when the card can't be shown (no permission, the
 * phone is locked, or the call is over), and the caller then uses the
 * notification instead. Main thread only.
 */
object CallerOverlay {
    private var view: View? = null
    private var shownCallId: String? = null
    private var params: WindowManager.LayoutParams? = null

    fun canShow(context: Context): Boolean {
        if (!Settings.canDrawOverlays(context)) return false
        val keyguard = context.getSystemService(KeyguardManager::class.java)
        return keyguard?.isKeyguardLocked != true // nothing private over the lock screen
    }

    fun show(context: Context, card: CallerCard): Boolean {
        if (CallTracker.activeCallId != card.callId || !canShow(context)) return false
        val app = context.applicationContext
        val windows = app.getSystemService(WindowManager::class.java) ?: return false
        return try {
            val content = build(app, card)
            val current = view
            if (current != null && shownCallId == card.callId) {
                windows.removeView(current) // same call: replace, keep the position
                windows.addView(content, params)
            } else {
                hideNow(app)
                val layout = WindowManager.LayoutParams(
                    WindowManager.LayoutParams.MATCH_PARENT,
                    WindowManager.LayoutParams.WRAP_CONTENT,
                    WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                    PixelFormat.TRANSLUCENT,
                ).apply {
                    gravity = Gravity.TOP
                    y = dp(app, 96)
                }
                windows.addView(content, layout)
                params = layout
            }
            view = content
            shownCallId = card.callId
            true
        } catch (e: Exception) {
            Log.e(CallEventBus.TAG, "Could not show the caller card", e)
            false
        }
    }

    /** At the end of the call (or when monitoring stops). */
    fun hide(context: Context, callId: String? = null) {
        if (callId == null || callId == shownCallId) hideNow(context.applicationContext)
    }

    private fun hideNow(context: Context) {
        val current = view ?: return
        try {
            context.getSystemService(WindowManager::class.java)?.removeView(current)
        } catch (e: Exception) {
            // Already gone.
        }
        view = null
        shownCallId = null
    }

    @SuppressLint("ClickableViewAccessibility", "SetTextI18n")
    private fun build(context: Context, card: CallerCard): View {
        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(context, 16), dp(context, 12), dp(context, 16), dp(context, 8))
            background = GradientDrawable().apply {
                setColor(Color.WHITE)
                cornerRadius = dp(context, 16).toFloat()
                setStroke(dp(context, 1), Color.parseColor("#DDDDDD"))
            }
            elevation = dp(context, 8).toFloat()
        }
        val header = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        header.addView(
            TextView(context).apply {
                text = if (card.callType == "OUTGOING") "Caller · Outgoing call" else "Caller"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
                setTextColor(Color.parseColor("#1565C0"))
            },
            LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f),
        )
        header.addView(
            TextView(context).apply {
                text = "×"
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
                setTextColor(Color.DKGRAY)
                setPadding(dp(context, 12), 0, 0, 0)
                contentDescription = "Close"
                setOnClickListener { hideNow(context) }
            },
        )
        root.addView(header)
        root.addView(
            TextView(context).apply {
                text = card.title
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
                setTypeface(typeface, Typeface.BOLD)
                setTextColor(Color.BLACK)
            },
        )
        for (line in card.lines) {
            root.addView(
                TextView(context).apply {
                    text = line.text
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
                    setTextColor(if (line.warning) Color.parseColor("#C62828") else Color.parseColor("#333333"))
                    if (line.warning) setTypeface(typeface, Typeface.BOLD)
                    setPadding(0, dp(context, 2), 0, 0)
                },
            )
        }
        root.addView(
            Button(context, null, android.R.attr.borderlessButtonStyle).apply {
                text = "Open in Caller"
                setTextColor(Color.parseColor("#1565C0"))
                setOnClickListener {
                    hideNow(context)
                    context.startActivity(
                        Intent(context, MainActivity::class.java)
                            .setAction(CallNotifier.ACTION_OPEN_ROUTE)
                            .putExtra(CallNotifier.EXTRA_ROUTE, card.openRoute)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    )
                }
            },
            LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { gravity = Gravity.END },
        )

        // Drag up and down so it doesn't cover the call buttons.
        var startY = 0
        var touchY = 0f
        root.setOnTouchListener { _, event ->
            val layout = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    startY = layout.y
                    touchY = event.rawY
                    false
                }
                MotionEvent.ACTION_MOVE -> {
                    layout.y = (startY + (event.rawY - touchY)).toInt().coerceAtLeast(0)
                    try {
                        view?.let { context.getSystemService(WindowManager::class.java)?.updateViewLayout(it, layout) }
                    } catch (e: Exception) {
                        // Removed meanwhile.
                    }
                    true
                }
                else -> false
            }
        }

        val frame = LinearLayout(context).apply {
            setPadding(dp(context, 12), 0, dp(context, 12), 0)
            addView(root, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        }
        return frame
    }

    private fun dp(context: Context, value: Int) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), context.resources.displayMetrics).toInt()
}
