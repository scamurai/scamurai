package com.technion.scamurai.browser

import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.view.ActionMode
import android.view.DragEvent
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.view.inputmethod.InputMethodManager
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.JsPromptResult
import android.webkit.JsResult
import android.webkit.ServiceWorkerController
import android.webkit.SslErrorHandler
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayInputStream
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/** Creates the web page inside `lib/ui/mini_browser_screen.dart`. */
class MiniBrowserFactory(
    private val activity: Activity,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        MiniBrowser(activity, MethodChannel(messenger, "$CHANNEL/$viewId"))

    companion object {
        /** The type of the view, and the start of each view's channel name. */
        const val CHANNEL = "safesms/browser"
    }
}

/**
 * A web page that the user can look at but not type in, for links from
 * unknown senders (#234).
 *
 * Nothing loads before Dart allowed its website: every move of the page to
 * another website is stopped, asked about with `visit`, and then started
 * again. Dart gets the name of the website, never the whole link, and nothing
 * is written to the log.
 */
class MiniBrowser(
    private val activity: Activity,
    private val channel: MethodChannel,
) : PlatformView, MethodChannel.MethodCallHandler {
    /** Websites Dart allowed, with whether the user may type there. */
    private val allowed = ConcurrentHashMap<String, Boolean>()

    /** Counts the moves that were asked about, so that an old answer is not used. */
    private var asked = 0

    /** Moves since a page last started, to end an endless chain of them. */
    private var moves = 0
    private var closed = false
    private val web = ReadOnlyWebView(activity)

    init {
        clearTraces()
        setUp()
        allowTyping(false)
        channel.setMethodCallHandler(this)
    }

    override fun getView(): View = web

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> {
                visit(Uri.parse(call.argument<String>("url") ?: ""))
                result.success(null)
            }
            "back" -> {
                val can = web.canGoBack()
                if (can) web.goBack()
                result.success(can)
            }
            else -> result.notImplemented()
        }
    }

    /** Clears everything the page left behind, and gives the app its keyboard back. */
    override fun dispose() {
        if (closed) return
        closed = true
        channel.setMethodCallHandler(null)
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM)
        web.stopLoading()
        web.clearHistory()
        web.clearCache(true)
        web.destroy()
        clearTraces()
    }

    @Suppress("SetJavaScriptEnabled") // Most websites are empty without it.
    private fun setUp() {
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            // The app's server checks websites; Google does not get them.
            safeBrowsingEnabled = false
            allowFileAccess = false
            allowContentAccess = false
            setGeolocationEnabled(false)
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            // A new window opens in this one, after the same question to Dart.
            setSupportMultipleWindows(false)
            javaScriptCanOpenWindowsAutomatically = false
            builtInZoomControls = true
            displayZoomControls = false
            useWideViewPort = true
            loadWithOverviewMode = true
        }
        CookieManager.getInstance().setAcceptThirdPartyCookies(web, false)
        // A page can leave a program that answers its requests. Those would
        // not pass shouldInterceptRequest.
        ServiceWorkerController.getInstance().serviceWorkerWebSettings.blockNetworkLoads = true
        web.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            web.importantForContentCapture = View.IMPORTANT_FOR_CONTENT_CAPTURE_NO_EXCLUDE_DESCENDANTS
        }
        web.webViewClient = Client()
        web.webChromeClient = Chrome()
        // With a listener nothing is downloaded, unless the listener does it.
        web.setDownloadListener { _, _, _, _, _ -> tell("refused", "download") }
    }

    private fun clearTraces() {
        CookieManager.getInstance().apply {
            removeAllCookies(null)
            flush()
        }
        WebStorage.getInstance().deleteAllData()
        // Android leaves this one, and it names the websites.
        File(filesOf(activity), "Default/Service Worker").deleteRecursively()
    }

    /** Asks Dart about the website of [link], and then loads it over https. */
    private fun visit(link: Uri) {
        // Also stops an older move that still waits for its answer.
        val move = ++asked
        val host = link.host?.lowercase()
        if (link.scheme?.lowercase() !in WEB || host.isNullOrEmpty()) {
            tell("refused", "app")
            return
        }
        if (++moves > MAX_MOVES) {
            tell("failed", null)
            return
        }
        // http would show the page to everyone on the way.
        val secure = link.buildUpon().scheme("https").build().toString()
        tell("loading", null)
        channel.invokeMethod("visit", host, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (closed || move != asked) return
                val typing = result as? Boolean
                if (typing == null) {
                    tell("failed", null)
                    return
                }
                allowed[host] = typing
                web.loadUrl(secure)
            }

            override fun error(code: String, message: String?, details: Any?) = success(null)

            override fun notImplemented() = success(null)
        })
    }

    private fun allowTyping(allow: Boolean) {
        val keyboard = activity.getSystemService(InputMethodManager::class.java)
        // Open from a page where typing was allowed.
        if (!allow) keyboard?.hideSoftInputFromWindow(web.windowToken, 0)
        web.typing = allow
        // Android opens the keyboard only for a view that has the focus. The
        // flag below is not enough: Android 10 looks at it only when the
        // window gets the focus, and this window already has it.
        web.isFocusable = allow
        web.isFocusableInTouchMode = allow
        val flag = WindowManager.LayoutParams.FLAG_ALT_FOCUSABLE_IM
        if (allow) {
            activity.window.clearFlags(flag)
        } else {
            activity.window.addFlags(flag)
        }
        keyboard?.restartInput(web)
    }

    private fun tell(what: String, about: String?) {
        if (!closed) channel.invokeMethod(what, about)
    }

    private inner class Client : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            val link = request.url
            // A part of the page, such as a map: it can load websites, but
            // not open another app.
            if (!request.isForMainFrame) return link.scheme?.lowercase() != "https"
            if (link.scheme?.lowercase() == "https" && allowed.containsKey(link.host?.lowercase())) {
                return false
            }
            visit(link)
            return true
        }

        /**
         * Runs on another thread. Android does not ask the function above
         * about a form that is sent, so this stops it. Where typing is
         * blocked no form is sent at all: behind a redirect it would reach a
         * website that nobody asked about.
         */
        override fun shouldInterceptRequest(
            view: WebView,
            request: WebResourceRequest,
        ): WebResourceResponse? {
            val scheme = request.url.scheme?.lowercase()
            if (scheme == "http") return nothing()
            if (!request.isForMainFrame || scheme != "https") return null
            val typing = allowed[request.url.host?.lowercase()]
            val isForm = request.method != "GET" && request.method != "HEAD"
            return if (typing == null || (isForm && !typing)) nothing() else null
        }

        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            moves = 0
            val page = Uri.parse(url)
            val host = page.host?.lowercase()
            val typing = allowed[host]
            if (host != null && typing == null) {
                // It got here without being asked about: a redirect after a form.
                view.stopLoading()
                allowTyping(false)
                visit(page)
                return
            }
            allowTyping(typing ?: false)
            if (host != null) tell("started", host)
        }

        override fun onPageFinished(view: WebView, url: String) = tell("finished", null)

        // Without the address, which is private: the screen shows its own words.
        override fun onReceivedError(
            view: WebView,
            request: WebResourceRequest,
            error: WebResourceError,
        ) {
            if (request.isForMainFrame) tell("failed", null)
        }

        override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) {
            handler.cancel()
            // Also called for a picture in the page; that one is only left out.
            if (Uri.parse(error.url).host == Uri.parse(view.url ?: "").host || view.url == null) {
                tell("failed", null)
            }
        }
    }

    /** Refuses the windows a page can open over the screen, and its log. */
    private inner class Chrome : WebChromeClient() {
        override fun onJsAlert(view: WebView, url: String, message: String, result: JsResult) = refuse(result)

        override fun onJsConfirm(view: WebView, url: String, message: String, result: JsResult) = refuse(result)

        override fun onJsPrompt(
            view: WebView,
            url: String,
            message: String,
            value: String?,
            result: JsPromptResult,
        ) = refuse(result)

        /** "Are you sure you want to leave?": always yes. */
        override fun onJsBeforeUnload(view: WebView, url: String, message: String, result: JsResult): Boolean {
            result.confirm()
            return true
        }

        private fun refuse(result: JsResult): Boolean {
            result.cancel()
            return true
        }

        /** No choosing of files or taking of pictures. */
        override fun onShowFileChooser(
            view: WebView,
            chosen: ValueCallback<Array<Uri>>,
            params: FileChooserParams,
        ): Boolean {
            chosen.onReceiveValue(null)
            return true
        }

        /** Android would write it to the phone's log, with the whole link. */
        override fun onConsoleMessage(message: ConsoleMessage) = true
    }

    private fun nothing() =
        WebResourceResponse("text/html", "utf-8", ByteArrayInputStream(ByteArray(0)))

    companion object {
        private val WEB = setOf("https", "http")
        private const val MAX_MOVES = 20

        private var cleared = false

        /** Where Android keeps what websites save. */
        private fun filesOf(context: Context): File = context.getDir("webview", Context.MODE_PRIVATE)

        /**
         * Deletes what pages left, when the app starts: [clearTraces] cannot
         * reach all of it, and the app may have stopped with a page open.
         * Once, before the first page: later Android uses the files.
         */
        fun clearOldFiles(context: Context) {
            if (cleared) return
            cleared = true
            filesOf(context).deleteRecursively()
        }
    }
}

/**
 * Takes no text unless [typing] is on: no keyboard, no keys, no paste, no
 * dropped text. Links can be tapped.
 */
private class ReadOnlyWebView(context: Context) : WebView(context) {
    /** Whether the page that shows now may get text. */
    var typing = false

    override fun onCheckIsTextEditor() = typing && super.onCheckIsTextEditor()

    override fun onCreateInputConnection(outAttrs: EditorInfo): InputConnection? =
        if (typing) super.onCreateInputConnection(outAttrs) else null

    override fun dispatchKeyEvent(event: KeyEvent): Boolean =
        if (typing || event.keyCode == KeyEvent.KEYCODE_BACK) super.dispatchKeyEvent(event) else true

    override fun onDragEvent(event: DragEvent): Boolean = typing && super.onDragEvent(event)

    // The menu of a selected text has "Paste", and opens other apps.
    override fun startActionMode(callback: ActionMode.Callback): ActionMode? = null

    override fun startActionMode(callback: ActionMode.Callback, type: Int): ActionMode? = null
}
