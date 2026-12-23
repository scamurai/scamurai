package com.technion.scamurai.receive

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.technion.scamurai.sms.SmsChannel
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.util.concurrent.Executors

/**
 * A headless Flutter engine that runs `smsBackgroundMain` in `lib/main.dart`,
 * so every incoming SMS is decided in Dart even when the app is closed.
 *
 * Started on the first SMS and kept for the life of the process. Messages
 * that arrive before Dart says it is ready wait in a queue. Everything here
 * runs on the main thread.
 */
object SmsBackgroundEngine {
    private const val TAG = "SafeSMS"
    private const val CHANNEL = "safesms/background"

    /** Dart must answer within this, or the message is kept hidden. */
    private const val TIMEOUT_MS = 8_000L

    /** Hidden store file; must match `lib/sms/hidden_store.dart`. Its lines are sealed by [HiddenStoreCipher]. */
    const val HIDDEN_FILE = "blocked_sms.jsonl"

    /**
     * Folder of the messages [hideFallback] hid, one file each; must match
     * `lib/sms/hidden_store.dart`. Dart rewrites [HIDDEN_FILE], so a line
     * added to it from here at that moment would be lost.
     */
    const val FALLBACK_FOLDER = "blocked_sms_fallback"

    /** Ending of a complete file in [FALLBACK_FOLDER]. */
    const val FALLBACK_ENDING = ".line"

    private val main = Handler(Looper.getMainLooper())

    /** Keystore work for the hidden store, and MMS files, off the main thread. */
    private val background = Executors.newSingleThreadExecutor()
    private var engine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private var ready = false
    private val pending = ArrayList<Pair<Map<String, Any>, (String) -> Unit>>()
    private val pendingCleanups = ArrayList<MethodChannel.Result>()
    private val pendingMms = ArrayList<MethodChannel.Result>()

    /** Messages Dart has not answered yet, by id: see `claim` in [deliver]. */
    private val claims = HashMap<Int, () -> Boolean>()
    private var nextId = 0

    /**
     * Sends [sms] (sender, body, timestamp) to Dart and calls [done] exactly
     * once with the verdict name, or "error"/"timeout". On error or timeout
     * the message is written to the hidden store, never shown.
     *
     * A message has one outcome: Dart "claims" it just before storing or
     * hiding it. After a timeout the claim is refused: Dart leaves a scam
     * alone, so it is not hidden twice; a message it judges safe is still
     * delivered, late, and Dart takes the "timeout" record out of the store.
     * If Dart claimed it and is merely slow, the timeout only lets the
     * broadcast go ("late") and Dart finishes the job; an error after that
     * still hides the message here.
     */
    fun deliver(context: Context, sms: Map<String, Any>, done: (String) -> Unit) {
        val app = context.applicationContext
        val id = nextId++
        var finished = false
        var claimed = false
        var released = false
        val release = { verdict: String ->
            if (!released) {
                released = true
                done(verdict)
            }
        }
        val finish = { verdict: String ->
            if (!finished) {
                finished = true
                claims.remove(id)
                if (verdict == "error" || verdict == "timeout") hideFallback(app, sms, verdict)
                release(verdict)
            }
        }
        claims[id] = {
            if (!finished) claimed = true
            !finished
        }
        main.postDelayed({ if (claimed) release("late") else finish("timeout") }, TIMEOUT_MS)

        try {
            start(app)
        } catch (e: Exception) {
            Log.e(TAG, "Could not start the background engine", e)
            finish("error")
            return
        }
        val message = sms + ("id" to id)
        if (ready) send(message, finish) else pending.add(message to finish)
    }

    /**
     * Setup cleanup: asks Dart to move the scams already in the phone's SMS
     * store to the hidden store (`lib/sms/existing_sms_cleanup.dart`).
     * [result] gets how many were removed.
     */
    fun cleanExisting(context: Context, result: MethodChannel.Result) {
        try {
            start(context.applicationContext)
        } catch (e: Exception) {
            Log.e(TAG, "Could not start the background engine", e)
            result.error(e.javaClass.simpleName, e.message, null)
            return
        }
        if (ready) {
            channel?.invokeMethod("cleanExisting", null, result)
            return
        }
        pendingCleanups.add(result)
        // If Dart never gets ready, answer anyway so setup does not wait forever.
        main.postDelayed({
            if (pendingCleanups.remove(result)) result.error("timeout", "The background engine did not start", null)
        }, TIMEOUT_MS)
    }

    /**
     * Asks Dart to continue with the picture messages on their way
     * (`lib/sms/mms_receiver.dart`) and calls [done] exactly once: true when
     * some are still not here, also when Dart failed or takes too long. The
     * files stay until Dart is done with them, so nothing is lost.
     */
    fun processMms(context: Context, done: (Boolean) -> Unit) {
        var finished = false
        val finish = { waiting: Boolean ->
            if (!finished) {
                finished = true
                done(waiting)
            }
        }
        try {
            start(context.applicationContext)
        } catch (e: Exception) {
            Log.e(TAG, "Could not start the background engine", e)
            finish(true)
            return
        }
        main.postDelayed({ finish(true) }, TIMEOUT_MS)
        val result = object : MethodChannel.Result {
            override fun success(result: Any?) = finish(result != 0)

            override fun error(code: String, message: String?, details: Any?) {
                Log.e(TAG, "Dart failed on an MMS: $code $message")
                finish(true)
            }

            override fun notImplemented() = finish(true)
        }
        if (ready) channel?.invokeMethod("onMms", null, result) else pendingMms.add(result)
    }

