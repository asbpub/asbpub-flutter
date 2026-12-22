import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';

const String _kPullRefreshSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<polyline points="23 4 23 10 17 10"></polyline>'
    '<path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"></path>'
    '</svg>';

/// Three ochre loading dots mirrored 1:1 from `asbpub/css/src/43-app-page-loading.css`.
class AsbLoadingDots extends StatefulWidget {
  const AsbLoadingDots({super.key, this.color = AsbColors.ochre});

  final Color color;

  @override
  State<AsbLoadingDots> createState() => _AsbLoadingDotsState();
}

class _AsbLoadingDotsState extends State<AsbLoadingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _dotValue(double t, double delayFraction) {
    final shifted = (t - delayFraction) % 1.0;
    if (shifted < 0.4) {
      return shifted / 0.4;
    }
    if (shifted < 0.8) {
      return 1.0 - ((shifted - 0.4) / 0.4);
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.8),
                shape: BoxShape.circle,
              ),
            ),
          ],
        ],
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) {
        final t = _controller.value;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 7),
              Builder(
                builder: (_) {
                  final v = _dotValue(t, i * (150 / 900));
                  final opacity = 0.25 + (0.75 * v);
                  final scale = 0.8 + (0.2 * v);
                  return Opacity(
                    opacity: opacity.clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          color: widget.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Custom Asb pull-to-refresh ring + centered 3 ochre loading dots mirrored
/// from `asbpub/js/src/47-app-page-loading.js` and `css/src/43-app-page-loading.css`.
class AsbPullToRefresh extends StatefulWidget {
  const AsbPullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.topOffset = 14.0,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double topOffset;

  @override
  State<AsbPullToRefresh> createState() => _AsbPullToRefreshState();
}

class _AsbPullToRefreshState extends State<AsbPullToRefresh>
    with SingleTickerProviderStateMixin {
  static const double _pullThreshold = 72.0;
  static const double _maxPull = 110.0;

  late final AnimationController _spinController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  int? _activePointer;
  Offset? _startPos;
  bool _atTop = true;
  bool _isDraggingDown = false;
  double _pulled = 0.0;
  bool _refreshing = false;
  Timer? _safetyTimer;

  @override
  void dispose() {
    _safetyTimer?.cancel();
    _spinController.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_refreshing || _activePointer != null || !_atTop) return;
    _activePointer = event.pointer;
    _startPos = event.position;
    _isDraggingDown = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_refreshing || event.pointer != _activePointer || _startPos == null) {
      return;
    }
    if (!_atTop) {
      if (_pulled > 0) setState(() => _pulled = 0.0);
      return;
    }
    final delta = event.position - _startPos!;
    if (!_isDraggingDown) {
      if (delta.dy > 8.0 && delta.dy > delta.dx.abs() * 1.15) {
        _isDraggingDown = true;
      } else if (delta.dy < -6.0 || delta.dx.abs() > 18.0) {
        _activePointer = null;
        _startPos = null;
        return;
      } else {
        return;
      }
    }
    final d = (delta.dy * 0.55).clamp(0.0, _maxPull);
    if ((d - _pulled).abs() >= 1.0) {
      setState(() => _pulled = d);
    }
  }

  void _onPointerUpOrCancel(int pointer) {
    if (pointer != _activePointer) return;
    _activePointer = null;
    _startPos = null;
    _isDraggingDown = false;
    if (_refreshing) return;

    if (_pulled >= _pullThreshold) {
      unawaited(_triggerRefresh());
    } else if (_pulled > 0) {
      setState(() => _pulled = 0.0);
    }
  }

  Future<void> _triggerRefresh() async {
    setState(() {
      _refreshing = true;
      _pulled = _pullThreshold;
    });
    _spinController.repeat();

    _safetyTimer?.cancel();
    _safetyTimer = Timer(const Duration(seconds: 10), _finishRefresh);

    final started = DateTime.now();
    try {
      await widget.onRefresh();
    } catch (_) {
      // Errors handled inside caller refresh callbacks.
    }
    final elapsed = DateTime.now().difference(started);
    if (elapsed < const Duration(milliseconds: 260)) {
      await Future<void>.delayed(
        const Duration(milliseconds: 260) - elapsed,
      );
    }
    _finishRefresh();
  }

  void _finishRefresh() {
    _safetyTimer?.cancel();
    _safetyTimer = null;
    if (!mounted) return;
    _spinController.stop();
    _spinController.reset();
    setState(() {
      _refreshing = false;
      _pulled = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktopNative) return widget.child;
    final palette = context.asb;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final activeDistance = _refreshing ? _pullThreshold : _pulled;
    final armed = _refreshing || activeDistance >= _pullThreshold;
    final ringOpacity =
        _refreshing ? 1.0 : (activeDistance / _pullThreshold).clamp(0.0, 1.0);
    final ringTop = widget.topOffset + (activeDistance - 48.0);

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (e) => _onPointerUpOrCancel(e.pointer),
      onPointerCancel: (e) => _onPointerUpOrCancel(e.pointer),
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.axis == Axis.vertical) {
            final nextAtTop = notification.metrics.pixels <= 0.5;
            if (nextAtTop != _atTop) {
              _atTop = nextAtTop;
            }
          }
          return false;
        },
        child: Stack(
          children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 160),
              opacity: _refreshing ? 0.45 : 1.0,
              child: widget.child,
            ),
            if (ringOpacity > 0.01)
              Positioned(
                top: ringTop,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: ringOpacity,
                      child: AnimatedContainer(
                        duration: _isDraggingDown
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: armed ? AsbColors.ochre : palette.surface,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: armed ? AsbColors.ochre : palette.border,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x22000000),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: _refreshing && !reduce
                              ? RotationTransition(
                                  turns: _spinController,
                                  child: SvgPicture.string(
                                    _kPullRefreshSvg,
                                    width: 18,
                                    height: 18,
                                    colorFilter: const ColorFilter.mode(
                                      Colors.white,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                )
                              : Transform.rotate(
                                  angle:
                                      (activeDistance * 3.0) * math.pi / 180.0,
                                  child: SvgPicture.string(
                                    _kPullRefreshSvg,
                                    width: 18,
                                    height: 18,
                                    colorFilter: ColorFilter.mode(
                                      armed ? Colors.white : AsbColors.ochre,
                                      BlendMode.srcIn,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_refreshing)
              const Positioned.fill(
                child: IgnorePointer(
                  child: Center(child: AsbLoadingDots()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
