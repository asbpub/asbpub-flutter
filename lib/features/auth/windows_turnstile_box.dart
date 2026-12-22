import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_windows/webview_windows.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/asb_tokens.dart';
import 'turnstile_service.dart';

/// Inline Microsoft Edge WebView2 Turnstile box for Windows desktop.
///
/// Runs silently inside the auth modal (`height: 1, opacity: 0`). Only when
/// Cloudflare requests an interactive check (or the user clicks submit before
/// a token arrives) does it smoothly expand into a clean branded card right
/// inside the modal — zero external browser tab, zero `127.0.0.1` URL.
///
/// If WebView2 Runtime is missing on an older Windows machine, it gracefully
/// notifies [TurnstileController.markEmbeddedFallbackLoopback] so auth falls
/// back to the 90s loopback handshake.
class AsbWindowsTurnstileBox extends ConsumerStatefulWidget {
  const AsbWindowsTurnstileBox({super.key});

  @override
  ConsumerState<AsbWindowsTurnstileBox> createState() =>
      _AsbWindowsTurnstileBoxState();
}

class _AsbWindowsTurnstileBoxState
    extends ConsumerState<AsbWindowsTurnstileBox> {
  WebviewController? _controller;
  StreamSubscription<dynamic>? _messageSub;
  TurnstileController? _turnstileCtrl;
  bool _ready = false;
  bool _failed = false;
  bool _visible = false;
  bool _lastIsDark = false;
  bool _booted = false;

  bool get _isWindowsDesktop =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  bool get _isTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isWindowsDesktop || _isTestBinding) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!_booted) {
      _booted = true;
      _lastIsDark = isDark;
      unawaited(_initWebView(isDark: isDark));
    } else if (_ready && isDark != _lastIsDark) {
      _lastIsDark = isDark;
      unawaited(
        _controller?.executeScript(
          'window.asbSetTurnstileTheme && window.asbSetTurnstileTheme(${isDark ? 'true' : 'false'});',
        ),
      );
    }
  }

  Future<void> _initWebView({required bool isDark}) async {
    final ctrl = ref.read(turnstileControllerProvider.notifier);
    _turnstileCtrl = ctrl;
    try {
      final version = await WebviewController.getWebViewVersion();
      if (!mounted) return;
      if (version == null || version.isEmpty) {
        debugPrint('[AsbTurnstile] WebView2 runtime not found; using loopback');
        ctrl.markEmbeddedFallbackLoopback();
        setState(() => _failed = true);
        return;
      }

      final webview = WebviewController();
      await webview.initialize();
      if (!mounted) {
        await webview.dispose();
        return;
      }

      await webview.setBackgroundColor(
        isDark ? AsbColors.darkSurface : AsbColors.lightSurface,
      );
      await webview.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);

      _messageSub = webview.webMessage.listen((raw) {
        _handleWebMessage(raw);
      });

      final host = Uri.parse(AppConfig.siteBaseUrl).host;
      final url = Uri.https(
        host,
        '/app-turnstile',
        <String, String>{
          'theme': isDark ? 'dark' : 'light',
          'interactive': '1',
          'embedded': '1',
        },
      ).toString();

      await webview.loadUrl(url);
      if (!mounted) {
        await _messageSub?.cancel();
        await webview.dispose();
        return;
      }

      ctrl.attachEmbeddedWindowsBox(
        onForceVisible: _forceVisible,
        onReset: _resetWidget,
      );

      setState(() {
        _controller = webview;
        _ready = true;
      });
    } catch (e) {
      debugPrint('[AsbTurnstile] WebView2 init failed: $e');
      ctrl.markEmbeddedFallbackLoopback();
      if (mounted) setState(() => _failed = true);
    }
  }

  void _forceVisible() {
    if (!mounted || !_ready) return;
    if (!_visible) setState(() => _visible = true);
    unawaited(
      _controller?.executeScript(
        'window.asbForceVisibleTurnstile && window.asbForceVisibleTurnstile();',
      ),
    );
  }

  void _resetWidget() {
    if (!mounted || !_ready) return;
    if (_visible) setState(() => _visible = false);
    unawaited(
      _controller?.executeScript(
        'window.asbResetTurnstile && window.asbResetTurnstile();',
      ),
    );
  }

  void _handleWebMessage(dynamic raw) {
    if (!mounted) return;
    final ctrl = _turnstileCtrl;
    if (ctrl == null) return;
    Map<String, dynamic>? msg;
    if (raw is Map) {
      msg = raw.cast<String, dynamic>();
    } else if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          msg = decoded.cast<String, dynamic>();
        }
      } catch (_) {}
    }
    if (msg == null) return;
    final fn = (msg['fn'] ?? '').toString();
    final arg = msg['arg']?.toString() ?? '';

    switch (fn) {
      case 'onToken':
        if (arg.trim().isNotEmpty) {
          setState(() => _visible = false);
          ctrl.acceptEmbeddedToken(arg);
        }
        break;
      case 'onBeforeInteractive':
        setState(() => _visible = true);
        ctrl.setEmbeddedInteracting(true);
        break;
      case 'onAfterInteractive':
      case 'onInteractiveCancelled':
        ctrl.setEmbeddedInteracting(false);
        break;
      case 'onExpired':
        ctrl.reportEmbeddedExpired();
        break;
      case 'onError':
        ctrl.reportEmbeddedError(arg.isEmpty ? 'error' : arg);
        break;
      case 'onTimeout':
        ctrl.reportEmbeddedError('TIMEOUT');
        break;
    }
  }

  @override
  void dispose() {
    _turnstileCtrl?.detachEmbeddedWindowsBox();
    unawaited(_messageSub?.cancel());
    final webview = _controller;
    _controller = null;
    if (webview != null) {
      unawaited(webview.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isWindowsDesktop || _isTestBinding || _failed || !_ready) {
      return const SizedBox.shrink();
    }
    final webview = _controller;
    if (webview == null) return const SizedBox.shrink();
    final palette = context.asb;

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: _visible
          ? Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: palette.body,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      'تأیید امنیتی — تأیید کنید که ربات نیستید.',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 82,
                    child: Webview(webview),
                  ),
                ],
              ),
            )
          : SizedBox(
              height: 1,
              child: Opacity(
                opacity: 0.0,
                child: IgnorePointer(
                  child: Webview(webview),
                ),
              ),
            ),
    );
  }
}
