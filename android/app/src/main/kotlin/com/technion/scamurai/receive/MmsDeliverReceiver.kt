package com.technion.scamurai.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SubscriptionManager
import android.util.Log

/**
 * Gets every MMS notification while SafeSMS is the default SMS app. It says
 * only where the operator keeps the message.
 *
 * The notification is written to a file at once, so the message is not lost
 * if anything after that fails. `lib/sms/mms_receiver.dart` does the rest.
 */
class MmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.WAP_PUSH_DELIVER_ACTION) return
        val data = intent.getByteArrayExtra("data") ?: return
        val subscription = intent.getIntExtra(
            SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX,
            // The name that Android itself still sends as well.
            intent.getIntExtra("subscription", SubscriptionManager.INVALID_SUBSCRIPTION_ID),
        )
        Log.i("SafeSMS", "MMS notification received")
        MmsFiles.saveNotification(context, data, subscription)
        MmsRetryJob.schedule(context)

        val pendingResult = goAsync()
        SmsBackgroundEngine.processMms(context) { pendingResult.finish() }
    }
}
