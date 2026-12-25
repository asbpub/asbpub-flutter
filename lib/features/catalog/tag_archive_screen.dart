import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_archive_pickers.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/work_card.dart';
import '../shell/desktop_top_bar.dart';

enum _TagAccessFilter { all, free, paid }

enum _TagSortMode { newest, oldest, popular, title, author }

String _tagSortLabel(_TagSortMode mode) => switch (mode) {
      _TagSortMode.newest => 'تازه‌ترین',
      _TagSortMode.oldest => 'قدیمی‌ترین',
      _TagSortMode.popular => 'پُرخواننده‌ترین',
      _TagSortMode.title => 'الفبایی (عنوان)',
      _TagSortMode.author => 'نویسنده',
    };

class TagArchiveScreen extends ConsumerStatefulWidget {
  const TagArchiveScreen({super.key, required this.tag});

  final String tag;

  @override
  ConsumerState<TagArchiveScreen> createState() => _TagArchiveScreenState();
}

class _TagArchiveScreenState extends ConsumerState<TagArchiveScreen> {
  _TagAccessFilter _accessFilter = _TagAccessFilter.all;
  _TagSortMode _sortMode = _TagSortMode.newest;
  String? _openPicker;

  Future<void> _showSortPopover(BuildContext anchorContext) async {
    setState(() => _openPicker = 'sort');
    try {
      final chosen = await showAsbArchivePickerPopover<_TagSortMode>(
        context: context,
        anchorContext: anchorContext,
        alignStartInRtl: false,
        title: 'مرتب‌سازی بر اساس',
        options: [
          for (final mode in _TagSortMode.values)
            AsbArchiveSheetOption<_TagSortMode>(
              value: mode,
              label: _tagSortLabel(mode),
              selected: mode == _sortMode,
            ),
        ],
      );
      if (chosen != null && mounted) {
        setState(() => _sortMode = chosen);
      }
    } finally {
      if (mounted) {
        setState(() => _openPicker = null);
      }
    }
  }

