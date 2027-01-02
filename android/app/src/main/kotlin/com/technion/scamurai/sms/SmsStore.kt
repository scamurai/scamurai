package com.technion.scamurai.sms

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.ContactsContract
import android.provider.Telephony
import android.telephony.SmsManager
import java.util.concurrent.ConcurrentHashMap

/**
 * Reads and writes the phone's SMS store (the Telephony content provider).
 *
 * Only the default SMS app may write to it, so inserts silently fail until
 * SafeSMS holds the role. Every message is returned as a map with the keys
 * Dart's `Message` expects: id, address, body, timestamp, isIncoming,
 * contactName; a picture message also has pictures and hasOtherFile. Those
 * come from [MmsStore].
 */
class SmsStore(private val context: Context) {
    private val mms = MmsStore(context)
    private val resolver get() = context.contentResolver

    /**
     * Contact name per address; [NO_CONTACT] for an address that is not a
     * saved contact, so unknown senders are not looked up again on every
     * inbox load. Emptied as soon as a contact is added, edited or deleted
     * ([ContactChanges]), and every [CONTACT_CACHE_MS] as a backup in case a
     * change was missed. Read from more than one thread.
     */
    private val contactCache = ConcurrentHashMap<String, String>()
    @Volatile private var contactCacheStarted = 0L
    @Volatile private var contactCacheVersion = -1L
    @Volatile private var phoneBook: PhoneBook? = null

