package com.technion.scamurai.debug

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.technion.scamurai.receive.HiddenStoreCipher
import com.technion.scamurai.receive.SmsBackgroundEngine
import java.io.File

/**
 * Debug builds only (this file and its manifest entry are in `src/debug`):
 * lets `tool/device_test.dart` read the encrypted hidden store. Writes the
 * decrypted records to `cache/blocked_sms_dump.jsonl`; the tool reads that
 * file with `run-as` and deletes it. Release builds have no such door.
 *
 *     adb shell am broadcast -n com.technion.scamurai/.debug.DumpHiddenReceiver
 */
class DumpHiddenReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val fallback = File(context.filesDir, SmsBackgroundEngine.FALLBACK_FOLDER).listFiles().orEmpty()
            .filter { it.name.endsWith(SmsBackgroundEngine.FALLBACK_ENDING) }
            .sortedBy { it.name }
        val records = (listOf(File(context.filesDir, SmsBackgroundEngine.HIDDEN_FILE)) + fallback)
            .flatMap { HiddenStoreCipher.readAll(it) }
        File(context.cacheDir, "blocked_sms_dump.jsonl").writeText(records.joinToString("") { it + "\n" })
    }
}
