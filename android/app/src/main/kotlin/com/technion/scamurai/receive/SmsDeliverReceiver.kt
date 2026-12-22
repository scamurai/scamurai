package com.technion.scamurai.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.provider.Telephony
import android.util.Log

/**
 * Gets every incoming SMS while SafeSMS is the default SMS app
 * (SMS_DELIVER goes only to the default app) and passes it straight to Dart.
 *
 * Nothing is stored or shown here: Dart decides, then stores and notifies
 * only safe messages. Logs how long the decision took (target: under 1 s).
 */
class SmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_DELIVER_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
        if (parts.isNullOrEmpty()) return

        val sender = parts[0].displayOriginatingAddress ?: parts[0].originatingAddress ?: return
        val body = parts.joinToString("") { it.displayMessageBody ?: "" }
        val sms = mapOf<String, Any>(
            "sender" to sender,
            "body" to body,
            "timestamp" to System.currentTimeMillis(),
        )

        val started = SystemClock.elapsedRealtime()
        val pendingResult = goAsync()
        SmsBackgroundEngine.deliver(context, sms) { verdict ->
            val ms = SystemClock.elapsedRealtime() - started
            Log.i(TAG, "SMS decided: verdict=$verdict in ${ms}ms")
            pendingResult.finish()
        }
    }

    private companion object {
        const val TAG = "SafeSMS"
    }
}
