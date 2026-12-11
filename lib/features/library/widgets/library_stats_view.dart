import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_reading_lamp.dart';
import '../library_service.dart';

enum _TrendRange { daily, weekly, monthly }

class LibraryStatsView extends StatefulWidget {
  const LibraryStatsView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;

  @override
  State<LibraryStatsView> createState() => _LibraryStatsViewState();
}

class _LibraryStatsViewState extends State<LibraryStatsView> {
  int _calOffset = 0;
  _TrendRange _trendRange = _TrendRange.daily;
  int _trendOffset = 0;
  int? _selectedTrendPoint;
  bool _timelineExpanded = false;

  static String _dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  static DateTime _midnight(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static String _formatSummaryDuration(int seconds) {
    if (seconds <= 0) return '۰ دقیقه';
    if (seconds < 60) return '${PersianUtils.toPersianDigits(seconds)} ثانیه';
    final m = (seconds / 60).round();
    if (m < 60) return '${PersianUtils.toPersianDigits(m)} دقیقه';
    final h = m ~/ 60;
    final rest = m % 60;
    return rest > 0
        ? '${PersianUtils.toPersianDigits(h)} ساعت و ${PersianUtils.toPersianDigits(rest)} دقیقه'
        : '${PersianUtils.toPersianDigits(h)} ساعت';
  }

  static String _exactDayDuration(int seconds) {
    if (seconds < 60) {
      return '${PersianUtils.toPersianDigits(seconds)} ثانیه مطالعه در این روز';
    }
    final m = (seconds / 60).round();
    if (m < 60) {
      return '${PersianUtils.toPersianDigits(m)} دقیقه مطالعه در این روز';
    }
    final h = m ~/ 60;
    final rest = m % 60;
    final txt = rest > 0
        ? '${PersianUtils.toPersianDigits(h)} ساعت و ${PersianUtils.toPersianDigits(rest)} دقیقه'
        : '${PersianUtils.toPersianDigits(h)} ساعت';
    return '$txt مطالعه در این روز';
  }

  Set<String> _allFinishedDays(List<LibraryActivityEvent> events) {
    final set = widget.snapshot.finishedDaysSet();
    for (final ev in events) {
      if (ev.type == 'read' && ev.percentage >= 100) {
        final dt = PersianUtils.parseTehranDate(ev.dateIso);
        if (dt != null) set.add(_dayKey(dt));
      }
    }
    return set;
  }

  Future<void> _openDayDetail(
    String dayIso,
    DateTime date,
    List<LibraryActivityEvent> allEvents,
  ) async {
    final works = <String, _DayWorkEntry>{};
    _DayWorkEntry workFor(String slug) =>
        works.putIfAbsent(slug, () => _DayWorkEntry(slug: slug));

    for (final r in widget.snapshot.readingDays) {
      final rDt = PersianUtils.parseTehranDate(r.dayIso);
      if (rDt == null || _dayKey(rDt) != dayIso) continue;
      final item = workFor(r.contentSlug);
      item.seconds += r.seconds;
      if (r.finished) item.finished = true;
    }

    var marks = 0;
    for (final ev in allEvents) {
      final evDt = PersianUtils.parseTehranDate(ev.dateIso);
      if (evDt == null || _dayKey(evDt) != dayIso) continue;
      if (ev.type == 'note' || ev.type == 'highlight') {
        marks += 1;
      } else if (ev.type == 'read' && ev.slug.isNotEmpty) {
        final item = workFor(ev.slug);
        if (ev.percentage >= 100) item.finished = true;
      }
    }

    final list = works.values.toList(growable: false)
      ..sort((a, b) => b.seconds.compareTo(a.seconds));
    final totalSec = list.fold<int>(0, (sum, w) => sum + w.seconds);
    final maxWorkSec = list.fold<int>(60, (m, w) => w.seconds > m ? w.seconds : m);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final palette = ctx.asb;
        final maxH = MediaQuery.sizeOf(ctx).height * 0.82;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              // Strictly solid opaque surface per design spec.
              color: palette.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              border: Border.all(color: palette.border),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                PersianUtils.formatJalaliDate(date),
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (totalSec > 0) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'مجموع مطالعه‌ی شما در این روز: ${_formatSummaryDuration(totalSec)}',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 12.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'بستن',
                          onPressed: () => Navigator.of(ctx).pop(),
                          style: IconButton.styleFrom(
                            backgroundColor: palette.surfaceAlt,
                            side: BorderSide(color: palette.border),
                          ),
                          icon: AsbSvgIcon(
                            AsbIcons.close,
                            size: 16,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: palette.border),
                  Flexible(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Scrollbar(
                        thumbVisibility: list.length > 4,
                        thickness: 6,
                        radius: const Radius.circular(999),
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (totalSec > 0)
                                    _DaySummaryChip(
                                      value: _formatSummaryDuration(totalSec),
                                      label: 'زمان این روز',
                                      highlighted: true,
                                    ),
                                  _DaySummaryChip(
                                    value:
                                        '${PersianUtils.toPersianDigits(list.length)} اثر',
                                    label: 'آثار این روز',
                                  ),
                                  if (marks > 0)
                                    _DaySummaryChip(
                                      value:
                                          '${PersianUtils.toPersianDigits(marks)} مورد',
                                      label: 'یادداشت و برجسته',
                                    ),
                                ],
                              ),
                              if (list.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(
                                  'آثار این روز',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (var i = 0; i < list.length; i++) ...[
                                  _DayWorkTile(
                                    entry: list[i],
                                    work: widget.bookBySlug[list[i].slug],
                                    maxSeconds: maxWorkSec,
                                    durationLabel:
                                        _exactDayDuration(list[i].seconds),
                                    onTap: () {
                                      Navigator.of(ctx).pop();
                                      context.push('/work/${list[i].slug}');
                                    },
                                  ),
                                  if (i != list.length - 1)
                                    Divider(height: 18, color: palette.border),
                                ],
                              ] else ...[
                                const SizedBox(height: 20),
                                Center(
                                  child: Text(
                                    'در این روز اثری ثبت نشده‌است.',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 13,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<_TrendPoint> _buildTrendPoints({
    required DateTime today,
    required Map<String, int> secondsByDay,
    required Map<String, int> counts,
  }) {
    final points = <_TrendPoint>[];
    if (_trendRange == _TrendRange.daily) {
      final endDay = DateTime(today.year, today.month, today.day - _trendOffset * 7);
      for (var i = 6; i >= 0; i--) {
        final d = DateTime(endDay.year, endDay.month, endDay.day - i);
        final k = _dayKey(d);
        final sec = secondsByDay[k] ?? 0;
        final j = PersianUtils.toJalali(d);
        final wdIdx = (d.weekday + 1) % 7;
        points.add(
          _TrendPoint(
            label:
                '${PersianUtils.jalaliWeekdayShorts[wdIdx]} ${PersianUtils.toPersianDigits(j.day)}',
            fullLabel: PersianUtils.formatJalaliDate(d),
            valMin: sec / 60.0,
            seconds: sec,
            dayKey: k,
            date: d,
            clickable: sec > 0 || (counts[k] ?? 0) > 0,
          ),
        );
      }
    } else if (_trendRange == _TrendRange.weekly) {
      final todaySatOffset = (today.weekday + 1) % 7;
      final endSat = DateTime(
        today.year,
        today.month,
        today.day - todaySatOffset - _trendOffset * 49,
      );
      for (var w = 6; w >= 0; w--) {
        final ws = DateTime(endSat.year, endSat.month, endSat.day - w * 7);
        var wkSec = 0;
        for (var i = 0; i < 7; i++) {
          final dt = DateTime(ws.year, ws.month, ws.day + i);
          wkSec += secondsByDay[_dayKey(dt)] ?? 0;
        }
        final rawWe = DateTime(ws.year, ws.month, ws.day + 6);
        final we = rawWe.isAfter(today) ? today : rawWe;
        final js = PersianUtils.toJalali(ws);
        final je = PersianUtils.toJalali(we);
        points.add(
          _TrendPoint(
            label:
                '${PersianUtils.toPersianDigits(js.day)} تا ${PersianUtils.toPersianDigits(je.day)}',
            fullLabel:
                '${PersianUtils.formatJalaliMonthDay(ws)} تا ${PersianUtils.formatJalaliMonthDay(we)}',
            valMin: (wkSec / 60.0).roundToDouble(),
            seconds: wkSec,
          ),
        );
      }
    } else {
      final nowJ = PersianUtils.toJalali(today);
      final totalMonthIndex = nowJ.year * 12 + (nowJ.month - 1) - _trendOffset * 6;
      for (var i = 5; i >= 0; i--) {
        final target = totalMonthIndex - i;
        final jy = target ~/ 12;
        final jm = (target % 12) + 1;
        final len = PersianUtils.jalaliMonthLength(jy, jm);
        var mSec = 0;
        for (var day = 1; day <= len; day++) {
          final g = PersianUtils.jalaliToGregorian(jy, jm, day);
          mSec += secondsByDay[_dayKey(g)] ?? 0;
        }
        points.add(
          _TrendPoint(
            label: PersianUtils.jalaliMonthNames[jm - 1],
            fullLabel: PersianUtils.formatJalaliMonthYear(jy, jm),
            valMin: (mSec / 60.0).roundToDouble(),
            seconds: mSec,
          ),
        );
      }
    }
    return points;
  }

  String _buildTrendPeriodTitle(DateTime today) {
    if (_trendRange == _TrendRange.daily) {
      final endDay = DateTime(today.year, today.month, today.day - _trendOffset * 7);
      final startDay = DateTime(endDay.year, endDay.month, endDay.day - 6);
      return '${PersianUtils.formatJalaliMonthDay(startDay)} تا ${PersianUtils.formatJalaliDate(endDay)}';
    }
    if (_trendRange == _TrendRange.weekly) {
      final todaySatOffset = (today.weekday + 1) % 7;
      final endSat = DateTime(
        today.year,
        today.month,
        today.day - todaySatOffset - _trendOffset * 49,
      );
      final firstWs = DateTime(endSat.year, endSat.month, endSat.day - 42);
      final rawLastWe = DateTime(endSat.year, endSat.month, endSat.day + 6);
      final lastWe = rawLastWe.isAfter(today) ? today : rawLastWe;
      return '${PersianUtils.formatJalaliMonthDay(firstWs)} تا ${PersianUtils.formatJalaliDate(lastWe)}';
    }
    final nowJ = PersianUtils.toJalali(today);
    final endTotal = nowJ.year * 12 + (nowJ.month - 1) - _trendOffset * 6;
    final startTotal = endTotal - 5;
    final firstMonth = PersianUtils.jalaliMonthNames[startTotal % 12];
    final lastMonth =
        PersianUtils.formatJalaliMonthYear(endTotal ~/ 12, (endTotal % 12) + 1);
    return '$firstMonth تا $lastMonth';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final snap = widget.snapshot;
    final counts = snap.activityCountByDay();
    final secondsMap = snap.secondsByDay();
    final allEvents = snap.buildTimelineEvents();
    final finishedDays = _allFinishedDays(allEvents);
    final totalMarks = snap.highlightsCount + snap.notesCount;
    final totalDays = counts.length;
    final today = _midnight(DateTime.now());
    final narrative = computeStreakNarrative(activityByDay: counts, now: today);

    final completedCount = snap.progressItems
        .where((p) => p.percentage >= 100 || p.isCompleted)
        .map((p) => p.slug)
        .toSet()
        .length;

    // Trend chart data
    final trendPoints = _buildTrendPoints(
      today: today,
      secondsByDay: secondsMap,
      counts: counts,
    );
    final trendTotalSec =
        trendPoints.fold<int>(0, (sum, p) => sum + p.seconds);
    final trendPeriodTitle = _buildTrendPeriodTitle(today);
    final trendSumLabel = switch (_trendRange) {
      _TrendRange.daily => _trendOffset == 0
          ? 'مجموع مطالعه‌ی ۷ روز اخیر'
          : 'مجموع مطالعه‌ی این بازه',
      _TrendRange.weekly => 'مجموع مطالعه‌ی ۷ هفته',
      _TrendRange.monthly => 'مجموع مطالعه‌ی ۶ ماه',
    };

    // Jalali calendar calculation
    final nowJ = PersianUtils.toJalali(today);
    final totalMonthIndex = nowJ.year * 12 + (nowJ.month - 1) - _calOffset;
    final jy = totalMonthIndex ~/ 12;
    final jm = (totalMonthIndex % 12) + 1;
    final monthDays = PersianUtils.jalaliMonthLength(jy, jm);
    final firstBlank = PersianUtils.jalaliWeekdayIndex(jy, jm, 1);
    final monthTitle = PersianUtils.formatJalaliMonthYear(jy, jm);

    final calendarCard = _IlluminatedCalendarCard(
      monthTitle: monthTitle,
      canNext: _calOffset > 0,
      canPrev: _calOffset < 24,
      onNext: () => setState(() => _calOffset = (_calOffset - 1).clamp(0, 24)),
      onPrev: () => setState(() => _calOffset = (_calOffset + 1).clamp(0, 24)),
      jy: jy,
      jm: jm,
      monthDays: monthDays,
      firstBlank: firstBlank,
      today: today,
      counts: counts,
      secondsByDay: secondsMap,
      finishedDays: finishedDays,
      onTapDay: (iso, dt) => _openDayDetail(iso, dt, allEvents),
    );

    final metricsGrid = Column(
      mainAxisSize: MainAxisSize.max,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _NumCard(
                  value: PersianUtils.toPersianDigits(narrative.longestStreakDays),
                  label: 'بیش‌ترین پیوستگی',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumCard(
                  value: PersianUtils.toPersianDigits(totalDays),
                  label: 'روز مطالعه',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: _NumCard(
                  value: PersianUtils.toPersianDigits(totalMarks),
                  label: 'یادداشت و برجسته',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumCard(
                  value: PersianUtils.toPersianDigits(completedCount),
                  label: 'اثر تمام‌شده',
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final stackedMetricsGrid = Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _NumCard(
                value: PersianUtils.toPersianDigits(narrative.longestStreakDays),
                label: 'بیش‌ترین پیوستگی',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _NumCard(
                value: PersianUtils.toPersianDigits(totalDays),
                label: 'روز مطالعه',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _NumCard(
                value: PersianUtils.toPersianDigits(totalMarks),
                label: 'یادداشت و برجسته',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _NumCard(
                value: PersianUtils.toPersianDigits(completedCount),
                label: 'اثر تمام‌شده',
              ),
            ),
          ],
        ),
      ],
    );

    final visibleEvents =
        _timelineExpanded ? allEvents : allEvents.take(6).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Hero Reading Lamp Banner + Always-visible 7-day weekly pill track
        _HeroLampBanner(
          narrative: narrative,
          today: today,
          counts: counts,
          onTapDay: (iso, dt) => _openDayDetail(iso, dt, allEvents),
        ),
        const SizedBox(height: 16),

        // 2. Daily / Weekly / Monthly Reading Trend Card
        _ReadingTrendCard(
          range: _trendRange,
          offset: _trendOffset,
          points: trendPoints,
          totalSeconds: trendTotalSec,
          summaryLabel: trendSumLabel,
          summaryValue: _formatSummaryDuration(trendTotalSec),
          periodTitle: trendPeriodTitle,
          selectedIndex: _selectedTrendPoint,
          onRangeChanged: (next) => setState(() {
            _trendRange = next;
            _trendOffset = 0;
            _selectedTrendPoint = null;
          }),
          onPrev: () => setState(() {
            _trendOffset = (_trendOffset + 1).clamp(0, 12);
            _selectedTrendPoint = null;
          }),
          onNext: () => setState(() {
            _trendOffset = (_trendOffset - 1).clamp(0, 12);
            _selectedTrendPoint = null;
          }),
          onTapPoint: (idx, pt) {
            if (_trendRange == _TrendRange.daily &&
                pt.clickable &&
                pt.dayKey != null &&
                pt.date != null) {
              _openDayDetail(pt.dayKey!, pt.date!, allEvents);
            } else {
              setState(() {
                _selectedTrendPoint = _selectedTrendPoint == idx ? null : idx;
              });
            }
          },
          formatDuration: _formatSummaryDuration,
        ),
        const SizedBox(height: 16),

        // 3. Responsive Calendar ("روزهای روشن") + 2x2 Metrics
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 700) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: calendarCard),
                    const SizedBox(width: 14),
                    Expanded(flex: 4, child: metricsGrid),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                calendarCard,
                const SizedBox(height: 12),
                stackedMetricsGrid,
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // 4. Recent Activities Timeline ("فعالیت‌های تازه")
        Row(
          children: [
            Text(
              'فعالیت‌های تازه',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const Spacer(),
            if (allEvents.length > 6)
              TextButton(
                onPressed: () =>
                    setState(() => _timelineExpanded = !_timelineExpanded),
                child: Text(
                  _timelineExpanded ? 'نمایش کم‌تر' : 'مشاهده‌ی همه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    color: palette.accentHover,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (visibleEvents.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Center(
              child: Text(
                'هنوز هیچ فعالیتی ثبت نشده‌است.',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  color: palette.textSecondary,
                ),
              ),
            ),
          )
        else
          for (var i = 0; i < visibleEvents.length; i++) ...[
            _ActivityEventRow(
              event: visibleEvents[i],
              work: widget.bookBySlug[visibleEvents[i].slug],
              onTap: () => context.push('/work/${visibleEvents[i].slug}'),
            ),
            if (i != visibleEvents.length - 1) const SizedBox(height: 8),
          ],
      ],
    );
  }
}

class _HeroLampBanner extends StatelessWidget {
  const _HeroLampBanner({
    required this.narrative,
    required this.today,
    required this.counts,
    required this.onTapDay,
  });

  final AsbStreakNarrative narrative;
  final DateTime today;
  final Map<String, int> counts;
  final void Function(String iso, DateTime dt) onTapDay;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lampGradient = isDark
        ? RadialGradient(
            center: const Alignment(0, -0.1),
            radius: 0.85,
            colors: [
              AsbColors.ochre.withValues(alpha: narrative.streakDays > 0 ? 0.14 : 0.04),
              const Color(0xFF23201A),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF7F0DF), Color(0xFFEDE3CA)],
          );
    final saturday = DateTime(
      today.year,
      today.month,
      today.day - narrative.todayWeekIndex,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: narrative.isNewPeak
              ? AsbColors.ochre.withValues(alpha: 0.52)
              : AsbColors.ochre.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: narrative.illumination == AsbLampIllumination.waiting
                        ? AsbColors.ochre.withValues(alpha: 0.4)
                        : AsbColors.ochre.withValues(
                            alpha: narrative.streakDays > 0 ? 0.32 : 0.14,
                          ),
                  ),
                  gradient: lampGradient,
                ),
                alignment: Alignment.center,
                child: AsbReadingLamp(
                  illumination: narrative.illumination,
                  size: 72,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          narrative.heading,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: narrative.isNewPeak
                                ? AsbColors.ochre.withValues(alpha: 0.18)
                                : AsbColors.ochre.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AsbColors.ochre.withValues(
                                alpha: narrative.isNewPeak ? 0.55 : 0.3,
                              ),
                            ),
                          ),
                          child: Text(
                            narrative.badge,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: narrative.isNewPeak
                                  ? AsbColors.ochre
                                  : palette.accentHover,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      narrative.subtitle,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        height: 1.65,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: List.generate(7, (i) {
              final dt = DateTime(
                saturday.year,
                saturday.month,
                saturday.day + i,
              );
              final k =
                  '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
              final done = (counts[k] ?? 0) > 0;
              final isToday = i == narrative.todayWeekIndex;
              final jDay = PersianUtils.toJalali(dt).day;
              final pill = Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done
                          ? AsbColors.ochre
                          : palette.surfaceAlt.withValues(alpha: 0.7),
                      border: Border.all(
                        color: isToday
                            ? AsbColors.ochre
                            : (done ? AsbColors.ochre : palette.border),
                        width: isToday && !done ? 1.8 : 1,
                      ),
                      boxShadow: done
                          ? [
                              BoxShadow(
                                color: AsbColors.ochre.withValues(alpha: 0.25),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: done
                        ? const Text(
                            '✓',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF17140E),
                              height: 1.0,
                            ),
                          )
                        : Text(
                            PersianUtils.toPersianDigits(jDay),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: isToday
                                  ? AsbColors.ochre
                                  : palette.textSecondary,
                            ),
                          ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    PersianUtils.jalaliWeekdayShorts[i],
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      color: isToday ? AsbColors.ochre : palette.textSecondary,
                    ),
                  ),
                ],
              );

              return Expanded(
                child: done
                    ? InkWell(
                        onTap: () => onTapDay(k, dt),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: pill,
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: pill,
                      ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _TrendPoint {
  const _TrendPoint({
    required this.label,
    required this.fullLabel,
    required this.valMin,
    required this.seconds,
    this.dayKey,
    this.date,
    this.clickable = false,
  });

  final String label;
  final String fullLabel;
  final double valMin;
  final int seconds;
  final String? dayKey;
  final DateTime? date;
  final bool clickable;
}

class _ReadingTrendCard extends StatelessWidget {
  const _ReadingTrendCard({
    required this.range,
    required this.offset,
    required this.points,
    required this.totalSeconds,
    required this.summaryLabel,
    required this.summaryValue,
    required this.periodTitle,
    required this.selectedIndex,
    required this.onRangeChanged,
    required this.onPrev,
    required this.onNext,
    required this.onTapPoint,
    required this.formatDuration,
  });

  final _TrendRange range;
  final int offset;
  final List<_TrendPoint> points;
  final int totalSeconds;
  final String summaryLabel;
  final String summaryValue;
  final String periodTitle;
  final int? selectedIndex;
  final ValueChanged<_TrendRange> onRangeChanged;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final void Function(int index, _TrendPoint pt) onTapPoint;
  final String Function(int seconds) formatDuration;

  static const List<int> _niceSteps = [
    5,
    10,
    15,
    20,
    25,
    30,
    50,
    60,
    100,
    120,
    150,
    200,
    300,
    500,
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final peakPt = (totalSeconds > 0 && points.isNotEmpty)
        ? points.reduce((best, p) => p.seconds > best.seconds ? p : best)
        : null;
    final peakIndex = peakPt == null ? -1 : points.indexOf(peakPt);
    final selectedPt = (selectedIndex != null &&
            selectedIndex! >= 0 &&
            selectedIndex! < points.length)
        ? points[selectedIndex!]
        : null;
    final peakUnitLabel = switch (range) {
      _TrendRange.daily => 'روز',
      _TrendRange.weekly => 'هفته‌ی',
      _TrendRange.monthly => 'ماه',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'روند مطالعه‌ی من',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$summaryLabel: $summaryValue',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.accentHover,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TrendTabButton(
                      label: 'روزانه',
                      selected: range == _TrendRange.daily,
                      onTap: () => onRangeChanged(_TrendRange.daily),
                    ),
                    _TrendTabButton(
                      label: 'هفتگی',
                      selected: range == _TrendRange.weekly,
                      onTap: () => onRangeChanged(_TrendRange.weekly),
                    ),
                    _TrendTabButton(
                      label: 'ماهانه',
                      selected: range == _TrendRange.monthly,
                      onTap: () => onRangeChanged(_TrendRange.monthly),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  periodTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _SquareNavBtn(
                tooltip: 'بازه‌ی قبلی',
                icon: Icons.chevron_right_rounded,
                enabled: offset < 12,
                onTap: onPrev,
              ),
              const SizedBox(width: 6),
              _SquareNavBtn(
                tooltip: 'بازه‌ی بعدی',
                icon: Icons.chevron_left_rounded,
                enabled: offset > 0,
                onTap: onNext,
              ),
            ],
          ),
          if (selectedPt != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: palette.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AsbColors.ochre.withValues(alpha: 0.42),
                ),
              ),
              child: Text(
                '${selectedPt.fullLabel}: ${formatDuration(selectedPt.seconds)}',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            height: 204,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                const h = 204.0;
                const padL = 16.0;
                const padR = 44.0;
                final plotRight = math.max(padL + 40.0, w - padR - 14.0);
                const padT = 20.0;
                const padB = 34.0;
                final plotW = math.max(40.0, plotRight - padL);
                const plotH = h - padT - padB;
                const baseY = padT + plotH;

                final rawMax = points.fold<double>(
                  10.0,
                  (m, p) => p.valMin > m ? p.valMin : m,
                );
                final minTop = rawMax * 1.15;
                var stepVal = 50;
                var foundStep = false;
                for (final candidate in _niceSteps) {
                  if (candidate * 3 >= minTop) {
                    stepVal = candidate;
                    foundStep = true;
                    break;
                  }
                }
                if (!foundStep) {
                  stepVal = (((minTop / 3) / 50).ceil()) * 50;
                }
                final maxMin = (stepVal * 3).toDouble();

                final offsets = List<Offset>.generate(points.length, (i) {
                  final frac =
                      points.length > 1 ? i / (points.length - 1) : 0.5;
                  final x = plotRight - frac * plotW;
                  final y = baseY - (points[i].valMin / maxMin) * plotH;
                  return Offset(x, y);
                });

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    if (offsets.isEmpty) return;
                    var bestIdx = 0;
                    var bestDist = double.infinity;
                    for (var i = 0; i < offsets.length; i++) {
                      final dx = (details.localPosition.dx - offsets[i].dx).abs();
                      final dy = (details.localPosition.dy - offsets[i].dy).abs();
                      final dist = dx + dy * 0.5;
                      if (dist < bestDist) {
                        bestDist = dist;
                        bestIdx = i;
                      }
                    }
                    if (bestDist <= 38) {
                      onTapPoint(bestIdx, points[bestIdx]);
                    }
                  },
                  child: CustomPaint(
                    size: Size(w, h),
                    painter: _ReadingTrendPainter(
                      points: points,
                      offsets: offsets,
                      stepVal: stepVal,
                      maxMin: maxMin,
                      peakIndex: peakIndex,
                      selectedIndex: selectedIndex,
                      cardBg: palette.surface,
                      hairlineColor: palette.border,
                      labelColor: palette.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            range == _TrendRange.daily
                ? 'روی نقطه‌ی هر روز ضربه بزنید تا آثار و دقیقه‌های همان روز باز شود.'
                : 'خلاصه‌ی زمان مطالعه بر حسب دقیقه در بازه‌ی انتخاب‌شده.',
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11.5,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: palette.border.withValues(alpha: 0.7)),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AsbColors.ochre,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: peakPt != null
                    ? Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            height: 1.65,
                            color: palette.textSecondary,
                          ),
                          children: [
                            TextSpan(
                              text: 'پُرمطالعه‌ترین $peakUnitLabel این بازه: ',
                            ),
                            TextSpan(
                              text: peakPt.fullLabel,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                            const TextSpan(text: ' با '),
                            TextSpan(
                              text: formatDuration(peakPt.seconds),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AsbColors.ochre,
                              ),
                            ),
                            const TextSpan(text: '.'),
                          ],
                        ),
                      )
                    : Text(
                        'در این بازه هنوز دقیقه‌ای ثبت نشده‌است؛ با چند دقیقه مطالعه نمودار جان می‌گیرد.',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          height: 1.65,
                          color: palette.textSecondary,
                        ),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TrendTabButton extends StatelessWidget {
  const _TrendTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? palette.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? AsbColors.ochre.withValues(alpha: 0.45)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? palette.textPrimary : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ReadingTrendPainter extends CustomPainter {
  const _ReadingTrendPainter({
    required this.points,
    required this.offsets,
    required this.stepVal,
    required this.maxMin,
    required this.peakIndex,
    required this.selectedIndex,
    required this.cardBg,
    required this.hairlineColor,
    required this.labelColor,
  });

  final List<_TrendPoint> points;
  final List<Offset> offsets;
  final int stepVal;
  final double maxMin;
  final int peakIndex;
  final int? selectedIndex;
  final Color cardBg;
  final Color hairlineColor;
  final Color labelColor;

  /// Fritsch-Carlson monotone cubic Hermite interpolation so curve never dips
  /// beneath zero between points and never wobbles awkwardly.
  static Path _buildMonotoneCubicPath(List<Offset> pts, double baseY) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    final n = pts.length;
    if (n == 1) return path;
    if (n == 2) {
      final midX = (pts[0].dx + pts[1].dx) / 2;
      path.cubicTo(midX, pts[0].dy, midX, pts[1].dy, pts[1].dx, pts[1].dy);
      return path;
    }

    final dx = List<double>.filled(n - 1, 0);
    final dy = List<double>.filled(n - 1, 0);
    final slope = List<double>.filled(n - 1, 0);
    for (var i = 0; i < n - 1; i++) {
      dx[i] = pts[i + 1].dx - pts[i].dx;
      dy[i] = pts[i + 1].dy - pts[i].dy;
      slope[i] = dx[i].abs() > 1e-6 ? dy[i] / dx[i] : 0.0;
    }

    final tan = List<double>.filled(n, 0);
    tan[0] = slope[0];
    tan[n - 1] = slope[n - 2];
    for (var i = 1; i < n - 1; i++) {
      tan[i] =
          slope[i - 1] * slope[i] <= 0 ? 0.0 : (slope[i - 1] + slope[i]) / 2;
    }

    for (var i = 0; i < n - 1; i++) {
      if (slope[i].abs() < 1e-6) {
        tan[i] = 0.0;
        tan[i + 1] = 0.0;
      } else {
        final a = tan[i] / slope[i];
        final b = tan[i + 1] / slope[i];
        final h = math.sqrt(a * a + b * b);
        if (h > 3.0) {
          final scale = 3.0 / h;
          tan[i] = scale * a * slope[i];
          tan[i + 1] = scale * b * slope[i];
        }
      }
    }

    for (var i = 0; i < n - 1; i++) {
      final segX = dx[i] / 3.0;
      final cp1y = math.min(baseY, pts[i].dy + tan[i] * segX);
      final cp2y = math.min(baseY, pts[i + 1].dy - tan[i + 1] * segX);
      path.cubicTo(
        pts[i].dx + segX,
        cp1y,
        pts[i + 1].dx - segX,
        cp2y,
        pts[i + 1].dx,
        pts[i + 1].dy,
      );
    }
    return path;
  }

  static void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    double dash = 3.0,
    double gap = 4.0,
  }) {
    final total = (end - start).distance;
    if (total <= 0) return;
    final dir = (end - start) / total;
    var walked = 0.0;
    while (walked < total) {
      final segEnd = math.min(total, walked + dash);
      canvas.drawLine(start + dir * walked, start + dir * segEnd, paint);
      walked += dash + gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (offsets.isEmpty) return;
    const padL = 16.0;
    const padR = 44.0;
    const padT = 20.0;
    const padB = 34.0;
    final w = size.width;
    final h = size.height;
    final plotRight = math.max(padL + 40.0, w - padR - 14.0);
    final plotH = h - padT - padB;
    final baseY = padT + plotH;

    final solidBasePaint = Paint()
      ..color = hairlineColor.withValues(alpha: 0.72)
      ..strokeWidth = 1.0;
    final dashedGridPaint = Paint()
      ..color = hairlineColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;

    for (var step = 0; step <= 3; step++) {
      final y = baseY - (step / 3) * plotH;
      if (step == 0) {
        canvas.drawLine(Offset(padL, y), Offset(plotRight, y), solidBasePaint);
      } else {
        _drawDashedLine(
          canvas,
          Offset(padL, y),
          Offset(plotRight, y),
          dashedGridPaint,
        );
      }
      final labelVal = PersianUtils.toPersianDigits(stepVal * step);
      final tp = TextPainter(
        text: TextSpan(
          text: labelVal,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 10.5,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, Offset(w - padR + 8, y - tp.height / 2));
    }

    if (peakIndex >= 0 && peakIndex < offsets.length) {
      final po = offsets[peakIndex];
      _drawDashedLine(
        canvas,
        po,
        Offset(po.dx, baseY),
        Paint()
          ..color = AsbColors.ochre.withValues(alpha: 0.28)
          ..strokeWidth = 1.0,
        dash: 3.0,
        gap: 3.0,
      );
    }

    final linePath = _buildMonotoneCubicPath(offsets, baseY);
    final areaPath = Path.from(linePath)
      ..lineTo(offsets.last.dx, baseY)
      ..lineTo(offsets.first.dx, baseY)
      ..close();

    canvas.drawPath(
      areaPath,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, padT),
          Offset(0, baseY),
          [
            AsbColors.ochre.withValues(alpha: 0.26),
            AsbColors.ochre.withValues(alpha: 0.04),
            AsbColors.ochre.withValues(alpha: 0.0),
          ],
          const [0.0, 0.85, 1.0],
        ),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = AsbColors.ochre
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < offsets.length; i++) {
      final o = offsets[i];
      final isPeak = i == peakIndex;
      final isSelected = i == selectedIndex;
      final r = isSelected ? 5.8 : (isPeak ? 5.0 : 4.2);
      if (isSelected || isPeak) {
        canvas.drawCircle(
          o,
          isSelected ? 10.0 : 8.5,
          Paint()
            ..color = AsbColors.ochre.withValues(
              alpha: isSelected ? 0.22 : 0.14,
            ),
        );
      }
      canvas.drawCircle(o, r, Paint()..color = cardBg);
      canvas.drawCircle(
        o,
        r,
        Paint()
          ..color = AsbColors.ochre
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );

      final tp = TextPainter(
        text: TextSpan(
          text: points[i].label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 10.2,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, Offset(o.dx - tp.width / 2, h - 22));
    }
  }

  @override
  bool shouldRepaint(covariant _ReadingTrendPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.stepVal != stepVal ||
      oldDelegate.peakIndex != peakIndex ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.cardBg != cardBg;
}

class _IlluminatedCalendarCard extends StatelessWidget {
  const _IlluminatedCalendarCard({
    required this.monthTitle,
    required this.canNext,
    required this.canPrev,
    required this.onNext,
    required this.onPrev,
    required this.jy,
    required this.jm,
    required this.monthDays,
    required this.firstBlank,
    required this.today,
    required this.counts,
    required this.secondsByDay,
    required this.finishedDays,
    required this.onTapDay,
  });

  final String monthTitle;
  final bool canNext;
  final bool canPrev;
  final VoidCallback onNext;
  final VoidCallback onPrev;
  final int jy;
  final int jm;
  final int monthDays;
  final int firstBlank;
  final DateTime today;
  final Map<String, int> counts;
  final Map<String, int> secondsByDay;
  final Set<String> finishedDays;
  final void Function(String iso, DateTime date) onTapDay;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    monthTitle,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'روزهای روشن',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              _SquareNavBtn(
                tooltip: 'ماه قبل',
                icon: Icons.chevron_right_rounded,
                enabled: canPrev,
                onTap: onPrev,
              ),
              const SizedBox(width: 6),
              _SquareNavBtn(
                tooltip: 'ماه بعد',
                icon: Icons.chevron_left_rounded,
                enabled: canNext,
                onTap: onNext,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final w in PersianUtils.jalaliWeekdayShorts)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          // Always 6 rows (42 slots) so card height matches evenly month-to-month.
          for (var row = 0; row < 6; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: List.generate(7, (col) {
                  final idx = row * 7 + col;
                  final dayNum = idx - firstBlank + 1;
                  if (dayNum < 1 || dayNum > monthDays) {
                    return const Expanded(child: SizedBox(height: 36));
                  }
                  final gDate = PersianUtils.jalaliToGregorian(jy, jm, dayNum);
                  final k =
                      '${gDate.year.toString().padLeft(4, '0')}-${gDate.month.toString().padLeft(2, '0')}-${gDate.day.toString().padLeft(2, '0')}';
                  final read = (counts[k] ?? 0) > 0;
                  final sec = secondsByDay[k] ?? 0;
                  final isDeep = read && sec >= 600;
                  final isShort = read && !isDeep;
                  final hasFinish = finishedDays.contains(k);
                  final isToday = gDate.year == today.year &&
                      gDate.month == today.month &&
                      gDate.day == today.day;

                  final bgColor = isDeep
                      ? AsbColors.ochre
                      : (isShort
                          ? AsbColors.ochre.withValues(alpha: 0.16)
                          : Colors.transparent);
                  final borderColor = isToday
                      ? AsbColors.ochre
                      : (isDeep
                          ? AsbColors.ochre
                          : (isShort
                              ? AsbColors.ochre.withValues(alpha: 0.48)
                              : Colors.transparent));
                  final textColor = isDeep
                      ? const Color(0xFF17140E)
                      : (isShort ? palette.textPrimary : palette.textSecondary);

                  final cell = Container(
                    height: 36,
                    alignment: Alignment.center,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: bgColor,
                            border: Border.all(
                              color: borderColor,
                              width: isToday && !isDeep ? 1.5 : 1,
                            ),
                            boxShadow: isDeep
                                ? [
                                    BoxShadow(
                                      color: AsbColors.ochre.withValues(
                                        alpha: 0.35,
                                      ),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            PersianUtils.toPersianDigits(dayNum),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight:
                                  read ? FontWeight.w700 : FontWeight.w400,
                              color: textColor,
                            ),
                          ),
                        ),
                        if (hasFinish)
                          Positioned(
                            top: 0,
                            left: 1,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDeep
                                    ? const Color(0xFFFFF8DF)
                                    : AsbColors.ochre,
                                border: Border.all(
                                  color: palette.surface,
                                  width: 1.2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );

                  return Expanded(
                    child: read
                        ? InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => onTapDay(k, gDate),
                            child: cell,
                          )
                        : cell,
                  );
                }),
              ),
            ),
          const SizedBox(height: 10),
          Divider(height: 1, color: palette.border),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _LegendDot(
                color: AsbColors.ochre.withValues(alpha: 0.16),
                borderColor: AsbColors.ochre.withValues(alpha: 0.55),
                label: 'مطالعه‌ی کوتاه',
              ),
              _LegendDot(
                color: AsbColors.ochre,
                borderColor: AsbColors.ochre,
                glow: true,
                label: 'مطالعه‌ی عمیق',
              ),
              _LegendDot(
                color: AsbColors.ochre,
                borderColor: palette.surface,
                size: 8,
                label: 'پایان یک اثر',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.borderColor,
    required this.label,
    this.glow = false,
    this.size = 11,
  });

  final Color color;
  final Color borderColor;
  final String label;
  final bool glow;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: glow
                ? [
                    BoxShadow(
                      color: AsbColors.ochre.withValues(alpha: 0.4),
                      blurRadius: 6,
                    ),
                  ]
                : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 11.5,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _SquareNavBtn extends StatelessWidget {
  const _SquareNavBtn({
    required this.tooltip,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: enabled
                ? palette.surfaceAlt
                : palette.surfaceAlt.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: enabled
                  ? AsbColors.ochre.withValues(alpha: 0.45)
                  : palette.border.withValues(alpha: 0.6),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 19,
            color: enabled
                ? palette.textPrimary
                : palette.textSecondary.withValues(alpha: 0.45),
          ),
        ),
      ),
    );
  }
}

