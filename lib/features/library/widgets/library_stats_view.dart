import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../library_service.dart';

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
  bool _timelineExpanded = false;

  String _dayKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _minutesText(int seconds) {
    final m = (seconds / 60).round();
    if (m < 1) return 'کم‌تر از یک دقیقه';
    if (m < 60) return '${PersianUtils.toPersianDigits(m)} دقیقه';
    final h = m ~/ 60;
    final rest = m % 60;
    return rest > 0
        ? '${PersianUtils.toPersianDigits(h)} ساعت و ${PersianUtils.toPersianDigits(rest)} دقیقه'
        : '${PersianUtils.toPersianDigits(h)} ساعت';
  }

  Future<void> _openDayDetail(
    String dayIso,
    DateTime date,
    List<LibraryActivityEvent> allEvents,
  ) async {
    final palette = context.asb;
    final works = <String, ({int seconds, bool finished})>{};
    for (final r in widget.snapshot.readingDays) {
      final d = PersianUtils.parseTehranDate(r.dayIso);
      if (d == null || _dayKey(d) != dayIso) continue;
      final cur = works[r.contentSlug] ?? (seconds: 0, finished: false);
      works[r.contentSlug] = (
        seconds: cur.seconds + r.seconds,
        finished: cur.finished || r.finished,
      );
    }

    var marks = 0;
    for (final ev in allEvents) {
      final d = PersianUtils.parseTehranDate(ev.dateIso);
      if (d == null || _dayKey(d) != dayIso) continue;
      if (ev.type == 'note' || ev.type == 'highlight') {
        marks += 1;
      } else if (ev.type == 'read' && ev.slug.isNotEmpty) {
        final cur = works[ev.slug] ?? (seconds: 0, finished: false);
        works[ev.slug] = (
          seconds: cur.seconds,
          finished: cur.finished || ev.percentage >= 100,
        );
      }
    }

    final totalSeconds = works.values.fold<int>(0, (s, w) => s + w.seconds);

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.viewPaddingOf(ctx).bottom + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      PersianUtils.formatJalaliDate(date),
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (totalSeconds > 0) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'جمع زمان مطالعه',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: palette.textSecondary,
                      ),
                    ),
                    Text(
                      _minutesText(totalSeconds),
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    ),
                  ],
                ),
              ],
              if (works.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final entry in works.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      widget.bookBySlug[entry.key]?.title ?? entry.key,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14,
                        color: palette.textPrimary,
                      ),
                    ),
                    trailing: Wrap(
                      spacing: 8,
                      children: [
                        if (entry.value.seconds > 0)
                          Text(
                            _minutesText(entry.value.seconds),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              color: palette.textSecondary,
                            ),
                          ),
                        if (entry.value.finished)
                          const Text(
                            'تمام شد',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: AsbColors.ochre,
                            ),
                          ),
                      ],
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      context.push('/work/${entry.key}',
                          extra: widget.bookBySlug[entry.key]);
                    },
                  ),
              ],
              if (marks > 0) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'یادداشت و برجسته',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: palette.textSecondary,
                      ),
                    ),
                    Text(
                      PersianUtils.toPersianDigits(marks),
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAllFinishedSheet(
    List<String> finishedSlugs,
    List<LibraryActivityEvent> events,
  ) async {
    final palette = context.asb;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.78,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            14,
            18,
            MediaQuery.viewPaddingOf(ctx).bottom + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'تمام‌شده‌ها',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: finishedSlugs.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: palette.border),
                  itemBuilder: (_, idx) {
                    final slug = finishedSlugs[idx];
                    final work = widget.bookBySlug[slug];
                    final endDate = widget.snapshot.progressBySlug[slug]?.updatedAt ?? '';
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(vertical: 6),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          width: 40,
                          height: 54,
                          child: work != null && work.fullCoverUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  cacheManager: AsbImageCacheManager.instance,
                                  imageUrl: work.fullCoverUrl,
                                  fit: BoxFit.cover,
                                )
                              : ColoredBox(color: palette.surfaceAlt),
                        ),
                      ),
                      title: Text(
                        work?.title ?? slug,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        [
                          if (work?.author.isNotEmpty == true) work!.author,
                          if (endDate.isNotEmpty)
                            'پایان مطالعه: ${PersianUtils.formatJalaliIso(endDate)}',
                        ].join(' · '),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        context.push('/work/$slug', extra: work);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final counts = widget.snapshot.activityCountByDay();
    final streak = widget.snapshot.currentStreakDays();
    final longest = widget.snapshot.longestStreakDays;
    final totalDays = counts.length;
    final finishedSlugs = widget.snapshot.finishedSlugs;
    final events = widget.snapshot.buildTimelineEvents();

    // Compute current Jalali month read days & finished count
    final now = DateTime.now();
    final todayLocal = DateTime(now.year, now.month, now.day);
    final jToday = PersianUtils.toJalali(todayLocal);
    var monthDays = 0;
    counts.forEach((key, _) {
      final dt = DateTime.tryParse(key);
      if (dt == null) return;
      final j = PersianUtils.toJalali(dt);
      if (j.year == jToday.year && j.month == jToday.month) monthDays += 1;
    });
    final monthFinished = <String>{};
    for (final ev in events) {
      if (ev.type == 'read' && ev.percentage >= 100) {
        final dt = PersianUtils.parseTehranDate(ev.dateIso);
        if (dt == null) continue;
        final j = PersianUtils.toJalali(dt);
        if (j.year == jToday.year && j.month == jToday.month) {
          monthFinished.add(ev.slug);
        }
      }
    }

    // Target month after `_calOffset` months back
    var calYear = jToday.year;
    var calMonth = jToday.month - _calOffset;
    while (calMonth <= 0) {
      calMonth += 12;
      calYear -= 1;
    }
    final monthLen = PersianUtils.jalaliMonthLength(calYear, calMonth);
    final firstWeekday = PersianUtils.jalaliWeekdayIndex(calYear, calMonth, 1);

    const visibleLimit = 6;
    final shownEvents = _timelineExpanded
        ? events
        : events.take(visibleLimit).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (streak > 0) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AsbColors.ochre.withValues(alpha: 0.14),
                  ),
                  alignment: Alignment.center,
                  child: const AsbSvgIcon(
                    AsbIcons.streakFlame,
                    size: 21,
                    color: AsbColors.ochre,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${PersianUtils.toPersianDigits(streak)} روز',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      Text(
                        'پیوسته خوانده‌اید. امروز هم بخوانید.',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Monthly narrative summary
        Text.rich(
          TextSpan(
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 15.5,
              height: 1.85,
              color: palette.textPrimary,
            ),
            children: monthDays > 0
                ? [
                    const TextSpan(text: 'در این ماه '),
                    TextSpan(
                      text: '${PersianUtils.toPersianDigits(monthDays)} روز',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    ),
                    const TextSpan(text: ' مطالعه کرده‌اید و '),
                    TextSpan(
                      text:
                          '${PersianUtils.toPersianDigits(monthFinished.length)} اثر',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AsbColors.ochre,
                      ),
                    ),
                    const TextSpan(text: ' را به پایان رسانده‌اید.'),
                  ]
                : const [
                    TextSpan(text: 'در این ماه هنوز مطالعه‌ای ثبت نشده‌است.'),
                  ],
          ),
        ),
        const SizedBox(height: 16),

        // Interactive Jalali Calendar Card (`step_35_shot_3_stats.png`)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    PersianUtils.formatJalaliMonthYear(calYear, calMonth),
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _calOffset < 24
                        ? () => setState(() => _calOffset += 1)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    tooltip: 'ماه قبل',
                  ),
                  IconButton(
                    onPressed: _calOffset > 0
                        ? () => setState(() => _calOffset -= 1)
                        : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    tooltip: 'ماه بعد',
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Weekday labels (Saturday..Friday)
              Row(
                children: [
                  for (final wd in PersianUtils.jalaliWeekdayShorts)
                    Expanded(
                      child: Center(
                        child: Text(
                          wd,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              // Fixed 6 rows x 7 cols calendar grid
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1,
                ),
                itemCount: 42,
                itemBuilder: (ctx, idx) {
                  final dayNum = idx - firstWeekday + 1;
                  if (dayNum < 1 || dayNum > monthLen) {
                    return const SizedBox.shrink();
                  }
                  final gDate =
                      PersianUtils.jalaliToGregorian(calYear, calMonth, dayNum);
                  final key = _dayKey(gDate);
                  final isRead = (counts[key] ?? 0) > 0;
                  final isToday = gDate.year == todayLocal.year &&
                      gDate.month == todayLocal.month &&
                      gDate.day == todayLocal.day;
                  final isFuture = gDate.isAfter(todayLocal);

                  final cellChild = Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isRead ? AsbColors.ochre : Colors.transparent,
                      border: isToday
                          ? Border.all(
                              color: isRead
                                  ? palette.surface
                                  : AsbColors.ochre,
                              width: 2,
                            )
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: isToday
                          ? BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AsbColors.ochre,
                                width: 1.5,
                              ),
                            )
                          : null,
                      alignment: Alignment.center,
                      child: Text(
                        PersianUtils.toPersianDigits(dayNum),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight:
                              isRead || isToday ? FontWeight.w700 : FontWeight.w500,
                          color: isRead
                              ? const Color(0xFF1A1610)
                              : isFuture
                                  ? palette.textMuted.withValues(alpha: 0.45)
                                  : palette.textSecondary,
                        ),
                      ),
                    ),
                  );

                  if (!isRead) return cellChild;
                  return InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _openDayDetail(key, gDate, events),
                    child: cellChild,
                  );
                },
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AsbColors.ochre,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'روزهای مطالعه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2x2 metric summary cards
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.75,
          children: [
            _MetricCard(
              value: PersianUtils.toPersianDigits(totalDays),
              label: 'روز مطالعه',
            ),
            _MetricCard(
              value: PersianUtils.toPersianDigits(longest),
              label: 'بیش‌ترین پیوستگی',
            ),
            _MetricCard(
              value: PersianUtils.toPersianDigits(finishedSlugs.length),
              label: 'اثر تمام‌شده',
            ),
            _MetricCard(
              value: PersianUtils.toPersianDigits(
                widget.snapshot.totalMarksCount,
              ),
              label: 'یادداشت و برجسته',
            ),
          ],
        ),

        if (finishedSlugs.isNotEmpty) ...[
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'تمام‌شده‌ها',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _openAllFinishedSheet(finishedSlugs, events),
                child: Text(
                  'مشاهده‌ی همه (${PersianUtils.toPersianDigits(finishedSlugs.length)})',
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 86,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: finishedSlugs.take(24).length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (ctx, idx) {
                final slug = finishedSlugs[idx];
                final work = widget.bookBySlug[slug];
                return InkWell(
                  onTap: () => context.push('/work/$slug', extra: work),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 64,
                    decoration: BoxDecoration(
                      color: palette.surfaceAlt,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: palette.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: work != null && work.fullCoverUrl.isNotEmpty
                        ? CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: work.fullCoverUrl,
                            fit: BoxFit.cover,
                          )
                        : Icon(Icons.menu_book_rounded,
                            color: palette.textMuted),
                  ),
                );
              },
            ),
          ),
        ],

        const SizedBox(height: 24),
        Text(
          'فعالیت‌های تازه',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (events.isEmpty)
          Text(
            'هنوز ردپایی از شما بر جا نیست.',
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: palette.textMuted,
            ),
          )
        else ...[
          for (var i = 0; i < shownEvents.length; i++) ...[
            if (i == 0 ||
                PersianUtils.formatRelativePersian(shownEvents[i].dateIso) !=
                    PersianUtils.formatRelativePersian(
                      shownEvents[i - 1].dateIso,
                    ))
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12, bottom: 6),
                child: Text(
                  PersianUtils.formatRelativePersian(shownEvents[i].dateIso),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
              ),
            _ActivityEventRow(
              event: shownEvents[i],
              work: widget.bookBySlug[shownEvents[i].slug],
              onTap: () => context.push(
                '/work/${shownEvents[i].slug}',
                extra: widget.bookBySlug[shownEvents[i].slug],
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (events.length > visibleLimit)
            Center(
              child: OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _timelineExpanded = !_timelineExpanded),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textSecondary,
                  side: BorderSide(color: palette.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                icon: Icon(
                  _timelineExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                ),
                label: Text(
                  _timelineExpanded
                      ? 'بستن فعالیت‌های پیشین'
                      : 'مشاهده‌ی فعالیت‌های پیشین',
                  style: const TextStyle(fontFamily: AsbFonts.ui, fontSize: 12),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.all(12),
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
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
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
      'read' => event.percentage >= 100
          ? AsbIcons.check
          : AsbIcons.shortStory,
      'saved' => AsbIcons.libTileBooks,
      'highlight' => AsbIcons.pencil,
      'note' => AsbIcons.collabDoc,
      _ => AsbIcons.shortStory,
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
