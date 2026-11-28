package com.safesms.app.receive

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import com.safesms.app.MainActivity
import com.safesms.app.R

/** Shows the "new message" notification. Called only for safe messages. */
object Notifier {
    private const val CHANNEL_ID = "messages"

    /** Intent extra: the sender whose conversation the tap should open. */
    const val EXTRA_ADDRESS = "com.safesms.app.ADDRESS"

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
        // One request code per sender, so each notification keeps its own
        // address instead of the latest one overwriting it.
        val open = PendingIntent.getActivity(
            context,
            address.hashCode(),
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_ADDRESS, address)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notification = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_notify_chat)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_MESSAGE)
            .build()
        try {
            manager.notify((System.currentTimeMillis() % Int.MAX_VALUE).toInt(), notification)
        } catch (e: SecurityException) {
            // POST_NOTIFICATIONS not granted (Android 13+); the message is still stored.
        }
    }
}