class _NumCard extends StatelessWidget {
  const _NumCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayWorkEntry {
  _DayWorkEntry({required this.slug});
  final String slug;
  int seconds = 0;
  bool finished = false;
}

class _DaySummaryChip extends StatelessWidget {
  const _DaySummaryChip({
    required this.value,
    required this.label,
    this.highlighted = false,
  });

  final String value;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: highlighted
            ? AsbColors.ochre.withValues(alpha: 0.14)
            : palette.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted
              ? AsbColors.ochre.withValues(alpha: 0.45)
              : palette.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: highlighted ? AsbColors.ochre : palette.textPrimary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _DayWorkTile extends StatelessWidget {
  const _DayWorkTile({
    required this.entry,
    required this.work,
    required this.maxSeconds,
    required this.durationLabel,
    required this.onTap,
  });

  final _DayWorkEntry entry;
  final WorkSummary? work;
  final int maxSeconds;
  final String durationLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final timed = entry.seconds > 0;
    final share = timed ? (entry.seconds / maxSeconds).clamp(0.06, 1.0) : 0.0;
    final statusText = entry.finished ? 'به پایان رسید' : 'در حال مطالعه';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    width: 34,
                    height: 48,
                    child: work != null && work!.fullCoverUrl.isNotEmpty
                        ? CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: work!.fullCoverUrl,
                            fit: BoxFit.cover,
                          )
                        : ColoredBox(color: palette.surfaceAlt),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        work?.title ?? entry.slug,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (timed) ...[
                        const SizedBox(height: 2),
                        Text(
                          durationLabel,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: entry.finished
                        ? AsbColors.ochre.withValues(alpha: 0.16)
                        : palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: entry.finished
                          ? AsbColors.ochre.withValues(alpha: 0.45)
                          : palette.border,
                    ),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: entry.finished
                          ? palette.accentHover
                          : palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (timed) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 5,
                  color: palette.surfaceAlt,
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: share,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AsbColors.ochre,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActivityEventRow extends StatelessWidget {
  const _ActivityEventRow({
    required this.event,
    required this.work,
    required this.onTap,
  });

  final LibraryActivityEvent event;
  final WorkSummary? work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final iconSvg = switch (event.type) {
      'read' =>
        event.percentage >= 100 ? AsbIcons.check : AsbIcons.continueReading,
      'saved' => AsbIcons.libTileBooks,
      'highlight' => AsbIcons.pencil,
      'note' => AsbIcons.collabDoc,
      _ => AsbIcons.continueReading,
    };
    final desc = switch (event.type) {
      'read' => event.percentage >= 100
          ? 'پایان مطالعه‌ی اثر'
          : 'ادامه‌ی مطالعه تا ${PersianUtils.toPersianDigits(event.percentage.round())}٪',
      'saved' => 'به کتابخانه افزوده شد.',
      'highlight' => 'برجسته‌سازی: «${event.text}»',
      'note' => 'یادداشت: ${event.text}',
      _ => '',
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AsbColors.ochre.withValues(alpha: 0.1),
              ),
              alignment: Alignment.center,
              child: AsbSvgIcon(iconSvg, size: 16, color: AsbColors.ochre),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    work?.title ?? event.slug,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                width: 32,
                height: 44,
                child: work != null && work!.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: AsbImageCacheManager.instance,
                        imageUrl: work!.fullCoverUrl,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(color: palette.surfaceAlt),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
