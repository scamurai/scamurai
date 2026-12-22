package com.technion.scamurai.receive

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.Log
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Encrypts the hidden store (blocked messages) at rest, one line at a time.
 *
 * The AES-256-GCM key lives in the Android Keystore: it cannot leave the
 * phone and only SafeSMS can use it, so the file is unreadable outside the
 * app (backups, a rooted shell, another app). A sealed line is
 * base64(12-byte IV + ciphertext + tag); it never starts with `{`, which is
 * how readers tell it from a plain line written by an older version.
 */
object HiddenStoreCipher {
    private const val TAG = "SafeSMS"
    private const val KEYSTORE = "AndroidKeyStore"
    private const val ALIAS = "safesms_hidden_store"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val IV_BYTES = 12
    private const val TAG_BITS = 128

    /** Synchronized: two threads must never create two keys for one alias. */
    @Synchronized
    private fun key(): SecretKey {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val spec = KeyGenParameterSpec.Builder(
            ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
            .apply { init(spec) }
            .generateKey()
    }

    /** Encrypts [line]. The Keystore picks a fresh random IV every time. */
    fun seal(line: String): String {
        val cipher = Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, key()) }
        val sealed = cipher.iv + cipher.doFinal(line.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    /** Decrypts a line made by [seal], or null if it is damaged or not ours. */
    fun open(sealed: String): String? = try {
        val bytes = Base64.decode(sealed, Base64.NO_WRAP)
        val cipher = Cipher.getInstance(TRANSFORMATION).apply {
            init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(TAG_BITS, bytes, 0, IV_BYTES))
        }
        String(cipher.doFinal(bytes, IV_BYTES, bytes.size - IV_BYTES), Charsets.UTF_8)
    } catch (e: Exception) {
        Log.e(TAG, "Could not read a hidden-store line: ${e.javaClass.simpleName}")
        null
    }

    /** Every record in [file] as plain JSON lines; unreadable lines are skipped. */
    fun readAll(file: File): List<String> =
        if (!file.exists()) {
            emptyList()
        } else {
            file.readLines().filter { it.isNotBlank() }.mapNotNull { if (it.startsWith("{")) it else open(it) }
        }
}
