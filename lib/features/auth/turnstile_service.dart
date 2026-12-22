import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform, immutable, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/platform_utils.dart';

const Duration kTurnstileSlowWait = Duration(seconds: 10);
const Duration kTurnstileFailWait = Duration(seconds: 45);
const Duration kTurnstileDesktopTimeout = Duration(seconds: 90);

const String kTurnstileSlowMsg =
    'بررسی امنیتی به دلیل کندی اینترنت کمی بیش‌تر طول می‌کشد؛ لطفاً صبر کنید.';
const String kTurnstileFailedMsg =
    'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و دوباره تلاش کنید.';

const String _kDesktopDoneHtml = '''<!DOCTYPE html>
<html lang="fa-IR" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>تأیید امنیتی | نشر اسب</title>
  <style>
    body {
      margin: 0; min-height: 100vh; display: flex; align-items: center;
      justify-content: center; background: #fbf8f0; color: #1f1b16;
      font-family: system-ui, -apple-system, "Segoe UI", Tahoma, sans-serif;
      padding: 24px; text-align: center;
    }
    .card {
      max-width: 420px; padding: 28px 24px; border-radius: 16px;
      background: #ffffff; border: 1px solid rgba(196, 146, 30, 0.35);
      box-shadow: 0 10px 30px rgba(0,0,0,0.06);
    }
    h1 { font-size: 1.2rem; margin: 0 0 10px; }
    p { font-size: 0.95rem; line-height: 1.8; margin: 0; color: #544b40; }
  </style>
</head>
<body>
  <div class="card">
    <h1>تأیید امنیتی انجام شد</h1>
    <p>می‌توانید این برگه را ببندید و به برنامه‌ی نشر اسب برگردید.</p>
  </div>
  <script>setTimeout(function () { try { window.close(); } catch (e) {} }, 1200);</script>
</body>
</html>''';

@immutable
class TurnstileState {
  const TurnstileState({
    this.token = '',
    this.slowReached = false,
    this.gaveUp = false,
    this.interacting = false,
    this.isDesktopMode = false,
  });

  final String token;
  final bool slowReached;
  final bool gaveUp;
  final bool interacting;
  final bool isDesktopMode;

  bool get hasToken => token.isNotEmpty;

  bool get canSubmit => hasToken || gaveUp || isDesktopMode;

  String? get noticeMessage {
    if (hasToken || interacting || isDesktopMode) return null;
    if (gaveUp) return kTurnstileFailedMsg;
    if (slowReached) return kTurnstileSlowMsg;
    return null;
  }

  bool get noticeIsError => gaveUp && !hasToken && !interacting;

  TurnstileState copyWith({
    String? token,
    bool? slowReached,
    bool? gaveUp,
    bool? interacting,
    bool? isDesktopMode,
  }) {
    return TurnstileState(
      token: token ?? this.token,
      slowReached: slowReached ?? this.slowReached,
      gaveUp: gaveUp ?? this.gaveUp,
      interacting: interacting ?? this.interacting,
      isDesktopMode: isDesktopMode ?? this.isDesktopMode,
    );
  }
}

/// Manages Cloudflare Turnstile silently in the background on Android
/// (`15-unified-auth-navigation-system.js` 1:1) and via a nonce-verified
/// loopback browser handshake on Windows / macOS / Linux desktops.
class TurnstileController extends Notifier<TurnstileState> {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/turnstile');

  @visibleForTesting
  bool? forceDesktopLoopback;

  @visibleForTesting
  Future<bool> Function(Uri uri)? desktopLauncher;

  @visibleForTesting
  Duration desktopTimeout = kTurnstileDesktopTimeout;

  Timer? _slowTimer;
  Timer? _failTimer;
  HttpServer? _desktopServer;
  bool _embeddedFallbackToLoopback = false;
  bool _embeddedWidgetMounted = false;
  VoidCallback? _embeddedForceVisible;
  VoidCallback? _embeddedReset;
  final List<Completer<String>> _waiters = [];

  bool get _isMacNative => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  bool get _isWindowsNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  bool get _isLinuxNative =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;

  bool get _useDesktop {
    if (forceDesktopLoopback != null) return forceDesktopLoopback!;
    if (_isMacNative) return false;
    if (_isWindowsNative) return _embeddedFallbackToLoopback;
    return _isLinuxNative || isDesktopNative;
  }

