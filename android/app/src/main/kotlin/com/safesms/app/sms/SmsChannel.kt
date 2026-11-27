package com.safesms.app.sms

import android.content.Context
import android.os.Handler
import android.os.Looper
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
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        io.execute {
            try {
                val value: Any? = when (call.method) {
                    "conversations" -> store.conversations()
                    "messages" -> store.messages(call.argument<String>("address")!!)
                    "send" -> store.send(
                        call.argument<String>("address")!!,
                        call.argument<String>("body")!!,
                    )
                    "insertIncoming" -> store.insertIncoming(
                        call.argument<String>("address")!!,
                        call.argument<String>("body")!!,
                        call.argument<Number>("timestamp")!!.toLong(),
                    )
                    "contactName" -> store.contactName(call.argument<String>("address")!!)
                    else -> NOT_IMPLEMENTED
                }
                main.post {
                    if (value === NOT_IMPLEMENTED) result.notImplemented() else result.success(value)
                }
            } catch (e: Exception) {
                main.post { result.error(e.javaClass.simpleName, e.message, null) }
            }
        }
    }

    companion object {
        /** Channel name; must match `lib/sms/android_message_repository.dart`. */
        const val NAME = "safesms/sms"

        private val NOT_IMPLEMENTED = Any()

        /** One worker thread, so writes happen in order. */
        private val io: ExecutorService = Executors.newSingleThreadExecutor()

        /** Registers the channel on [messenger] (one per Flutter engine). */
        fun register(context: Context, messenger: BinaryMessenger): SmsChannel =
            SmsChannel(context, messenger)
    }
}
