import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';

/// Tight-cropped launch horse SVG matching `asbpub/templates/_header.html:43-45`.
const String kAsbLaunchHorseSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="236 171 563 647">'
    '<path fill="currentColor" d="M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1"/>'
    '</svg>';

/// Cold-launch preloader curtain + horse flight onto the bottom-nav search horse
/// (`asbpub/templates/_header.html:42-246`, `css/src/15-overlays.css:93-141`).
class AsbLaunchHorseOverlay extends StatefulWidget {
  const AsbLaunchHorseOverlay({
    super.key,
    required this.targetHorseKey,
    required this.onFlightChanged,
    this.forceShowForTest = false,
  });

  /// Plays once per cold process launch.
  static bool hasPlayed = false;

  /// Native splash vertical offset (dp) between Android's full-screen center
  /// and Flutter's content center, preloaded before `runApp`.
  static double? nativeStartOffsetY;

  static const MethodChannel _barsChannel =
      MethodChannel('ir.asbpub.app/system_bars');

  /// Fetches the native splash vertical center delta before `runApp` so frame 0
  /// matches Android 12+'s splash icon position with zero jump.
  static Future<void> preloadNativeSplashOffset() async {
    try {
      final raw = await _barsChannel
          .invokeMethod<num>('getSplashOffset')
          .timeout(const Duration(milliseconds: 150));
      if (raw != null) {
        nativeStartOffsetY = raw.toDouble();
      }
    } catch (_) {}
  }

  final GlobalKey targetHorseKey;
  final ValueChanged<bool> onFlightChanged;
  final bool forceShowForTest;

  @override
  State<AsbLaunchHorseOverlay> createState() => _AsbLaunchHorseOverlayState();
}

