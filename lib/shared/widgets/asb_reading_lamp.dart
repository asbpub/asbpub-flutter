import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';

/// Five progressive seal tiers matching the website (`off`, `waiting`, `lvl-1`..`lvl-4`).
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

/// Computes normalized sweep fraction (`0.0` for 0, `1..6 -> n/7`, `7+ -> 1.0`).
double sealProgressForStreak(int streakDays) {
  if (streakDays <= 0) return 0.0;
  if (streakDays >= 7) return 1.0;
  return (streakDays / 7.0).clamp(0.0, 1.0);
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

/// Computes unified Persian copy and Numeral Seal state from active-day counts keyed
/// by local `yyyy-MM-dd`. Matches the website's `computeStreakInfo` / `computeProfileStreakState` 1:1.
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

  var heading = 'آغاز مطالعه';
  var badge = 'آماده';
  var subtitle =
      'امروز چند دقیقه‌ای بخوانید تا نخستین روز مطالعه‌تان ثبت شود.';
  var profileTitle = 'آغاز مطالعه';
  var profileSubtitle =
      'امروز چند دقیقه‌ای بخوانید تا نخستین روز مطالعه‌تان ثبت شود.';

  if (streak > 0) {
    final faStreak = PersianUtils.toPersianDigits(streak);
    final faNext = PersianUtils.toPersianDigits(streak + 1);

    if (!readToday) {
      heading = '$faStreak روز پیاپی';
      profileTitle = '$faStreak روز پیاپی';
      badge = 'نوبت امروز';
      subtitle =
          'امروز هنوز نخوانده‌اید؛ با چند دقیقه مطالعه، امروز روز $faNext ثبت می‌شود.';
      profileSubtitle = subtitle;
    } else if (streak == 1) {
      heading = 'روز نخست';
      profileTitle = 'روز نخست';
      badge = 'ثبت شد';
      subtitle = 'مطالعه‌ی امروزتان ثبت شد؛ فردا هم سری به اسب بزنید.';
      profileSubtitle = subtitle;
    } else if (streak < 7) {
      heading = '$faStreak روز پیاپی';
      profileTitle = '$faStreak روز پیاپی';
      badge = 'در جریان';
      subtitle = '$faStreak روز است که هر روز می‌خوانید.';
      profileSubtitle = subtitle;
    } else if (streak == 7) {
      heading = '۷ روز پیاپی';
      profileTitle = '۷ روز پیاپی';
      badge = 'یک هفته';
      subtitle =
          'هفت روز پیاپی خوانده‌اید و یک هفته‌ی کامل کنار اسب بوده‌اید.';
      profileSubtitle = 'هفت روز پیاپی کنار اسب بوده‌اید.';
    } else if (streak < 15) {
      heading = '$faStreak روز پیاپی';
      profileTitle = '$faStreak روز پیاپی';
      badge = 'بیش از یک هفته';
      subtitle =
          '$faStreak روز است که هر روز می‌خوانید و اسب بخشی از روزمرگی‌تان شده‌است.';
      profileSubtitle = subtitle;
    } else {
      heading = '$faStreak روز پیاپی';
      profileTitle = '$faStreak روز پیاپی';
      badge = 'پایدار';
      subtitle =
          'عادت کتاب‌خوانی در شما ریشه دوانده‌است؛ مسیرتان پیوسته و پُرثمر است.';
      profileSubtitle = 'عادت کتاب‌خوانی در شما ریشه دوانده‌است.';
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

/// Elevated Editorial Numeral Seal & Progress Ring matching Website `renderStreakSealSvg` 1:1.
class AsbReadingLamp extends StatefulWidget {
  const AsbReadingLamp({
    super.key,
    required this.illumination,
    this.size = 84,
    this.streakDays = 0,
    this.isNewPeak = false,
    this.compact = false,
  });

  final AsbLampIllumination illumination;
  final double size;
  final int streakDays;
  final bool isNewPeak;
  final bool compact;

  @override
  State<AsbReadingLamp> createState() => _AsbReadingLampState();
}

typedef AsbStreakSeal = AsbReadingLamp;

class _AsbReadingLampState extends State<AsbReadingLamp>
    with TickerProviderStateMixin {
  late final AnimationController _sweepController;
  late final AnimationController _pulseController;
  bool _reduceMotion = false;

  int get _effectiveStreak {
    if (widget.streakDays > 0) return widget.streakDays;
    return switch (widget.illumination) {
      AsbLampIllumination.off => 0,
      AsbLampIllumination.lvl1 => 1,
      AsbLampIllumination.lvl2 => 3,
      AsbLampIllumination.lvl3 => 7,
      AsbLampIllumination.lvl4 => 14,
      AsbLampIllumination.waiting => 1,
    };
  }

  @override
  void initState() {
    super.initState();
    _sweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _syncAnimations(initial: !_sweepController.isCompleted);
  }

  @override
  void didUpdateWidget(covariant AsbReadingLamp oldWidget) {
    super.didUpdateWidget(oldWidget);
    final streakChanged = oldWidget.streakDays != widget.streakDays ||
        oldWidget.illumination != widget.illumination;
    _syncAnimations(initial: streakChanged);
  }

  void _syncAnimations({required bool initial}) {
    if (_reduceMotion) {
      _sweepController.value = 1.0;
      _pulseController.stop();
      _pulseController.value = 0.0;
      return;
    }

    if (widget.illumination == AsbLampIllumination.off || _effectiveStreak == 0) {
      _sweepController.value = 1.0;
    } else if (initial) {
      _sweepController.forward(from: 0.0);
    }

    if (widget.illumination == AsbLampIllumination.waiting) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
    } else {
      _pulseController.stop();
      _pulseController.value = 0.0;
    }
  }

  @override
  void dispose() {
    _sweepController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final streak = _effectiveStreak;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: Listenable.merge([_sweepController, _pulseController]),
        builder: (context, _) {
          final sweepT = Curves.easeOutCubic.transform(_sweepController.value);
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _AsbEditorialSealPainter(
              streakDays: streak,
              illumination: widget.illumination,
              isNewPeak: widget.isNewPeak,
              compact: widget.compact || widget.size <= 60,
              isDark: isDark,
              sweepT: sweepT,
              pulseT: _pulseController.value,
            ),
          );
        },
      ),
    );
  }
}

