package com.technion.scamurai.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import java.io.File

/**
 * Android calls this when SafeSMS becomes the default SMS app or stops being
 * it. Another app receives the messages in between, so the setup cleanup has
 * to check all messages again: forget that it already did.
 */
class DefaultSmsAppReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.ACTION_DEFAULT_SMS_PACKAGE_CHANGED) return
        File(context.filesDir, CLEANUP_RECORD).delete()
    }

    private companion object {
        /** Must match `lib/sms/cleanup_record.dart`. */
        const val CLEANUP_RECORD = "cleanup_done.txt"
    }
}
