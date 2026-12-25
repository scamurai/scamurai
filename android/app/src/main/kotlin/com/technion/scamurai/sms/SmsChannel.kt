package com.technion.scamurai.sms

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Pass-through from Dart's `AndroidMessageRepository` to [SmsStore], on the
 * `safesms/sms` channel. Database work runs off the main thread.
 */
class SmsChannel private constructor(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val store = SmsStore(context.applicationContext)
    private val main = Handler(Looper.getMainLooper())

    /** The channel, also used to tell Dart about messages stored elsewhere. */
    val channel = MethodChannel(messenger, NAME)

    init {
        channel.setMethodCallHandler(this)
        live.add(this)
    }

    /** Stops this channel, for example when its engine is destroyed. */
    fun unregister() {
        channel.setMethodCallHandler(null)
        live.remove(this)
    }

    /**
     * Tells every other engine (usually the open app, when the message was
     * stored by the background engine) that [message] was stored.
     */
    private fun announce(message: Any?) {
        for (other in live) {
            if (other !== this) other.channel.invokeMethod("onMessageStored", message)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        // Reads get their own threads, so opening a chat does not wait for an
        // inbox load (or a send) that is still running.
        val executor = if (call.method in READS) reads else io
        executor.execute {
            val started = SystemClock.elapsedRealtime()
            try {
                val value: Any? = when (call.method) {
                    "conversations" -> store.conversations()
                    "messages" -> store.messages(
                        call.argument<String>("address")!!,
                        before = call.argument<Number>("before")?.toLong(),
                        limit = call.argument<Number>("limit")?.toInt() ?: PAGE_SIZE,
                    )
                    "search" -> store.search(
                        call.argument<String>("text")!!,
                        address = call.argument<String>("address"),
                        limit = call.argument<Number>("limit")?.toInt() ?: PAGE_SIZE,
                    )
                    "send" -> store.send(
                        call.argument<String>("address")!!,
                        call.argument<String>("body")!!,
                    )
                    "resend" -> store.resend(call.argument<String>("id")!!)
                    "insertIncoming" -> store.insertIncoming(
                        call.argument<String>("address")!!,
                        call.argument<String>("body")!!,
                        call.argument<Number>("timestamp")!!.toLong(),
                    )
                    "insertIncomingMms" -> store.insertIncomingMms(
                        id = call.argument<String>("id")!!,
                        address = call.argument<String>("address")!!,
                        timestamp = call.argument<Number>("timestamp")!!.toLong(),
                        subject = call.argument<String>("subject")!!,
                        parts = call.argument<List<Map<*, *>>>("parts")!!,
                    )
                    "hasMms" -> store.hasMms(call.argument<String>("id")!!)
                    "picture" -> store.picture(call.argument<String>("id")!!)
                    "inbox" -> store.inbox()
                    "delete" -> store.delete(call.argument<String>("id")!!)
                    "contactName" -> store.contactName(call.argument<String>("address")!!)
                    "lookupContact" -> store.lookupContact(call.argument<String>("address")!!)
                    else -> NOT_IMPLEMENTED
                }
                Log.d(TAG, "${call.method} took ${SystemClock.elapsedRealtime() - started}ms")
                main.post {
                    if (value === NOT_IMPLEMENTED) {
                        result.notImplemented()
                    } else {
                        result.success(value)
                        if (call.method in STORES) announce(value)
                    }
                }
            } catch (e: Exception) {
                main.post { result.error(e.javaClass.simpleName, e.message, null) }
            }
        }
    }

    companion object {
        /** Channel name; must match `lib/sms/android_message_repository.dart`. */
        const val NAME = "safesms/sms"

        private const val TAG = "SafeSMS"

        /** Default page size; must match `messagePageSize` in Dart. */
        private const val PAGE_SIZE = 100

        private val NOT_IMPLEMENTED = Any()

        /** Channels of engines that are alive; touched on the main thread only. */
        private val live = ArrayList<SmsChannel>()

        /** One worker thread, so writes happen in order. */
        private val io: ExecutorService = Executors.newSingleThreadExecutor()

        /** Methods that only read; they run on [reads]. */
        private val READS =
            setOf("conversations", "messages", "contactName", "lookupContact", "search", "picture")

        /** Methods that store a received message; the open app is told. */
        private val STORES = setOf("insertIncoming", "insertIncomingMms")

        private val reads: ExecutorService = Executors.newFixedThreadPool(2)

        /**
         * Tells every open engine that a stored message changed (for example,
         * a sent message failed). Call on the main thread.
         */
        fun announceChanged(message: Map<String, Any?>) {
            for (each in live) each.channel.invokeMethod("onMessageChanged", message)
        }

        /** Registers the channel on [messenger] (one per Flutter engine). */
        fun register(context: Context, messenger: BinaryMessenger): SmsChannel =
            SmsChannel(context, messenger)
    }
}
