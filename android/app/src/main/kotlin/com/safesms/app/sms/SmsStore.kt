package com.safesms.app.sms

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.Telephony
import android.telephony.PhoneNumberUtils
import android.telephony.SmsManager

/**
 * Reads and writes the phone's SMS store (the Telephony content provider).
 *
 * Only the default SMS app may write to it, so inserts silently fail until
 * SafeSMS holds the role. Every message is returned as a map with the keys
 * Dart's `Message` expects: id, address, body, timestamp, isIncoming,
 * contactName.
 */
class SmsStore(private val context: Context) {
    private val resolver get() = context.contentResolver
    private val contactCache = HashMap<String, String?>()

    /** Latest message of every conversation, newest first. */
    fun conversations(): List<Map<String, Any?>> {
        val latestByThread = LinkedHashMap<Long, Map<String, Any?>>()
        query(Telephony.Sms.CONTENT_URI, null, null, "${Telephony.Sms.DATE} DESC")?.use { c ->
            var rows = 0
            while (c.moveToNext() && rows < MAX_ROWS) {
                rows++
                val thread = c.getLong(c.getColumnIndexOrThrow(Telephony.Sms.THREAD_ID))
                if (!latestByThread.containsKey(thread)) {
                    toMessage(c)?.let { latestByThread[thread] = it }
                }
            }
        }
        return latestByThread.values.toList()
    }

    /** Every message in the conversation with [address], oldest first. */
    fun messages(address: String): List<Map<String, Any?>> {
        val thread = threadIdFor(address)
        val (selection, args) = if (thread != null) {
            "${Telephony.Sms.THREAD_ID} = ?" to arrayOf(thread.toString())
        } else {
            "${Telephony.Sms.ADDRESS} = ?" to arrayOf(address)
        }
        val result = ArrayList<Map<String, Any?>>()
        query(Telephony.Sms.CONTENT_URI, selection, args, "${Telephony.Sms.DATE} ASC")?.use { c ->
            while (c.moveToNext()) toMessage(c)?.let { result.add(it) }
        }
        return result
    }

    /** Sends [body] to [address] and stores it in the Sent box. */
    fun send(address: String, body: String): Map<String, Any?> {
        val manager = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }
        val parts = manager.divideMessage(body)
        manager.sendMultipartTextMessage(address, null, parts, null, null)

        val now = System.currentTimeMillis()
        val values = ContentValues().apply {
            put(Telephony.Sms.ADDRESS, address)
            put(Telephony.Sms.BODY, body)
            put(Telephony.Sms.DATE, now)
            put(Telephony.Sms.READ, 1)
            put(Telephony.Sms.SEEN, 1)
            put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_SENT)
        }
        val uri = resolver.insert(Telephony.Sms.Sent.CONTENT_URI, values)
        return message(uri, address, body, now, incoming = false)
    }

    /**
     * Stores a received message the filter judged safe in the Inbox.
     * [timestamp] is in milliseconds since the epoch.
     */
    fun insertIncoming(address: String, body: String, timestamp: Long): Map<String, Any?> {
        val values = ContentValues().apply {
            put(Telephony.Sms.ADDRESS, address)
            put(Telephony.Sms.BODY, body)
            put(Telephony.Sms.DATE, timestamp)
            put(Telephony.Sms.DATE_SENT, timestamp)
            put(Telephony.Sms.READ, 0)
            put(Telephony.Sms.SEEN, 0)
            put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_INBOX)
        }
        val uri = resolver.insert(Telephony.Sms.Inbox.CONTENT_URI, values)
        return message(uri, address, body, timestamp, incoming = true)
    }

    /** Saved contact name for [address], or null. Needs READ_CONTACTS. */
    fun contactName(address: String): String? = contactCache.getOrPut(address) {
        try {
            val uri = Uri.withAppendedPath(
                ContactsContract.PhoneLookup.CONTENT_FILTER_URI,
                Uri.encode(address),
            )
            resolver.query(
                uri,
                arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
        } catch (e: SecurityException) {
            null
        } catch (e: IllegalArgumentException) {
            null
        }
    }

    /**
     * The conversation with [address]. Tries the exact address first, then
     * the same number written another way (+972 54… vs 054…, spaces), so
     * opening a contact shows the history stored under another format.
     */
    private fun threadIdFor(address: String): Long? =
        exactThreadIdFor(address) ?: matchingThreadIdFor(address)

    private fun exactThreadIdFor(address: String): Long? =
        query(
            Telephony.Sms.CONTENT_URI,
            "${Telephony.Sms.ADDRESS} = ?",
            arrayOf(address),
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            if (c.moveToFirst()) c.getLong(c.getColumnIndexOrThrow(Telephony.Sms.THREAD_ID)) else null
        }

    private fun matchingThreadIdFor(address: String): Long? {
        if (!address.any { it.isDigit() } || address.any { it.isLetter() }) return null
        resolver.query(
            Telephony.Sms.CONTENT_URI,
            arrayOf(Telephony.Sms.THREAD_ID, Telephony.Sms.ADDRESS),
            null,
            null,
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            val seen = HashSet<Long>()
            while (c.moveToNext()) {
                val thread = c.getLong(0)
                if (!seen.add(thread)) continue
                val other = c.getString(1) ?: continue
                if (PhoneNumberUtils.compare(context, address, other)) return thread
            }
        }
        return null
    }

    private fun query(uri: Uri, selection: String?, args: Array<String>?, order: String): Cursor? =
        resolver.query(uri, PROJECTION, selection, args, order)

    private fun toMessage(c: Cursor): Map<String, Any?>? {
        val address = c.getString(c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)) ?: return null
        val type = c.getInt(c.getColumnIndexOrThrow(Telephony.Sms.TYPE))
        return mapOf(
            "id" to c.getLong(c.getColumnIndexOrThrow(Telephony.Sms._ID)).toString(),
            "address" to address,
            "body" to (c.getString(c.getColumnIndexOrThrow(Telephony.Sms.BODY)) ?: ""),
            "timestamp" to c.getLong(c.getColumnIndexOrThrow(Telephony.Sms.DATE)),
            "isIncoming" to (type == Telephony.Sms.MESSAGE_TYPE_INBOX),
            "contactName" to contactName(address),
        )
    }

    private fun message(
        uri: Uri?,
        address: String,
        body: String,
        timestamp: Long,
        incoming: Boolean,
    ): Map<String, Any?> = mapOf(
        // If the insert failed (not the default SMS app) the id is still unique.
        "id" to (uri?.lastPathSegment ?: "local-$timestamp"),
        "address" to address,
        "body" to body,
        "timestamp" to timestamp,
        "isIncoming" to incoming,
        "contactName" to contactName(address),
    )

    private companion object {
        /** Upper bound on rows scanned for the inbox, to keep it fast. */
        const val MAX_ROWS = 5000

        val PROJECTION = arrayOf(
            Telephony.Sms._ID,
            Telephony.Sms.THREAD_ID,
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
            Telephony.Sms.TYPE,
        )
    }
}
