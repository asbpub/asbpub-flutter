import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/utils/persian_utils.dart';

/// Five progressive illumination tiers matching the website's Classic Library
/// desk lamp (`off`, `waiting`, `lvl-1`..`lvl-4`).
enum AsbLampIllumination {
  off,
  waiting,
  lvl1,
  lvl2,
  lvl3,
  lvl4,
}

class AsbStreakNarrative {
  const AsbStreakNarrative({
    required this.streakDays,
    required this.longestStreakDays,
    required this.previousBestStreak,
    required this.readToday,
    required this.isNewPeak,
    required this.illumination,
    required this.heading,
    required this.badge,
    required this.subtitle,
    required this.profileTitle,
    required this.profileSubtitle,
    required this.weekDotsActive,
    required this.todayWeekIndex,
  });

  final int streakDays;
  final int longestStreakDays;
  final int previousBestStreak;
  final bool readToday;
  final bool isNewPeak;
  final AsbLampIllumination illumination;
  final String heading;
  final String badge;
  final String subtitle;
  final String profileTitle;
  final String profileSubtitle;
  final List<bool> weekDotsActive;
  final int todayWeekIndex;
}

String _localDayKey(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime? _parseDayKey(String key) {
  final parts = key.split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// Computes unified Persian copy and lamp state from active-day counts keyed
/// by local `yyyy-MM-dd`. Matches the website's `computeStreakInfo` 1:1.
AsbStreakNarrative computeStreakNarrative({
  required Map<String, int> activityByDay,
  DateTime? now,
}) {
  final clock = now ?? DateTime.now();
  final today = DateTime(clock.year, clock.month, clock.day);
  final activeKeys = <String>{
    for (final e in activityByDay.entries)
      if (e.value > 0) e.key,
  };
  final readToday = activeKeys.contains(_localDayKey(today));

  var streak = 0;
  final streakKeys = <String>{};
  var previousBest = 0;

  if (activeKeys.isNotEmpty) {
    var cursor = readToday
        ? today
        : DateTime(today.year, today.month, today.day - 1);
    while (activeKeys.contains(_localDayKey(cursor))) {
      streak += 1;
      streakKeys.add(_localDayKey(cursor));
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    final priorDays = <DateTime>[
      for (final k in activeKeys)
        if (!streakKeys.contains(k)) ?_parseDayKey(k),
    ]..sort();

    if (priorDays.isNotEmpty) {
      var run = 1;
      previousBest = 1;
      for (var i = 1; i < priorDays.length; i++) {
        final expectedNext = DateTime(
          priorDays[i - 1].year,
          priorDays[i - 1].month,
          priorDays[i - 1].day + 1,
        );
        run = expectedNext == priorDays[i] ? run + 1 : 1;
        if (run > previousBest) previousBest = run;
      }
    }
  }

  final longest = streak > previousBest ? streak : previousBest;
  final isNewPeak =
      readToday && streak > 1 && previousBest >= 2 && streak > previousBest;

  AsbLampIllumination illumination;
  if (streak > 0 && !readToday) {
    illumination = AsbLampIllumination.waiting;
  } else if (streak >= 14 || isNewPeak) {
    illumination = AsbLampIllumination.lvl4;
  } else if (streak >= 7) {
    illumination = AsbLampIllumination.lvl3;
  } else if (streak >= 3) {
    illumination = AsbLampIllumination.lvl2;
  } else if (streak >= 1) {
    illumination = AsbLampIllumination.lvl1;
  } else {
    illumination = AsbLampIllumination.off;
  }

  var heading = 'آماده‌ی آغاز';
  var badge = 'گام نخست';
  var subtitle =
      'امروز با چند دقیقه مطالعه، نخستین روز روشن این هفته را بسازید.';
  var profileTitle = 'چراغ مطالعه آماده‌ی آغاز';
  var profileSubtitle = 'امروز نخستین روز روشن این هفته را بسازید';

  if (streak > 0) {
    final faStreak = PersianUtils.toPersianDigits(streak);
    heading = '$faStreak روز پیوسته';
    profileTitle = '$faStreak روز پیوسته';

    if (!readToday) {
      badge = 'منتظر امروز';
      subtitle =
          'تا امشب فرصت دارید با خواندن چند صفحه، پیوستگی $faStreak روزه‌تان را زنده نگه دارید.';
      profileSubtitle = 'چراغ منتظر مطالعه‌ی امروز شماست';
    } else if (isNewPeak) {
      final faPrev = PersianUtils.toPersianDigits(previousBest);
      badge = 'اوج تازه‌ی شما';
      subtitle =
          'بهترین پیوستگی پیشینتان ($faPrev روز) را پشت‌سر گذاشتید؛ درخشان‌ترین دوره‌ی مطالعه‌ی شماست.';
      profileSubtitle = 'اوج تازه‌ی شما — عبور از $faPrev روز';
    } else if (streak == 1) {
      badge = 'چراغ روشن شد';
      subtitle = 'امروز چراغ مطالعه‌تان روشن شد؛ فردا روز دوم را بسازید.';
      profileSubtitle = 'امروز چراغ مطالعه‌تان روشن شد';
    } else if (streak < 7) {
      final faNext = PersianUtils.toPersianDigits(streak + 1);
      badge = 'در مسیر عادت';
      subtitle =
          '$faStreak روز پیاپی همراه کتاب بوده‌اید؛ فردا گام $faNext را بردارید.';
      profileSubtitle = 'در مسیر عادت — گام بعدی روز $faNext';
    } else if (streak < 15) {
      final faNext = PersianUtils.toPersianDigits(streak + 1);
      badge = 'هفته‌ی طلایی';
      subtitle =
          'در هر هفت روز این هفته مطالعه داشته‌اید؛ فردا گام $faNext را بردارید.';
      profileSubtitle = 'هفته‌ی طلایی پیوستگی شما روشن است';
    } else {
      badge = 'پیوستگی درخشان';
      subtitle =
          'عادت کتاب‌خوانی در شما ریشه دوانده‌است؛ مسیرتان پیوسته و پُرثمر است.';
      profileSubtitle = 'عادت کتاب‌خوانی در شما ریشه دوانده‌است';
    }
  }

  // Sat (0) .. Fri (6) matching JS `(Date.getDay() + 1) % 7`
  final todayWeekIndex = (today.weekday + 1) % 7;
  final saturday = DateTime(today.year, today.month, today.day - todayWeekIndex);
  final weekDotsActive = List<bool>.generate(7, (i) {
    final day = DateTime(saturday.year, saturday.month, saturday.day + i);
    return activeKeys.contains(_localDayKey(day));
  });

  return AsbStreakNarrative(
    streakDays: streak,
    longestStreakDays: longest,
    previousBestStreak: previousBest,
    readToday: readToday,
    isNewPeak: isNewPeak,
    illumination: illumination,
    heading: heading,
    badge: badge,
    subtitle: subtitle,
    profileTitle: profileTitle,
    profileSubtitle: profileSubtitle,
    weekDotsActive: weekDotsActive,
    todayWeekIndex: todayWeekIndex,
  );
}

/// Classic Library Brass Desk Lamp (`چراغ کلاسیک کتابخانه`) with progressive
/// smooth gradient illumination and breathing light beam.
class AsbReadingLamp extends StatefulWidget {
  const AsbReadingLamp({
    super.key,
    required this.illumination,
    this.size = 72,
  });

  final AsbLampIllumination illumination;
  final double size;

  @override
  State<AsbReadingLamp> createState() => _AsbReadingLampState();
}

class _AsbReadingLampState extends State<AsbReadingLamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _idleTimer;
  bool _started = false;
  bool _disposed = false;

  bool get _shouldAnimate =>
      widget.illumination != AsbLampIllumination.off &&
      !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _durationFor(widget.illumination),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            !_disposed &&
            mounted &&
            _shouldAnimate) {
          _scheduleNextCycle();
        }
      });
  }

  Duration _durationFor(AsbLampIllumination tier) =>
      tier == AsbLampIllumination.waiting
          ? const Duration(milliseconds: 2200)
          : const Duration(milliseconds: 2600);

  void _scheduleNextCycle() {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(milliseconds: 900), () {
      if (_disposed || !mounted || !_shouldAnimate) return;
      _controller.forward(from: 0.0);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant AsbReadingLamp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.illumination != widget.illumination) {
      _controller.duration = _durationFor(widget.illumination);
    }
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_shouldAnimate) {
      if (!_started) {
        _started = true;
        _controller.forward(from: 0.0);
      }
    } else {
      _idleTimer?.cancel();
      _idleTimer = null;
      _controller.stop();
      _controller.value = 0.0;
      _started = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _idleTimer?.cancel();
    _idleTimer = null;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final pulse = math.sin(math.pi * _controller.value);
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _AsbClassicLampPainter(
              illumination: widget.illumination,
              pulse: pulse,
              isDark: isDark,
            ),
          );
        },
      ),
    );
  }
}

