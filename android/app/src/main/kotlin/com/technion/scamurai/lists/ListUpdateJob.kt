package com.technion.scamurai.lists

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/** A short-lived Flutter engine downloads the list independently of SMS delivery. */
class ListUpdateJob : JobService() {
    companion object {
        const val CHANNEL = "safesms/lists"
        private const val STARTUP = 6600
        private const val HOURLY = 6601
        private const val HOUR_MS = 3_600_000L

        fun schedule(context: Context) {
            val scheduler = checkNotNull(context.getSystemService(JobScheduler::class.java))
            val service = ComponentName(context, ListUpdateJob::class.java)
            fun enqueue(id: Int) {
                // Reopening the app must not postpone an existing hourly job.
                if (scheduler.getPendingJob(id) != null) return
                val job = JobInfo.Builder(id, service).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                if (id == HOURLY) {
                    job.setPeriodic(HOUR_MS, JobInfo.getMinFlexMillis()).setPersisted(true)
                }
                check(scheduler.schedule(job.build()) == JobScheduler.RESULT_SUCCESS)
            }
            enqueue(STARTUP)
            enqueue(HOURLY)
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var active: JobParameters? = null
    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        // Both jobs use this service on the main thread. One download covers
        // both when the app opens just as the hourly job runs.
        if (active != null) return false
        active = params
        main.postDelayed({ finish(params) }, 45_000L)
        main.post {
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(applicationContext)
                loader.ensureInitializationComplete(applicationContext, null)
                val flutter = FlutterEngine(applicationContext)
                engine = flutter
                MethodChannel(flutter.dartExecutor.binaryMessenger, CHANNEL)
                    .setMethodCallHandler { call, result ->
                        if (call.method == "finished") {
                            result.success(null)
                            // Let Flutter return from this callback before tearing it down.
                            main.post { finish(params) }
                        } else {
                            result.notImplemented()
                        }
                    }
                flutter.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "listUpdateMain"),
                )
            } catch (e: Exception) {
                Log.e("SafeSMS", "Could not start the list update", e)
                finish(params)
            }
        }
        return true
    }

    private fun finish(params: JobParameters) {
        if (active !== params) return
        release()
        jobFinished(params, false)
    }

    override fun onStopJob(params: JobParameters): Boolean {
        if (active?.jobId != params.jobId) return false
        release()
        return true
    }

    private fun release() {
        main.removeCallbacksAndMessages(null)
        active = null
        engine?.destroy()
        engine = null
    }

    override fun onDestroy() {
        release()
        super.onDestroy()
    }
}