    /**
     * Latest message of every conversation, newest first. Android can keep
     * two numbers that only end the same in one thread; each of them is a
     * conversation of its own here.
     */
    fun conversations(): List<Map<String, Any?>> {
        val latestByThread = LinkedHashMap<Long, MutableList<Map<String, Any?>>>()
        query(Telephony.Sms.CONTENT_URI, null, null, "${Telephony.Sms.DATE} DESC")?.use { c ->
            var rows = 0
            while (c.moveToNext() && rows < MAX_ROWS) {
                rows++
                val thread = c.getLong(c.getColumnIndexOrThrow(Telephony.Sms.THREAD_ID))
                val latest = latestByThread.getOrPut(thread) { ArrayList(1) }
                val address = c.getString(c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)) ?: continue
                if (latest.all { PhoneKey.isLookalike(addressOf(it), address) }) {
                    toMessage(c)?.let { latest.add(it) }
                }
            }
        }
        for (message in mms.latestPerThread()) {
            val latest = latestByThread.getOrPut(message.thread) { ArrayList(1) }
            val index = latest.indexOfFirst { !PhoneKey.isLookalike(addressOf(it), message.address) }
            if (index < 0) {
                latest.add(toMessage(message))
            } else if (timeOf(latest[index]) < message.timestamp) {
                latest[index] = toMessage(message)
            }
        }
        return latestByThread.values.flatten().sortedByDescending { timeOf(it) }
    }

    /**
     * The newest [limit] messages in the conversation with [address] (only
     * those older than [before], in ms, when given), oldest first. Reading a
     * page instead of the whole history keeps opening a chat fast. Throws
     * when the store cannot be read: a hidden message that seems not to be
     * saved yet would be saved twice.
     */
    fun messages(address: String, before: Long? = null, limit: Int = 100): List<Map<String, Any?>> {
        val thread = threadIdFor(address)
        val where = StringBuilder()
        val args = ArrayList<String>()
        if (thread != null) {
            where.append("${Telephony.Sms.THREAD_ID} = ?")
            args.add(thread.toString())
        } else {
            where.append("${Telephony.Sms.ADDRESS} = ?")
            args.add(address)
        }
        if (before != null) {
            where.append(" AND ${Telephony.Sms.DATE} < ?")
            args.add(before.toString())
        }
        val max = limit.coerceIn(1, 500)
        // Null means that the provider failed. Throw, so that it is not
        // mistaken for a conversation without messages.
        val result = checkNotNull(newest(where.toString(), args.toTypedArray(), max, address)) {
            "The SMS store could not be read"
        }
        checkReadable()
        if (thread != null) {
            mms.messages(thread, before, max) { !PhoneKey.isLookalike(it, address) }
                .mapTo(result) { toMessage(it) }
            result.sortByDescending { timeOf(it) }
        }
        return result.take(max).reversed()
    }

    /**
     * The newest [max] SMS that match [where], newest first, or null when the
     * store does not answer. With [address], leaves out the messages of
     * another number that only ends the same: Android can keep both in one
     * thread, and a stranger's message must not appear in a contact's chat.
     */
    private fun newest(
        where: String,
        args: Array<String>,
        max: Int,
        address: String?,
    ): ArrayList<Map<String, Any?>>? {
        val order = "${Telephony.Sms.DATE} DESC"
        val limited = try {
            query(Telephony.Sms.CONTENT_URI, where, args, "$order LIMIT $max")
        } catch (e: IllegalArgumentException) {
            // Some phone makers' SMS stores refuse LIMIT; read and stop early.
            null
        }
        var leftOut = false
        fun read(cursor: Cursor): ArrayList<Map<String, Any?>> {
            val result = ArrayList<Map<String, Any?>>()
            cursor.use { c ->
                while (result.size < max && c.moveToNext()) {
                    val message = toMessage(c) ?: continue
                    if (address != null && PhoneKey.isLookalike(addressOf(message), address)) {
                        leftOut = true
                    } else {
                        result.add(message)
                    }
                }
            }
            return result
        }
        if (limited != null) {
            val result = read(limited)
            // A page with messages left out may be short although older
            // messages exist: then read on without the LIMIT.
            if (!leftOut) return result
        }
        return query(Telephony.Sms.CONTENT_URI, where, args, order)?.let { read(it) }
    }

    /**
     * Up to [limit] messages whose text contains [text], newest first: from
     * every conversation, or only from the one with [address] when given.
     * SQLite's LIKE ignores case for English letters; Hebrew and Arabic
     * have none.
     */
    fun search(text: String, address: String? = null, limit: Int = 100): List<Map<String, Any?>> {
        val needle = text.trim()
        if (needle.isEmpty()) return emptyList()
        val thread = address?.let { threadIdFor(it) }
        val escaped = needle.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        val where = StringBuilder("${Telephony.Sms.BODY} LIKE ? ESCAPE '\\'")
        val argList = arrayListOf("%$escaped%")
        if (address != null) {
            if (thread != null) {
                where.append(" AND ${Telephony.Sms.THREAD_ID} = ?")
                argList.add(thread.toString())
            } else {
                where.append(" AND ${Telephony.Sms.ADDRESS} = ?")
                argList.add(address)
            }
        }
        val max = limit.coerceIn(1, 500)
        val result = newest(where.toString(), argList.toTypedArray(), max, address) ?: ArrayList()
        // Without a conversation with this address there is nothing to find.
        if (address == null || thread != null) {
            mms.search(needle, thread, max) { address == null || !PhoneKey.isLookalike(it, address) }
                .mapTo(result) { toMessage(it) }
        }
        result.sortByDescending { timeOf(it) }
        return result.take(max)
    }

    /**
     * Stores [body] to [address] in the Outbox, then sends it. When Android
     * reports the result, [SmsSentReceiver] moves it to Sent or marks it
     * failed, so a message that never left the phone is not shown as sent.
     */
    fun send(address: String, body: String): Map<String, Any?> {
        val manager = smsManager()
        val parts = manager.divideMessage(body)

        val now = System.currentTimeMillis()
        val values = ContentValues().apply {
            put(Telephony.Sms.ADDRESS, address)
            put(Telephony.Sms.BODY, body)
            put(Telephony.Sms.DATE, now)
            put(Telephony.Sms.READ, 1)
            put(Telephony.Sms.SEEN, 1)
            put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_OUTBOX)
        }
        val uri = resolver.insert(Telephony.Sms.Outbox.CONTENT_URI, values)
        val sentIntents = uri?.let { SmsSentReceiver.intentsFor(context, it, parts.size) }
        try {
            manager.sendMultipartTextMessage(address, null, parts, sentIntents, null)
        } catch (e: Exception) {
            uri?.let { setType(it, Telephony.Sms.MESSAGE_TYPE_FAILED) }
            throw e
        }
        return message(uri, address, body, now, incoming = false)
    }

    /**
     * Sends the stored message with [id] again (a failed one): moves the same
     * row back to the Outbox with the current time, so no copy appears, and
     * [SmsSentReceiver] moves it to Sent or Failed as for a new message.
     */
    fun resend(id: String): Map<String, Any?> {
        val uri = Uri.withAppendedPath(Telephony.Sms.CONTENT_URI, id)
        val (address, body) = resolver.query(
            uri,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY),
            null,
            null,
            null,
        )?.use { c -> if (c.moveToFirst()) c.getString(0) to (c.getString(1) ?: "") else null }
            ?: throw IllegalArgumentException("No stored message $id")
        if (address == null) throw IllegalArgumentException("Message $id has no address")

        val now = System.currentTimeMillis()
        val values = ContentValues().apply {
            put(Telephony.Sms.TYPE, Telephony.Sms.MESSAGE_TYPE_OUTBOX)
            put(Telephony.Sms.DATE, now)
        }
        resolver.update(uri, values, null, null)

        val manager = smsManager()
        val parts = manager.divideMessage(body)
        try {
            manager.sendMultipartTextMessage(
                address,
                null,
                parts,
                SmsSentReceiver.intentsFor(context, uri, parts.size),
                null,
            )
        } catch (e: Exception) {
            setType(uri, Telephony.Sms.MESSAGE_TYPE_FAILED)
            throw e
        }
        return message(uri, address, body, now, incoming = false)
    }

    private fun smsManager(): SmsManager =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }

    /**
     * Sets the box of the stored message at [uri] (Sent, Failed, ...) and
     * returns it as a message map, or null if it is gone. With [onlyIfType],
     * changes it only while it still has that type.
     */
    fun setType(uri: Uri, type: Int, onlyIfType: Int? = null): Map<String, Any?>? {
        val values = ContentValues().apply { put(Telephony.Sms.TYPE, type) }
        val (where, args) = if (onlyIfType != null) {
            "${Telephony.Sms.TYPE} = ?" to arrayOf(onlyIfType.toString())
        } else {
            null to null
        }
        resolver.update(uri, values, where, args)
        return resolver.query(uri, PROJECTION, null, null, null)?.use { c ->
            if (c.moveToFirst()) toMessage(c) else null
        }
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
        // A null uri means the store refused it (for example, SafeSMS is not
        // the default SMS app). Throw so Dart can retry and keep the message
        // instead of believing it was saved.
        val uri = resolver.insert(Telephony.Sms.Inbox.CONTENT_URI, values)
            ?: throw IllegalStateException("The SMS store did not save the message")
        return message(uri, address, body, timestamp, incoming = true)
    }

    /**
     * Every received SMS, newest first, for the setup cleanup. Not
     * capped like [conversations]: a scam must not survive by being old.
     * Throws when the store cannot be read, so that the cleanup does not
     * count the messages as checked.
     */
    fun inbox(): List<Map<String, Any?>> {
        val result = ArrayList<Map<String, Any?>>()
        val cursor = query(Telephony.Sms.Inbox.CONTENT_URI, null, null, "${Telephony.Sms.DATE} DESC")
        checkNotNull(cursor) { "The SMS store could not be read" }
        cursor.use { c ->
            while (c.moveToNext()) toMessage(c)?.let { result.add(it) }
        }
        checkReadable()
        return result
    }

    /**
     * Stores a received picture message the filter judged safe, once however
     * often it is called. [parts]: see [MmsStore.insertIncoming].
     */
    fun insertIncomingMms(
        id: String,
        address: String,
        timestamp: Long,
        subject: String,
        parts: List<Map<*, *>>,
    ): Map<String, Any?> = toMessage(mms.insertIncoming(id, address, timestamp, subject, parts))

    /**
     * Whether that picture message is stored. Throws when the store cannot be
     * read, so that the message is not stored or hidden a second time.
     */
    fun hasMms(id: String): Boolean {
        if (mms.has(id)) return true
        checkReadable()
        return false
    }

    /** The bytes of a picture of a stored message, or null when it is gone. */
    fun picture(id: String): ByteArray? = mms.picture(id)

    /**
     * Removes the stored message with [id]. False when it is still there:
     * without write access Android deletes nothing and reports no error.
     * Throws when the store cannot be read to find out. Default SMS app only.
     */
    fun delete(id: String): Boolean {
        val uri = Uri.withAppendedPath(Telephony.Sms.CONTENT_URI, id)
        if (resolver.delete(uri, null, null) > 0) return true
        val cursor = query(uri, null, null, Telephony.Sms._ID)
        checkNotNull(cursor) { "The SMS store could not be read" }
        val gone = cursor.use { it.count == 0 }
        checkReadable()
        return gone
    }

    /** Throws when Android refuses the messages: a query then finds nothing. */
    private fun checkReadable() =
        check(ReadAccess.sms(context)) { "Android does not let the app read the SMS store" }

    /** Saved contact name for [address], or null, also without contacts. */
    fun contactName(address: String): String? =
        try {
            lookupContact(address)
        } catch (e: IllegalStateException) {
            null
        }

    /**
     * Saved contact name for [address], or null when no contact has it.
     * Throws when the contacts cannot be read, so that strict mode does not
     * take a contact for a stranger.
     */
    fun lookupContact(address: String): String? {
        val now = SystemClock.elapsedRealtime()
        // Watch first and read the version before the contacts: a change that
        // lands while they are being read then empties the cache again on
        // the next call. A saved contact must be trusted from its first
        // message, not up to 2 minutes later.
        ContactChanges.watch(context)
        val version = ContactChanges.version
        if (version != contactCacheVersion || now - contactCacheStarted > CONTACT_CACHE_MS) {
            contactCache.clear()
            phoneBook = null
            contactCacheStarted = now
            contactCacheVersion = version
        }
        val name = contactCache[address] ?: run {
            val book = phoneBook ?: loadPhoneBook()?.also { phoneBook = it }
                // Not kept: ask again next time.
                ?: throw IllegalStateException("The contacts could not be read")
            (book.nameFor(address) ?: NO_CONTACT).also { contactCache[address] = it }
        }
        return if (name === NO_CONTACT) null else name
    }

    /**
     * Every saved phone number with its contact's name, read in one query.
     * Asking the contacts provider about each sender took about 6 ms per
     * sender, seconds for a full inbox. Null when the contacts cannot be
     * read, for example without READ_CONTACTS.
     */
    private fun loadPhoneBook(): PhoneBook? =
        try {
            val names = HashMap<String, String>()
            resolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.NUMBER,
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ),
                null,
                null,
                null,
            )?.use { c ->
                while (c.moveToNext()) {
                    val number = c.getString(0) ?: continue
                    val name = c.getString(1) ?: continue
                    PhoneKey.of(number)?.let { names.putIfAbsent(it, name) }
                }
                PhoneBook(names)
                    // Refused contacts look like no contacts at all.
                    .takeIf { ReadAccess.contacts(context) }
            }
        } catch (e: SecurityException) {
            null
        } catch (e: IllegalArgumentException) {
            null
        }

    /** The name of each saved number's contact, by the number's [PhoneKey]. */
    private class PhoneBook(private val names: Map<String, String>) {
        /**
         * Name of the contact whose number is [address], also when written
         * another way (+972 54…, 972 54… or 054…). Sender names with letters
         * ("Bank") are never a contact's number.
         */
        fun nameFor(address: String): String? = PhoneKey.of(address)?.let { names[it] }
    }

    /**
     * The conversation with [address]. Tries the exact address first, then
     * the same number written another way (+972 54… vs 054…, spaces), so
     * opening a contact shows the history stored under another format.
     */
    private fun threadIdFor(address: String): Long? =
        exactThreadIdFor(address)
            ?: matchingThreadIdFor(address)
            // Someone who only ever sent pictures.
            ?: mms.threadOf { it == address || PhoneKey.isSame(it, address) }

    private fun exactThreadIdFor(address: String): Long? {
        // Only the newest row's thread id is needed, not every message.
        val columns = arrayOf(Telephony.Sms.THREAD_ID)
        val where = "${Telephony.Sms.ADDRESS} = ?"
        val args = arrayOf(address)
        val order = "${Telephony.Sms.DATE} DESC"
        val cursor = try {
            resolver.query(Telephony.Sms.CONTENT_URI, columns, where, args, "$order LIMIT 1")
        } catch (e: IllegalArgumentException) {
            // Some phone makers' SMS stores refuse LIMIT.
            resolver.query(Telephony.Sms.CONTENT_URI, columns, where, args, order)
        }
        return cursor?.use { c -> if (c.moveToFirst()) c.getLong(0) else null }
    }

    private fun matchingThreadIdFor(address: String): Long? {
        val key = PhoneKey.of(address) ?: return null
        resolver.query(
            Telephony.Sms.CONTENT_URI,
            arrayOf(Telephony.Sms.THREAD_ID, Telephony.Sms.ADDRESS),
            null,
            null,
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            val seen = HashSet<Pair<Long, String>>()
            while (c.moveToNext()) {
                val thread = c.getLong(0)
                val other = c.getString(1) ?: continue
                // Not only the first message of a thread: Android can keep
                // two numbers that end the same in one thread.
                if (!seen.add(thread to other)) continue
                if (PhoneKey.of(other) == key) return thread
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
            "failed" to (type == Telephony.Sms.MESSAGE_TYPE_FAILED),
            "contactName" to contactName(address),
        )
    }

    private fun toMessage(m: MmsStore.Mms): Map<String, Any?> = mapOf(
        // SMS and MMS are numbered separately.
        "id" to "mms-${m.id}",
        "address" to m.address,
        "body" to m.body,
        "timestamp" to m.timestamp,
        "isIncoming" to true,
        "failed" to false,
        "contactName" to contactName(m.address),
        "pictures" to m.pictures,
        "hasOtherFile" to m.hasOtherFile,
    )

    private fun timeOf(message: Map<String, Any?>): Long = message["timestamp"] as Long

    private fun addressOf(message: Map<String, Any?>): String = message["address"] as String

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
        "failed" to false,
        "contactName" to contactName(address),
    )

    private companion object {
        /** Upper bound on rows scanned for the inbox, to keep it fast. */
        const val MAX_ROWS = 5000

        /**
         * Longest that contact names are remembered, in milliseconds. A
         * backup only: [ContactChanges] empties the cache at once.
         */
        const val CONTACT_CACHE_MS = 2 * 60 * 1000L

        /** Cached value for an address that is not a saved contact. */
        val NO_CONTACT = String(charArrayOf())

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
