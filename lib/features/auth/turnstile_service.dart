import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const Duration kTurnstileSlowWait = Duration(seconds: 10);
const Duration kTurnstileFailWait = Duration(seconds: 45);

const String kTurnstileSlowMsg =
    'بررسی امنیتی به‌دلیل کندی اینترنت کمی بیش‌تر طول می‌کشد؛ لطفاً صبر کنید.';
const String kTurnstileFailedMsg =
    'بررسی امنیتی بارگذاری نشد. لطفاً اتصال اینترنت خود را بررسی و دوباره تلاش کنید.';

@immutable
class TurnstileState {
  const TurnstileState({
    this.token = '',
    this.slowReached = false,
    this.gaveUp = false,
    this.interacting = false,
  });

  final String token;
  final bool slowReached;
  final bool gaveUp;
  final bool interacting;

  bool get hasToken => token.isNotEmpty;

  bool get canSubmit => hasToken || gaveUp;

  String? get noticeMessage {
    if (hasToken || interacting) return null;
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
  }) {
    return TurnstileState(
      token: token ?? this.token,
      slowReached: slowReached ?? this.slowReached,
      gaveUp: gaveUp ?? this.gaveUp,
      interacting: interacting ?? this.interacting,
    );
  }
}

/// Manages Cloudflare Turnstile silently in the background, mirroring
/// `15-unified-auth-navigation-system.js` lines 895-1186 1:1.
class TurnstileController extends Notifier<TurnstileState> {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/turnstile');

  Timer? _slowTimer;
  Timer? _failTimer;
  final List<Completer<String>> _waiters = [];

  @override
  TurnstileState build() {
    _channel.setMethodCallHandler(_handleNativeCall);
    ref.onDispose(() {
      _cancelTimers();
      _resolveWaiters('');
      _channel.setMethodCallHandler(null);
    });
    return const TurnstileState();
  }

  void _cancelTimers() {
    _slowTimer?.cancel();
    _slowTimer = null;
    _failTimer?.cancel();
    _failTimer = null;
  }

  void _armTimers() {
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
    _cancelTimers();
    _resolveWaiters('');
    state = const TurnstileState();
    _restartTimers();
    await _invokeSafe('reset', {
      'dark': isDark,
      'allowInteractive': allowInteractive,
      'hardReload': true,
    });
  }

  Future<String> waitForToken({
    required bool isDark,
    Duration timeout = const Duration(seconds: 20),
    bool allowInteractive = true,
  }) async {
    if (state.hasToken) return state.token;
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
        if (elapsed >= timeout) {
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
    state = const TurnstileState();
    await _invokeSafe('clearTokenAndHide');
  }

  Future<void> hideInteractive() async {
    if (state.interacting) {
      state = state.copyWith(interacting: false);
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
