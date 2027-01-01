package ir.asbpub.asbpub_app

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.UiModeManager
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.media.MediaScannerConnection
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import com.google.android.gms.auth.api.phone.SmsRetriever
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Status
import com.google.firebase.messaging.FirebaseMessaging
import java.lang.ref.WeakReference
import java.io.EOFException
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.ProtocolException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.security.MessageDigest
import javax.net.ssl.SSLException
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_CODE_POST_NOTIFICATIONS = 4801
        private const val REQUEST_CODE_SMS_CONSENT = 4802
        private var activeInstance: WeakReference<MainActivity>? = null

        fun onFcmTokenRefresh(token: String) {
            val activity = activeInstance?.get() ?: return
            activity.mainHandler.post {
                activity.pushChannel?.invokeMethod("onTokenRefresh", token)
            }
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var turnstileChannel: MethodChannel? = null
    private var pushChannel: MethodChannel? = null
    private var smsOtpChannel: MethodChannel? = null
    private var videoQuoteBridge: AsbVideoQuoteBridge? = null
    private var smsConsentReceiver: BroadcastReceiver? = null
    private var updateProgressSink: EventChannel.EventSink? = null
    @Volatile
    private var updateDownloadCancelled: Boolean = false
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPushLink: String? = null
    private var turnstileOverlay: FrameLayout? = null
    private var turnstileWebView: WebView? = null
    private var turnstileLoaded = false
    private var turnstileScriptReady = false
    private var turnstileCachedToken = ""
    private var turnstileInteractiveAllowed = false
    private var turnstilePendingInteractive = false
    private var turnstileAttemptSeq = 0
    private var turnstileFallbackAttempted = false
    private var turnstileInlineHtml = ""
    private var turnstileCardBg: GradientDrawable? = null
    private var turnstileTitleView: TextView? = null
    private var turnstileSubtitleView: TextView? = null
    private var turnstileCancelView: TextView? = null
    private var isImmersiveMode = false
    private var allowLandscape = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splashScreenView ->
                splashScreenView.remove()
            }
        }
        activeInstance = WeakReference(this)
        applyOrientationPolicy()
        AsbFirebaseMessagingService.ensureChannel(this)
        pendingPushLink = extractPushLink(intent)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractPushLink(intent)
        if (!link.isNullOrEmpty()) {
            if (pushChannel != null) {
                pushChannel?.invokeMethod("onNotificationTap", link)
            } else {
                pendingPushLink = link
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_CODE_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val cb = pendingPermissionResult
            pendingPermissionResult = null
            cb?.success(granted)
        }
    }

    private fun extractPushLink(intent: Intent?): String? {
        val extras = intent?.extras ?: return null
        for (key in listOf(AsbFirebaseMessagingService.EXTRA_PUSH_LINK, "link", "url")) {
            val value = extras.getString(key)?.trim()
            if (!value.isNullOrEmpty()) return value
        }
        return null
    }

    private fun hasNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/system_bars"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setBars" -> {
                    val fallbackBg = (call.argument<Number>("bgColor")?.toInt()) ?: 0xFFF3EFE3.toInt()
                    val statusColor = (call.argument<Number>("statusBarColor")?.toInt()) ?: fallbackBg
                    val navColor = (call.argument<Number>("navBarColor")?.toInt()) ?: fallbackBg
                    val fallbackDark = call.argument<Boolean>("darkIcons") ?: true
                    val darkStatus = call.argument<Boolean>("darkStatusIcons") ?: fallbackDark
                    val darkNav = call.argument<Boolean>("darkNavIcons") ?: fallbackDark
                    applySystemBars(statusColor, navColor, darkStatus, darkNav)
                    result.success(null)
                }
                "setAppNightMode" -> {
                    val mode = call.argument<String>("mode") ?: "system"
                    applyAppNightMode(mode)
                    result.success(null)
                }
                "setImmersive" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    applyImmersiveMode(on)
                    result.success(null)
                }
                "setKeepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(null)
                }
                "setOrientation" -> {
                    allowLandscape = call.argument<Boolean>("allowLandscape") ?: false
                    applyOrientationPolicy()
                    result.success(null)
                }
                "setSecureScreen" -> {
                    val secure = call.argument<Boolean>("secure") ?: false
                    runOnUiThread {
                        if (secure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(null)
                }
                "setBrightness" -> {
                    val raw = call.argument<Number>("value")?.toDouble() ?: 0.5
                    val clamped = raw.coerceIn(0.005, 1.0).toFloat()
                    runOnUiThread {
                        try {
                            val attrs = window.attributes
                            attrs.screenBrightness = clamped
                            window.attributes = attrs
                        } catch (_: Throwable) {
                        }
                    }
                    result.success(null)
                }
                "resetBrightness" -> {
                    runOnUiThread {
                        try {
                            val attrs = window.attributes
                            attrs.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                            window.attributes = attrs
                        } catch (_: Throwable) {
                        }
                    }
                    result.success(null)
                }
                "getSystemBrightness" -> {
                    val floatLevel = try {
                        Settings.System.getFloat(contentResolver, "screen_brightness_float", -1f)
                    } catch (_: Throwable) {
                        -1f
                    }
                    val normalized = if (floatLevel in 0f..1f) {
                        floatLevel.toDouble()
                    } else {
                        val intLevel = try {
                            Settings.System.getInt(
                                contentResolver,
                                Settings.System.SCREEN_BRIGHTNESS,
                                128,
                            )
                        } catch (_: Throwable) {
                            128
                        }
                        if (intLevel > 255) intLevel / 4095.0 else intLevel / 255.0
                    }
                    result.success(normalized.coerceIn(0.005, 1.0))
                }
                "getSplashOffset" -> {
                    val density = resources.displayMetrics.density.toDouble().takeIf { it > 0.0 } ?: 1.0
                    val decor = window.decorView
                    val contentView = findViewById<View>(android.R.id.content)
                    fun computeOffsetDp(): Double? {
                        val dh = decor.height
                        val ch = contentView?.height ?: 0
                        if (dh > 0 && ch > 0 && contentView != null) {
                            val loc = IntArray(2)
                            contentView.getLocationOnScreen(loc)
                            return ((dh / 2.0) - (loc[1] + ch / 2.0)) / density
                        }
                        return null
                    }
                    val immediate = computeOffsetDp()
                    if (immediate != null) {
                        result.success(immediate)
                    } else {
                        var replied = false
                        var layoutListener: View.OnLayoutChangeListener? = null
                        fun finish(value: Double) {
                            if (replied) return
                            replied = true
                            layoutListener?.let { decor.removeOnLayoutChangeListener(it) }
                            result.success(value)
                        }
                        layoutListener = View.OnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
                            val measured = computeOffsetDp()
                            if (measured != null) {
                                finish(measured)
                            }
                        }
                        decor.addOnLayoutChangeListener(layoutListener)
                        mainHandler.postDelayed({
                            finish(computeOffsetDp() ?: 0.0)
                        }, 130)
                    }
                }
                "saveImageToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val rawName = call.argument<String>("filename") ?: "asbpub-card.png"
                    if (bytes == null || bytes.isEmpty()) {
                        result.error("INVALID_BYTES", "Missing PNG bytes", null)
                    } else {
                        savePngToGallery(bytes, rawName, result)
                    }
                }
                "openExternalBrowser" -> {
                    val url = call.argument<String>("url")?.trim() ?: ""
                    result.success(openExternalBrowser(url))
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/updater_progress"
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                updateProgressSink = events
            }

            override fun onCancel(arguments: Any?) {
                updateProgressSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/updater"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "installUpdate" -> {
                    val url = call.argument<String>("url") ?: ""
                    val sha256 = call.argument<String>("sha256")
                    if (url.isBlank()) {
                        result.error("INVALID_URL", "Missing APK url", null)
                    } else {
                        updateDownloadCancelled = false
                        downloadAndInstallApk(url, sha256, result)
                    }
                }
                "cancelUpdate" -> {
                    updateDownloadCancelled = true
                    result.success(true)
                }
                "getSupportedAbis" -> {
                    result.success(Build.SUPPORTED_ABIS.toList())
                }
                else -> result.notImplemented()
            }
        }

        turnstileChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/turnstile"
        ).apply {
            setMethodCallHandler { call, result ->
                val isDark = call.argument<Boolean>("dark") ?: false
                val allowInteractive = call.argument<Boolean>("allowInteractive") ?: false
                when (call.method) {
                    "prepare" -> {
                        turnstileInteractiveAllowed = allowInteractive
                        prepareTurnstile(isDark)
                        turnstileWebView?.evaluateJavascript(
                            "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(${if (allowInteractive) "true" else "false"});",
                            null,
                        )
                        result.success(true)
                    }
                    "reset" -> {
                        val hardReload = call.argument<Boolean>("hardReload") ?: false
                        turnstileInteractiveAllowed = allowInteractive
                        resetTurnstile(isDark, hardReload = hardReload)
                        turnstileWebView?.evaluateJavascript(
                            "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(${if (allowInteractive) "true" else "false"});",
                            null,
                        )
                        result.success(true)
                    }
                    "hideInteractive" -> {
                        turnstileInteractiveAllowed = false
                        turnstilePendingInteractive = false
                        setTurnstileOverlayVisible(false)
                        turnstileWebView?.evaluateJavascript(
                            "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(false); window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(true);",
                            null,
                        )
                        result.success(true)
                    }
                    "clearTokenAndHide" -> {
                        turnstileInteractiveAllowed = false
                        turnstilePendingInteractive = false
                        turnstileCachedToken = ""
                        setTurnstileOverlayVisible(false)
                        turnstileWebView?.evaluateJavascript(
                            "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(false); window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(true);",
                            null,
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        pushChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/push"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermission" -> result.success(hasNotificationPermission())
                    "requestPermission" -> {
                        if (hasNotificationPermission()) {
                            result.success(true)
                        } else {
                            pendingPermissionResult?.success(false)
                            pendingPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this@MainActivity,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQUEST_CODE_POST_NOTIFICATIONS,
                            )
                        }
                    }
                    "getToken" -> {
                        try {
                            FirebaseMessaging.getInstance().token
                                .addOnCompleteListener { task ->
                                    if (task.isSuccessful) {
                                        result.success(task.result)
                                    } else {
                                        Log.w("AsbPush", "FCM getToken failed", task.exception)
                                        result.error(
                                            "TOKEN_FAILED",
                                            task.exception?.message ?: "Failed to retrieve FCM token",
                                            null,
                                        )
                                    }
                                }
                        } catch (e: Exception) {
                            result.error("TOKEN_ERROR", e.message, null)
                        }
                    }
                    "consumeInitialLink" -> {
                        val link = pendingPushLink
                        pendingPushLink = null
                        result.success(link)
                    }
                    "setBadgeCount" -> {
                        val count = (call.argument<Number>("count")?.toInt() ?: 0).coerceAtLeast(0)
                        AsbFirebaseMessagingService.setUnreadCount(this@MainActivity, count)
                        if (count == 0) {
                            androidx.core.app.NotificationManagerCompat.from(this@MainActivity).cancelAll()
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        smsOtpChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/sms_otp"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "startListening" -> {
                        startSmsConsentListener()
                        result.success(true)
                    }
                    "stopListening" -> {
                        stopSmsConsentListener()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "ir.asbpub.app/landing_webview",
            AsbLandingWebViewFactory(this, flutterEngine.dartExecutor.binaryMessenger),
        )

        videoQuoteBridge = AsbVideoQuoteBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    private fun startSmsConsentListener() {
        stopSmsConsentListener()
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != SmsRetriever.SMS_RETRIEVED_ACTION) return
                val extras = intent.extras ?: return
                @Suppress("DEPRECATION")
                val status = extras.get(SmsRetriever.EXTRA_STATUS) as? Status ?: return
                if (status.statusCode == CommonStatusCodes.SUCCESS) {
                    @Suppress("DEPRECATION")
                    val consentIntent = extras.getParcelable<Intent>(SmsRetriever.EXTRA_CONSENT_INTENT)
                        ?: return
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(consentIntent, REQUEST_CODE_SMS_CONSENT)
                    } catch (e: Exception) {
                        Log.w("AsbSmsOtp", "Failed to launch SMS consent UI", e)
                    }
                }
            }
        }
        smsConsentReceiver = receiver
        try {
            ContextCompat.registerReceiver(
                this,
                receiver,
                IntentFilter(SmsRetriever.SMS_RETRIEVED_ACTION),
                SmsRetriever.SEND_PERMISSION,
                null,
                ContextCompat.RECEIVER_EXPORTED,
            )
            SmsRetriever.getClient(this).startSmsUserConsent(null)
        } catch (e: Exception) {
            Log.w("AsbSmsOtp", "SMS User Consent unavailable on this device", e)
            stopSmsConsentListener()
        }
    }

    private fun stopSmsConsentListener() {
        val receiver = smsConsentReceiver ?: return
        smsConsentReceiver = null
        try {
            unregisterReceiver(receiver)
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_CODE_SMS_CONSENT && resultCode == Activity.RESULT_OK && data != null) {
            val rawSms = data.getStringExtra(SmsRetriever.EXTRA_SMS_MESSAGE) ?: return
            val ascii = normalizeSmsDigits(rawSms)
            val otp = Regex("""\b(\d{6})\b""").find(ascii)?.groupValues?.get(1)
                ?: Regex("""(\d{6})""").find(ascii)?.groupValues?.get(1)
                ?: return
            stopSmsConsentListener()
            mainHandler.post {
                smsOtpChannel?.invokeMethod("onOtpReceived", otp)
            }
        }
    }

    private fun normalizeSmsDigits(input: String): String {
        val sb = StringBuilder(input.length)
        for (ch in input) {
            when (ch) {
                in '۰'..'۹' -> sb.append(('0'.code + (ch.code - '۰'.code)).toChar())
                in '٠'..'٩' -> sb.append(('0'.code + (ch.code - '٠'.code)).toChar())
                else -> sb.append(ch)
            }
        }
        return sb.toString()
    }

    private fun applyAppNightMode(mode: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val target = when (mode) {
            "dark" -> UiModeManager.MODE_NIGHT_YES
            "light" -> UiModeManager.MODE_NIGHT_NO
            else -> UiModeManager.MODE_NIGHT_AUTO
        }
        val prefs = getSharedPreferences("asb_native_theme", Context.MODE_PRIVATE)
        if (prefs.getInt("applied_night_mode", -1) == target) return
        val ui = getSystemService(UiModeManager::class.java) ?: return
        ui.setApplicationNightMode(target)
        prefs.edit().putInt("applied_night_mode", target).apply()
    }

    private fun applySystemBars(
        statusColor: Int,
        navColor: Int,
        darkStatusIcons: Boolean,
        darkNavIcons: Boolean,
    ) {
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS)
        @Suppress("DEPRECATION")
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_NAVIGATION)
        @Suppress("DEPRECATION")
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS)
        @Suppress("DEPRECATION")
        window.statusBarColor = statusColor
        @Suppress("DEPRECATION")
        window.navigationBarColor = navColor
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.navigationBarDividerColor = Color.TRANSPARENT
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = window.insetsController
            if (controller != null) {
                val mask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                    WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
                var flags = 0
                if (darkStatusIcons) {
                    flags = flags or WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                }
                if (darkNavIcons) {
                    flags = flags or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
                }
                controller.setSystemBarsAppearance(flags, mask)
            }
        } else {
            @Suppress("DEPRECATION")
            var vis = window.decorView.systemUiVisibility
            @Suppress("DEPRECATION")
            vis = if (darkStatusIcons) {
                vis or View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            } else {
                vis and View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR.inv()
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                @Suppress("DEPRECATION")
                vis = if (darkNavIcons) {
                    vis or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
                } else {
                    vis and View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR.inv()
                }
            }
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = vis
        }
    }

    private fun applyImmersiveMode(on: Boolean) {
        isImmersiveMode = on
        runOnUiThread {
            try {
                Log.d("AsbBars", "applyImmersiveMode on=$on")
                val bars = WindowCompat.getInsetsController(window, window.decorView)
                if (on) {
                    bars.systemBarsBehavior =
                        WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    bars.hide(WindowInsetsCompat.Type.systemBars())
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        window.insetsController?.hide(
                            WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars()
                        )
                    }
                } else {
                    ensureSystemBarsVisibleNow()
                    window.decorView.post {
                        if (!isImmersiveMode && !isFinishing && !isDestroyed) {
                            ensureSystemBarsVisibleNow()
                        }
                    }
                    mainHandler.postDelayed({
                        if (!isImmersiveMode && !isFinishing && !isDestroyed) {
                            ensureSystemBarsVisibleNow()
                        }
                    }, 120)
                }
            } catch (t: Throwable) {
                Log.e("AsbBars", "applyImmersiveMode($on) failed", t)
            }
        }
    }

    private fun isTrustedUpdateUrl(url: URL): Boolean {
        if (!url.protocol.equals("https", ignoreCase = true)) return false
        val host = url.host.lowercase()
        return host == "www.asbpub.org" || host == "asbpub.org" || host == "www.asbpub.ir" || host == "asbpub.ir" || host == "dl.asbpub.ir"
    }

    private fun installedSignatureDigests(): Set<String> {
        return try {
            val pm = packageManager
            val rawSignatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = pm.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                val si = info.signingInfo ?: return emptySet()
                if (si.hasMultipleSigners()) si.apkContentsSigners else si.signingCertificateHistory
            } else {
                @Suppress("DEPRECATION")
                val info = pm.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                @Suppress("DEPRECATION")
                info.signatures
            } ?: return emptySet()
            rawSignatures.map { sig ->
                MessageDigest.getInstance("SHA-256").digest(sig.toByteArray())
                    .joinToString("") { "%02x".format(it) }
            }.toSet()
        } catch (_: Throwable) {
            emptySet()
        }
    }

    private enum class ApkCertCheck {
        MATCH,
        MISMATCH,
        UNAVAILABLE,
    }

    private fun buildUpdateHostCandidates(primaryUrl: String): List<URL> {
        val list = mutableListOf<URL>()
        val primary = runCatching { URL(primaryUrl) }.getOrNull() ?: return list
        list.add(primary)
        val altHost = when (primary.host.lowercase()) {
            "www.asbpub.org", "asbpub.org", "www.asbpub.ir", "asbpub.ir" -> "dl.asbpub.ir"
            "dl.asbpub.ir" -> "www.asbpub.org"
            else -> null
        }
        if (altHost != null) {
            runCatching {
                URL(primary.protocol, altHost, primary.port, primary.file)
            }.getOrNull()?.let { list.add(it) }
        }
        return list
    }

    private fun checkDownloadedApkCert(apkFile: File): ApkCertCheck {
        val expected = installedSignatureDigests()
        if (expected.isEmpty()) return ApkCertCheck.UNAVAILABLE
        return try {
            val pm = packageManager
            val digests = linkedSetOf<String>()
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                @Suppress("DEPRECATION")
                PackageManager.GET_SIGNING_CERTIFICATES or PackageManager.GET_SIGNATURES
            } else {
                @Suppress("DEPRECATION")
                PackageManager.GET_SIGNATURES
            }
            @Suppress("DEPRECATION")
            val archiveInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                pm.getPackageArchiveInfo(
                    apkFile.absolutePath,
                    PackageManager.PackageInfoFlags.of(flags.toLong()),
                )
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageArchiveInfo(apkFile.absolutePath, flags)
            } ?: return ApkCertCheck.UNAVAILABLE
            if (archiveInfo.packageName != packageName) return ApkCertCheck.MISMATCH
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val si = archiveInfo.signingInfo
                if (si != null) {
                    val list = if (si.hasMultipleSigners()) {
                        si.apkContentsSigners
                    } else {
                        si.signingCertificateHistory
                    }
                    list?.forEach { sig ->
                        val hex = MessageDigest.getInstance("SHA-256")
                            .digest(sig.toByteArray())
                            .joinToString("") { "%02x".format(it) }
                        digests.add(hex)
                    }
                }
            }
            @Suppress("DEPRECATION")
            archiveInfo.signatures?.forEach { sig ->
                val hex = MessageDigest.getInstance("SHA-256")
                    .digest(sig.toByteArray())
                    .joinToString("") { "%02x".format(it) }
                digests.add(hex)
            }
            if (digests.isEmpty()) {
                // Several OEM Android ROMs return empty signingInfo/signatures for
                // uninstalled archive files; SHA-256 verification + OS PackageInstaller
                // still enforce cryptographic & signing integrity before installing.
                ApkCertCheck.UNAVAILABLE
            } else if (digests.any { it in expected }) {
                ApkCertCheck.MATCH
            } else {
                ApkCertCheck.MISMATCH
            }
        } catch (_: Throwable) {
            ApkCertCheck.UNAVAILABLE
        }
    }

    private fun emitUpdateProgress(
        stage: String,
        received: Long = 0L,
        total: Long = -1L,
        progress: Double = -1.0,
    ) {
        val payload = mapOf(
            "stage" to stage,
            "receivedBytes" to received,
            "totalBytes" to total,
            "progress" to progress,
        )
        mainHandler.post {
            updateProgressSink?.success(payload)
        }
    }

    private fun friendlyUpdateError(t: Throwable): String = when (t) {
        is UnknownHostException ->
            "به اینترنت متصل نیستید. لطفاً اتصال خود را بررسی کنید و دوباره تلاش کنید."
        is SocketTimeoutException ->
            "سرور پاسخ نداد. لطفاً چند لحظه‌ی دیگر دوباره تلاش کنید."
        is EOFException,
        is ProtocolException,
        is SocketException,
        is SSLException,
        is IOException ->
            "اتصال اینترنت حین دریافت قطع شد. لطفاً دوباره تلاش یا از مرورگر دریافت کنید."
        else ->
            "دریافت به‌روزرسانی ناموفق بود. لطفاً دوباره تلاش یا از مرورگر دریافت کنید."
    }

    private fun parseContentRangeTotal(header: String?): Long {
        if (header.isNullOrBlank()) return -1L
        val slash = header.lastIndexOf('/')
        if (slash < 0 || slash == header.length - 1) return -1L
        val raw = header.substring(slash + 1).trim()
        if (raw == "*") return -1L
        return raw.toLongOrNull()?.takeIf { it > 0L } ?: -1L
    }

    private fun downloadAndInstallApk(
        apkUrl: String,
        expectedSha256: String?,
        result: MethodChannel.Result,
    ) {
        Thread {
            try {
                emitUpdateProgress("downloading", 0L, -1L, -1.0)
                val updatesDir = File(cacheDir, "updates").apply { mkdirs() }
                val outFile = File(updatesDir, "asbpub-update.apk")
                if (outFile.exists()) outFile.delete()

                val candidates = buildUpdateHostCandidates(apkUrl)
                if (candidates.isEmpty() || !isTrustedUpdateUrl(candidates.first())) {
                    emitUpdateProgress("error")
                    mainHandler.post {
                        result.error("UNTRUSTED_HOST", "نشانی به‌روزرسانی معتبر نیست.", null)
                    }
                    return@Thread
                }

                var candidateIdx = 0
                var currentUrl = candidates[candidateIdx]
                val maxAttempts = 10
                var attempt = 0
                var receivedBytes = 0L
                var totalBytes = -1L
                var lastEmitAt = 0L

                while (true) {
                    if (updateDownloadCancelled) {
                        outFile.delete()
                        emitUpdateProgress("cancelled")
                        mainHandler.post { result.success(false) }
                        return@Thread
                    }

                    // Keep resume offset synced to the bytes actually flushed on disk.
                    receivedBytes = if (outFile.exists()) outFile.length() else 0L

                    var conn: HttpURLConnection? = null
                    try {
                        var redirects = 0
                        var resolvedUrl = currentUrl
                        while (true) {
                            if (updateDownloadCancelled) {
                                outFile.delete()
                                emitUpdateProgress("cancelled")
                                mainHandler.post { result.success(false) }
                                return@Thread
                            }
                            conn = (resolvedUrl.openConnection() as HttpURLConnection).apply {
                                connectTimeout = 25_000
                                readTimeout = 45_000
                                instanceFollowRedirects = false
                                useCaches = false
                                setRequestProperty("User-Agent", "AsbApp-Native/1.0")
                                setRequestProperty("Accept-Encoding", "identity")
                                setRequestProperty("Connection", "keep-alive")
                                if (receivedBytes > 0L) {
                                    setRequestProperty("Range", "bytes=$receivedBytes-")
                                }
                            }
                            val code = conn.responseCode
                            if (code in 300..399 && redirects < 5) {
                                val loc = conn.getHeaderField("Location") ?: break
                                val nextUrl = URL(resolvedUrl, loc)
                                conn.disconnect()
                                if (!isTrustedUpdateUrl(nextUrl)) {
                                    outFile.delete()
                                    emitUpdateProgress("error")
                                    mainHandler.post {
                                        result.error(
                                            "UNTRUSTED_HOST",
                                            "نشانی تغییرمسیر به‌روزرسانی معتبر نیست.",
                                            null,
                                        )
                                    }
                                    return@Thread
                                }
                                resolvedUrl = nextUrl
                                redirects++
                            } else {
                                break
                            }
                        }
                        currentUrl = resolvedUrl
                        val activeConn = conn!!
                        val code = activeConn.responseCode

                        if (code == 416 && totalBytes > 0L && receivedBytes >= totalBytes) {
                            activeConn.disconnect()
                            break
                        }

                        if (code != 200 && code != 206) {
                            activeConn.disconnect()
                            if (attempt + 1 < maxAttempts) {
                                attempt++
                                if (candidates.size > 1 && attempt % 3 == 0) {
                                    candidateIdx = (candidateIdx + 1) % candidates.size
                                    currentUrl = candidates[candidateIdx]
                                }
                                Thread.sleep((800L * attempt).coerceAtMost(5000L))
                                continue
                            }
                            outFile.delete()
                            emitUpdateProgress("error")
                            mainHandler.post {
                                result.error(
                                    "HTTP_$code",
                                    "دریافت فایل به‌روزرسانی از سرور ناموفق بود. لطفاً دوباره تلاش یا از مرورگر دریافت کنید.",
                                    null,
                                )
                            }
                            return@Thread
                        }

                        val appendMode = (code == 206 && receivedBytes > 0L)
                        if (appendMode) {
                            if (totalBytes <= 0L) {
                                val parsed = parseContentRangeTotal(
                                    activeConn.getHeaderField("Content-Range"),
                                )
                                if (parsed > 0L) {
                                    totalBytes = parsed
                                } else {
                                    val rem = activeConn.contentLengthLong
                                    if (rem > 0L) totalBytes = receivedBytes + rem
                                }
                            }
                        } else {
                            receivedBytes = 0L
                            if (outFile.exists()) outFile.delete()
                            val rawLength = activeConn.contentLengthLong
                            if (rawLength > 0L) {
                                totalBytes = rawLength
                            }
                        }

                        emitUpdateProgress(
                            "downloading",
                            receivedBytes,
                            totalBytes,
                            if (totalBytes > 0L) {
                                (receivedBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                            } else {
                                -1.0
                            },
                        )

                        var cancelledDuringStream = false
                        activeConn.inputStream.use { input ->
                            FileOutputStream(outFile, appendMode).use { output ->
                                val buf = ByteArray(64 * 1024)
                                while (true) {
                                    if (updateDownloadCancelled) {
                                        cancelledDuringStream = true
                                        break
                                    }
                                    val read = input.read(buf)
                                    if (read <= 0) break
                                    output.write(buf, 0, read)
                                    receivedBytes += read
                                    val now = SystemClock.elapsedRealtime()
                                    if (now - lastEmitAt >= 90L) {
                                        lastEmitAt = now
                                        val frac = if (totalBytes > 0L) {
                                            (receivedBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                                        } else {
                                            -1.0
                                        }
                                        emitUpdateProgress("downloading", receivedBytes, totalBytes, frac)
                                    }
                                }
                                output.flush()
                            }
                        }
                        activeConn.disconnect()
                        conn = null

                        if (cancelledDuringStream || updateDownloadCancelled) {
                            outFile.delete()
                            emitUpdateProgress("cancelled")
                            mainHandler.post { result.success(false) }
                            return@Thread
                        }

                        if (totalBytes > 0L && receivedBytes < totalBytes) {
                            throw EOFException("Truncated download at $receivedBytes/$totalBytes")
                        }
                        break
                    } catch (ioe: IOException) {
                        try {
                            conn?.disconnect()
                        } catch (_: Throwable) {}
                        if (updateDownloadCancelled) {
                            outFile.delete()
                            emitUpdateProgress("cancelled")
                            mainHandler.post { result.success(false) }
                            return@Thread
                        }
                        if (attempt + 1 < maxAttempts) {
                            attempt++
                            if (candidates.size > 1 && attempt % 3 == 0) {
                                candidateIdx = (candidateIdx + 1) % candidates.size
                                currentUrl = candidates[candidateIdx]
                            }
                            Log.w(
                                "AsbUpdater",
                                "Download interrupted at $receivedBytes/$totalBytes; retry $attempt/$maxAttempts via ${currentUrl.host}",
                                ioe,
                            )
                            Thread.sleep((800L * attempt).coerceAtMost(5000L))
                            continue
                        }
                        throw ioe
                    }
                }

                emitUpdateProgress("verifying", receivedBytes, totalBytes, 1.0)

                val cleanExpectedSha = expectedSha256?.trim()?.lowercase()
                var shaVerified = false
                if (!cleanExpectedSha.isNullOrEmpty()) {
                    val digest = MessageDigest.getInstance("SHA-256")
                    FileInputStream(outFile).use { fis ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = fis.read(buf)
                            if (n <= 0) break
                            digest.update(buf, 0, n)
                        }
                    }
                    val actualSha = digest.digest().joinToString("") { "%02x".format(it) }
                    if (actualSha != cleanExpectedSha) {
                        outFile.delete()
                        emitUpdateProgress("error")
                        mainHandler.post {
                            result.error(
                                "CHECKSUM_MISMATCH",
                                "فایل دریافت‌شده ناقص است. لطفاً دوباره تلاش کنید یا از مرورگر دریافت کنید.",
                                null,
                            )
                        }
                        return@Thread
                    }
                    shaVerified = true
                }

                val certCheck = checkDownloadedApkCert(outFile)
                if (certCheck == ApkCertCheck.MISMATCH ||
                    (certCheck == ApkCertCheck.UNAVAILABLE && !shaVerified)
                ) {
                    outFile.delete()
                    emitUpdateProgress("error")
                    val errMsg = if (certCheck == ApkCertCheck.MISMATCH) {
                        "امضای نسخه‌ی فعلی با فایل تازه هم‌خوانی ندارد؛ نسخه‌ی جدید را از مرورگر دریافت و پس از حذف نسخه‌ی قبلی نصب کنید."
                    } else {
                        "امضای فایل به‌روزرسانی بررسی نشد. لطفاً نسخه‌ی جدید را از مرورگر دریافت کنید."
                    }
                    mainHandler.post {
                        result.error("INVALID_SIGNATURE", errMsg, null)
                    }
                    return@Thread
                }

                emitUpdateProgress("installing", receivedBytes, totalBytes, 1.0)

                mainHandler.post {
                    if (isFinishing || isDestroyed) {
                        emitUpdateProgress("error")
                        result.error("ACTIVITY_CLOSED", "دریافت به‌روزرسانی ناموفق بود. لطفاً دوباره تلاش کنید.", null)
                        return@post
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        val permIntent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName"),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(permIntent)
                        emitUpdateProgress("error")
                        result.error(
                            "INSTALL_PERMISSION_NEEDED",
                            "ابتدا اجازه‌ی نصب از این برنامه را در تنظیمات اندروید فعال کنید و دوباره تلاش کنید.",
                            null,
                        )
                        return@post
                    }

                    val apkUri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        outFile,
                    )
                    val installIntent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(apkUri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(installIntent)
                    emitUpdateProgress("done", receivedBytes, totalBytes, 1.0)
                    result.success(true)
                }
            } catch (t: Throwable) {
                Log.e("AsbUpdater", "APK update error", t)
                File(File(cacheDir, "updates"), "asbpub-update.apk").delete()
                emitUpdateProgress("error")
                mainHandler.post {
                    result.error("UPDATE_FAILED", friendlyUpdateError(t), null)
                }
            }
        }.start()
    }

    private fun savePngToGallery(
        bytes: ByteArray,
        rawName: String,
        result: MethodChannel.Result,
    ) {
        val base = rawName.trim()
            .replace(Regex("""[^A-Za-z0-9._-]"""), "-")
            .trim('-')
            .ifEmpty { "asbpub-card" }
        val filename = if (base.lowercase().endsWith(".png")) base else "$base.png"

        Thread {
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    val values = ContentValues().apply {
                        put(MediaStore.Images.Media.DISPLAY_NAME, filename)
                        put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                        put(
                            MediaStore.Images.Media.RELATIVE_PATH,
                            "${Environment.DIRECTORY_PICTURES}/AsbPub",
                        )
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                    val resolver = applicationContext.contentResolver
                    val uri = resolver.insert(
                        MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                        values,
                    ) ?: throw IllegalStateException("MediaStore insert returned null")
                    try {
                        resolver.openOutputStream(uri)?.use { out ->
                            out.write(bytes)
                            out.flush()
                        } ?: throw IllegalStateException("Unable to open output stream")
                        values.clear()
                        values.put(MediaStore.Images.Media.IS_PENDING, 0)
                        resolver.update(uri, values, null, null)
                    } catch (inner: Throwable) {
                        try {
                            resolver.delete(uri, null, null)
                        } catch (_: Throwable) {
                        }
                        throw inner
                    }
                } else {
                    @Suppress("DEPRECATION")
                    val picturesDir = Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_PICTURES,
                    )
                    val outDir = File(picturesDir, "AsbPub").apply { mkdirs() }
                    val outFile = File(outDir, filename)
                    FileOutputStream(outFile).use { out ->
                        out.write(bytes)
                        out.flush()
                    }
                    MediaScannerConnection.scanFile(
                        applicationContext,
                        arrayOf(outFile.absolutePath),
                        arrayOf("image/png"),
                        null,
                    )
                }
                mainHandler.post { result.success(true) }
            } catch (t: Throwable) {
                Log.e("AsbGallery", "Failed to save image to gallery", t)
                mainHandler.post {
                    result.error(
                        "SAVE_FAILED",
                        t.message ?: "خطا در ذخیره‌ی تصویر در گالری",
                        null,
                    )
                }
            }
        }.start()
    }

    override fun onDestroy() {
        videoQuoteBridge?.release()
        videoQuoteBridge = null
        stopSmsConsentListener()
        destroyTurnstileViews()
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        AsbFirebaseMessagingService.setUnreadCount(this, 0)
        applyOrientationPolicy()
        if (!isImmersiveMode) {
            ensureSystemBarsVisibleNow()
        }
    }

    private fun applyOrientationPolicy() {
        runOnUiThread {
            if (isFinishing || isDestroyed) return@runOnUiThread
            val isTablet = resources.configuration.smallestScreenWidthDp >= 600
            requestedOrientation = if (allowLandscape || isTablet) {
                ActivityInfo.SCREEN_ORIENTATION_FULL_USER
            } else {
                ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyImmersiveMode(isImmersiveMode)
        }
    }

    private fun ensureSystemBarsVisibleNow() {
        try {
            val bars = WindowCompat.getInsetsController(window, window.decorView)
            bars.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
            bars.show(WindowInsetsCompat.Type.systemBars())
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.insetsController?.show(
                    WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars()
                )
            }
        } catch (t: Throwable) {
            Log.e("AsbBars", "ensureSystemBarsVisibleNow failed", t)
        }
    }

    private fun destroyTurnstileViews() {
        (turnstileOverlay?.parent as? ViewGroup)?.removeView(turnstileOverlay)
        turnstileOverlay = null
        turnstileCardBg = null
        turnstileTitleView = null
        turnstileSubtitleView = null
        turnstileCancelView = null
        (turnstileWebView?.parent as? ViewGroup)?.removeView(turnstileWebView)
        turnstileWebView?.apply {
            stopLoading()
            removeJavascriptInterface("AsbTurnstile")
            destroy()
        }
        turnstileWebView = null
        turnstileLoaded = false
        turnstileScriptReady = false
        turnstilePendingInteractive = false
    }

    private fun setTurnstileOverlayVisible(visible: Boolean) {
        mainHandler.post {
            val overlay = turnstileOverlay ?: return@post
            if (visible) {
                overlay.visibility = View.VISIBLE
                overlay.translationY = 0f
                overlay.alpha = 1f
                overlay.isClickable = true
                overlay.isFocusable = true
                overlay.bringToFront()
            } else {
                // Keep within active viewport with near-zero alpha (not -10000px) so
                // vendor WebViews (Xiaomi/Samsung) do not throttle Cloudflare execution;
                // our custom FrameLayout drops all touch events whenever alpha < 0.5f.
                overlay.visibility = View.VISIBLE
                overlay.translationY = 0f
                overlay.alpha = 0.01f
                overlay.isClickable = false
                overlay.isFocusable = false
            }
        }
    }

    private fun updateTurnstileOverlayTheme(isDark: Boolean) {
        val density = resources.displayMetrics.density
        val bgInt = Color.parseColor(if (isDark) "#1E1E1E" else "#FBF8F0")
        val borderInt = Color.parseColor(if (isDark) "#333333" else "#DCD3BC")
        val textInt = Color.parseColor(if (isDark) "#EAEAEA" else "#1A1A1A")
        val mutedInt = Color.parseColor(if (isDark) "#A0A0A0" else "#555555")
        turnstileCardBg?.apply {
            setColor(bgInt)
            setStroke((1 * density).toInt().coerceAtLeast(1), borderInt)
        }
        turnstileTitleView?.setTextColor(textInt)
        turnstileSubtitleView?.setTextColor(mutedInt)
        turnstileCancelView?.setTextColor(mutedInt)
        turnstileWebView?.setBackgroundColor(bgInt)
        turnstileWebView?.evaluateJavascript(
            "window.asbSetTurnstileTheme && window.asbSetTurnstileTheme(${if (isDark) "true" else "false"});",
            null,
        )
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun prepareTurnstile(isDark: Boolean) {
        mainHandler.post {
            if (isFinishing || isDestroyed) return@post
            if (turnstileCachedToken.isNotBlank()) {
                turnstileChannel?.invokeMethod("onToken", mapOf("token" to turnstileCachedToken))
                return@post
            }

            if (turnstileWebView != null) {
                if (!turnstileScriptReady && turnstileLoaded) {
                    destroyTurnstileViews()
                } else {
                    updateTurnstileOverlayTheme(isDark)
                    if (turnstileInteractiveAllowed && turnstilePendingInteractive) {
                        turnstilePendingInteractive = false
                        setTurnstileOverlayVisible(true)
                        turnstileChannel?.invokeMethod("onBeforeInteractive", null)
                    } else if (turnstileLoaded && turnstileScriptReady) {
                        turnstileWebView?.evaluateJavascript(
                            "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(${if (turnstileInteractiveAllowed) "true" else "false"}); window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(false); window.asbEnsureTurnstile && window.asbEnsureTurnstile();",
                            null,
                        )
                    }
                    return@post
                }
            }

            val rootContent = findViewById<ViewGroup>(android.R.id.content) ?: return@post
            val density = resources.displayMetrics.density
            val bgInt = Color.parseColor(if (isDark) "#1E1E1E" else "#FBF8F0")
            val borderInt = Color.parseColor(if (isDark) "#333333" else "#DCD3BC")
            val textInt = Color.parseColor(if (isDark) "#EAEAEA" else "#1A1A1A")
            val mutedInt = Color.parseColor(if (isDark) "#A0A0A0" else "#555555")

            val wv = WebView(this)
            turnstileWebView = wv
            turnstileLoaded = false
            turnstileFallbackAttempted = false
            wv.setBackgroundColor(bgInt)

            val cm = CookieManager.getInstance()
            cm.setAcceptCookie(true)
            cm.setAcceptThirdPartyCookies(wv, true)

            wv.settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true
                @Suppress("DEPRECATION")
                databaseEnabled = true
                javaScriptCanOpenWindowsAutomatically = true
                cacheMode = WebSettings.LOAD_DEFAULT
                mixedContentMode = WebSettings.MIXED_CONTENT_COMPATIBILITY_MODE
                userAgentString = userAgentString
                    .replace("; wv", "")
                    .replace(Regex("Version/[\\d.]+\\s*"), "")
            }

            wv.webChromeClient = object : WebChromeClient() {
                override fun onConsoleMessage(msg: ConsoleMessage): Boolean {
                    Log.d("AsbTurnstile", "${msg.messageLevel()}: ${msg.message()}")
                    return true
                }
            }
            wv.webViewClient = object : WebViewClient() {
                override fun onReceivedError(
                    view: WebView,
                    request: WebResourceRequest,
                    error: WebResourceError,
                ) {
                    Log.w("AsbTurnstile", "HTTP/network error on ${request.url}: ${error.description}")
                    if (request.isForMainFrame) {
                        if (!turnstileFallbackAttempted && turnstileInlineHtml.isNotEmpty()) {
                            turnstileFallbackAttempted = true
                            turnstileLoaded = false
                            view.loadDataWithBaseURL(
                                "https://www.asbpub.org/",
                                turnstileInlineHtml,
                                "text/html",
                                "UTF-8",
                                "https://www.asbpub.org/",
                            )
                            return
                        }
                        turnstileLoaded = false
                        turnstileCachedToken = ""
                        setTurnstileOverlayVisible(false)
                        turnstileChannel?.invokeMethod(
                            "onError",
                            mapOf("code" to "SCRIPT_LOAD_FAILED"),
                        )
                    }
                }

                override fun onReceivedHttpError(
                    view: WebView,
                    request: WebResourceRequest,
                    errorResponse: WebResourceResponse,
                ) {
                    if (request.isForMainFrame &&
                        errorResponse.statusCode >= 400 &&
                        !turnstileFallbackAttempted &&
                        turnstileInlineHtml.isNotEmpty()
                    ) {
                        Log.w("AsbTurnstile", "Remote turnstile HTTP ${errorResponse.statusCode}, using inline fallback")
                        turnstileFallbackAttempted = true
                        turnstileLoaded = false
                        view.loadDataWithBaseURL(
                            "https://www.asbpub.org/",
                            turnstileInlineHtml,
                            "text/html",
                            "UTF-8",
                            "https://www.asbpub.org/",
                        )
                    }
                }

                override fun onReceivedSslError(
                    view: WebView,
                    handler: SslErrorHandler,
                    error: SslError,
                ) {
                    Log.e("AsbTurnstile", "SSL error ${error.primaryError} on ${error.url}")
                    handler.cancel()
                    turnstileLoaded = false
                    turnstileCachedToken = ""
                    setTurnstileOverlayVisible(false)
                    turnstileChannel?.invokeMethod(
                        "onError",
                        mapOf("code" to "SSL_ERROR"),
                    )
                }

                override fun onPageFinished(view: WebView, url: String?) {
                    turnstileLoaded = true
                }
            }

            class Bridge {
                @JavascriptInterface
                fun onScriptReady() {
                    mainHandler.post {
                        turnstileScriptReady = true
                    }
                }

                @JavascriptInterface
                fun onToken(token: String) {
                    mainHandler.post {
                        if (token.isNotBlank()) {
                            turnstileInteractiveAllowed = false
                            turnstilePendingInteractive = false
                            turnstileCachedToken = token
                            setTurnstileOverlayVisible(false)
                            try {
                                CookieManager.getInstance().flush()
                            } catch (_: Throwable) {}
                            turnstileChannel?.invokeMethod("onToken", mapOf("token" to token))
                        }
                    }
                }

                @JavascriptInterface
                fun onExpired() {
                    mainHandler.post {
                        turnstileCachedToken = ""
                        turnstileChannel?.invokeMethod("onExpired", null)
                    }
                }

                @JavascriptInterface
                fun onError(code: String) {
                    mainHandler.post {
                        Log.w("AsbTurnstile", "Turnstile callback error: $code")
                        turnstileCachedToken = ""
                        if (code == "SCRIPT_LOAD_FAILED") {
                            turnstileScriptReady = false
                            turnstileLoaded = false
                        }
                        setTurnstileOverlayVisible(false)
                        turnstileChannel?.invokeMethod("onError", mapOf("code" to code))
                    }
                }

                @JavascriptInterface
                fun onTimeout() {
                    mainHandler.post {
                        Log.w("AsbTurnstile", "Turnstile timeout callback")
                        turnstileCachedToken = ""
                        setTurnstileOverlayVisible(false)
                        turnstileChannel?.invokeMethod("onTimeout", null)
                    }
                }

                @JavascriptInterface
                fun onBeforeInteractive() {
                    mainHandler.post {
                        if (!turnstileInteractiveAllowed) {
                            turnstilePendingInteractive = true
                            Log.d("AsbTurnstile", "Queued background interactive challenge until auth modal opens")
                            return@post
                        }
                        turnstilePendingInteractive = false
                        Log.d("AsbTurnstile", "Turnstile requested interactive challenge")
                        setTurnstileOverlayVisible(true)
                        turnstileChannel?.invokeMethod("onBeforeInteractive", null)
                    }
                }

                @JavascriptInterface
                fun onAfterInteractive() {
                    mainHandler.post {
                        turnstilePendingInteractive = false
                        Log.d("AsbTurnstile", "Turnstile completed interactive challenge")
                        setTurnstileOverlayVisible(false)
                        turnstileChannel?.invokeMethod("onAfterInteractive", null)
                    }
                }
            }

            wv.addJavascriptInterface(Bridge(), "AsbTurnstile")

            val cardBg = GradientDrawable().apply {
                setColor(bgInt)
                cornerRadius = 16 * density
                setStroke((1 * density).toInt().coerceAtLeast(1), borderInt)
            }
            turnstileCardBg = cardBg

            val titleView = TextView(this).apply {
                text = "تأیید امنیتی"
                textSize = 15f
                setTextColor(textInt)
            }
            turnstileTitleView = titleView

            val cancelView = TextView(this).apply {
                text = "انصراف"
                textSize = 13.5f
                setTextColor(mutedInt)
                setPadding(
                    (8 * density).toInt(),
                    (4 * density).toInt(),
                    (8 * density).toInt(),
                    (4 * density).toInt(),
                )
                setOnClickListener {
                    turnstileInteractiveAllowed = false
                    setTurnstileOverlayVisible(false)
                    turnstileWebView?.evaluateJavascript(
                        "window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(true);",
                        null,
                    )
                    turnstileChannel?.invokeMethod("onInteractiveCancelled", null)
                }
            }
            turnstileCancelView = cancelView

            val subtitleView = TextView(this).apply {
                text = ""
                visibility = View.GONE
                textSize = 12.5f
                setTextColor(mutedInt)
                setPadding(
                    (16 * density).toInt(),
                    0,
                    (16 * density).toInt(),
                    (4 * density).toInt(),
                )
                layoutDirection = View.LAYOUT_DIRECTION_RTL
                gravity = Gravity.START
            }
            turnstileSubtitleView = subtitleView

            val headerRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                layoutDirection = View.LAYOUT_DIRECTION_RTL
                setPadding(
                    (16 * density).toInt(),
                    (12 * density).toInt(),
                    (16 * density).toInt(),
                    (4 * density).toInt(),
                )
                addView(titleView, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
                addView(cancelView)
            }

            val maxCardW = (resources.displayMetrics.widthPixels - (40 * density).toInt())
                .coerceAtLeast((260 * density).toInt())
            val wvWidthPx = (320 * density).toInt().coerceAtMost(maxCardW)
            val wvHeightPx = (112 * density).toInt()
            val wvWrap = FrameLayout(this).apply {
                setPadding(
                    (10 * density).toInt(),
                    (4 * density).toInt(),
                    (10 * density).toInt(),
                    (14 * density).toInt(),
                )
                addView(wv, FrameLayout.LayoutParams(wvWidthPx, wvHeightPx, Gravity.CENTER))
            }

            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                background = cardBg
                elevation = 12 * density
                addView(headerRow)
                addView(subtitleView)
                addView(wvWrap)
            }

            // Keep WebView active inside the compositor with near-zero alpha when hidden
            // so Chromium never throttles background execution, while dropping all touches.
            val overlay = object : FrameLayout(this) {
                override fun onInterceptTouchEvent(ev: MotionEvent?): Boolean {
                    return alpha < 0.5f || super.onInterceptTouchEvent(ev)
                }

                override fun dispatchTouchEvent(ev: MotionEvent?): Boolean {
                    if (alpha < 0.5f) return false
                    return super.dispatchTouchEvent(ev)
                }
            }.apply {
                setBackgroundColor(Color.parseColor("#88000000"))
                visibility = View.VISIBLE
                alpha = 0.01f
                translationY = 0f
                isClickable = false
                isFocusable = false
                setOnClickListener {
                    turnstileInteractiveAllowed = false
                    setTurnstileOverlayVisible(false)
                    turnstileWebView?.evaluateJavascript(
                        "window.asbSetInteractiveAllowed && window.asbSetInteractiveAllowed(false); window.asbSetTurnstilePaused && window.asbSetTurnstilePaused(true);",
                        null,
                    )
                    turnstileChannel?.invokeMethod("onInteractiveCancelled", null)
                }
                val cardLp = FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT,
                    Gravity.CENTER,
                )
                addView(card, cardLp)
            }
            turnstileOverlay = overlay
            rootContent.addView(
                overlay,
                FrameLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT,
                ),
            )

            turnstileAttemptSeq += 1
            val attemptSeq = turnstileAttemptSeq
            val bgCss = if (isDark) "#1E1E1E" else "#FBF8F0"
            val tsTheme = if (isDark) "dark" else "light"
            val initInteractive = if (turnstileInteractiveAllowed) "true" else "false"
            val html = """
<!DOCTYPE html>
<html dir="rtl" lang="fa">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  html,body{margin:0;padding:0;background:$bgCss;display:flex;align-items:center;justify-content:center;min-height:100vh;overflow:hidden;}
</style>
</head>
<body>
<div id="ts"></div>
<script>
(function(){
  var wid = null;
  var paused = false;
  var interactiveAllowed = $initInteractive;
  var currentAppearance = 'interaction-only';
  var darkTheme = ${if (isDark) "true" else "false"};
  var scriptRetries = 0;
  var maxScriptRetries = 2;
  var widgetErrorCount = 0;
  var maxWidgetErrors = 3;
  var retryResetTimer = null;
  var visibleFallbackTimer = null;
  function clearVisibleFallbackTimer() {
    if (visibleFallbackTimer !== null) { clearTimeout(visibleFallbackTimer); visibleFallbackTimer = null; }
  }
  function scheduleVisibleFallback() {
    clearVisibleFallbackTimer();
    if (paused || currentAppearance === 'always') return;
    visibleFallbackTimer = setTimeout(function() {
      visibleFallbackTimer = null;
      if (paused || !interactiveAllowed || typeof turnstile === 'undefined') return;
      try { if (wid !== null && turnstile.getResponse(wid)) return; } catch(e) {}
      window.asbForceVisibleTurnstile();
    }, 8000);
  }
  function scheduleRetryReset() {
    if (paused || retryResetTimer !== null || widgetErrorCount >= maxWidgetErrors) return;
    retryResetTimer = setTimeout(function() {
      retryResetTimer = null;
      if (paused || wid === null || typeof turnstile === 'undefined') return;
      try { turnstile.reset(wid); } catch(e) {}
    }, 1500);
  }
  function destroyWidget() {
    if (wid !== null && typeof turnstile !== 'undefined') {
      try { turnstile.remove(wid); } catch(e) {}
    }
    wid = null;
    var host = document.getElementById('ts');
    if (host) host.innerHTML = '';
  }
  function renderWidget(appearanceMode) {
    if (typeof turnstile === 'undefined') return;
    var nextMode = appearanceMode || 'interaction-only';
    if (wid !== null && currentAppearance === nextMode) return;
    if (wid !== null) destroyWidget();
    currentAppearance = nextMode;
    try { AsbTurnstile.onScriptReady(); } catch(e) {}
    try {
      wid = turnstile.render('#ts', {
        sitekey: '0x4AAAAAAD458RlLbsbXZwcg',
        theme: darkTheme ? 'dark' : 'light',
        language: 'fa',
        appearance: currentAppearance,
        callback: function(token) {
          widgetErrorCount = 0;
          clearVisibleFallbackTimer();
          if (retryResetTimer !== null) { clearTimeout(retryResetTimer); retryResetTimer = null; }
          AsbTurnstile.onToken(token || '');
        },
        'expired-callback': function() {
          AsbTurnstile.onExpired();
          scheduleRetryReset();
        },
        'error-callback': function(err) {
          widgetErrorCount += 1;
          AsbTurnstile.onError(String(err || 'error'));
          if (interactiveAllowed && currentAppearance !== 'always') {
            window.asbForceVisibleTurnstile();
          } else {
            scheduleRetryReset();
          }
        },
        'timeout-callback': function() {
          widgetErrorCount += 1;
          AsbTurnstile.onTimeout();
          if (interactiveAllowed && currentAppearance !== 'always') {
            window.asbForceVisibleTurnstile();
          } else {
            scheduleRetryReset();
          }
        },
        'before-interactive-callback': function() {
          clearVisibleFallbackTimer();
          AsbTurnstile.onBeforeInteractive();
        },
        'after-interactive-callback': function() { AsbTurnstile.onAfterInteractive(); }
      });
      if (currentAppearance === 'always') {
        AsbTurnstile.onBeforeInteractive();
      } else {
        scheduleVisibleFallback();
      }
    } catch (e) {
      AsbTurnstile.onError(String(e));
    }
  }
  function loadScript(cacheBust) {
    var existing = document.getElementById('cf-turnstile-js');
    if (existing && existing.parentNode) existing.parentNode.removeChild(existing);
    var s = document.createElement('script');
    s.id = 'cf-turnstile-js';
    s.async = true;
    s.defer = true;
    s.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit'
      + (cacheBust ? '&_r=' + encodeURIComponent(cacheBust) : '');
    s.onload = function() {
      scriptRetries = 0;
      renderWidget('interaction-only');
    };
    s.onerror = function() {
      if (s.parentNode) s.parentNode.removeChild(s);
      if (scriptRetries < maxScriptRetries) {
        scriptRetries += 1;
        setTimeout(function() {
          loadScript('${attemptSeq}_' + scriptRetries + '_' + Date.now());
        }, scriptRetries * 2000);
      } else {
        AsbTurnstile.onError('SCRIPT_LOAD_FAILED');
      }
    };
    (document.head || document.body || document.documentElement).appendChild(s);
  }
  window.asbSetTurnstilePaused = function(p) {
    paused = !!p;
    if (paused) clearVisibleFallbackTimer();
  };
  window.asbSetInteractiveAllowed = function(allowed) {
    interactiveAllowed = !!allowed;
    if (interactiveAllowed && typeof turnstile !== 'undefined' && wid !== null) {
      try {
        if (!turnstile.getResponse(wid) && currentAppearance !== 'always') {
          scheduleVisibleFallback();
        }
      } catch(e) {}
    }
  };
  window.asbSetTurnstileTheme = function(dark) {
    darkTheme = !!dark;
    document.documentElement.style.background = darkTheme ? '#1E1E1E' : '#FBF8F0';
    if (document.body) document.body.style.background = darkTheme ? '#1E1E1E' : '#FBF8F0';
    if (typeof turnstile !== 'undefined') {
      destroyWidget();
      renderWidget(currentAppearance);
    }
  };
  window.asbForceVisibleTurnstile = function() {
    if (paused || typeof turnstile === 'undefined') return;
    renderWidget('always');
  };
  window.asbResetTurnstile = function() {
    paused = false;
    widgetErrorCount = 0;
    clearVisibleFallbackTimer();
    if (retryResetTimer !== null) { clearTimeout(retryResetTimer); retryResetTimer = null; }
    if (typeof turnstile === 'undefined') {
      scriptRetries = 0;
      loadScript('${attemptSeq}_manual_' + Date.now());
      return;
    }
    try { AsbTurnstile.onScriptReady(); } catch(e) {}
    destroyWidget();
    renderWidget('interaction-only');
  };
  window.asbEnsureTurnstile = function() {
    paused = false;
    if (typeof turnstile === 'undefined') {
      if (!document.getElementById('cf-turnstile-js')) {
        scriptRetries = 0;
        loadScript('${attemptSeq}_ensure_' + Date.now());
      }
      return;
    }
    try { AsbTurnstile.onScriptReady(); } catch(e) {}
    if (wid === null) { renderWidget('interaction-only'); return; }
    try {
      if (!turnstile.getResponse(wid)) {
        if (interactiveAllowed && currentAppearance !== 'always') {
          scheduleVisibleFallback();
        } else {
          turnstile.reset(wid);
        }
      }
    } catch(e) {
      renderWidget('interaction-only');
    }
  };
  loadScript(${if (attemptSeq > 1) "'$attemptSeq'" else "''"});
})();
</script>
</body>
</html>
            """.trimIndent()
            turnstileInlineHtml = html
            val remoteUrl = "https://www.asbpub.org/app-turnstile?theme=$tsTheme&interactive=${if (turnstileInteractiveAllowed) 1 else 0}&v=$attemptSeq"
            wv.loadUrl(remoteUrl)
        }
    }

    private fun resetTurnstile(isDark: Boolean, hardReload: Boolean = false) {
        mainHandler.post {
            turnstileCachedToken = ""
            turnstilePendingInteractive = false
            setTurnstileOverlayVisible(false)
            if (isFinishing || isDestroyed) return@post
            if (!hardReload && turnstileLoaded && turnstileScriptReady && turnstileWebView != null) {
                updateTurnstileOverlayTheme(isDark)
                turnstileWebView?.evaluateJavascript(
                    "window.asbResetTurnstile && window.asbResetTurnstile();",
                    null,
                )
            } else {
                destroyTurnstileViews()
                prepareTurnstile(isDark)
            }
        }
    }

    private fun openExternalBrowser(rawUrl: String): Boolean {
        val parsed = runCatching { Uri.parse(rawUrl) }.getOrNull() ?: return false
        val scheme = parsed.scheme?.lowercase() ?: ""
        if (scheme != "https" && scheme != "http") return false
        return try {
            val probe = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"))
                .addCategory(Intent.CATEGORY_BROWSABLE)
            val preferred = listOf(
                "com.android.chrome",
                "com.sec.android.app.sbrowser",
                "org.mozilla.firefox",
                "com.microsoft.emmx",
                "com.brave.browser",
                "com.opera.browser",
                "com.mi.globalbrowser",
            )
            var targetPkg: String? = null
            val defInfo = packageManager.resolveActivity(probe, PackageManager.MATCH_DEFAULT_ONLY)
            val defPkg = defInfo?.activityInfo?.packageName
            if (!defPkg.isNullOrBlank() && defPkg != packageName && defPkg != "android") {
                targetPkg = defPkg
            }
            if (targetPkg == null) {
                val candidates = packageManager.queryIntentActivities(probe, PackageManager.MATCH_ALL)
                    .mapNotNull { it.activityInfo?.packageName }
                    .filter { it.isNotBlank() && it != packageName && it != "android" }
                targetPkg = preferred.firstOrNull { it in candidates } ?: candidates.firstOrNull()
            }
            val viewIntent = Intent(Intent.ACTION_VIEW, parsed)
                .addCategory(Intent.CATEGORY_BROWSABLE)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (targetPkg != null) {
                viewIntent.setPackage(targetPkg)
            }
            startActivity(viewIntent)
            true
        } catch (_: Throwable) {
            false
        }
    }
}