class _AsbLaunchHorseOverlayState extends State<AsbLaunchHorseOverlay>
    with TickerProviderStateMixin {
  static const double _kHorseW = 288.0 * (563.0 / 3235.0);
  static const double _kHorseH = 288.0 * (647.0 / 3235.0);
  static const int _kHoldMs = 320;
  static const int _kFlightMs = 640;
  static const int _kFadeMs = 70;
  static const int _kTotalAnimMs = _kFlightMs + _kFadeMs;
  static const Curve _kFlightCurve = Cubic(0.22, 0.80, 0.20, 1.0);

  late final Widget _cachedHorseSvg = RepaintBoundary(
    child: SvgPicture.string(
      kAsbLaunchHorseSvg,
      width: _kHorseW,
      height: _kHorseH,
      colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    ),
  );

  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _flyCtrl;
  Ticker? _stepTicker;
  Timer? _holdTimer;
  Duration _lastTickElapsed = Duration.zero;
  double _accumulatedMs = 0.0;

  bool _initialized = false;
  bool _dismissed = false;
  bool _flying = false;
  bool _targetShown = false;
  double _startOffsetY = 0.0;
  double _safeBottomShift = 0.0;
  Offset _flightDelta = Offset.zero;
  double _targetScale = 1.0;

  double get _effectiveStartOffsetY => _startOffsetY + _safeBottomShift;

  @override
  void initState() {
    super.initState();
    _flyCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _kTotalAnimMs),
    )..addListener(() {
        if (!_targetShown &&
            mounted &&
            _flyCtrl.value >= (_kFlightMs / _kTotalAnimMs)) {
          _targetShown = true;
          widget.onFlightChanged(false);
        }
      })
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          if (!_targetShown) {
            _targetShown = true;
            widget.onFlightChanged(false);
          }
          setState(() => _dismissed = true);
        }
      });
  }

  bool _isWidgetTestBinding() {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_flying) {
      _startOffsetY = AsbLaunchHorseOverlay.nativeStartOffsetY ?? 0.0;
    }
    if (_initialized) return;
    _initialized = true;

    final skipForTest = !widget.forceShowForTest && _isWidgetTestBinding();
    final alreadyPlayed =
        !widget.forceShowForTest && AsbLaunchHorseOverlay.hasPlayed;
    if (skipForTest || alreadyPlayed || MediaQuery.disableAnimationsOf(context)) {
      _dismissed = true;
      return;
    }

    if (!widget.forceShowForTest) {
      AsbLaunchHorseOverlay.hasPlayed = true;
    }

    if (AsbLaunchHorseOverlay.nativeStartOffsetY == null &&
        !_isWidgetTestBinding()) {
      unawaited(() async {
        await AsbLaunchHorseOverlay.preloadNativeSplashOffset();
        if (mounted && !_flying && !_dismissed) {
          setState(() {
            _startOffsetY = AsbLaunchHorseOverlay.nativeStartOffsetY ?? 0.0;
          });
        }
      }());
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _dismissed || _flying) return;
      _holdTimer ??=
          Timer(const Duration(milliseconds: _kHoldMs), _startFlight);
    });
  }

  void _startFlight() {
    if (!mounted || _dismissed) return;
    final overlayObj = _overlayKey.currentContext?.findRenderObject();
    final targetObj = widget.targetHorseKey.currentContext?.findRenderObject();

    Offset delta = Offset.zero;
    double scale = 0.42;

    if (overlayObj is RenderBox &&
        overlayObj.hasSize &&
        targetObj is RenderBox &&
        targetObj.hasSize) {
      final fullH = MediaQuery.sizeOf(context).height;
      _safeBottomShift =
          ((fullH - overlayObj.size.height) / 2.0).clamp(0.0, 120.0);
      final startCenter =
          overlayObj.size.center(Offset.zero) + Offset(0, _effectiveStartOffsetY);
      // Match the optical center of the silhouette inside kAsbBottomNavHorseSvg
      // (`viewBox="0 0 1024 1024"`, x in [236, 799], y in [171, 818]).
      final targetOpticalLocal = Offset(
        targetObj.size.width * (517.5 / 1024.0),
        targetObj.size.height * (494.5 / 1024.0),
      );
      final targetGlobal = targetObj.localToGlobal(targetOpticalLocal);
      final targetLocal = overlayObj.globalToLocal(targetGlobal);
      delta = targetLocal - startCenter;
      final targetHorseH = targetObj.size.height * (647.0 / 1024.0);
      scale = (targetHorseH / _kHorseH).clamp(0.25, 1.0);
    }

    _targetShown = false;
    widget.onFlightChanged(true);
    setState(() {
      _flying = true;
      _flightDelta = delta;
      _targetScale = scale;
    });
    if (_isWidgetTestBinding()) {
      _flyCtrl.forward(from: 0.0);
    } else {
      _stepTicker?.dispose();
      _lastTickElapsed = Duration.zero;
      _accumulatedMs = 0.0;
      _flyCtrl.value = 0.0;
      _stepTicker = createTicker(_onRealFrameTick)..start();
    }
  }

  void _onRealFrameTick(Duration elapsed) {
    if (!mounted || _dismissed) {
      _stepTicker?.stop();
      return;
    }
    final rawDeltaMs = (elapsed - _lastTickElapsed).inMicroseconds / 1000.0;
    _lastTickElapsed = elapsed;
    if (rawDeltaMs <= 0) return;
    // Cap per-frame advancement to 20ms so any cold-start build/shader stall
    // never teleports the horse past its easing curve and curtain fade.
    final stepMs = rawDeltaMs > 20.0 ? 20.0 : rawDeltaMs;
    _accumulatedMs += stepMs;
    if (_accumulatedMs >= _kTotalAnimMs) {
      _accumulatedMs = _kTotalAnimMs.toDouble();
      _flyCtrl.value = 1.0;
      _stepTicker?.stop();
      if (!_targetShown) {
        _targetShown = true;
        widget.onFlightChanged(false);
      }
      setState(() => _dismissed = true);
      return;
    }
    _flyCtrl.value = _accumulatedMs / _kTotalAnimMs;
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _stepTicker?.dispose();
    _stepTicker = null;
    if (_flying && !_dismissed && !_targetShown) {
      widget.onFlightChanged(false);
    }
    _flyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final palette = context.asb;

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: _flying,
        child: RepaintBoundary(
          child: SizedBox.expand(
            key: _overlayKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (!_flying) {
                  final fullH = MediaQuery.sizeOf(context).height;
                  _safeBottomShift =
                      ((fullH - constraints.maxHeight) / 2.0).clamp(0.0, 120.0);
                }
                return AnimatedBuilder(
                  animation: _flyCtrl,
                  child: _cachedHorseSvg,
                  builder: (context, horseChild) {
                    final elapsedMs = _flyCtrl.value * _kTotalAnimMs;
                    final rawMoveT = (elapsedMs / _kFlightMs).clamp(0.0, 1.0);
                    final moveT =
                        _flying ? _kFlightCurve.transform(rawMoveT) : 0.0;

                    // Curtain veil fades from 1 -> 0 across t in [0.16, 0.72] of flight.
                    double veilOpacity;
                    if (!_flying || rawMoveT <= 0.16) {
                      veilOpacity = 1.0;
                    } else if (rawMoveT >= 0.72) {
                      veilOpacity = 0.0;
                    } else {
                      final localT = (rawMoveT - 0.16) / 0.56;
                      veilOpacity = 1.0 - Curves.easeInOutCubic.transform(localT);
                    }

                    // Smoothly fade the flying horse over the final 70ms handoff
                    // once the underlying nav search horse becomes visible again.
                    double horseOpacity = 1.0;
                    if (_flying && elapsedMs > _kFlightMs) {
                      final fadeT =
                          ((elapsedMs - _kFlightMs) / _kFadeMs).clamp(0.0, 1.0);
                      horseOpacity = 1.0 - fadeT;
                    }

                    final dx = _flightDelta.dx * moveT;
                    final dy =
                        _effectiveStartOffsetY + _flightDelta.dy * moveT;
                    final scale = 1.0 + (_targetScale - 1.0) * moveT;
                    final horseColor = Color.lerp(
                          palette.textPrimary,
                          palette.textSecondary,
                          moveT,
                        ) ??
                        palette.textPrimary;

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        if (veilOpacity > 0.001)
                          ColoredBox(
                            color: palette.body.withValues(
                              alpha: veilOpacity.clamp(0.0, 1.0),
                            ),
                          ),
                        Center(
                          child: Transform.translate(
                            offset: Offset(dx, dy),
                            child: Transform.scale(
                              scale: scale,
                              child: ColorFiltered(
                                colorFilter: ColorFilter.mode(
                                  horseColor.withValues(
                                    alpha: horseOpacity.clamp(0.0, 1.0),
                                  ),
                                  BlendMode.srcIn,
                                ),
                                child: horseChild,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
