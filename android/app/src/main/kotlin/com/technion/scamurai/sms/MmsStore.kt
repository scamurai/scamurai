package com.technion.scamurai.sms

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.provider.Telephony
import android.util.Log
import java.util.concurrent.ConcurrentHashMap

/**
 * The received picture messages (MMS) in the phone's message store.
 *
 * Only messages this app stored are read. Every one went through the filter;
 * a message that an earlier SMS app stored did not, and could be a scam.
 * [MARK] in the transaction id, which has no use after the download, tells
 * them apart.
 */
class MmsStore(private val context: Context) {
    private val resolver get() = context.contentResolver

    /** One stored message. [timestamp] is in milliseconds. */
    class Mms(
        val id: Long,
        val thread: Long,
        val timestamp: Long,
        val address: String,
        val body: String,
        /** Ids of its pictures, for [picture]. */
        val pictures: List<String>,
        val hasOtherFile: Boolean,
    )

    /** A stored message never changes, and reading one takes three queries. */
    private val cache = ConcurrentHashMap<Long, Mms>()

    /** The newest message of every conversation that has one. */
    fun latestPerThread(): List<Mms> {
        val latest = LinkedHashMap<Long, Row>()
        rowsOrNone().forEach { latest.putIfAbsent(it.thread, it) }
        return latest.values.mapNotNull { load(it) }
    }

    /**
     * The newest [limit] messages of [thread] whose sender [matches], before
     * [before] (ms) when given; newest first.
     */
    fun messages(thread: Long, before: Long?, limit: Int, matches: (String) -> Boolean): List<Mms> {
        val where = StringBuilder("${Telephony.Mms.THREAD_ID} = ?")
        val args = arrayListOf(thread.toString())
        if (before != null) {
            // The store keeps whole seconds.
            where.append(" AND ${Telephony.Mms.DATE} <= ?")
            args.add(((before - 1) / 1000).toString())
        }
        return rowsOrNone(where.toString(), args).asSequence()
            .mapNotNull { load(it) }
            .filter { matches(it.address) }
            .take(limit)
            .toList()
    }

    /**
     * The newest [limit] messages with [text] in them whose sender [matches],
     * in [thread] when given; newest first.
     */
    fun search(text: String, thread: Long?, limit: Int, matches: (String) -> Boolean): List<Mms> {
        val rows = if (thread == null) {
            rowsOrNone()
        } else {
            rowsOrNone("${Telephony.Mms.THREAD_ID} = ?", listOf(thread.toString()))
        }
        return rows.asSequence()
            .mapNotNull { load(it) }
            .filter { it.body.contains(text, ignoreCase = true) && matches(it.address) }
            .take(limit)
            .toList()
    }

    /** The conversation whose sender [matches], or null. */
    fun threadOf(matches: (String) -> Boolean): Long? =
        latestPerThread().firstOrNull { matches(it.address) }?.thread

    /** Whether the message with this id (`IncomingMms.id` in Dart) is stored. */
    fun has(id: String): Boolean = find(id) != null

    /** The bytes of the picture with [id], or null when it is gone. */
    fun picture(id: String): ByteArray? =
        resolver.openInputStream(ContentUris.withAppendedId(PARTS, id.toLong()))?.use { it.readBytes() }