class _AsbClassicLampPainter extends CustomPainter {
  const _AsbClassicLampPainter({
    required this.illumination,
    required this.pulse,
    required this.isDark,
  });

  final AsbLampIllumination illumination;
  final double pulse;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 80.0;
    canvas.save();
    canvas.scale(scale, scale);

    final isOff = illumination == AsbLampIllumination.off;
    final isWait = illumination == AsbLampIllumination.waiting;

    final coneBase = switch (illumination) {
      AsbLampIllumination.lvl4 => 0.64,
      AsbLampIllumination.lvl3 => 0.50,
      AsbLampIllumination.lvl2 => 0.36,
      AsbLampIllumination.lvl1 => 0.22,
      AsbLampIllumination.waiting || AsbLampIllumination.off => 0.0,
    };
    final poolBase = switch (illumination) {
      AsbLampIllumination.lvl4 => 0.60,
      AsbLampIllumination.lvl3 => 0.46,
      AsbLampIllumination.lvl2 => 0.32,
      AsbLampIllumination.lvl1 => 0.18,
      AsbLampIllumination.waiting || AsbLampIllumination.off => 0.0,
    };
    final rimOpacity = switch (illumination) {
      AsbLampIllumination.lvl4 => 0.85,
      AsbLampIllumination.lvl3 => 0.68,
      AsbLampIllumination.lvl2 => 0.50,
      AsbLampIllumination.lvl1 || AsbLampIllumination.waiting => 0.34,
      AsbLampIllumination.off => 0.20,
    };