class _AsbEditorialSealPainter extends CustomPainter {
  const _AsbEditorialSealPainter({
    required this.streakDays,
    required this.illumination,
    required this.isNewPeak,
    required this.compact,
    required this.isDark,
    required this.sweepT,
    required this.pulseT,
  });

  final int streakDays;
  final AsbLampIllumination illumination;
  final bool isNewPeak;
  final bool compact;
  final bool isDark;
  final double sweepT;
  final double pulseT;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 88.0;
    canvas.save();
    canvas.scale(scale, scale);

    const center = Offset(44, 44);
    final isOff = illumination == AsbLampIllumination.off || streakDays <= 0;
    final isWait = illumination == AsbLampIllumination.waiting;
    final isPeakOrFull = !isOff && (streakDays >= 7 || isNewPeak);

    final targetProgress = isOff ? 0.0 : sealProgressForStreak(streakDays);
    final drawnProgress = (targetProgress * sweepT).clamp(0.0, 1.0);

    // Pure Asb brand tokens ONLY
    final faceA = isDark ? const Color(0xFF2A2A2A) : AsbColors.lightSurface;
    final faceB = isDark ? AsbColors.darkSurface : AsbColors.lightBody;
    final surfaceBg = isDark ? AsbColors.darkSurface : AsbColors.lightSurface;
    final trackCol = isDark ? AsbColors.darkBorder : AsbColors.lightBorder;
    final goldA = isDark ? AsbColors.ochre : AsbColors.ochreHover;
    final goldB = isDark ? AsbColors.foldDark : AsbColors.ochre;
    final numCol = isOff
        ? (isDark ? AsbColors.darkTextSecondary : AsbColors.lightTextSecondary)
        : (isPeakOrFull
            ? goldB
            : (isDark ? AsbColors.darkTextPrimary : AsbColors.lightTextPrimary));
    final subCol =
        isDark ? AsbColors.darkTextSecondary : AsbColors.lightTextSecondary;

