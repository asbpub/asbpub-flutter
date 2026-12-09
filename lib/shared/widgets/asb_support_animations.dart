import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import 'asb_icons.dart';

void _startCycleFrom(
  AnimationController ctrl, {
  required double initialPhase,
  required bool Function() isDisposed,
}) {
  ctrl.addStatusListener((status) {
    if (status == AnimationStatus.completed && !isDisposed()) {
      ctrl.repeat();
    }
  });
  ctrl.forward(from: initialPhase);
}

/// Heart icon pulsing gently from outline to solid fill every 6 seconds
/// (mirrors `@keyframes supportFill` in `css/src/03-header-nav.css:289-317`).
class AsbSupportHeartIcon extends StatefulWidget {
  const AsbSupportHeartIcon({
    super.key,
    this.size = 17,
    this.color = Colors.white,
  });

  final double size;
  final Color color;

  @override
  State<AsbSupportHeartIcon> createState() => _AsbSupportHeartIconState();
}

class _AsbSupportHeartIconState extends State<AsbSupportHeartIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      _started = false;
    } else if (!_started) {
      _started = true;
      _startCycleFrom(
        _ctrl,
        initialPhase: 0.52,
        isDisposed: () => _disposed || !mounted,
      );
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ctrl.dispose();
    super.dispose();
  }

  double _fillOpacityAt(double t) {
    if (t <= 0.62) return 0.0;
    if (t < 0.74) {
      return Curves.easeInOut.transform((t - 0.62) / 0.12);
    }
    if (t <= 0.86) return 1.0;
    return 1.0 - Curves.easeInOut.transform((t - 0.86) / 0.14);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AsbSvgIcon(
            AsbIcons.heart,
            size: widget.size,
            color: widget.color,
          ),
          if (!disabled)
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, child) => Opacity(
                opacity: _fillOpacityAt(_ctrl.value),
                child: child,
              ),
              child: AsbSvgIcon(
                AsbIcons.heartFilled,
                size: widget.size,
                color: widget.color,
              ),
            ),
        ],
      ),
    );
  }
}

/// Gold rule beneath «با همراهی‌تان اسب چابک‌تر می‌تازد» whose light gleam
/// sweeps horizontally every 6 seconds (`@keyframes supportSweep` in `13-footer.css:135-163`).
class AsbSupportSweepLine extends StatefulWidget {
  const AsbSupportSweepLine({super.key});

  @override
  State<AsbSupportSweepLine> createState() => _AsbSupportSweepLineState();
}

class _AsbSupportSweepLineState extends State<AsbSupportSweepLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      _started = false;
    } else if (!_started) {
      _started = true;
      _startCycleFrom(
        _ctrl,
        initialPhase: 0.50,
        isDisposed: () => _disposed || !mounted,
      );
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(height: 1.5, color: AsbColors.ochre);
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final t = _ctrl.value;
        // 0..0.58 parked off-edge; 0.58..0.88 sweeps across; 0.88..1.0 parked.
        var sweepProgress = 0.0;
        if (t > 0.58 && t < 0.88) {
          sweepProgress =
              const Cubic(0.4, 0, 0.2, 1).transform((t - 0.58) / 0.30);
        } else if (t >= 0.88) {
          sweepProgress = 1.0;
        }
        final centerAlign = 1.45 - 2.90 * sweepProgress;
        return Container(
          height: 1.5,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(centerAlign - 0.38, 0),
              end: Alignment(centerAlign + 0.38, 0),
              colors: const [
                Color(0x59D49A00),
                Color(0xFFFFF2B8),
                Color(0x59D49A00),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Diagonal light sheen overlay for `.access-pill` chips
/// (mirrors `@keyframes pillSheen` in `css/src/06-cards-carousels.css:487-521`).
class AsbPillSheenOverlay extends StatefulWidget {
  const AsbPillSheenOverlay({super.key});

  @override
  State<AsbPillSheenOverlay> createState() => _AsbPillSheenOverlayState();
}

class _AsbPillSheenOverlayState extends State<AsbPillSheenOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _started = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 6000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
      _started = false;
    } else if (!_started) {
      _started = true;
      // First sheen occurs ~1.2s after mount, matching `animation-delay: 1.2s`.
      _startCycleFrom(
        _ctrl,
        initialPhase: 0.80,
        isDisposed: () => _disposed || !mounted,
      );
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          final t = _ctrl.value;
          final progress = t <= 0.14
              ? Curves.easeInOut.transform(t / 0.14)
              : 1.0;
          return CustomPaint(
            painter: _PillSheenPainter(progress: progress),
          );
        },
      ),
    );
  }
}

class _PillSheenPainter extends CustomPainter {
  const _PillSheenPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0.001 || progress >= 0.999) return;
    if (size.width <= 0 || size.height <= 0) return;

    final offsetX = (-1.4 + 2.8 * progress) * size.width;
    canvas.save();
    canvas.translate(offsetX, 0);
    final rect = Offset.zero & size;
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.95, -0.26), // ~105deg diagonal
        end: Alignment(0.95, 0.26),
        stops: [0.38, 0.50, 0.62],
        colors: [
          Color(0x00FFFFFF),
          Color(0x99FFFFFF),
          Color(0x00FFFFFF),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PillSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Wiggling gift SVG icon on paid work pages (`@keyframes gift-wiggle` in
/// `css/src/40-gift.css:41-69`): rocks softly in the first 700ms of each 5s cycle.
class AsbWigglingGiftIcon extends StatefulWidget {
  const AsbWigglingGiftIcon({
    super.key,
    this.size = 18,
    this.color = AsbColors.ochre,
  });

  final double size;
  final Color color;

  @override
  State<AsbWigglingGiftIcon> createState() => _AsbWigglingGiftIconState();
}

class _AsbWigglingGiftIconState extends State<AsbWigglingGiftIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5000),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating && !_disposed) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _ctrl.dispose();
    super.dispose();
  }

  double _angleDegAt(double t) {
    if (t >= 0.14) return 0.0;
    if (t < 0.02) return -9.0 * (t / 0.02);
    if (t < 0.05) return -9.0 + 16.0 * ((t - 0.02) / 0.03);
    if (t < 0.08) return 7.0 - 11.0 * ((t - 0.05) / 0.03);
    if (t < 0.11) return -4.0 + 6.0 * ((t - 0.08) / 0.03);
    return 2.0 * (1.0 - (t - 0.11) / 0.03);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    final icon = AsbSvgIcon(
      AsbIcons.gift,
      size: widget.size,
      color: widget.color,
    );
    if (disabled) return icon;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, child) => Transform.rotate(
        angle: _angleDegAt(_ctrl.value) * math.pi / 180.0,
        alignment: const Alignment(0, 0.56),
        child: child,
      ),
      child: icon,
    );
  }
}