    final breathFactor = 0.88 + pulse * 0.22;
    final coneOpacity = (coneBase * breathFactor).clamp(0.0, 0.92);
    final poolOpacity = (poolBase * breathFactor).clamp(0.0, 0.90);

    final brassA = isOff ? const Color(0xFF757168) : const Color(0xFFFCE397);
    final brassB = isOff ? const Color(0xFF58544D) : const Color(0xFFE5A930);
    final brassC = isOff ? const Color(0xFF3E3C37) : const Color(0xFF8E5F06);

    final brassPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(18, 16),
        const Offset(56, 67),
        [brassA, brassB, brassC],
        const [0.0, 0.48, 1.0],
      );

    // 1. Subtle desk horizon baseline
    final baselineColor = isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.black.withValues(alpha: 0.16);
    canvas.drawLine(
      const Offset(14, 67),
      const Offset(66, 67),
      Paint()
        ..color = baselineColor
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round,
    );

    // 2. Smooth desk pool + diagonal warm light beam (un-blurred clean gradient)
    if (!isOff && !isWait) {
      final poolRect = Rect.fromCenter(
        center: const Offset(35, 66.5),
        width: 46,
        height: 9.6,
      );
      final poolPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFCE397).withValues(alpha: poolOpacity),
            const Color(0xFFE5A930).withValues(alpha: poolOpacity * 0.25),
            const Color(0xFFE5A930).withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.70, 1.0],
        ).createShader(poolRect);
      canvas.drawOval(poolRect, poolPaint);

      final conePath = Path()
        ..moveTo(21, 35)
        ..lineTo(11, 66.5)
        ..quadraticBezierTo(35, 70.5, 59, 66.5)
        ..lineTo(51, 35)
        ..close();
      final conePaint = Paint()
        ..shader = ui.Gradient.linear(
          const Offset(36, 35),
          const Offset(36, 67),
          [
            const Color(0xFFFFEBA8).withValues(alpha: coneOpacity),
            const Color(0xFFE5A930).withValues(alpha: coneOpacity * 0.32),
            const Color(0xFFE5A930).withValues(alpha: 0.0),
          ],
          const [0.0, 0.55, 1.0],
        );
      canvas.drawPath(conePath, conePaint);
    }

    // 3. Soft bulb glow in waiting mode
    if (isWait) {
      final waitRect = Rect.fromCenter(
        center: const Offset(36, 39),
        width: 28,
        height: 16,
      );
      final waitOpacity = 0.24 + pulse * 0.24;
      canvas.drawOval(
        waitRect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.2),
            colors: [
              const Color(0xFFFCE397).withValues(alpha: waitOpacity),
              const Color(0xFFE5A930).withValues(alpha: 0.0),
            ],
          ).createShader(waitRect),
      );
    }

    // 4. Weighted brass base + collar
    final basePath = Path()
      ..moveTo(30, 67)
      ..lineTo(56, 67)
      ..cubicTo(56, 63.8, 52, 62, 43, 62)
      ..cubicTo(34, 62, 30, 63.8, 30, 67)
      ..close();
    canvas.drawPath(basePath, brassPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(37, 58.8, 12, 3.4),
        const Radius.circular(1.4),
      ),
      brassPaint,
    );

    // 5. Gooseneck curved brass neck + finial screw knob
    final neckPath = Path()
      ..moveTo(43, 59.5)
      ..cubicTo(43, 46, 53, 38, 50.5, 24)
      ..cubicTo(49.5, 18, 43.5, 14.5, 36.5, 17);
    canvas.drawPath(
      neckPath,
      Paint()
        ..shader = brassPaint.shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(36.5, 17), 2.1, brassPaint);

    // 6. Shade dark cavity + bulb
    final cavityPath = Path()
      ..moveTo(20, 35)
      ..cubicTo(30, 32.5, 42, 32.5, 52, 35)
      ..cubicTo(45, 38.5, 28, 38.5, 20, 35)
      ..close();
    canvas.drawPath(cavityPath, Paint()..color = const Color(0xFF23190B));

    final bulbRect = Rect.fromCenter(
      center: const Offset(36, 35.6),
      width: 12.4,
      height: 6.0,
    );
    if (isOff) {
      canvas.drawOval(
        bulbRect,
        Paint()..color = const Color(0xFF48453E).withValues(alpha: 0.65),
      );
    } else {
      final bulbAlpha = isWait ? (0.48 + pulse * 0.34) : 1.0;
      canvas.drawOval(
        bulbRect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, -0.3),
            colors: [
              const Color(0xFFFFFBE8).withValues(alpha: bulbAlpha),
              const Color(0xFFF6B933).withValues(alpha: bulbAlpha),
              const Color(0xFFA66E06).withValues(alpha: 0.25 * bulbAlpha),
            ],
            stops: const [0.0, 0.70, 1.0],
          ).createShader(bulbRect),
      );
    }

    // 7. Signature brass pull-chain + pearl bead
    canvas.drawLine(
      const Offset(46, 35),
      const Offset(46, 42.5),
      Paint()
        ..color = brassA
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(46, 43.3),
      1.6,
      Paint()..color = brassA,
    );

    // 8. Lampshade dome + specular highlight
    final shadePath = Path()
      ..moveTo(17.5, 35)
      ..cubicTo(19, 22, 28.5, 16, 38.5, 16)
      ..cubicTo(46.5, 16, 53.5, 21, 55, 32.5)
      ..lineTo(52.5, 35.2)
      ..cubicTo(42.5, 32.5, 28.5, 32.5, 17.5, 35)
      ..close();
    canvas.drawPath(shadePath, brassPaint);

    final rimPath = Path()
      ..moveTo(22.5, 27.5)
      ..cubicTo(25, 21.5, 30.2, 18.5, 36, 18.2);
    canvas.drawPath(
      rimPath,
      Paint()
        ..color = const Color(0xFFFFF8E2).withValues(alpha: rimOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AsbClassicLampPainter oldDelegate) =>
      oldDelegate.illumination != illumination ||
      oldDelegate.pulse != pulse ||
      oldDelegate.isDark != isDark;
}