    // 1. Subtle outer hairline ring (r = 41)
    canvas.drawCircle(
      center,
      41,
      Paint()
        ..color = (isOff ? trackCol : goldA).withValues(alpha: isOff ? 0.45 : 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );

    // 2. Recessed satin dial face (r = 34)
    canvas.drawCircle(
      center,
      34,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(44, 40),
          36,
          [faceA, faceB],
        ),
    );
    if (isPeakOrFull) {
      canvas.drawCircle(
        center,
        compact ? 32.4 : 32.6,
        Paint()
          ..color = goldB.withValues(alpha: 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // 3. Precision micro-ticks (8 for compact <= 60px, 12 for 84px hero)
    final tickCount = compact ? 8 : 12;
    for (var k = 0; k < tickCount; k++) {
      final ang = (-90.0 + k * (360.0 / tickCount)) * math.pi / 180.0;
      final isCard = !compact && (k % 3 == 0);
      final rIn = compact ? 30.2 : (isCard ? 29.8 : 30.8);
      final rOut = compact ? 32.8 : 33.0;
      final p1 = Offset(44 + rIn * math.cos(ang), 44 + rIn * math.sin(ang));
      final p2 = Offset(44 + rOut * math.cos(ang), 44 + rOut * math.sin(ang));
      final litTick = !isOff && (targetProgress >= 1 || (k / tickCount) < targetProgress);
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = (litTick ? goldB : trackCol)
              .withValues(alpha: litTick ? (isWait ? 0.65 : 0.88) : 0.45)
          ..strokeWidth = compact ? 1.2 : (isCard ? 1.35 : 0.95)
          ..strokeCap = StrokeCap.round,
      );
    }

    // 4. Base track circle (r = 37)
    const arcR = 37.0;
    final trackStrokeW = isOff ? (compact ? 2.6 : 2.4) : (compact ? 3.6 : 3.2);
    if (isOff) {
      const dashCount = 29;
      final stepAngle = (2 * math.pi) / dashCount;
      final dashSweep = stepAngle * 0.44;
      final dashPaint = Paint()
        ..color = trackCol.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = trackStrokeW
        ..strokeCap = StrokeCap.butt;
      final rect = Rect.fromCircle(center: center, radius: arcR);
      for (var i = 0; i < dashCount; i++) {
        canvas.drawArc(rect, -math.pi / 2 + i * stepAngle, dashSweep, false, dashPaint);
      }
    } else {
      canvas.drawCircle(
        center,
        arcR,
        Paint()
          ..color = trackCol.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = trackStrokeW,
      );
    }

    // 5. Metallic brand-gold sweep arc (12 o'clock clockwise)
    final arcOpacity = isWait ? (0.45 + 0.40 * math.sin(pulseT * math.pi)) : 1.0;
    if (drawnProgress > 0) {
      final arcRect = Rect.fromCircle(center: center, radius: arcR);
      final sweepAngle = drawnProgress * 2 * math.pi;
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = compact ? 3.8 : 3.4
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          const Offset(14, 8),
          const Offset(74, 80),
          [
            goldA.withValues(alpha: arcOpacity),
            goldB.withValues(alpha: arcOpacity),
          ],
        );
      if (drawnProgress >= 0.999) {
        canvas.drawCircle(center, arcR, arcPaint);
      } else {
        canvas.drawArc(arcRect, -math.pi / 2, sweepAngle, false, arcPaint);
      }
    }

    // 6. Leading jewel dot on partial arc
    if (!isOff && drawnProgress > 0.02 && drawnProgress < 0.995) {
      final theta = -math.pi / 2 + drawnProgress * 2 * math.pi;
      final tip = Offset(44 + arcR * math.cos(theta), 44 + arcR * math.sin(theta));
      canvas.drawCircle(
        tip,
        2.8,
        Paint()..color = goldB.withValues(alpha: arcOpacity),
      );
      canvas.drawCircle(
        tip,
        2.8,
        Paint()
          ..color = surfaceBg
          ..style = PaintingStyle.stroke
          ..strokeWidth = compact ? 1.4 : 1.3,
      );
    }

    // 7. 12-o'clock crown lozenge
    final crown = Path()
      ..moveTo(44, 2.2)
      ..lineTo(46.4, 4.6)
      ..lineTo(44, 7.0)
      ..lineTo(41.6, 4.6)
      ..close();
    canvas.drawPath(
      crown,
      Paint()
        ..color = (isOff ? trackCol : goldB).withValues(alpha: isOff ? 0.6 : 0.95),
    );

    // 8. Centered Persian numeral & micro-caption
    final numFont = compact
        ? (streakDays >= 100 ? 20.0 : (streakDays >= 10 ? 24.0 : 26.0))
        : (streakDays >= 100 ? 19.0 : (streakDays >= 10 ? 22.0 : 24.0));
    final numTp = TextPainter(
      text: TextSpan(
        text: PersianUtils.toPersianDigits(streakDays < 0 ? 0 : streakDays),
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontWeight: FontWeight.w600,
          fontSize: numFont,
          height: 1.0,
          color: numCol,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout();
    numTp.paint(
      canvas,
      Offset(44 - numTp.width / 2, (compact ? 42.0 : 42.5) - numTp.height / 2),
    );

    final capTp = TextPainter(
      text: TextSpan(
        text: isOff ? 'آغاز' : 'روز',
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontWeight: FontWeight.w500,
          fontSize: compact ? 11.0 : 10.2,
          height: 1.0,
          color: subCol,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout();
    capTp.paint(
      canvas,
      Offset(44 - capTp.width / 2, (compact ? 59.5 : 59.0) - capTp.height / 2),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AsbEditorialSealPainter oldDelegate) =>
      oldDelegate.streakDays != streakDays ||
      oldDelegate.illumination != illumination ||
      oldDelegate.isNewPeak != isNewPeak ||
      oldDelegate.compact != compact ||
      oldDelegate.isDark != isDark ||
      oldDelegate.sweepT != sweepT ||
      oldDelegate.pulseT != pulseT;
}
