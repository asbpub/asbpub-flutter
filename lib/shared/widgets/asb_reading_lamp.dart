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
            painter: _AsbArchitectLampPainter(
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

class _AsbArchitectLampPainter extends CustomPainter {
  const _AsbArchitectLampPainter({
    required this.illumination,
    required this.pulse,
    required this.isDark,
  });

  final AsbLampIllumination illumination;
  final double pulse;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 84.0;
    canvas.save();
    canvas.scale(scale, scale);

    final isOff = illumination == AsbLampIllumination.off;
    final isWait = illumination == AsbLampIllumination.waiting;

    final coneBase = switch (illumination) {
      AsbLampIllumination.lvl4 => 0.56,
      AsbLampIllumination.lvl3 => 0.44,
      AsbLampIllumination.lvl2 => 0.34,
      AsbLampIllumination.lvl1 => 0.24,
      AsbLampIllumination.waiting || AsbLampIllumination.off => 0.0,
    };
    final poolBase = switch (illumination) {
      AsbLampIllumination.lvl4 => 0.52,
      AsbLampIllumination.lvl3 => 0.40,
      AsbLampIllumination.lvl2 => 0.30,
      AsbLampIllumination.lvl1 => 0.20,
      AsbLampIllumination.waiting || AsbLampIllumination.off => 0.0,
    };
    final breathFactor = 0.88 + pulse * 0.22;
    final coneOpacity = (coneBase * breathFactor).clamp(0.0, 0.88);
    final poolOpacity = (poolBase * breathFactor).clamp(0.0, 0.86);

    // Distinct Light (daytime charcoal-bronze + gold beam) vs Dark (antique brass)
    final armA = isOff
        ? const Color(0xFF7E7970)
        : (isDark ? const Color(0xFFFCE397) : const Color(0xFF5A4B38));
    final armB = isOff
        ? const Color(0xFF5E5A53)
        : (isDark ? const Color(0xFFE5A930) : const Color(0xFF382E22));
    final armC = isOff
        ? const Color(0xFF3B3935)
        : (isDark ? const Color(0xFF8A5D06) : const Color(0xFF1E1812));

    final jointFill = isOff
        ? const Color(0xFF3A3732)
        : (isDark ? const Color(0xFF231D15) : const Color(0xFFF3EFE3));
    final jointRing = isOff
        ? const Color(0xFF6D685E)
        : (isDark ? const Color(0xFFE5A930) : const Color(0xFFB67F00));

    final beamA = isDark ? const Color(0xFFFFEBA8) : const Color(0xFFE3A714);
    final beamB = isDark ? const Color(0xFFE5A930) : const Color(0xFFC48900);
    final poolA = isDark ? const Color(0xFFFCE397) : const Color(0xFFE5A91A);
    final poolB = isDark ? const Color(0xFFE5A930) : const Color(0xFFB87E00);

    final bookFill = isOff
        ? const Color(0xFF7E7970).withValues(alpha: 0.26)
        : (isDark ? const Color(0xFFF3EFE3) : Colors.white);
    final bookStroke = isOff
        ? const Color(0xFF6D685E)
        : (isDark ? const Color(0xFFC99118) : const Color(0xFF8A6208));

    final armPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(22, 16),
        const Offset(68, 69),
        [armA, armB, armC],
        const [0.0, 0.52, 1.0],
      );

    // 1. Subtle desk horizon baseline + base contact shadow
    final horizonColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.black.withValues(alpha: 0.14);
    canvas.drawLine(
      const Offset(11, 70),
      const Offset(73, 70),
      Paint()
        ..color = horizonColor
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(59, 70), width: 26, height: 4.8),
      Paint()
        ..color = isDark
            ? Colors.black.withValues(alpha: 0.32)
            : const Color(0xFF19140E).withValues(alpha: 0.14),
    );

    // 2. Smooth diagonal spotlight beam & desk pool
    if (!isOff && !isWait) {
      final poolRect = Rect.fromCenter(
        center: const Offset(28, 68.5),
        width: 44,
        height: 10,
      );
      canvas.drawOval(
        poolRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              poolA.withValues(alpha: poolOpacity),
              poolB.withValues(alpha: poolOpacity * 0.28),
              poolB.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.68, 1.0],
          ).createShader(poolRect),
      );

      final conePath = Path()
        ..moveTo(20.5, 33.5)
        ..lineTo(8.5, 67.5)
        ..quadraticBezierTo(28, 73, 48, 68)
        ..lineTo(35.5, 41.5)
        ..close();
      canvas.drawPath(
        conePath,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(28, 36),
            const Offset(29, 70),
            [
              beamA.withValues(alpha: coneOpacity),
              beamB.withValues(alpha: coneOpacity * 0.34),
              beamB.withValues(alpha: 0.0),
            ],
            const [0.0, 0.58, 1.0],
          ),
      );
    }

    // 3. Soft waiting standby halo under the shade
    if (isWait) {
      final waitRect = Rect.fromCenter(
        center: const Offset(29, 39.5),
        width: 24,
        height: 18,
      );
      final waitAlpha = 0.24 + pulse * 0.22;
      canvas.drawOval(
        waitRect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              beamA.withValues(alpha: waitAlpha),
              beamB.withValues(alpha: 0.0),
            ],
          ).createShader(waitRect),
      );
    }

    // 4. Open miniature book resting in the warm cone
    final bookPath = Path()
      ..moveTo(13.5, 65.8)
      ..quadraticBezierTo(20.5, 63, 27.5, 66)
      ..quadraticBezierTo(34.5, 63, 41.5, 65.8)
      ..lineTo(40, 69.2)
      ..quadraticBezierTo(33.8, 66.8, 27.5, 69.2)
      ..quadraticBezierTo(21.2, 66.8, 15, 69.2)
      ..close();
    canvas.drawPath(bookPath, Paint()..color = bookFill);
    canvas.drawPath(
      bookPath,
      Paint()
        ..color = bookStroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawLine(
      const Offset(27.5, 66),
      const Offset(27.5, 69.2),
      Paint()
        ..color = bookStroke
        ..strokeWidth = 0.9,
    );
    final pageLinesPaint = Paint()
      ..color = bookStroke.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(16.5, 66.2)
        ..quadraticBezierTo(21.2, 65.1, 25, 66.2),
      pageLinesPaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(30, 66.2)
        ..quadraticBezierTo(33.8, 65.1, 38.5, 66.2),
      pageLinesPaint,
    );

    // 5. Stepped base & articulated twin arms with precision circular joints
    final basePath = Path()
      ..moveTo(47, 69.5)
      ..lineTo(71, 69.5)
      ..cubicTo(71, 65.6, 66.5, 63.6, 59, 63.6)
      ..cubicTo(51.5, 63.6, 47, 65.6, 47, 69.5)
      ..close();
    canvas.drawPath(basePath, armPaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(53, 61.5, 12, 2.4),
        const Radius.circular(1.1),
      ),
      armPaint,
    );

    final strutsPath = Path()
      ..moveTo(59, 62.5)
      ..lineTo(66, 42)
      ..lineTo(43, 22);
    canvas.drawPath(
      strutsPath,
      Paint()
        ..shader = armPaint.shader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (final joint in const [
      (Offset(66, 42), 3.1),
      (Offset(43, 22), 2.8),
    ]) {
      canvas.drawCircle(joint.$1, joint.$2, Paint()..color = jointFill);
      canvas.drawCircle(
        joint.$1,
        joint.$2,
        Paint()
          ..color = jointRing
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // 6. Tilted bulb core inside conical shade
    final bulbAlpha = isOff ? 0.65 : (isWait ? (0.48 + pulse * 0.34) : 1.0);
    final bulbColor = isOff
        ? const Color(0xFF4A463E)
        : (isDark ? const Color(0xFFFFF7D6) : const Color(0xFFFFF2B8));
    canvas.save();
    canvas.translate(29, 36.6);
    canvas.rotate(-32 * math.pi / 180);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 11.0, height: 6.4),
      Paint()..color = bulbColor.withValues(alpha: bulbAlpha),
    );
    canvas.restore();

    // 7. Tapered conical shade & specular rim highlight
    final shadePath = Path()
      ..moveTo(43, 22)
      ..lineTo(34.5, 16.2)
      ..lineTo(19.2, 33)
      ..lineTo(36.2, 42.2)
      ..close();
    canvas.drawPath(shadePath, armPaint);

    canvas.drawLine(
      const Offset(35.2, 19.6),
      const Offset(23.5, 31.6),
      Paint()
        ..color = (isDark ? const Color(0xFFFFF8E1) : const Color(0xFFFFFAE8))
            .withValues(alpha: isOff ? 0.2 : (isDark ? 0.72 : 0.60))
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AsbArchitectLampPainter oldDelegate) =>
      oldDelegate.illumination != illumination ||
      oldDelegate.pulse != pulse ||
      oldDelegate.isDark != isDark;
}
