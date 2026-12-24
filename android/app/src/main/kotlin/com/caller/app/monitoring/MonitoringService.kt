package com.caller.app.monitoring

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.telephony.PhoneStateListener
import android.telephony.TelephonyCallback
import android.telephony.TelephonyManager
import android.util.Log
import com.caller.app.MainActivity
import com.caller.app.R

/**
 * Foreground service that watches the phone state while monitoring is on.
 *
 * * Android 12+: [TelephonyCallback]; older versions: [PhoneStateListener].
 *   Both need READ_PHONE_STATE.
 * * On Android 12+ the callback gives no number, so the phone-state
 *   broadcast is also watched; it carries the number when READ_CALL_LOG is
 *   granted. [CallerScreeningService] is the other number source.
 *
 * Monitoring on/off is device-only (a SharedPreferences flag). The detected
 * calls are sent to the server by a [BackgroundEngine] running Dart.
 */
class MonitoringService : Service() {
    companion object {
        private const val CHANNEL_ID = "monitoring"
        private const val NOTIFICATION_ID = 1001
        private const val PREFS = "caller.monitoring"
        private const val KEY_ENABLED = "monitoring_enabled"

        @Volatile
        var isRunning = false
            private set

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

        private fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_ENABLED, enabled).apply()
        }

        fun start(context: Context) {
            setEnabled(context, true)
            context.startForegroundService(Intent(context, MonitoringService::class.java))
        }

        /** Also used at logout, so monitoring never outlives the session. */
        fun stop(context: Context) {
            setEnabled(context, false)
            context.stopService(Intent(context, MonitoringService::class.java))
        }
    }

    private lateinit var telephony: TelephonyManager
    private var telephonyCallback: TelephonyCallback? = null
    private var phoneStateListener: PhoneStateListener? = null
    private var numberReceiver: BroadcastReceiver? = null
    private var backgroundEngine: BackgroundEngine? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        telephony = getSystemService(TelephonyManager::class.java)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Restarted by the system after it was killed (intent == null): only
        // continue if the user still has monitoring switched on.
        if (!isEnabled(this) || !hasPhoneStatePermission()) {
            if (intent == null) CallEventBus.log("Restart skipped: monitoring is off or the phone permission was removed.")
            setEnabled(this, false)
            stopSelf()
            return START_NOT_STICKY
        }
        if (!goForeground()) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (!isRunning) {
            isRunning = true
            startSender()
            CallTracker.enable(this)
            registerListeners()
            CallEventBus.emit(
                "monitoring_started",
                mapOf("restarted" to (intent == null), "api" to listenerKind()),
            )
        }
        return START_STICKY
    }

    override fun onDestroy() {
        unregisterListeners()
        CallTracker.disable()
        CallerOverlay.hide(this)
        CallEventBus.callListener = null
        backgroundEngine?.destroy()
        backgroundEngine = null
        if (isRunning) {
            isRunning = false
            CallEventBus.emit("monitoring_stopped")
        }
        super.onDestroy()
    }

    /** The background engine sends every call event to the server (phase 5b). */
    private fun startSender() {
        try {
            val engine = BackgroundEngine(this)
            engine.start()
            backgroundEngine = engine
            CallEventBus.callListener = engine::deliver
        } catch (e: Exception) {
            // Calls are still detected and listed; they just aren't sent.
            Log.e(CallEventBus.TAG, "Could not start the background engine", e)
            CallEventBus.emit("error", mapOf("message" to "Calls can't be sent to the server: ${e.javaClass.simpleName}"))
        }
    }

    private fun hasPhoneStatePermission() =
        checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED

    private fun listenerKind() =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) "TelephonyCallback" else "PhoneStateListener"

    private fun goForeground(): Boolean {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Call monitoring", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shown while Caller is watching for incoming and outgoing calls."
                setShowBadge(false)
            },
        )
        val open = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_call)
            .setContentTitle("Call monitoring is on")
            .setContentText("Incoming and outgoing calls are being identified.")
            .setContentIntent(open)
            .setOngoing(true)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            true
        } catch (e: Exception) {
            // e.g. ForegroundServiceStartNotAllowedException when restarted from the background.
            Log.e(CallEventBus.TAG, "Could not start the foreground service", e)
            CallEventBus.emit("error", mapOf("message" to "Could not start monitoring: ${e.javaClass.simpleName}"))
            setEnabled(this, false)
            false
        }
    }

    private fun registerListeners() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val callback = object : TelephonyCallback(), TelephonyCallback.CallStateListener {
                override fun onCallStateChanged(state: Int) = CallTracker.onCallState(state)
            }
            telephony.registerTelephonyCallback(mainExecutor, callback)
            telephonyCallback = callback

            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    val state = intent.getStringExtra(TelephonyManager.EXTRA_STATE)
                    @Suppress("DEPRECATION")
                    val number = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER)
                    // Sent twice when READ_CALL_LOG is granted; only one copy has the number.
                    if (!number.isNullOrBlank()) {
                        when (state) {
                            TelephonyManager.EXTRA_STATE_RINGING -> CallTracker.onIncomingNumber(number, "phone_state")
                            TelephonyManager.EXTRA_STATE_OFFHOOK -> CallTracker.onOutgoingNumber(number, "phone_state")
                        }
                    }
                }
            }
            val filter = IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(receiver, filter)
            }
            numberReceiver = receiver
        } else {
            @Suppress("DEPRECATION")
            val listener = object : PhoneStateListener() {
                @Deprecated("Deprecated in Java")
                override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                    // The number is empty unless READ_CALL_LOG is granted.
                    if (!phoneNumber.isNullOrBlank()) {
                        when (state) {
                            TelephonyManager.CALL_STATE_RINGING -> CallTracker.onIncomingNumber(phoneNumber, "phone_state")
                            TelephonyManager.CALL_STATE_OFFHOOK -> CallTracker.onOutgoingNumber(phoneNumber, "phone_state")
                        }
                    }
                    CallTracker.onCallState(state)
                }
            }
            @Suppress("DEPRECATION")
            telephony.listen(listener, PhoneStateListener.LISTEN_CALL_STATE)
            phoneStateListener = listener
        }
    }

    private fun unregisterListeners() {
        telephonyCallback?.let { telephony.unregisterTelephonyCallback(it) }
        telephonyCallback = null
        @Suppress("DEPRECATION")
        phoneStateListener?.let { telephony.listen(it, PhoneStateListener.LISTEN_NONE) }
        phoneStateListener = null
        numberReceiver?.let { unregisterReceiver(it) }
        numberReceiver = null
    }
}
