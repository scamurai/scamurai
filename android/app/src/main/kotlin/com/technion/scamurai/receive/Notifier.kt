package com.technion.scamurai.receive

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.technion.scamurai.MainActivity
import com.technion.scamurai.R

/**
 * Shows the "new message" notifications. Called only for safe messages.
 *
 * One notification per sender: a new message from the same person updates
 * it (showing their latest messages) instead of adding another one, and
 * opening that conversation removes it ([cancel]).
 */
object Notifier {
    private const val CHANNEL_ID = "messages"

    /** How many of a sender's latest messages the notification lists. */
    private const val MAX_LINES = 5

    /** Intent extra: the sender whose conversation the tap should open. */
    const val EXTRA_ADDRESS = "com.technion.scamurai.ADDRESS"

    /** Unseen messages per sender (by [key]), newest last. Main thread only. */
    private val unseen = HashMap<String, ArrayList<String>>()

    /**
     * Shows [body] from [title]; tapping it opens the conversation with
     * [address]. Silently does nothing without permission.
     */
    fun show(context: Context, address: String, title: String, body: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    context.getString(R.string.channel_messages),
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
        }
        val key = key(address)
        val lines = unseen.getOrPut(key) { ArrayList() }
        // A picture message can have no text.
        val text = body.ifEmpty { context.getString(R.string.new_message) }
        lines.add(text)
        while (lines.size > MAX_LINES) lines.removeAt(0)

        // One request code per sender, so each notification keeps its own
        // address instead of the latest one overwriting it.
        val open = PendingIntent.getActivity(
            context,
            key.hashCode(),
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_ADDRESS, address)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val style = if (lines.size == 1) {
            Notification.BigTextStyle().bigText(text)
        } else {
            Notification.InboxStyle().also { inbox -> lines.forEach { inbox.addLine(it) } }
        }
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(style)
            .setNumber(lines.size)
            .setContentIntent(open)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            // Without this Android adds an "Open link" button by itself, which
            // skips the warnings in the app (#201). Remove it to get it back.
            .setAllowSystemGeneratedContextualActions(false)
            .setWhen(System.currentTimeMillis())
            .build()
        try {
            manager.notify(key.hashCode(), notification)
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS not granted (Android 13+); the message is still stored.
        }
    }

    /** Removes the notification for [address], e.g. when its chat opens. */
    fun cancel(context: Context, address: String) {
        val key = key(address)
        unseen.remove(key)
        context.getSystemService(NotificationManager::class.java)?.cancel(key.hashCode())
    }

    /**
     * The same sender gets the same key however the number is written
     * (+972 50…, 050…): phone numbers by their last 9 digits, sender names
     * such as "Clinic" in lower case. Matches `sameAddress` in Dart.
     */
    private fun key(address: String): String {
        val digits = address.filter { it.isDigit() }
        val isNumber = address.matches(Regex("^\\+?[0-9][0-9\\- ]*$"))
        return when {
            !isNumber -> address.lowercase()
            digits.length >= 9 -> digits.takeLast(9)
            else -> digits
        }
    }
}