    /**
     * Stores a received message the filter judged safe, and returns it. Does
     * not store the same message twice. [parts] are the maps that
     * `android_message_repository.dart` sends.
     */
    fun insertIncoming(
        id: String,
        address: String,
        timestamp: Long,
        subject: String,
        parts: List<Map<*, *>>,
    ): Mms {
        find(id)?.let { row -> load(row)?.let { return it } }
        val values = ContentValues().apply {
            // The conversation with the sender, also for a group message:
            // the app has no group conversations.
            put(Telephony.Mms.THREAD_ID, Telephony.Threads.getOrCreateThreadId(context, address))
            put(Telephony.Mms.DATE, timestamp / 1000)
            put(Telephony.Mms.DATE_SENT, timestamp / 1000)
            put(Telephony.Mms.MESSAGE_BOX, Telephony.Mms.MESSAGE_BOX_INBOX)
            put(Telephony.Mms.READ, 0)
            put(Telephony.Mms.SEEN, 0)
            put(Telephony.Mms.MESSAGE_TYPE, TYPE_RETRIEVED)
            put(Telephony.Mms.MMS_VERSION, VERSION_1_2)
            put(Telephony.Mms.MESSAGE_CLASS, "personal")
            put(Telephony.Mms.CONTENT_TYPE, "application/vnd.wap.multipart.related")
            put(Telephony.Mms.TEXT_ONLY, if (parts.any { it["data"] != null }) 0 else 1)
            if (subject.isNotEmpty()) {
                // Android keeps the bytes of the text, one in each character.
                put(Telephony.Mms.SUBJECT, String(subject.toByteArray(Charsets.UTF_8), Charsets.ISO_8859_1))
                put(Telephony.Mms.SUBJECT_CHARSET, CHARSET_UTF8)
            }
        }
        val uri = resolver.insert(Telephony.Mms.Inbox.CONTENT_URI, values)
            ?: throw IllegalStateException("The message store did not save the MMS")
        try {
            insertSender(uri, address)
            parts.forEachIndexed { index, part -> insertPart(uri, index, part) }
            // Last, because only a marked message is shown: one that was cut
            // off half-way is then stored again, and never shown without its
            // pictures.
            val mark = ContentValues().apply { put(Telephony.Mms.TRANSACTION_ID, MARK + id) }
            check(resolver.update(uri, mark, null, null) == 1) { "The message store lost the MMS" }
            return find(id)?.let { load(it) } ?: throw IllegalStateException("The stored MMS is unreadable")
        } catch (e: Exception) {
            resolver.delete(uri, null, null)
            throw e
        }
    }

    private fun insertSender(message: Uri, address: String) {
        val values = ContentValues().apply {
            put(Telephony.Mms.Addr.ADDRESS, address)
            put(Telephony.Mms.Addr.CHARSET, CHARSET_UTF8)
            put(Telephony.Mms.Addr.TYPE, ADDRESS_FROM)
        }
        checkNotNull(resolver.insert(Uri.withAppendedPath(message(message), "addr"), values)) {
            "The message store did not save the sender"
        }
    }

    private fun insertPart(message: Uri, index: Int, part: Map<*, *>) {
        val text = part["text"] as String?
        val values = ContentValues().apply {
            put(Telephony.Mms.Part.SEQ, index)
            put(Telephony.Mms.Part.CONTENT_TYPE, part["type"] as String)
            (part["name"] as String?)?.let { put(Telephony.Mms.Part.NAME, it) }
            (part["contentId"] as String?)?.let { put(Telephony.Mms.Part.CONTENT_ID, it) }
            (part["contentLocation"] as String?)?.let { put(Telephony.Mms.Part.CONTENT_LOCATION, it) }
            if (text != null) {
                put(Telephony.Mms.Part.CHARSET, CHARSET_UTF8)
                put(Telephony.Mms.Part.TEXT, text)
            }
        }
        val uri = checkNotNull(resolver.insert(Uri.withAppendedPath(message(message), "part"), values)) {
            "The message store did not save a part"
        }
        if (text == null) {
            checkNotNull(resolver.openOutputStream(uri)) { "The message store did not open a part" }
                .use { it.write(part["data"] as ByteArray) }
        }
    }

    /** `content://mms/<id>`: what is inside a message hangs under this, not under its box. */
    private fun message(uri: Uri): Uri =
        ContentUris.withAppendedId(Telephony.Mms.CONTENT_URI, ContentUris.parseId(uri))

    private class Row(val id: Long, val thread: Long, val date: Long, val subject: String)