  Future<void> _showAccessPopover(
    BuildContext anchorContext,
    List<WorkSummary> allMatches,
  ) async {
    setState(() => _openPicker = 'access');
    final palette = context.asb;
    final freeCount =
        allMatches.where((w) => !w.isUpcoming && !w.isPremium).length;
    final paidCount =
        allMatches.where((w) => !w.isUpcoming && w.isPremium).length;
    try {
      await showAsbAnchoredArchiveDialog<void>(
        context: context,
        anchorContext: anchorContext,
        alignRightEdge: true,
        minWidth: 210.0,
        maxWidthCap: 280.0,
        builder: (dialogCtx) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'دسته‌بندی و دسترسی',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                  if (_accessFilter != _TagAccessFilter.all) ...[
                    const SizedBox(width: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (mounted) {
                            setState(
                              () => _accessFilter = _TagAccessFilter.all,
                            );
                          }
                          Navigator.of(dialogCtx).pop();
                        },
                        child: const Text(
                          'پاک کردن',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AsbColors.ochre,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
            const SizedBox(height: 4),
            for (final opt in [
              (
                val: _TagAccessFilter.all,
                label: 'همه',
                count: allMatches.length,
              ),
              (
                val: _TagAccessFilter.free,
                label: 'رایگان',
                count: freeCount,
              ),
              (
                val: _TagAccessFilter.paid,
                label: 'فروشی',
                count: paidCount,
              ),
            ])
              AsbArchiveOptionTile(
                label: opt.label,
                count: opt.count,
                selected: _accessFilter == opt.val,
                onTap: () {
                  if (mounted) {
                    setState(() => _accessFilter = opt.val);
                  }
                  Navigator.of(dialogCtx).pop();
                },
              ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openPicker = null);
      }
    }
  }

  static const _groupOrder = <(String, String, String)>[
    ('novel', 'رمان', AsbIcons.novel),
    ('novelette', 'داستان بلند', AsbIcons.novelette),
    ('short-story', 'داستان کوتاه', AsbIcons.shortStory),
    ('flash-fiction', 'داستان برق‌آسا', AsbIcons.flashFiction),
    ('non-fiction', 'جستار', AsbIcons.nonFiction),
    ('magazine', 'مجله‌ی اسب', AsbIcons.magazine),
  ];

  String _groupKeyFor(String category) {
    final root = category.split('/').first.trim();
    if (root == 'novel' ||
        root == 'novelette' ||
        root == 'short-story' ||
        root == 'flash-fiction' ||
        root == 'non-fiction' ||
        root == 'magazine') {
      return root;
    }
    return 'short-story';
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final slugTags =
        ref.watch(searchIndexBySlugTagsProvider).valueOrNull ?? const {};
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final ownedAccessTypes =
        ref.watch(ownedAccessTypesProvider).valueOrNull ??
            const <String, String>{};
    final topStats = ref.watch(homeTopStatsProvider).valueOrNull;
    final palette = context.asb;
    final needle = widget.tag.trim();
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 900;
    final hPad = asbCenteredHorizontalPadding(
      width,
      maxWidth: 1200,
      minPadding: 16,
    );

    final allMatches = catalog.books.where((b) {
      final tags = slugTags[b.slug];
      if (tags != null && tags.any((t) => t.trim() == needle)) return true;
      return false;
    }).toList(growable: false);

    final originalIndex = <String, int>{
      for (var i = 0; i < allMatches.length; i++) allMatches[i].slug: i,
    };

    final hasFree = allMatches.any((w) => !w.isPremium && !w.isUpcoming);
    final hasPaid = allMatches.any((w) => w.isPremium && !w.isUpcoming);
    final showControls = allMatches.length > 2;

    final filtered = allMatches.where((w) {
      if (_accessFilter == _TagAccessFilter.free) {
        return !w.isPremium && !w.isUpcoming;
      }
      if (_accessFilter == _TagAccessFilter.paid) {
        return w.isPremium && !w.isUpcoming;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      return switch (_sortMode) {
        _TagSortMode.newest =>
          (originalIndex[a.slug] ?? 0).compareTo(originalIndex[b.slug] ?? 0),
        _TagSortMode.oldest =>
          (originalIndex[b.slug] ?? 0).compareTo(originalIndex[a.slug] ?? 0),
        _TagSortMode.popular => () {
            final rank = <String, int>{};
            final topViews = topStats?.topViews;
            if (topViews != null) {
              for (var i = 0; i < topViews.length; i++) {
                rank[topViews[i].slug] = i;
              }
            }
            final ra = rank[a.slug] ?? 999999;
            final rb = rank[b.slug] ?? 999999;
            final byRank = ra.compareTo(rb);
            return byRank != 0
                ? byRank
                : (originalIndex[a.slug] ?? 0)
                    .compareTo(originalIndex[b.slug] ?? 0);
          }(),
        _TagSortMode.title => PersianUtils.comparePersian(a.title, b.title),
        _TagSortMode.author => () {
            final cmp = PersianUtils.comparePersian(
              a.authorsPlain.isNotEmpty ? a.authorsPlain : a.author,
              b.authorsPlain.isNotEmpty ? b.authorsPlain : b.author,
            );
            return cmp != 0
                ? cmp
                : PersianUtils.comparePersian(a.title, b.title);
          }(),
      };
    });

    final grouped = <String, List<WorkSummary>>{};
    for (final w in filtered) {
      final k = _groupKeyFor(w.category);
      grouped.putIfAbsent(k, () => <WorkSummary>[]).add(w);
    }

    final orderedGroups = _groupOrder
        .where((g) => (grouped[g.$1] ?? const []).isNotEmpty)
        .toList(growable: false);

    final cardWidth = isWide
        ? 176.0
        : ((width - (hPad * 2) - 24) / 3).clamp(98.0, 176.0);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final gridSpacing = isWide ? 20.0 : 12.0;

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(
        context,
        showBack: true,
        onLogoTap: () => context.go('/'),
      ),
      backgroundColor: palette.body,
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            hPad,
            asbPageTopPadding(context, mobile: 18, desktop: 40),
            hPad,
            AsbSpacing.screenBottomClearance,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                const Text(
                  '#',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                    color: AsbColors.ochre,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    needle,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: isWide ? 28 : 23,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${PersianUtils.toPersianDigits(allMatches.length.toString())} اثر',
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: palette.border),
            if (showControls) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (hasFree && hasPaid)
                    Flexible(
                      child: Builder(
                        builder: (anchorCtx) => AsbArchivePickerTrigger(
                          leadingSvg: AsbIcons.categoryGridRounded,
                          label: switch (_accessFilter) {
                            _TagAccessFilter.all => 'دسته‌بندی',
                            _TagAccessFilter.free => 'رایگان',
                            _TagAccessFilter.paid => 'فروشی',
                          },
                          isActive: _accessFilter != _TagAccessFilter.all,
                          isOpen: _openPicker == 'access',
                          onTap: () =>
                              _showAccessPopover(anchorCtx, allMatches),
                        ),
                      ),
                    )
                  else
                    Text(
                      '${PersianUtils.toPersianDigits(filtered.length.toString())} اثر',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Builder(
                      builder: (anchorCtx) => AsbArchivePickerTrigger(
                        leadingSvg: AsbIcons.sortLines,
                        label: _tagSortLabel(_sortMode),
                        isActive: _sortMode != _TagSortMode.newest,
                        isOpen: _openPicker == 'sort',
                        onTap: () => _showSortPopover(anchorCtx),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, thickness: 1, color: palette.border),
            ],
            const SizedBox(height: 22),
            if (catalog.isInitialLoading && catalog.books.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: AsbColors.ochre),
                ),
              )
            else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Column(
                  children: [
                    Text(
                      'اثری با این فیلتر پیدا نشد.',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14.5,
                        color: palette.textSecondary,
                      ),
                    ),
                    if (_accessFilter != _TagAccessFilter.all) ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: () => setState(
                          () => _accessFilter = _TagAccessFilter.all,
                        ),
                        child: const Text('نمایش همه‌ی آثار'),
                      ),
                    ],
                  ],
                ),
              )
            else
              for (var gi = 0; gi < orderedGroups.length; gi++) ...[
                Builder(
                  builder: (context) {
                    final group = orderedGroups[gi];
                    final items = grouped[group.$1]!;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (orderedGroups.length > 1) ...[
                          Padding(
                            padding: EdgeInsets.only(
                              top: gi == 0 ? 0 : 28,
                              bottom: 14,
                            ),
                            child: Row(
                              children: [
                                AsbSvgIcon(
                                  group.$3,
                                  size: 20,
                                  color: AsbColors.ochre,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  group.$2,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        Wrap(
                          spacing: gridSpacing,
                          runSpacing: isWide ? 24 : 18,
                          children: [
                            for (final work in items)
                              SizedBox(
                                width: cardWidth,
                                height: cardWidth /
                                        AsbSpacing.bookCoverAspectRatio +
                                    (16.0 + 82.0 * textScale).ceilToDouble(),
                                child: WorkCard(
                                  work: work,
                                  width: cardWidth,
                                  titleMaxLines: 1,
                                  reserveAuthorLine: true,
                                  isUnlocked: ownedSlugs.contains(work.slug),
                                  accessType: ownedAccessTypes[work.slug],
                                  onTap: () => context.push(
                                    '/work/${work.slug}',
                                    extra: work,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
          ],
        ),
      ),
    );
  }
}
