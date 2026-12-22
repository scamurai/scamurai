package com.technion.scamurai.contacts

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Pass-through for Dart's `AndroidContactsRepository` on the
 * `safesms/contacts` channel: searches saved contacts by name or number.
 * Without READ_CONTACTS it answers with an empty list.
 */
class ContactsChannel(context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val resolver: ContentResolver = context.applicationContext.contentResolver
    private val main = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    /** Stops answering, when the engine goes away. */
    fun unregister() = channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "search") {
            result.notImplemented()
            return
        }
        val query = call.argument<String>("query") ?: ""
        io.execute {
            val contacts = try {
                search(query.trim())
            } catch (e: Exception) {
                emptyList()
            }
            main.post { result.success(contacts) }
        }
    }

    private fun search(query: String): List<Map<String, String>> {
        val uri = if (query.isEmpty()) {
            Phone.CONTENT_URI
        } else {
            Uri.withAppendedPath(Phone.CONTENT_FILTER_URI, Uri.encode(query))
        }
        val found = ArrayList<Map<String, String>>()
        val seen = HashSet<String>()
        resolver.query(
            uri,
            arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER),
            null,
            null,
            "${Phone.DISPLAY_NAME} COLLATE LOCALIZED ASC",
        )?.use { c ->
            while (c.moveToNext() && found.size < MAX_RESULTS) {
                val name = c.getString(0)
                val number = c.getString(1)
                // The same number often appears twice (e.g. synced accounts).
                val key = name + "|" + number?.filter { it.isDigit() }?.takeLast(9)
                if (name != null && number != null && seen.add(key)) {
                    found.add(mapOf("name" to name, "number" to number))
                }
            }
        }
        return found
    }

    companion object {
        /** Channel name; must match `lib/contacts/contacts_repository.dart`. */
        const val NAME = "safesms/contacts"

        /**
         * Safety bound only: the whole address book is listed, so a person
         * who scrolls for a name instead of typing it finds every contact.
         */
        private const val MAX_RESULTS = 10000

        private val io = Executors.newSingleThreadExecutor()
    }
}
