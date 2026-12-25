package com.technion.scamurai.receive

import android.app.Service
import android.content.Intent
import android.os.IBinder

/**
 * Android requires a default SMS app to declare this service ("reply with a
 * message" from the incoming-call screen). Not used in sprint 0.
 */
class HeadlessSmsSendService : Service() {
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        stopSelf(startId)
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
