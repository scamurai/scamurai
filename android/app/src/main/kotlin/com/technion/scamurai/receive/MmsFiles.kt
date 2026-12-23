package com.technion.scamurai.receive

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException

/**
 * The files of picture messages on their way, in the app's own folder.
 * `lib/sms/mms_receiver.dart` explains their names and reads them.
 */
object MmsFiles {
    /** Must match `MmsReceiver.folderName` in Dart. */
    private const val FOLDER = "mms"

    private val NAME = Regex("[0-9]+_-?[0-9]+\\.[a-z]+")

    /** The file of the message [name] with this [extension]. */
    fun file(context: Context, name: String, extension: String): File = file(context, "$name.$extension")

    /** Only names this app makes, so a path can never lead outside the folder. */
    fun file(context: Context, fileName: String): File {
        require(NAME.matches(fileName)) { "Not the name of an MMS file" }
        return File(File(context.filesDir, FOLDER), fileName)
    }

    /** Writes beside the file, then renames, so Dart never reads half of it. */
    fun saveNotification(context: Context, data: ByteArray, subscription: Int) {
        var time = System.currentTimeMillis()
        while (file(context, "${time}_$subscription", "ind").exists()) time++
        val target = file(context, "${time}_$subscription", "ind")
        target.parentFile?.mkdirs()
        val copy = file(context, "${time}_$subscription", "tmp")
        copy.writeBytes(data)
        check(copy.renameTo(target)) { "Could not keep the MMS notification" }
    }

    /** What [MmsFileProvider] calls the file. */
    fun uri(context: Context, file: File): Uri =
        Uri.Builder().scheme("content").authority("${context.packageName}.mms").path(file.name).build()
}

/**
 * Lets Android's MMS service write a download into the app's folder, and read
 * the answer to the operator from it. Not exported: `SmsManager` gives the
 * service access to the one file of each call.
 */
class MmsFileProvider : ContentProvider() {
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val file = try {
            MmsFiles.file(context!!, uri.lastPathSegment ?: "")
        } catch (e: IllegalArgumentException) {
            throw FileNotFoundException(e.message)
        }
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.parseMode(mode))
    }

    override fun onCreate(): Boolean = true

    override fun getType(uri: Uri): String? = null

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor? = null

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = 0

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