private val TRUSTED_LANDING_HOSTS = setOf(
    "www.asbpub.org",
    "asbpub.org",
    "www.asbpub.ir",
    "asbpub.ir",
)

private fun isTrustedLandingUri(uri: Uri?): Boolean {
    if (uri == null) return false
    val scheme = uri.scheme?.lowercase() ?: return false
    val host = uri.host?.lowercase() ?: return false
    return scheme == "https" && host in TRUSTED_LANDING_HOSTS
}

private class AsbLandingWebViewFactory(
    private val fallbackContext: Context,
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context?, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?>
        return AsbLandingPlatformView(context ?: fallbackContext, messenger, viewId, params)
    }
}

@SuppressLint("SetJavaScriptEnabled")
private class AsbLandingPlatformView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    params: Map<String, Any?>?,
) : PlatformView {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "ir.asbpub.app/landing_webview_$viewId")
    private val webView = WebView(context)
    private var lastLoadedUrl: String? = null

    init {
        val isDark = params?.get("dark") as? Boolean ?: false
        val initialUrl = (params?.get("url") as? String)?.trim() ?: ""

        webView.setBackgroundColor(
            if (isDark) Color.parseColor("#121212") else Color.parseColor("#F3EFE3"),
        )
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            useWideViewPort = true
            loadWithOverviewMode = true
            allowFileAccess = false
            allowContentAccess = false
        }
        CookieManager.getInstance().setAcceptCookie(true)
        webView.addJavascriptInterface(BridgeInterface(), "AsbAppBridgeNative")
        webView.webChromeClient = WebChromeClient()
        webView.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?,
            ): Boolean {
                val uri = request?.url ?: return true
                if (isTrustedLandingUri(uri)) {
                    return false
                }
                val scheme = uri.scheme?.lowercase() ?: ""
                if (scheme == "https" || scheme == "http") {
                    val payload = JSONObject()
                        .put("action", "open_url")
                        .put("url", uri.toString())
                        .toString()
                    mainHandler.post {
                        channel.invokeMethod("onAction", payload)
                    }
                }
                return true
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                mainHandler.post {
                    channel.invokeMethod("onLoaded", url)
                }
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?,
            ) {
                super.onReceivedError(view, request, error)
                if (request?.isForMainFrame == true) {
                    mainHandler.post {
                        channel.invokeMethod("onLoadError", error?.description?.toString() ?: "error")
                    }
                }
            }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "loadUrl" -> {
                    val nextUrl = (call.argument<String>("url") ?: "").trim()
                    val parsed = Uri.parse(nextUrl)
                    if (isTrustedLandingUri(parsed)) {
                        lastLoadedUrl = nextUrl
                        webView.loadUrl(nextUrl)
                        result.success(true)
                    } else {
                        result.error("UNTRUSTED_URL", "Untrusted landing URL", null)
                    }
                }
                "setTheme" -> {
                    val dark = call.argument<Boolean>("dark") ?: false
                    webView.setBackgroundColor(
                        if (dark) Color.parseColor("#121212") else Color.parseColor("#F3EFE3"),
                    )
                    webView.evaluateJavascript(
                        "window.asbSetEmbedTheme && window.asbSetEmbedTheme(${if (dark) "true" else "false"});",
                        null,
                    )
                    result.success(true)
                }
                "reload" -> {
                    val url = lastLoadedUrl
                    if (!url.isNullOrEmpty()) {
                        webView.loadUrl(url)
                    } else {
                        webView.reload()
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        val initialUri = if (initialUrl.isNotEmpty()) Uri.parse(initialUrl) else null
        if (isTrustedLandingUri(initialUri)) {
            lastLoadedUrl = initialUrl
            webView.loadUrl(initialUrl)
        } else {
            mainHandler.post {
                channel.invokeMethod("onLoadError", "Untrusted landing URL")
            }
        }
    }

    override fun getView(): View = webView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        webView.removeJavascriptInterface("AsbAppBridgeNative")
        webView.stopLoading()
        webView.destroy()
    }

    private inner class BridgeInterface {
        @JavascriptInterface
        fun postMessage(raw: String?) {
            val trimmed = raw?.trim().orEmpty()
            if (trimmed.isEmpty()) return
            mainHandler.post {
                channel.invokeMethod("onAction", trimmed)
            }
        }
    }
}
