package ir.asbpub.asbpub_app

import android.annotation.SuppressLint
import android.app.Dialog
import android.app.UiModeManager
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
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
                else -> result.notImplemented()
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

    @SuppressLint("SetJavaScriptEnabled")
    private fun launchTurnstileCheck(isDark: Boolean, result: MethodChannel.Result) {
        var settled = false
        var webView: WebView? = null
        var hiddenHost: FrameLayout? = null
        var interactiveDialog: Dialog? = null
        var timeoutRunnable: Runnable? = null

        fun cleanup() {
            timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
            timeoutRunnable = null
            interactiveDialog?.dismiss()
            interactiveDialog = null
            (webView?.parent as? ViewGroup)?.removeView(webView)
            webView?.apply {
                stopLoading()
                removeJavascriptInterface("AsbTurnstile")
                destroy()
            }
            webView = null
            (hiddenHost?.parent as? ViewGroup)?.removeView(hiddenHost)
            hiddenHost = null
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

        val wv = WebView(this)
        webView = wv
        wv.setBackgroundColor(if (isDark) Color.parseColor("#1E1E1E") else Color.parseColor("#FBF8F0"))
        wv.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            cacheMode = WebSettings.LOAD_DEFAULT
        }
        wv.webChromeClient = WebChromeClient()
        wv.webViewClient = WebViewClient()

        class Bridge {
            @JavascriptInterface
            fun onToken(token: String) {
                if (token.isNotBlank()) finishSuccess(token)
            }

            @JavascriptInterface
            fun onInteractive() {
                mainHandler.post {
                    if (settled || isFinishing) return@post
                    val view = webView ?: return@post
                    (view.parent as? ViewGroup)?.removeView(view)
                    val density = resources.displayMetrics.density
                    val widthPx = (330 * density).toInt()
                    val heightPx = (140 * density).toInt()
                    val box = FrameLayout(this@MainActivity).apply {
                        setPadding((14 * density).toInt(), (18 * density).toInt(), (14 * density).toInt(), (18 * density).toInt())
                        setBackgroundColor(if (isDark) Color.parseColor("#1E1E1E") else Color.parseColor("#FBF8F0"))
                        addView(view, FrameLayout.LayoutParams(widthPx, heightPx, Gravity.CENTER))
                    }
                    val dlg = Dialog(this@MainActivity).apply {
                        setContentView(box)
                        setCanceledOnTouchOutside(true)
                        setOnCancelListener {
                            finishError("CANCELLED", "تأیید امنیتی لغو شد.")
                        }
                    }
                    interactiveDialog = dlg
                    dlg.show()
                }
            }

            @JavascriptInterface
            fun onError(code: String) {
                finishError("TURNSTILE_ERROR", code)
            }
        }

        wv.addJavascriptInterface(Bridge(), "AsbTurnstile")

        val root = window.decorView.findViewById<ViewGroup>(android.R.id.content)
        val host = FrameLayout(this).apply {
            alpha = 0.01f
            layoutParams = FrameLayout.LayoutParams(340, 120, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL)
            addView(wv, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        }
        hiddenHost = host
        root.addView(host)

        val bgCss = if (isDark) "#1E1E1E" else "#FBF8F0"
        val tsTheme = if (isDark) "dark" else "light"
        val html = """
<!DOCTYPE html>
<html dir="rtl" lang="fa">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
  html,body{margin:0;padding:0;background:$bgCss;display:flex;align-items:center;justify-content:center;min-height:100vh;}
</style>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" async defer></script>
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
      callback: function(token) { AsbTurnstile.onToken(token || ''); },
      'error-callback': function(err) { AsbTurnstile.onError(String(err || 'error')); },
      'expired-callback': function() { try { turnstile.reset(); } catch(e){} },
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
        mainHandler.postDelayed(runnable, 45_000L)
    }
}