  /// Registers the inline Windows WebView2 Turnstile box callbacks.
  void attachEmbeddedWindowsBox({
    required VoidCallback onForceVisible,
    required VoidCallback onReset,
  }) {
    _embeddedWidgetMounted = true;
    _embeddedFallbackToLoopback = false;
    _embeddedForceVisible = onForceVisible;
    _embeddedReset = onReset;
    if (state.isDesktopMode) {
      state = state.copyWith(isDesktopMode: false);
    }
    if (_waiters.isNotEmpty) {
      onForceVisible();
    }
  }

  void detachEmbeddedWindowsBox() {
    _embeddedWidgetMounted = false;
    _embeddedForceVisible = null;
    _embeddedReset = null;
  }

  /// Called if WebView2 runtime is unavailable on an older Windows machine.
  void markEmbeddedFallbackLoopback() {
    _embeddedFallbackToLoopback = true;
    _embeddedWidgetMounted = false;
    _embeddedForceVisible = null;
    _embeddedReset = null;
    state = state.copyWith(isDesktopMode: true, interacting: false);
  }

  void acceptEmbeddedToken(String token) {
    final t = token.trim();
    if (t.isEmpty) return;
    _cancelTimers();
    state = TurnstileState(
      token: t,
      slowReached: false,
      gaveUp: false,
      interacting: false,
      isDesktopMode: false,
    );
    _resolveWaiters(t);
  }

  void setEmbeddedInteracting(bool interacting) {
    if (interacting) {
      _cancelTimers();
      state = state.copyWith(interacting: true, slowReached: false, gaveUp: false);
    } else {
      state = state.copyWith(interacting: false);
      if (!state.hasToken) {
        _restartTimers();
      }
    }
  }

  void reportEmbeddedError(String code) {
    debugPrint('[AsbTurnstile] embedded error code=$code');
    if (code == 'SCRIPT_LOAD_FAILED' || code == 'SSL_ERROR') {
      _cancelTimers();
      state = const TurnstileState(
        token: '',
        slowReached: false,
        gaveUp: true,
        interacting: false,
      );
      _resolveWaiters('');
    } else {
      state = state.copyWith(token: '', interacting: false);
      _armTimers();
    }
  }

  void reportEmbeddedExpired() {
    state = state.copyWith(token: '');
    _restartTimers();
  }

  @override
  TurnstileState build() {
    if (_useDesktop) {
      ref.onDispose(() {
        _cancelTimers();
        _resolveWaiters('');
        unawaited(_closeDesktopServer());
      });
      return const TurnstileState(isDesktopMode: true);
    }

    _channel.setMethodCallHandler(_handleNativeCall);
    ref.onDispose(() {
      _cancelTimers();
      _resolveWaiters('');
      _channel.setMethodCallHandler(null);
    });
    return const TurnstileState();
  }

  Future<void> _closeDesktopServer() async {
    final s = _desktopServer;
    _desktopServer = null;
    if (s != null) {
      try {
        await s.close(force: true);
      } catch (_) {}
    }
  }

