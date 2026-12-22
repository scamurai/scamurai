package com.technion.scamurai.sms

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Telephony
import android.util.Log
import java.util.concurrent.Executors

/**
 * Gets Android's "sent / not sent" result for each part of a message that
 * [SmsStore.send] put in the Outbox. Any failed part marks the message
 * failed; the last part succeeding moves it to Sent (unless a part already
 * failed). Open screens are told through [SmsChannel.announceChanged].
 */
class SmsSentReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val uri = intent.data ?: return
        val part = intent.getIntExtra(EXTRA_PART, 0)
        val count = intent.getIntExtra(EXTRA_COUNT, 1)
        // Read before goAsync(): afterwards resultCode always reads 0.
        val code = resultCode
        val ok = code == Activity.RESULT_OK
        if (ok && part != count - 1) return

        val app = context.applicationContext
        val pending = goAsync()
        io.execute {
            try {
                val store = SmsStore(app)
                val changed = if (ok) {
                    store.setType(
                        uri,
                        Telephony.Sms.MESSAGE_TYPE_SENT,
                        onlyIfType = Telephony.Sms.MESSAGE_TYPE_OUTBOX,
                    )
                } else {
                    Log.w(TAG, "SMS part ${part + 1}/$count not sent, result=$code")
                    store.setType(uri, Telephony.Sms.MESSAGE_TYPE_FAILED)
                }
                if (changed != null) main.post { SmsChannel.announceChanged(changed) }
            } catch (e: Exception) {
                Log.e(TAG, "Could not record the send result", e)
            } finally {
                pending.finish()
            }
        }
    }

    companion object {
        private const val TAG = "SafeSMS"
        private const val ACTION = "com.technion.scamurai.SMS_SENT"
        private const val EXTRA_PART = "part"
        private const val EXTRA_COUNT = "count"
        private val io = Executors.newSingleThreadExecutor()
        private val main = Handler(Looper.getMainLooper())

        /** One result intent per part of the message stored at [uri]. */
        fun intentsFor(context: Context, uri: Uri, count: Int): ArrayList<PendingIntent> {
            val id = uri.lastPathSegment?.toIntOrNull() ?: 0
            return ArrayList((0 until count).map { part ->
                val intent = Intent(ACTION, uri, context, SmsSentReceiver::class.java)
                    .putExtra(EXTRA_PART, part)
                    .putExtra(EXTRA_COUNT, count)
                PendingIntent.getBroadcast(
                    context,
                    id * 32 + part,
                    intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
            })
        }
    }
}
