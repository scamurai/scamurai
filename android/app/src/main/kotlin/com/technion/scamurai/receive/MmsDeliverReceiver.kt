package com.technion.scamurai.receive

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Android requires a default SMS app to declare an MMS receiver. Picture
 * messages are out of scope for sprint 0, so this only logs them.
 */
class MmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Log.i("SafeSMS", "MMS received and ignored (not in sprint 0)")
    }
}