  String _generateNonce([int length = 24]) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)])
        .join();
  }

  void _cancelTimers() {
    _slowTimer?.cancel();
    _slowTimer = null;
    _failTimer?.cancel();
    _failTimer = null;
  }

  void _armTimers() {
    if (_useDesktop) return;
    if (_slowTimer != null || _failTimer != null) return;
    if (state.hasToken || state.gaveUp || state.interacting) return;
    _slowTimer = Timer(kTurnstileSlowWait, () {
      _slowTimer = null;
      if (state.hasToken || state.gaveUp || state.interacting) return;
      state = state.copyWith(slowReached: true);
    });
    _failTimer = Timer(kTurnstileFailWait, () {
      _failTimer = null;
      if (state.hasToken || state.gaveUp || state.interacting) return;
      state = state.copyWith(gaveUp: true);
      _resolveWaiters('');
    });
  }

  void _restartTimers() {
    if (_useDesktop) return;
    _cancelTimers();
    state = state.copyWith(slowReached: false, gaveUp: false);
    _armTimers();
  }

  void _resolveWaiters(String token) {
    if (_waiters.isEmpty) return;
    final pending = List<Completer<String>>.from(_waiters);
    _waiters.clear();
    for (final c in pending) {
      if (!c.isCompleted) c.complete(token);
    }
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    final args = call.arguments is Map ? call.arguments as Map : const {};
    switch (call.method) {
      case 'onToken':
        final t = (args['token'] as String? ?? '').trim();
        if (t.isNotEmpty) {
          _cancelTimers();
          state = TurnstileState(
            token: t,
            slowReached: false,
            gaveUp: false,
            interacting: false,
          );
          _resolveWaiters(t);
        }
        break;
      case 'onExpired':
        state = state.copyWith(token: '');
        _restartTimers();
        break;
      case 'onError':
        final code = args['code'] as String? ?? '';
        debugPrint('[AsbTurnstile] native error code=$code');
        if (code == 'SCRIPT_LOAD_FAILED' || code == 'SSL_ERROR') {
          _cancelTimers();
          state = const TurnstileState(
            token: '',
            slowReached: false,
            gaveUp: true,
            interacting: false,
          );
          _resolveWaiters('');
        } else {
          state = state.copyWith(token: '', interacting: false);
          _armTimers();
        }
        break;
      case 'onTimeout':
        debugPrint('[AsbTurnstile] native timeout');
        state = state.copyWith(token: '', interacting: false);
        _armTimers();
        break;
      case 'onBeforeInteractive':
        _cancelTimers();
        state = state.copyWith(interacting: true);
        break;
      case 'onAfterInteractive':
      case 'onInteractiveCancelled':
        state = state.copyWith(interacting: false);
        if (!state.hasToken) {
          _restartTimers();
        }
        break;
    }
  }

  Future<void> prepare({
    required bool isDark,
    bool forceRetryIfGaveUp = false,
    bool allowInteractive = false,
  }) async {
    if (_useDesktop) {
      if (!state.isDesktopMode) {
        state = state.copyWith(isDesktopMode: true);
      }
      return;
    }
    if (state.hasToken) return;
    if (forceRetryIfGaveUp && state.gaveUp) {
      _restartTimers();
      await _invokeSafe('reset', {
        'dark': isDark,
        'allowInteractive': allowInteractive,
        'hardReload': true,
      });
      return;
    }
    _armTimers();
    await _invokeSafe('prepare', {
      'dark': isDark,
      'allowInteractive': allowInteractive,
    });
  }

  Future<void> retry({
    required bool isDark,
    bool allowInteractive = true,
  }) async {
    if (_useDesktop) {
      await _closeDesktopServer();
      state = const TurnstileState(isDesktopMode: true);
      return;
    }
    _cancelTimers();
    _resolveWaiters('');
    state = const TurnstileState();
    _restartTimers();
    if (_embeddedWidgetMounted && _embeddedReset != null) {
      _embeddedReset!.call();
      return;
    }
    await _invokeSafe('reset', {
      'dark': isDark,
      'allowInteractive': allowInteractive,
      'hardReload': true,
    });
  }

  /// Opens `/app-turnstile` in the system browser on desktop and waits for the
  /// nonce-verified loopback callback on `http://127.0.0.1:<port>/cb`.
  Future<String> ensureToken({
    required bool isDark,
    Duration? timeout,
    bool allowInteractive = true,
  }) async {
    if (state.hasToken) return state.token;
    if (!_useDesktop) {
      return waitForToken(
        isDark: isDark,
        timeout: timeout ?? const Duration(seconds: 20),
        allowInteractive: allowInteractive,
      );
    }

    await _closeDesktopServer();
    HttpServer? server;
    final completer = Completer<String>();
    final nonce = _generateNonce();
    state = state.copyWith(
      isDesktopMode: true,
      interacting: true,
      gaveUp: false,
      slowReached: false,
    );

    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _desktopServer = server;

      server.listen((HttpRequest req) async {
        try {
          if (req.uri.path != '/cb') {
            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
            return;
          }
          final gotNonce = req.uri.queryParameters['nonce'] ?? '';
          final gotToken = (req.uri.queryParameters['token'] ?? '').trim();
          if (gotNonce != nonce) {
            req.response.statusCode = HttpStatus.forbidden;
            req.response.headers.contentType = ContentType.text;
            req.response.write('Invalid verification nonce.');
            await req.response.close();
            return;
          }
          if (gotToken.isEmpty) {
            req.response.statusCode = HttpStatus.badRequest;
            req.response.headers.contentType = ContentType.text;
            req.response.write('Missing verification token.');
            await req.response.close();
            return;
          }
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.contentType =
              ContentType('text', 'html', charset: 'utf-8');
          req.response.write(_kDesktopDoneHtml);
          await req.response.close();
          if (!completer.isCompleted) {
            completer.complete(gotToken);
          }
        } catch (_) {
          try {
            await req.response.close();
          } catch (_) {}
        }
      });

      final challengeUri = Uri.https(
        Uri.parse(AppConfig.siteBaseUrl).host,
        '/app-turnstile',
        <String, String>{
          'theme': isDark ? 'dark' : 'light',
          'interactive': '1',
          'desktop_port': server.port.toString(),
          'nonce': nonce,
        },
      );

      final launcher = desktopLauncher ??
          (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
      final launched = await launcher(challengeUri);
      if (!launched) {
        if (!completer.isCompleted) completer.complete('');
      }

      final token = await completer.future.timeout(
        timeout ?? desktopTimeout,
        onTimeout: () => '',
      );
      state = TurnstileState(
        token: token,
        isDesktopMode: true,
        interacting: false,
        gaveUp: token.isEmpty,
      );
      return token;
    } catch (e) {
      debugPrint('[AsbTurnstile] desktop loopback error: $e');
      state = const TurnstileState(
        isDesktopMode: true,
        interacting: false,
        gaveUp: true,
      );
      return '';
    } finally {
      await _closeDesktopServer();
    }
  }

  Future<String> waitForToken({
    required bool isDark,
    Duration? timeout,
    bool allowInteractive = true,
  }) async {
    if (state.hasToken) return state.token;
    if (_useDesktop) {
      return ensureToken(
        isDark: isDark,
        timeout: timeout ?? desktopTimeout,
        allowInteractive: allowInteractive,
      );
    }
    final effectiveTimeout = timeout ?? const Duration(seconds: 20);
    if (_embeddedWidgetMounted && allowInteractive) {
      _embeddedForceVisible?.call();
    }
    await prepare(
      isDark: isDark,
      forceRetryIfGaveUp: true,
      allowInteractive: allowInteractive,
    );
    if (state.hasToken) return state.token;

    final completer = Completer<String>();
    _waiters.add(completer);
    var elapsed = Duration.zero;
    const step = Duration(milliseconds: 250);
    Timer? guard;
    guard = Timer.periodic(step, (t) {
      if (completer.isCompleted) {
        t.cancel();
        return;
      }
      if (!state.interacting) {
        elapsed += step;
        if (elapsed >= effectiveTimeout) {
          t.cancel();
          if (!completer.isCompleted) completer.complete('');
        }
      }
    });
    try {
      return await completer.future;
    } finally {
      guard.cancel();
      _waiters.remove(completer);
    }
  }

  Future<void> consumeTokenAndReset({
    required bool isDark,
    bool allowInteractive = false,
  }) async {
    _resolveWaiters('');
    if (_useDesktop) {
      state = const TurnstileState(isDesktopMode: true);
      return;
    }
    state = const TurnstileState();
    _restartTimers();
    await _invokeSafe('reset', {
      'dark': isDark,
      'allowInteractive': allowInteractive,
    });
  }

  Future<void> clearTokenAndHide() async {
    _cancelTimers();
    _resolveWaiters('');
    if (_useDesktop) {
      await _closeDesktopServer();
      state = const TurnstileState(isDesktopMode: true);
      return;
    }
    state = const TurnstileState();
    await _invokeSafe('clearTokenAndHide');
  }

  Future<void> hideInteractive() async {
    if (state.interacting) {
      state = state.copyWith(interacting: false);
    }
    if (_useDesktop) {
      await _closeDesktopServer();
      return;
    }
    await _invokeSafe('hideInteractive');
  }

  Future<void> _invokeSafe(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Ignore in widget tests / non-Android embedders.
    } catch (e) {
      debugPrint('[AsbTurnstile] $method skipped: $e');
    }
  }
}

final turnstileControllerProvider =
    NotifierProvider<TurnstileController, TurnstileState>(
  TurnstileController.new,
);
