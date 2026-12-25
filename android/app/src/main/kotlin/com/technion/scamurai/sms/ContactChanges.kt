package com.technion.scamurai.sms

import android.content.Context
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.util.Log
import java.util.concurrent.atomic.AtomicLong

/**
 * Counts changes to the phone's contacts, so anything that remembers
 * contact names knows at once when to read them again.
 *
 * One observer for the whole process, registered the first time [watch]
 * succeeds. It only raises [version]; nothing is read on the main thread.
 */
object ContactChanges {
    private const val TAG = "SafeSMS"

    private val counter = AtomicLong()
    @Volatile private var watching = false
    private var failureLogged = false

    /**
     * Goes up every time a contact is added, edited or deleted, and when the
     * user returns to the app.
     */
    val version: Long get() = counter.get()

    /**
     * The user is back in the app, perhaps from saving a contact. Android
     * can hold back changes from an app in the background, so do not wait.
     */
    fun mayHaveChanged() {
        counter.incrementAndGet()
    }

    /**
     * Starts watching the contacts, once. Safe to call again and again: it
     * retries if an earlier call failed and does nothing once it worked.
     */
    fun watch(context: Context) {
        if (watching) return
        synchronized(this) {
            if (watching) return
            try {
                context.applicationContext.contentResolver.registerContentObserver(
                    ContactsContract.AUTHORITY_URI,
                    true,
                    object : ContentObserver(Handler(Looper.getMainLooper())) {
                        override fun onChange(selfChange: Boolean) {
                            counter.incrementAndGet()
                        }
                    },
                )
                watching = true
            } catch (e: SecurityException) {
                // The 2-minute refresh in SmsStore still picks changes up.
                if (!failureLogged) Log.w(TAG, "Could not watch contacts for changes", e)
                failureLogged = true
            }
        }
    }
}
