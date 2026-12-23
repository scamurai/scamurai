package com.technion.scamurai.receive

import android.app.Activity
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.util.Log

/**
 * Downloads picture messages and answers the operator, through Android's MMS
 * service. That uses the mobile network of the SIM, also while on Wi-Fi.
 */
object MmsTransport {
    /** Downloads [url] into the `.part` file of [name]; [MmsDownloadReceiver] gets the result. */
    fun download(context: Context, name: String, url: String, subscription: Int) {
        val target = MmsFiles.file(context, name, "part")
        target.writeBytes(ByteArray(0))
        val done = PendingIntent.getBroadcast(
            context,
            name.hashCode(),
            Intent(context, MmsDownloadReceiver::class.java).putExtra(MmsDownloadReceiver.EXTRA_NAME, name),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        smsManager(context, subscription)
            .downloadMultimediaMessage(context, url, MmsFiles.uri(context, target), null, done)
    }

    /** Sends [pdu], the answer that the message at [url] was downloaded. */
    fun acknowledge(context: Context, name: String, url: String, subscription: Int, pdu: ByteArray) {
        val file = MmsFiles.file(context, name, "resp")
        file.writeBytes(pdu)
        val manager = smsManager(context, subscription)
        // Some operators want the answer at the message's own address.
        val toMessage = manager.carrierConfigValues
            .getBoolean(SmsManager.MMS_CONFIG_NOTIFY_WAP_MMSC_ENABLED)
        manager.sendMultimediaMessage(
            context,
            MmsFiles.uri(context, file),
            if (toMessage) url else null,
            null,
            null,
        )
    }

    /** Whether an address that ends with `=` still needs the transaction id. */
    fun appendsTransactionId(context: Context, subscription: Int): Boolean =
        smsManager(context, subscription).carrierConfigValues
            .getBoolean(SmsManager.MMS_CONFIG_APPEND_TRANSACTION_ID)

    private fun smsManager(context: Context, subscription: Int): SmsManager {
        val id = if (SubscriptionManager.isValidSubscriptionId(subscription)) {
            subscription
        } else {
            SubscriptionManager.getDefaultSmsSubscriptionId()
        }
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(SmsManager::class.java).createForSubscriptionId(id)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getSmsManagerForSubscriptionId(id)
        }
    }
}

/** Android's result of a download that [MmsTransport.download] started. */
class MmsDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val name = intent.getStringExtra(EXTRA_NAME) ?: return
        val part = MmsFiles.file(context, name, "part")
        if (resultCode != Activity.RESULT_OK || part.length() == 0L) {
            // An SmsManager.MMS_ERROR_ number. MmsRetryJob tries again.
            Log.w("SafeSMS", "MMS download failed: result $resultCode, ${part.length()} bytes")
            part.delete()
            return
        }
        Log.i("SafeSMS", "MMS downloaded: ${part.length()} bytes")
        part.renameTo(MmsFiles.file(context, name, "pdu"))
        val pendingResult = goAsync()
        SmsBackgroundEngine.processMms(context) { pendingResult.finish() }
    }

    companion object {
        /** Intent extra: which message was downloaded. */
        const val EXTRA_NAME = "com.technion.scamurai.MMS_NAME"
    }
}

/**
 * Tries picture messages again that are still not downloaded, for example
 * because there was no mobile data: after 2 minutes, then 4, 8 and so on (at
 * most 5 hours), until none is left. After a restart of the phone, the next
 * message or opening the app tries again.
 */
class MmsRetryJob : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        SmsBackgroundEngine.processMms(this) { waiting -> jobFinished(params, waiting) }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean = true

    companion object {
        private const val JOB_ID = 127
        private const val FIRST_RETRY_MS = 2 * 60 * 1000L

        /** Starts trying, from the shortest wait. */
        fun schedule(context: Context) {
            val job = JobInfo.Builder(JOB_ID, ComponentName(context, MmsRetryJob::class.java))
                .setMinimumLatency(FIRST_RETRY_MS)
                .setBackoffCriteria(FIRST_RETRY_MS, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build()
            context.getSystemService(JobScheduler::class.java).schedule(job)
        }
    }
}
