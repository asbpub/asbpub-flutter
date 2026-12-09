import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import 'asb_icons.dart';

/// Shared ticker/timer mix-in so ambient animations only run an active
/// [AnimationController] during their brief visual motion window and sleep with
/// zero per-frame ticks during the idle interval.
mixin _IntervalPulseMixin<T extends StatefulWidget>
    on SingleTickerProviderStateMixin<T> {
  late final AnimationController _ctrl;
  Timer? _timer;
  bool _started = false;
  bool _disposed = false;

  Duration get activeDuration;
  Duration get idleDuration;
  Duration get initialDelay => Duration.zero;

  void _initPulseController() {
    _ctrl = AnimationController(vsync: this, duration: activeDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_disposed && mounted) {
          _scheduleNext(idleDuration);
        }
      });
  }

  void _syncAnimationPreference() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _timer?.cancel();
      _timer = null;
      _ctrl.stop();
      _ctrl.value = 0.0;
      _started = false;
      return;
    }
    if (!_started) {
      _started = true;
      if (initialDelay == Duration.zero) {
        _ctrl.forward(from: 0.0);
      } else {
        _scheduleNext(initialDelay);
      }
    }
  }

  void _scheduleNext(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, () {
      if (!_disposed && mounted) {
        _ctrl.forward(from: 0.0);
      }
    });
  }

  void _disposePulse() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _ctrl.dispose();
  }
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
    with SingleTickerProviderStateMixin, _IntervalPulseMixin {
  @override
  Duration get activeDuration => const Duration(milliseconds: 2280);

  @override
  Duration get idleDuration => const Duration(milliseconds: 3720);

  @override
  Duration get initialDelay => const Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();
    _initPulseController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationPreference();
  }

  @override
  void dispose() {
    _disposePulse();
    super.dispose();
  }

  double _fillOpacityAt(double t) {
    if (t <= 0.0 || t >= 1.0) return 0.0;
    if (t < 0.316) {
      return Curves.easeInOut.transform(t / 0.316);
    }
    if (t <= 0.632) return 1.0;
    return 1.0 - Curves.easeInOut.transform((t - 0.632) / 0.368);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: SizedBox(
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
    with SingleTickerProviderStateMixin, _IntervalPulseMixin {
  @override
  Duration get activeDuration => const Duration(milliseconds: 1800);

  @override
  Duration get idleDuration => const Duration(milliseconds: 4200);

  @override
  Duration get initialDelay => const Duration(milliseconds: 500);

  @override
  void initState() {
    super.initState();
    _initPulseController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationPreference();
  }

  @override
  void dispose() {
    _disposePulse();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Container(height: 1.5, color: AsbColors.ochre);
    }

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) {
          if (!_ctrl.isAnimating) {
            return Container(
              height: 1.5,
              color: const Color(0x59D49A00),
            );
          }
          final sweepProgress =
              const Cubic(0.4, 0, 0.2, 1).transform(_ctrl.value);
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
      ),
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
    with SingleTickerProviderStateMixin, _IntervalPulseMixin {
  @override
  Duration get activeDuration => const Duration(milliseconds: 840);

  @override
  Duration get idleDuration => const Duration(milliseconds: 5160);

  @override
  Duration get initialDelay => const Duration(milliseconds: 1200);

  @override
  void initState() {
    super.initState();
    _initPulseController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationPreference();
  }

  @override
  void dispose() {
    _disposePulse();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _PillSheenPainter(controller: _ctrl),
        ),
      ),
    );
  }
}

class _PillSheenPainter extends CustomPainter {
  _PillSheenPainter({required Animation<double> controller})
      : _controller = controller,
        super(repaint: controller);

  final Animation<double> _controller;

  @override
  void paint(Canvas canvas, Size size) {
    final t = _controller.value;
    if (t <= 0.001 || t >= 0.999) return;
    if (size.width <= 0 || size.height <= 0) return;

    final progress = Curves.easeInOut.transform(t);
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
      oldDelegate._controller != _controller;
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
    with SingleTickerProviderStateMixin, _IntervalPulseMixin {
  @override
  Duration get activeDuration => const Duration(milliseconds: 700);

  @override
  Duration get idleDuration => const Duration(milliseconds: 4300);

  @override
  void initState() {
    super.initState();
    _initPulseController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimationPreference();
  }

  @override
  void dispose() {
    _disposePulse();
    super.dispose();
  }

  double _angleDegAt(double t) {
    if (t <= 0.0 || t >= 1.0) return 0.0;
    if (t < 0.143) return -9.0 * (t / 0.143);
    if (t < 0.357) return -9.0 + 16.0 * ((t - 0.143) / 0.214);
    if (t < 0.571) return 7.0 - 11.0 * ((t - 0.357) / 0.214);
    if (t < 0.786) return -4.0 + 6.0 * ((t - 0.571) / 0.215);
    return 2.0 * (1.0 - (t - 0.786) / 0.214);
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

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, child) => Transform.rotate(
          angle: _angleDegAt(_ctrl.value) * math.pi / 180.0,
          alignment: const Alignment(0, 0.56),
          child: child,
        ),
        child: icon,
      ),
    );
  }
}
