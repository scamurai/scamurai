package com.technion.scamurai

import android.Manifest
import android.app.role.RoleManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import com.technion.scamurai.browser.MiniBrowser
import com.technion.scamurai.browser.MiniBrowserFactory
import com.technion.scamurai.contacts.ContactsChannel
import com.technion.scamurai.lists.ListUpdateJob
import com.technion.scamurai.receive.Notifier
import com.technion.scamurai.receive.SmsBackgroundEngine
import com.technion.scamurai.sms.ContactChanges
import com.technion.scamurai.sms.SmsChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var smsChannel: SmsChannel? = null
    private var contactsChannel: ContactsChannel? = null
    private var roleResult: MethodChannel.Result? = null
    private var permissionResult: MethodChannel.Result? = null
    private var openChannel: MethodChannel? = null

    /** Conversation a tapped notification asked for, until Dart takes it. */
    private var launchAddress: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Only on a fresh start: a recreated activity (rotation, language
        // change) must not open the conversation again.
        if (savedInstanceState == null) {
            launchAddress = intent?.getStringExtra(Notifier.EXTRA_ADDRESS)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onResume() {
        // Before Dart hears of it and reads the names again.
        ContactChanges.mayHaveChanged()
        super.onResume()
    }

    /** A notification tapped while the app is already open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val address = intent.getStringExtra(Notifier.EXTRA_ADDRESS) ?: return
        openChannel?.invokeMethod("openConversation", address)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        smsChannel = SmsChannel.register(this, messenger)
        // Start the SMS engine shortly after the app opens (not during the
        // first frame), so an SMS that arrives while the app is open does not
        // freeze the screen while Flutter starts a second engine.
        window.decorView.postDelayed({
            if (isDefaultSmsApp()) SmsBackgroundEngine.warmUp(this)
        }, WARM_UP_DELAY_MS)
        contactsChannel = ContactsChannel(this, messenger)
        MethodChannel(messenger, ListUpdateJob.CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "schedule" -> try {
                    ListUpdateJob.schedule(applicationContext)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("schedule", e.message, null)
                }
                else -> result.notImplemented()
            }
        }
        // Opening the conversation of a tapped notification (lib/ui/notification_taps.dart).
        openChannel = MethodChannel(messenger, OPEN_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeLaunchConversation" -> {
                        result.success(launchAddress)
                        launchAddress = null
                    }
                    "clearNotification" -> {
                        Notifier.cancel(this@MainActivity, call.argument<String>("address") ?: "")
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Opening a link the user said yes to (lib/ui/message_links.dart).
        MethodChannel(messenger, LINKS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> result.success(openWebsite(call.argument<String>("url")))
                else -> result.notImplemented()
            }
        }
        // The web page inside lib/ui/mini_browser_screen.dart.
        MiniBrowser.clearOldFiles(this)
        flutterEngine.platformViewsController.registry
            .registerViewFactory(MiniBrowserFactory.CHANNEL, MiniBrowserFactory(this, messenger))
        // A4: pass-through for the first-run setup screen (lib/setup/default_sms_role.dart).
        MethodChannel(messenger, SETUP_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isDefaultSmsApp" -> result.success(isDefaultSmsApp())
                "requestDefaultSmsRole" -> requestRole(result)
                "requestPermissions" -> requestOtherPermissions(result)
                "canReadContacts" -> result.success(
                    checkSelfPermission(Manifest.permission.READ_CONTACTS) ==
                        PackageManager.PERMISSION_GRANTED,
                )
                "openDefaultAppsSettings" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS))
                    result.success(null)
                }
                // Only the default SMS app may delete from the SMS store.
                "cleanExistingSms" ->
                    if (isDefaultSmsApp()) SmsBackgroundEngine.cleanExisting(this, result) else result.success(0)
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ListUpdateJob.CHANNEL)
            .setMethodCallHandler(null)
        openChannel?.setMethodCallHandler(null)
        openChannel = null
        smsChannel?.unregister()
        smsChannel = null
        contactsChannel?.unregister()
        contactsChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Opens [url] outside the app. False when it is no website or nothing can open it. */
    private fun openWebsite(url: String?): Boolean {
        val uri = Uri.parse(url ?: return false)
        if (uri.scheme != "https" && uri.scheme != "http") return false
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    private fun roleManager(): RoleManager? = getSystemService(RoleManager::class.java)

    private fun isDefaultSmsApp(): Boolean =
        roleManager()?.isRoleHeld(RoleManager.ROLE_SMS) ?: false

    private fun requestRole(result: MethodChannel.Result) {
        val manager = roleManager()
        when {
            isDefaultSmsApp() -> result.success(true)
            manager == null || !manager.isRoleAvailable(RoleManager.ROLE_SMS) -> result.success(false)
            else -> {
                roleResult?.success(false)
                roleResult = result
                @Suppress("DEPRECATION")
                startActivityForResult(manager.createRequestRoleIntent(RoleManager.ROLE_SMS), REQUEST_ROLE)
            }
        }
    }

    /** Contacts (for "Known contact") and, on Android 13+, notifications. */
    private fun requestOtherPermissions(result: MethodChannel.Result) {
        val wanted = mutableListOf(Manifest.permission.READ_CONTACTS)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            wanted.add(Manifest.permission.POST_NOTIFICATIONS)
        }
        val missing = wanted.filter {
            checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(missing.toTypedArray(), REQUEST_PERMISSIONS)
    }

    @Deprecated("Deprecated in Android; still the simplest way for one role request")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_ROLE) {
            roleResult?.success(isDefaultSmsApp())
            roleResult = null
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_PERMISSIONS) {
            permissionResult?.success(grantResults.all { it == PackageManager.PERMISSION_GRANTED })
            permissionResult = null
        }
    }

    private companion object {
        const val SETUP_CHANNEL = "safesms/setup"
        const val OPEN_CHANNEL = "safesms/open"
        const val LINKS_CHANNEL = "safesms/links"
        const val REQUEST_ROLE = 4201
        const val REQUEST_PERMISSIONS = 4202
        const val WARM_UP_DELAY_MS = 1_500L
    }
}
