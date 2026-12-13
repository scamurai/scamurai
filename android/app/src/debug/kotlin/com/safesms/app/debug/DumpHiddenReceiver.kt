package com.safesms.app.debug

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.safesms.app.receive.HiddenStoreCipher
import com.safesms.app.receive.SmsBackgroundEngine
import java.io.File

/**
 * Debug builds only (this file and its manifest entry are in `src/debug`):
 * lets `tool/device_test.dart` read the encrypted hidden store. Writes the
 * decrypted records to `cache/blocked_sms_dump.jsonl`; the tool reads that
 * file with `run-as` and deletes it. Release builds have no such door.
 *
 *     adb shell am broadcast -n com.safesms.app/.debug.DumpHiddenReceiver
 */
class DumpHiddenReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val records = HiddenStoreCipher.readAll(File(context.filesDir, SmsBackgroundEngine.HIDDEN_FILE))
        File(context.cacheDir, "blocked_sms_dump.jsonl").writeText(records.joinToString("") { it + "\n" })
    }
}
