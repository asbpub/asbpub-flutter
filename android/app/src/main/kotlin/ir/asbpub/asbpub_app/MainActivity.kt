package ir.asbpub.asbpub_app

import android.annotation.SuppressLint
import android.app.Dialog
import android.app.UiModeManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.net.http.SslError
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.Window
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import androidx.core.content.FileProvider
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import android.webkit.ConsoleMessage
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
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
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/updater"
        ).setMethodCallHandler { call, result ->
            if (call.method == "installUpdate") {
                val url = call.argument<String>("url") ?: ""
                if (url.isBlank()) {
                    result.error("INVALID_URL", "Missing APK url", null)
                } else {
                    downloadAndInstallApk(url, result)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.asbpub.app/turnstile"
        ).setMethodCallHandler { call, result ->
            if (call.method == "getToken") {
                val isDark = call.argument<Boolean>("dark") ?: false
                launchTurnstileCheck(isDark, result)
            } else {
                result.notImplemented()
            }
        }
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
        runOnUiThread {
            try {
                Log.d("AsbBars", "applyImmersiveMode on=$on")
                val bars = WindowCompat.getInsetsController(window, window.decorView)
                if (on) {
                    bars.systemBarsBehavior =
                        WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                    bars.hide(WindowInsetsCompat.Type.systemBars())
                } else {
                    bars.systemBarsBehavior =
                        WindowInsetsControllerCompat.BEHAVIOR_DEFAULT
                    bars.show(WindowInsetsCompat.Type.systemBars())
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        window.insetsController?.show(
                            WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars()
                        )
                    }
                }
            } catch (t: Throwable) {
                Log.e("AsbBars", "applyImmersiveMode($on) failed", t)
            }
        }
    }

    private fun downloadAndInstallApk(apkUrl: String, result: MethodChannel.Result) {
        Thread {
            try {
                val updatesDir = File(cacheDir, "updates").apply { mkdirs() }
                val outFile = File(updatesDir, "asbpub-update.apk")
                if (outFile.exists()) outFile.delete()

                var currentUrl = URL(apkUrl)
                var conn: HttpURLConnection
                var redirects = 0
                while (true) {
                    conn = (currentUrl.openConnection() as HttpURLConnection).apply {
                        connectTimeout = 20_000
                        readTimeout = 60_000
                        instanceFollowRedirects = false
                        setRequestProperty("User-Agent", "AsbApp-Native/0.7")
                    }
                    val code = conn.responseCode
                    if (code in 300..399 && redirects < 5) {
                        val loc = conn.getHeaderField("Location") ?: break
                        currentUrl = URL(currentUrl, loc)
                        conn.disconnect()
                        redirects++
                    } else {
                        break
                    }
                }

                if (conn.responseCode !in 200..299) {
                    val code = conn.responseCode
                    conn.disconnect()
                    mainHandler.post {
                        result.error("HTTP_$code", "خطا در دریافت فایل به‌روزرسانی ($code)", null)
                    }
                    return@Thread
                }

                conn.inputStream.use { input ->
                    FileOutputStream(outFile).use { output ->
                        val buf = ByteArray(16 * 1024)
                        while (true) {
                            val read = input.read(buf)
                            if (read <= 0) break
                            output.write(buf, 0, read)
                        }
                        output.flush()
                    }
                }
                conn.disconnect()

                mainHandler.post {
                    if (isFinishing || isDestroyed) {
                        result.error("ACTIVITY_CLOSED", "Activity unavailable", null)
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
                    result.success(true)
                }
            } catch (t: Throwable) {
                Log.e("AsbUpdater", "APK update error", t)
                mainHandler.post {
                    result.error("UPDATE_FAILED", t.message ?: "خطا در دریافت به‌روزرسانی", null)
                }
            }
        }.start()
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun launchTurnstileCheck(isDark: Boolean, result: MethodChannel.Result) {
        var settled = false
        var webView: WebView? = null
        var turnstileDialog: Dialog? = null
        var timeoutRunnable: Runnable? = null

        fun cleanup() {
            timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
            timeoutRunnable = null
            turnstileDialog?.dismiss()
            turnstileDialog = null
            (webView?.parent as? ViewGroup)?.removeView(webView)
            webView?.apply {
                stopLoading()
                removeJavascriptInterface("AsbTurnstile")
                destroy()
            }
            webView = null
            try {
                CookieManager.getInstance().flush()
            } catch (_: Throwable) {}
        }

        fun finishSuccess(token: String) {
            mainHandler.post {
                if (settled) return@post
                settled = true
                cleanup()
                result.success(token)
            }
        }

        fun finishError(code: String, message: String) {
            mainHandler.post {
                if (settled) return@post
                settled = true
                cleanup()
                result.error(code, message, null)
            }
        }

        val density = resources.displayMetrics.density
        val bgInt = Color.parseColor(if (isDark) "#1E1E1E" else "#FBF8F0")
        val borderInt = Color.parseColor(if (isDark) "#333333" else "#DCD3BC")
        val textInt = Color.parseColor(if (isDark) "#EAEAEA" else "#1A1A1A")
        val mutedInt = Color.parseColor(if (isDark) "#A0A0A0" else "#555555")

        val wv = WebView(this)
        webView = wv
        wv.setBackgroundColor(bgInt)

        val cm = CookieManager.getInstance()
        cm.setAcceptCookie(true)
        cm.setAcceptThirdPartyCookies(wv, true)

        wv.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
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
                    finishError("SCRIPT_LOAD_FAILED", "بررسی امنیتی بارگذاری نشد.")
                }
            }

            override fun onReceivedSslError(
                view: WebView,
                handler: SslErrorHandler,
                error: SslError,
            ) {
                Log.e("AsbTurnstile", "SSL error ${error.primaryError} on ${error.url}")
                handler.cancel()
                finishError("TURNSTILE_ERROR", "خطای امنیتی ارتباط")
            }
        }

        class Bridge {
            @JavascriptInterface
            fun onToken(token: String) {
                if (token.isNotBlank()) finishSuccess(token)
            }

            @JavascriptInterface
            fun onInteractive() {
                Log.d("AsbTurnstile", "Turnstile requested interactive challenge")
            }

            @JavascriptInterface
            fun onError(code: String) {
                Log.w("AsbTurnstile", "Turnstile callback error: $code")
                finishError(if (code == "SCRIPT_LOAD_FAILED") "SCRIPT_LOAD_FAILED" else "TURNSTILE_ERROR", code)
            }
        }

        wv.addJavascriptInterface(Bridge(), "AsbTurnstile")

        val cardBg = GradientDrawable().apply {
            setColor(bgInt)
            cornerRadius = 16 * density
            setStroke((1 * density).toInt().coerceAtLeast(1), borderInt)
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding((16 * density).toInt(), (12 * density).toInt(), (16 * density).toInt(), (8 * density).toInt())

            addView(
                TextView(this@MainActivity).apply {
                    text = "بررسی امنیتی"
                    textSize = 15f
                    setTextColor(textInt)
                },
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f),
            )
            addView(
                TextView(this@MainActivity).apply {
                    text = "انصراف"
                    textSize = 13.5f
                    setTextColor(mutedInt)
                    setPadding((8 * density).toInt(), (4 * density).toInt(), (8 * density).toInt(), (4 * density).toInt())
                    setOnClickListener {
                        finishError("CANCELLED", "تأیید امنیتی لغو شد.")
                    }
                },
            )
        }

        val wvWidthPx = (320 * density).toInt()
        val wvHeightPx = (100 * density).toInt()
        val wvWrap = FrameLayout(this).apply {
            setPadding((10 * density).toInt(), (4 * density).toInt(), (10 * density).toInt(), (14 * density).toInt())
            addView(wv, FrameLayout.LayoutParams(wvWidthPx, wvHeightPx, Gravity.CENTER))
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = cardBg
            addView(headerRow)
            addView(wvWrap)
        }

        val dlg = Dialog(this).apply {
            requestWindowFeature(Window.FEATURE_NO_TITLE)
            window?.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setContentView(card)
            setCanceledOnTouchOutside(true)
            setOnCancelListener {
                finishError("CANCELLED", "تأیید امنیتی لغو شد.")
            }
        }
        turnstileDialog = dlg
        if (!isFinishing) {
            dlg.show()
        }

        val bgCss = if (isDark) "#1E1E1E" else "#FBF8F0"
        val tsTheme = if (isDark) "dark" else "light"
        val html = """
<!DOCTYPE html>
<html dir="rtl" lang="fa">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  html,body{margin:0;padding:0;background:$bgCss;display:flex;align-items:center;justify-content:center;min-height:100vh;overflow:hidden;}
</style>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" async defer onerror="AsbTurnstile.onError('SCRIPT_LOAD_FAILED')"></script>
</head>
<body>
<div id="ts"></div>
<script>
(function waitAndRender(){
  if (typeof turnstile === 'undefined') { setTimeout(waitAndRender, 100); return; }
  try {
    turnstile.render('#ts', {
      sitekey: '0x4AAAAAAD458RlLbsbXZwcg',
      theme: '$tsTheme',
      language: 'fa',
      size: 'normal',
      callback: function(token) { AsbTurnstile.onToken(token || ''); },
      'error-callback': function(err) { AsbTurnstile.onError(String(err || 'error')); },
      'expired-callback': function() { try { turnstile.reset(); } catch(e){} },
      'timeout-callback': function() { AsbTurnstile.onError('TIMEOUT'); },
      'before-interactive-callback': function() { AsbTurnstile.onInteractive(); }
    });
  } catch (e) {
    AsbTurnstile.onError(String(e));
  }
})();
</script>
</body>
</html>
        """.trimIndent()

        wv.loadDataWithBaseURL("https://www.asbpub.ir/", html, "text/html", "UTF-8", null)

        val runnable = Runnable {
            finishError("TIMEOUT", "تأیید امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی کنید.")
        }
        timeoutRunnable = runnable
        mainHandler.postDelayed(runnable, 35_000L)
    }
}
