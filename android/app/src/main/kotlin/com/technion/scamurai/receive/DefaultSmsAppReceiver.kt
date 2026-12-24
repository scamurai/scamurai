package com.technion.scamurai.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.io.IOException

/**
 * Android calls this when SafeSMS becomes the default SMS app or stops being
 * it. Another app receives the messages in between, so the setup cleanup has
 * to check all messages again. Counted instead of deleting the cleanup's
 * record: a check that is running now would write that record again.
 */
class DefaultSmsAppReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.ACTION_DEFAULT_SMS_PACKAGE_CHANGED) return
        try {
            // One byte for each change, so the size of the file is the count.
            FileOutputStream(File(context.filesDir, CHANGES_FILE), true).use { it.write(1) }
        } catch (e: IOException) {
            Log.e(TAG, "Could not count a change of the default SMS app", e)
        }
    }

    private companion object {
        const val TAG = "SafeSMS"

        /** Must match `lib/sms/cleanup_record.dart`. */
        const val CHANGES_FILE = "default_sms_app_changes"
    }
}
