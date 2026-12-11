import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef ReadingTimeRpcSender = Future<void> Function(Map<String, dynamic> params);

/// Records active reading time per Tehran calendar day via `add_reading_seconds`,
/// matching the website's `js/src/18a-reading-time.js` behavior:
/// - 15s active tick while mounted, resumed, and recently touched (< 120s idle)
/// - 60s background flush + immediate flush on app pause / dispose
/// - `markFinished()` sweeps any remaining partial active seconds + sends `p_finished: true`.
class ReadingTimeTracker with WidgetsBindingObserver {
  ReadingTimeTracker({
    required this.slug,
    this.onFlushed,
    ReadingTimeRpcSender? rpcSender,
    DateTime Function()? nowProvider,
  })  : _rpcSender = rpcSender ?? _defaultRpcSender,
        _now = nowProvider ?? DateTime.now;

  static const int tickSeconds = 15;
  static const Duration idleCutoff = Duration(seconds: 120);
  static const Duration flushPeriod = Duration(seconds: 60);

  final String slug;
  final VoidCallback? onFlushed;
  final ReadingTimeRpcSender _rpcSender;
  final DateTime Function() _now;

  Timer? _tickTimer;
  Timer? _flushTimer;
  bool _started = false;
  bool _disposed = false;
  bool _isResumed = true;
  Future<void>? _inFlightFlush;
  bool _finishedSent = false;

  int _pendingSeconds = 0;
  DateTime _lastTouchAt = DateTime.now();
  DateTime _lastTickAt = DateTime.now();

  int get pendingSeconds => _pendingSeconds;

  /// Canonical Tehran calendar day (`yyyy-MM-dd`) matching Postgres `CURRENT_DATE AT TIME ZONE 'Asia/Tehran'`.
  static String tehranDayIso(DateTime now) {
    final tehran = now.toUtc().add(const Duration(hours: 3, minutes: 30));
    final y = tehran.year.toString().padLeft(4, '0');
    final m = tehran.month.toString().padLeft(2, '0');
    final d = tehran.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static Future<void> _defaultRpcSender(Map<String, dynamic> params) async {
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      await client.rpc('add_reading_seconds', params: params);
    } catch (_) {
      // Offline or uninitialized Supabase client (e.g., headless tests): best effort.
    }
  }

  void start() {
    if (_started || _disposed || slug.trim().isEmpty) return;
    _started = true;
    final now = _now();
    _lastTouchAt = now;
    _lastTickAt = now;

    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {
      // WidgetsBinding may not be initialized in pure Dart unit tests.
    }

    _tickTimer = Timer.periodic(
      const Duration(seconds: tickSeconds),
      (_) => recordTick(),
    );
    _flushTimer = Timer.periodic(
      flushPeriod,
      (_) => unawaited(flush()),
    );
  }

  /// Marks reader interaction (scroll, page turn, tap) to keep the idle window alive.
  void touch() {
    if (_disposed) return;
    _lastTouchAt = _now();
  }

  /// Evaluates a single 15-second tick (exposed for deterministic unit tests).
  @visibleForTesting
  void recordTick() {
    if (_disposed || !_isResumed) return;
    final now = _now();
    if (now.difference(_lastTouchAt) < idleCutoff) {
      _pendingSeconds += tickSeconds;
      _lastTickAt = now;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    _isResumed = active;
    if (!active) {
      unawaited(flush());
    } else {
      final now = _now();
      _lastTouchAt = now;
      _lastTickAt = now;
    }
  }

  /// Sends accumulated seconds (and optional `p_finished`) to `add_reading_seconds`.
  Future<void> flush({bool finished = false}) async {
    if (slug.trim().isEmpty) return;
    if (_inFlightFlush != null) {
      if (!finished) return;
      await _inFlightFlush;
    }
    if (_pendingSeconds <= 0 && !finished) return;

    final completer = Completer<void>();
    _inFlightFlush = completer.future;
    final secs = _pendingSeconds;
    _pendingSeconds = 0;
    try {
      await _rpcSender({
        'p_slug': slug,
        'p_day': tehranDayIso(_now()),
        'p_seconds': secs,
        'p_finished': finished,
      });
      onFlushed?.call();
    } catch (_) {
      // Restore unsent seconds on transient failure unless widget is already gone.
      _pendingSeconds += secs;
    } finally {
      _inFlightFlush = null;
      if (!completer.isCompleted) completer.complete();
    }
  }

  /// Flushes any sub-15s active tail plus `p_finished: true` when a work reaches completion.
  Future<void> markFinished() async {
    if (_finishedSent || slug.trim().isEmpty) return;
    _finishedSent = true;
    final now = _now();
    if (_isResumed && now.difference(_lastTouchAt) < idleCutoff) {
      final partial = now.difference(_lastTickAt).inSeconds.clamp(0, tickSeconds);
      _pendingSeconds += partial;
      _lastTickAt = now;
    }
    await flush(finished: true);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _tickTimer?.cancel();
    _flushTimer?.cancel();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {
      // Safe no-op when binding isn't mounted.
    }
    if (_pendingSeconds > 0) {
      unawaited(flush());
    }
  }
}