    /**
     * Starts the engine ahead of time, so the first SMS does not pay for
     * starting Flutter. Creating an engine has to happen on the main thread,
     * so when this happened on SMS arrival with the app open, the screen
     * froze for that time. Safe to call more than once.
     */
    fun warmUp(context: Context) {
        try {
            start(context.applicationContext)
        } catch (e: Exception) {
            Log.e(TAG, "Could not warm up the background engine", e)
        }
    }

    private fun start(app: Context) {
        if (engine != null) return
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)

        val newEngine = FlutterEngine(app)
        val messenger = newEngine.dartExecutor.binaryMessenger
        SmsChannel.register(app, messenger)

        val newChannel = MethodChannel(messenger, CHANNEL)
        newChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    ready = true
                    result.success(null)
                    flush()
                }
                // False once the message was hidden by the timeout; Dart then
                // only delivers it if it is safe (IncomingSmsHandler.handle).
                "claim" -> result.success(claims[call.arguments as Int]?.invoke() ?: false)
                "notify" -> {
                    Notifier.show(
                        app,
                        call.argument<String>("address") ?: "",
                        call.argument<String>("title") ?: "",
                        call.argument<String>("body") ?: "",
                    )
                    result.success(null)
                }
                "filesDir" -> result.success(app.filesDir.absolutePath)
                // The setup cleanup must not run blind to contacts.
                "canReadContacts" -> result.success(
                    app.checkSelfPermission(Manifest.permission.READ_CONTACTS) ==
                        PackageManager.PERMISSION_GRANTED,
                )
                "downloadMms" -> offMain(result) {
                    MmsTransport.download(
                        app,
                        call.argument<String>("name")!!,
                        call.argument<String>("url")!!,
                        call.argument<Int>("subscription")!!,
                    )
                    null
                }
                "mmsAppendsTransactionId" -> offMain(result) {
                    MmsTransport.appendsTransactionId(app, call.arguments as Int)
                }
                "acknowledgeMms" -> offMain(result) {
                    MmsTransport.acknowledge(
                        app,
                        call.argument<String>("name")!!,
                        call.argument<String>("url")!!,
                        call.argument<Int>("subscription")!!,
                        call.argument<ByteArray>("pdu")!!,
                    )
                    null
                }
                // lib/sms/hidden_store.dart: encrypt one line, decrypt a list.
                "sealHidden" -> offMain(result) { HiddenStoreCipher.seal(call.arguments as String) }
                "openHidden" -> offMain(result) {
                    (call.arguments as List<*>).map { HiddenStoreCipher.open(it as String) }
                }
                else -> result.notImplemented()
            }
        }

        newEngine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "smsBackgroundMain"),
        )
        engine = newEngine
        channel = newChannel
    }

    /** Runs [work] on the background thread and answers [result] on the main thread. */
    private fun offMain(result: MethodChannel.Result, work: () -> Any?) {
        background.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error(e.javaClass.simpleName, e.message, null) }
            }
        }
    }

    private fun flush() {
        val queued = ArrayList(pending)
        pending.clear()
        for ((sms, finish) in queued) send(sms, finish)
        val cleanups = ArrayList(pendingCleanups)
        pendingCleanups.clear()
        for (result in cleanups) channel?.invokeMethod("cleanExisting", null, result)
        val mms = ArrayList(pendingMms)
        pendingMms.clear()
        for (result in mms) channel?.invokeMethod("onMms", null, result)
    }

    private fun send(sms: Map<String, Any>, finish: (String) -> Unit) {
        val ch = channel ?: return finish("error")
        ch.invokeMethod("onSms", sms, object : MethodChannel.Result {
            override fun success(result: Any?) = finish(result as? String ?: "error")

            override fun error(code: String, message: String?, details: Any?) {
                Log.e(TAG, "Dart failed on an SMS: $code $message")
                finish("error")
            }

            override fun notImplemented() = finish("error")
        })
    }

    /** Fail closed: if Dart could not decide, keep the message hidden. */
    private fun hideFallback(app: Context, sms: Map<String, Any>, reason: String) {
        try {
            val line = JSONObject()
                .put("sender", sms["sender"])
                .put("body", sms["body"])
                .put("timestamp", sms["timestamp"])
                .put("verdict", reason)
                .put("hiddenAt", System.currentTimeMillis())
                .toString()
            // Keeping the message matters more than sealing it right now: if
            // the Keystore fails, write it plain. Dart seals plain lines the
            // next time the engine starts (HiddenStore.sealPlainLines).
            val stored = try {
                HiddenStoreCipher.seal(line)
            } catch (e: Exception) {
                Log.e(TAG, "Could not encrypt a hidden message; keeping it plain for now", e)
                line
            }
            // Dart takes only complete files, so rename when it is written.
            val folder = File(app.filesDir, FALLBACK_FOLDER).apply { mkdirs() }
            val name = "${System.currentTimeMillis()}-${System.nanoTime()}"
            val draft = File(folder, "$name.tmp").apply { writeText(stored) }
            check(draft.renameTo(File(folder, name + FALLBACK_ENDING))) { "rename failed" }
        } catch (e: Exception) {
            Log.e(TAG, "Could not write the hidden store", e)
        }
    }
}
