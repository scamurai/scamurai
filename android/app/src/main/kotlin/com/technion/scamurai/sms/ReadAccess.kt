package com.technion.scamurai.sms

import android.Manifest
import android.app.AppOpsManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Process

/**
 * Whether Android really lets the app read. The permission alone does not
 * tell: Android can also refuse through AppOps. A query then finds nothing
 * and reports no error, like a phone without messages or contacts.
 */
object ReadAccess {
    /** The phone's SMS store. */
    fun sms(context: Context): Boolean =
        allowed(context, Manifest.permission.READ_SMS, AppOpsManager.OPSTR_READ_SMS)

    /** The phone's contacts. */
    fun contacts(context: Context): Boolean =
        allowed(context, Manifest.permission.READ_CONTACTS, AppOpsManager.OPSTR_READ_CONTACTS)

    private fun allowed(context: Context, permission: String, op: String): Boolean {
        if (context.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) return false
        val mode = context.getSystemService(AppOpsManager::class.java)
            .unsafeCheckOpNoThrow(op, Process.myUid(), context.packageName)
        return mode != AppOpsManager.MODE_IGNORED && mode != AppOpsManager.MODE_ERRORED
    }
}