    /**
     * [rows] for the screens: a phone whose store fails on MMS must still
     * show every SMS.
     */
    private fun rowsOrNone(where: String? = null, args: List<String> = emptyList()): List<Row> =
        try {
            rows(where, args)
        } catch (e: RuntimeException) {
            Log.e("SafeSMS", "Reading the picture messages failed: ${e.javaClass.simpleName}")
            emptyList()
        }

    /**
     * Rows of this app's messages that match [where], newest first. Throws
     * when the store cannot be read, so that a stored message is never taken
     * for a new one.
     */
    private fun rows(where: String? = null, args: List<String> = emptyList()): List<Row> {
        val ours = "${Telephony.Mms.TRANSACTION_ID} LIKE '$MARK%'"
        val result = ArrayList<Row>()
        resolver.query(
            Telephony.Mms.Inbox.CONTENT_URI,
            arrayOf(
                Telephony.Mms._ID,
                Telephony.Mms.THREAD_ID,
                Telephony.Mms.DATE,
                Telephony.Mms.SUBJECT,
            ),
            if (where == null) ours else "$ours AND $where",
            args.toTypedArray(),
            "${Telephony.Mms.DATE} DESC",
        ).let { checkNotNull(it) { "The message store did not answer" } }.use { c ->
            while (c.moveToNext()) {
                val subject = c.getString(3) ?: ""
                result.add(
                    Row(
                        c.getLong(0),
                        c.getLong(1),
                        c.getLong(2),
                        String(subject.toByteArray(Charsets.ISO_8859_1), Charsets.UTF_8),
                    ),
                )
            }
        }
        return result
    }

    private fun find(id: String): Row? =
        rows("${Telephony.Mms.TRANSACTION_ID} = ?", listOf(MARK + id)).firstOrNull()

    /** The message of [row] with its sender and parts, or null if it was just deleted. */
    private fun load(row: Row): Mms? {
        // Its thread is not from the cache: the store can move a message.
        cache[row.id]?.let { if (it.thread == row.thread && it.timestamp == row.date * 1000) return it }
        val message = ContentUris.withAppendedId(Telephony.Mms.CONTENT_URI, row.id)
        val address = resolver.query(
            Uri.withAppendedPath(message, "addr"),
            arrayOf(Telephony.Mms.Addr.ADDRESS),
            "${Telephony.Mms.Addr.TYPE} = $ADDRESS_FROM",
            null,
            null,
        )?.use { c -> if (c.moveToFirst()) c.getString(0) else null } ?: return null

        val texts = arrayListOf(row.subject)
        val pictures = ArrayList<String>()
        var hasOtherFile = false
        resolver.query(
            Uri.withAppendedPath(message, "part"),
            arrayOf(Telephony.Mms.Part._ID, Telephony.Mms.Part.CONTENT_TYPE, Telephony.Mms.Part.TEXT),
            null,
            null,
            "${Telephony.Mms.Part.SEQ}, ${Telephony.Mms.Part._ID}",
        ).let { it ?: return null }.use { c ->
            while (c.moveToNext()) {
                val type = c.getString(1) ?: ""
                when {
                    type == "text/plain" -> texts.add(c.getString(2) ?: "")
                    type.startsWith("image/") -> pictures.add(c.getLong(0).toString())
                    type != "application/smil" -> hasOtherFile = true
                }
            }
        }
        // The same text as `MmsContent.text` in Dart, which the filter checked.
        val body = texts.filter { it.isNotEmpty() }.joinToString("\n")
        return Mms(row.id, row.thread, row.date * 1000, address, body, pictures, hasOtherFile)
            .also { cache[row.id] = it }
    }

    private companion object {
        const val MARK = "scamurai:"

        val PARTS: Uri = Uri.withAppendedPath(Telephony.Mms.CONTENT_URI, "part")

        // Numbers of the MMS protocol, which Android has no public names for.
        const val TYPE_RETRIEVED = 132
        const val VERSION_1_2 = 18
        const val ADDRESS_FROM = 137
        const val CHARSET_UTF8 = 106
    }
}
