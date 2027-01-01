import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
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

enum _AccessFilter { all, free, paid }

enum _OriginFilter { all, original, translated }

/// Returns true when a work has a non-empty translator credit.
bool isTranslatedWork(WorkSummary work) => work.translator.trim().isNotEmpty;

enum _ArchiveSort { newest, oldest, popular, title, author }

const _kLatestCategoryOrder = [
  'flash-fiction',
  'short-story',
  'novelette',
  'novel',
  'non-fiction',
];

class CategoryArchiveScreen extends ConsumerStatefulWidget {
  const CategoryArchiveScreen({super.key, required this.categorySlug});

  final String categorySlug;

  @override
  ConsumerState<CategoryArchiveScreen> createState() =>
      _CategoryArchiveScreenState();
}

class _CategoryArchiveScreenState extends ConsumerState<CategoryArchiveScreen> {
  static const int _kLatestLimit = 40;
  static const double _kControlHeight = kAsbArchiveControlHeight;

  _AccessFilter _filter = _AccessFilter.all;
  _OriginFilter _originFilter = _OriginFilter.all;
  _ArchiveSort _sort = _ArchiveSort.newest;
  String _latestCategory = 'all';
  String? _openPicker;

  bool get _isLatest => widget.categorySlug.toLowerCase() == 'latest';

  String _categorySvg(String slug) {
    final s = slug.toLowerCase();
    if (s == 'latest') return AsbIcons.latestClock;
    if (s.startsWith('flash-fiction')) return AsbIcons.flashFiction;
    if (s.startsWith('short-story')) return AsbIcons.shortStory;
    if (s.startsWith('novelette')) return AsbIcons.novelette;
    if (s.startsWith('novel')) return AsbIcons.novel;
    if (s.startsWith('non-fiction')) return AsbIcons.nonFiction;
    if (s.startsWith('magazine')) return AsbIcons.magazine;
    return AsbIcons.shortStory;
  }

  String _sortLabel(_ArchiveSort sort) => switch (sort) {
        _ArchiveSort.newest => 'تازه‌ترین',
        _ArchiveSort.oldest => 'قدیمی‌ترین',
        _ArchiveSort.popular => 'پُرخواننده‌ترین',
        _ArchiveSort.title => 'الفبایی (عنوان)',
        _ArchiveSort.author => 'نویسنده',
      };

  List<({String slug, String label, int count})> _buildLatestCategories(
    List<WorkSummary> baseItems,
  ) {
    final counts = <String, int>{};
    for (final book in baseItems) {
      final topSlug = book.category.split('/').first.toLowerCase();
      if (topSlug.isEmpty) continue;
      counts[topSlug] = (counts[topSlug] ?? 0) + 1;
    }
    return [
      for (final slug in _kLatestCategoryOrder)
        if ((counts[slug] ?? 0) > 0)
          (
            slug: slug,
            label: PersianUtils.categoryLabel(slug),
            count: counts[slug]!,
          ),
    ];
  }

  Future<void> _showSortPopover(BuildContext anchorContext) async {
    setState(() => _openPicker = 'sort');
    try {
      final chosen = await showAsbArchivePickerPopover<_ArchiveSort>(
        context: context,
        anchorContext: anchorContext,
        alignStartInRtl: false,
        title: 'مرتب‌سازی بر اساس',
        options: [
          for (final mode in _ArchiveSort.values)
            AsbArchiveSheetOption<_ArchiveSort>(
              value: mode,
              label: _sortLabel(mode),
              selected: mode == _sort,
            ),
        ],
      );
      if (chosen != null && mounted) {
        setState(() => _sort = chosen);
      }
    } finally {
      if (mounted) {
        setState(() => _openPicker = null);
      }
    }
  }

  String _categoryTriggerLabel({required bool hasCategoryMenu}) {
    final parts = <String>[];
    if (hasCategoryMenu && _latestCategory != 'all') {
      parts.add(PersianUtils.categoryLabel(_latestCategory));
    }
    final accessText = switch (_filter) {
      _AccessFilter.all => '',
      _AccessFilter.free => 'رایگان',
      _AccessFilter.paid => 'فروشی',
    };
    if (accessText.isNotEmpty) parts.add(accessText);
    final originText = switch (_originFilter) {
      _OriginFilter.all => '',
      _OriginFilter.original => 'تألیفی',
      _OriginFilter.translated => 'ترجمه',
    };
    if (originText.isNotEmpty) parts.add(originText);
    if (parts.isEmpty) return 'دسته‌بندی';
    if (hasCategoryMenu && _latestCategory == 'all') {
      return 'دسته‌بندی · ${parts.join(' · ')}';
    }
    return parts.join(' · ');
  }

  bool _matchesAccess(WorkSummary b, _AccessFilter f) => switch (f) {
        _AccessFilter.all => true,
        _AccessFilter.free => !b.isUpcoming && !b.isPremium,
        _AccessFilter.paid => !b.isUpcoming && b.isPremium,
      };

  bool _matchesOrigin(WorkSummary b, _OriginFilter f) => switch (f) {
        _OriginFilter.all => true,
        _OriginFilter.original => !isTranslatedWork(b),
        _OriginFilter.translated => isTranslatedWork(b),
      };

  Widget _buildFilterGroupLabel(AsbPalette palette, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 3),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: palette.textMuted,
        ),
      ),
    );
  }

  Future<void> _showFilterPopover(
    BuildContext anchorContext,
    List<WorkSummary> baseItems, {
    required bool showAccessFilter,
    required bool showOriginFilter,
  }) async {
    setState(() => _openPicker = 'access');
    final palette = context.asb;
    var localFilter = _filter;
    var localOrigin = _originFilter;
    final freeCount = baseItems.where((b) => !b.isUpcoming && !b.isPremium).length;
    final paidCount = baseItems.where((b) => !b.isUpcoming && b.isPremium).length;
    final useCombinedSegments = showOriginFilter;
    try {
      await showAsbAnchoredArchiveDialog<void>(
        context: context,
        anchorContext: anchorContext,
        alignRightEdge: true,
        minWidth: useCombinedSegments ? 244.0 : 210.0,
        maxWidthCap: 304.0,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (_, setPopoverState) {
            final hasAnyFilter = localFilter != _AccessFilter.all ||
                localOrigin != _OriginFilter.all;
            return Column(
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
                      if (hasAnyFilter) ...[
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setPopoverState(() {
                                localFilter = _AccessFilter.all;
                                localOrigin = _OriginFilter.all;
                              });
                              if (mounted) {
                                setState(() {
                                  _filter = _AccessFilter.all;
                                  _originFilter = _OriginFilter.all;
                                });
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
                if (useCombinedSegments) ...[
                  if (showAccessFilter) ...[
                    _buildFilterGroupLabel(palette, 'دسترسی'),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
                      child: Container(
                        key: const ValueKey<String>('archive_access_filter'),
                        height: _kControlHeight,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: palette.surfaceHover,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final entry in [
                              (val: _AccessFilter.all, label: 'همه'),
                              (val: _AccessFilter.free, label: 'رایگان'),
                              (val: _AccessFilter.paid, label: 'فروشی'),
                            ])
                              Expanded(
                                child: AsbSegmentPillItem(
                                  label: entry.label,
                                  selected: localFilter == entry.val,
                                  compact: true,
                                  onTap: () {
                                    setPopoverState(() => localFilter = entry.val);
                                    if (mounted) {
                                      setState(() => _filter = entry.val);
                                    }
                                  },
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  _buildFilterGroupLabel(palette, 'نوع اثر'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Container(
                      key: const ValueKey<String>('archive_origin_filter'),
                      height: _kControlHeight,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: palette.surfaceHover,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in [
                            (val: _OriginFilter.all, label: 'همه'),
                            (val: _OriginFilter.original, label: 'تألیفی'),
                            (val: _OriginFilter.translated, label: 'ترجمه'),
                          ])
                            Expanded(
                              child: AsbSegmentPillItem(
                                label: entry.label,
                                selected: localOrigin == entry.val,
                                compact: true,
                                onTap: () {
                                  setPopoverState(() => localOrigin = entry.val);
                                  if (mounted) {
                                    setState(() => _originFilter = entry.val);
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  for (final opt in [
                    (
                      val: _AccessFilter.all,
                      label: 'همه',
                      count: baseItems.length,
                    ),
                    (
                      val: _AccessFilter.free,
                      label: 'رایگان',
                      count: freeCount,
                    ),
                    (
                      val: _AccessFilter.paid,
                      label: 'فروشی',
                      count: paidCount,
                    ),
                  ])
                    AsbArchiveOptionTile(
                      label: opt.label,
                      count: opt.count,
                      selected: _filter == opt.val,
                      onTap: () {
                        if (mounted) {
                          setState(() => _filter = opt.val);
                        }
                        Navigator.of(dialogCtx).pop();
                      },
                    ),
                ],
              ],
            );
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openPicker = null);
      }
    }
  }

  Future<void> _showLatestCategoryPopover(
    BuildContext anchorContext,
    List<WorkSummary> baseItems,
    List<({String slug, String label, int count})> categories,
    bool showAccessFilter,
    bool showOriginFilter,
  ) async {
    setState(() => _openPicker = 'category');
    final palette = context.asb;
    var localCat = _latestCategory;
    var localFilter = _filter;
    var localOrigin = _originFilter;

    void applyCategoryChoice(String slug, BuildContext dialogCtx) {
      if (!mounted) return;
      setState(() {
        _latestCategory = slug;
        if (_filter != _AccessFilter.all || _originFilter != _OriginFilter.all) {
          final hasMatch = baseItems.any((b) {
            final catOk = slug == 'all' ||
                b.category.split('/').first.toLowerCase() == slug;
            return catOk &&
                _matchesAccess(b, _filter) &&
                _matchesOrigin(b, _originFilter);
          });
          if (!hasMatch) {
            _filter = _AccessFilter.all;
            _originFilter = _OriginFilter.all;
          }
        }
      });
      Navigator.of(dialogCtx).pop();
    }

    try {
      await showAsbAnchoredArchiveDialog<void>(
        context: context,
        anchorContext: anchorContext,
        alignRightEdge: true,
        minWidth: 236.0,
        maxWidthCap: 296.0,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (_, setPopoverState) {
            final hasAnyFilter = localCat != 'all' ||
                localFilter != _AccessFilter.all ||
                localOrigin != _OriginFilter.all;
            final options = <AsbArchiveSheetOption<String>>[
              AsbArchiveSheetOption<String>(
                value: 'all',
                label: 'همه‌ی دسته‌ها',
                count: baseItems.length,
                selected: localCat == 'all',
              ),
              for (final c in categories)
                AsbArchiveSheetOption<String>(
                  value: c.slug,
                  label: c.label,
                  count: c.count,
                  selected: localCat == c.slug,
                ),
            ];
            return Column(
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
                      if (hasAnyFilter) ...[
                        const SizedBox(width: 8),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              if (mounted) {
                                setState(() {
                                  _latestCategory = 'all';
                                  _filter = _AccessFilter.all;
                                  _originFilter = _OriginFilter.all;
                                });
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
                if (showAccessFilter) ...[
                  if (showOriginFilter)
                    _buildFilterGroupLabel(palette, 'دسترسی'),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      4,
                      showOriginFilter ? 0 : 8,
                      4,
                      showOriginFilter ? 2 : 8,
                    ),
                    child: Container(
                      key: const ValueKey<String>('archive_access_filter'),
                      height: _kControlHeight,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: palette.surfaceHover,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in [
                            (val: _AccessFilter.all, label: 'همه'),
                            (val: _AccessFilter.free, label: 'رایگان'),
                            (val: _AccessFilter.paid, label: 'فروشی'),
                          ])
                            Expanded(
                              child: AsbSegmentPillItem(
                                label: entry.label,
                                selected: localFilter == entry.val,
                                compact: true,
                                onTap: () {
                                  setPopoverState(() => localFilter = entry.val);
                                  if (mounted) {
                                    setState(() => _filter = entry.val);
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (showOriginFilter) ...[
                  _buildFilterGroupLabel(palette, 'نوع اثر'),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                    child: Container(
                      key: const ValueKey<String>('archive_origin_filter'),
                      height: _kControlHeight,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: palette.surfaceHover,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final entry in [
                            (val: _OriginFilter.all, label: 'همه'),
                            (val: _OriginFilter.original, label: 'تألیفی'),
                            (val: _OriginFilter.translated, label: 'ترجمه'),
                          ])
                            Expanded(
                              child: AsbSegmentPillItem(
                                label: entry.label,
                                selected: localOrigin == entry.val,
                                compact: true,
                                onTap: () {
                                  setPopoverState(() => localOrigin = entry.val);
                                  if (mounted) {
                                    setState(() => _originFilter = entry.val);
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (showAccessFilter || showOriginFilter)
                  Divider(height: 1, color: palette.border),
                const SizedBox(height: 4),
                for (final opt in options)
                  AsbArchiveOptionTile(
                    label: opt.label,
                    count: opt.count,
                    selected: opt.selected,
                    onTap: () => applyCategoryChoice(opt.value, dialogCtx),
                  ),
              ],
            );
          },
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _openPicker = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final ownedAccessTypes =
        ref.watch(ownedAccessTypesProvider).valueOrNull ??
            const <String, String>{};
    final topStats = ref.watch(homeTopStatsProvider).valueOrNull;

    final baseItems = _isLatest
        ? catalog.books
            .where(
              (b) =>
                  b.category != 'magazine' &&
                  b.category != 'creators' &&
                  !b.isUpcoming,
            )
            .take(_kLatestLimit)
            .toList(growable: false)
        : catalog.books
            .where(
              (b) =>
                  b.category == widget.categorySlug ||
                  b.category.startsWith('${widget.categorySlug}/'),
            )
            .toList(growable: false);

    final hasFree = baseItems.any((b) => !b.isUpcoming && !b.isPremium);
    final hasPaid = baseItems.any((b) => !b.isUpcoming && b.isPremium);
    final showAccessFilter = hasFree && hasPaid;

    final hasOriginal = baseItems.any((b) => !isTranslatedWork(b));
    final hasTranslated = baseItems.any((b) => isTranslatedWork(b));
    final showOriginFilter = hasOriginal && hasTranslated;

    final latestCats = _isLatest
        ? _buildLatestCategories(baseItems)
        : const <({String slug, String label, int count})>[];

    final isMagazine = widget.categorySlug.toLowerCase().startsWith('magazine');
    final showControls =
        baseItems.isNotEmpty && !isMagazine && (_isLatest || baseItems.length > 2);
    final showCategoryMenu = _isLatest && latestCats.length > 1;

    var items = baseItems.where((b) {
      if (_isLatest && _latestCategory != 'all') {
        final topSlug = b.category.split('/').first.toLowerCase();
        if (topSlug != _latestCategory) return false;
      }
      if (showAccessFilter && !_matchesAccess(b, _filter)) return false;
      if (showOriginFilter && !_matchesOrigin(b, _originFilter)) return false;
      return true;
    }).toList();

    final originalIndex = <String, int>{
      for (var i = 0; i < baseItems.length; i++) baseItems[i].slug: i,
    };

    if (_sort == _ArchiveSort.oldest) {
      items.sort(
        (a, b) =>
            (originalIndex[b.slug] ?? 0).compareTo(originalIndex[a.slug] ?? 0),
      );
    } else if (_sort == _ArchiveSort.popular && topStats != null) {
      final rankMap = <String, int>{};
      for (var i = 0; i < topStats.topViews.length; i++) {
        rankMap[topStats.topViews[i].slug] = i;
      }
      items.sort((a, b) {
        final ra = rankMap[a.slug] ?? 9999;
        final rb = rankMap[b.slug] ?? 9999;
        if (ra != rb) return ra.compareTo(rb);
        return (originalIndex[a.slug] ?? 0).compareTo(originalIndex[b.slug] ?? 0);
      });
    } else if (_sort == _ArchiveSort.title) {
      items.sort((a, b) => PersianUtils.comparePersian(a.title, b.title));
    } else if (_sort == _ArchiveSort.author) {
      items.sort((a, b) {
        final byAuthor = PersianUtils.comparePersian(a.author, b.author);
        return byAuthor != 0
            ? byAuthor
            : PersianUtils.comparePersian(a.title, b.title);
      });
    }

    final hPad = asbCenteredHorizontalPadding(MediaQuery.sizeOf(context).width);
    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                hPad,
                asbPageTopPadding(context, mobile: 18, desktop: 40),
                hPad,
                10,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      AsbSvgIcon(
                        _categorySvg(widget.categorySlug),
                        color: AsbColors.ochre,
                        size: 25,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          PersianUtils.categoryLabel(widget.categorySlug),
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(height: 2, color: AsbColors.ochre),
                  if (_isLatest) ...[
                    const SizedBox(height: 10),
                    Text(
                      'تازه‌ترین آثار منتشرشده در نشر اسب',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (showControls)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(hPad, 2, hPad, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (showCategoryMenu || showAccessFilter || showOriginFilter)
                          Flexible(
                            child: Builder(
                              builder: (catBtnCtx) => AsbArchivePickerTrigger(
                                key: const ValueKey<String>(
                                  'archive_cat_picker_btn',
                                ),
                                leadingSvg: AsbIcons.categoryGridRounded,
                                label: _categoryTriggerLabel(
                                  hasCategoryMenu: showCategoryMenu,
                                ),
                                isActive: (showCategoryMenu &&
                                        _latestCategory != 'all') ||
                                    _filter != _AccessFilter.all ||
                                    _originFilter != _OriginFilter.all,
                                isOpen: _openPicker == 'category' ||
                                    _openPicker == 'access',
                                onTap: () => showCategoryMenu
                                    ? _showLatestCategoryPopover(
                                        catBtnCtx,
                                        baseItems,
                                        latestCats,
                                        showAccessFilter,
                                        showOriginFilter,
                                      )
                                    : _showFilterPopover(
                                        catBtnCtx,
                                        baseItems,
                                        showAccessFilter: showAccessFilter,
                                        showOriginFilter: showOriginFilter,
                                      ),
                              ),
                            ),
                          )
                        else if (!_isLatest)
                          Text(
                            '${PersianUtils.toPersianDigits(baseItems.length)} اثر',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              color: palette.textMuted,
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        const SizedBox(width: 8),
                        Builder(
                          builder: (sortBtnCtx) => AsbArchivePickerTrigger(
                            key: const ValueKey<String>(
                              'archive_sort_picker_btn',
                            ),
                            leadingSvg: AsbIcons.sortLines,
                            label: _sortLabel(_sort),
                            isOpen: _openPicker == 'sort',
                            onTap: () => _showSortPopover(sortBtnCtx),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Divider(height: 1, thickness: 1, color: palette.border),
                  ],
                ),
              ),
            ),
          if (items.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  hPad,
                  16,
                  hPad,
                  AsbSpacing.screenBottomClearance,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 34,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        baseItems.isEmpty
                            ? 'هنوز اثری در این بخش منتشر نشده‌است.'
                            : _filter == _AccessFilter.free
                                ? 'اثر رایگانی در این بخش وجود ندارد.'
                                : _filter == _AccessFilter.paid
                                    ? 'اثر فروشی در این بخش وجود ندارد.'
                                    : 'اثری با این فیلتر پیدا نشد.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14,
                          color: palette.textSecondary,
                        ),
                      ),
                      if (baseItems.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: () {
                            setState(() {
                              _filter = _AccessFilter.all;
                              _originFilter = _OriginFilter.all;
                              final anyInCat = !_isLatest ||
                                  _latestCategory == 'all' ||
                                  baseItems.any(
                                    (b) =>
                                        b.category.split('/').first.toLowerCase() ==
                                        _latestCategory,
                                  );
                              if (!anyInCat) {
                                _latestCategory = 'all';
                              }
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AsbColors.ochre,
                            backgroundColor:
                                AsbColors.ochre.withValues(alpha: 0.1),
                            side: const BorderSide(color: AsbColors.ochre),
                            shape: const StadiumBorder(),
                            minimumSize: const Size(0, _kControlHeight),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          child: const Text(
                            'نمایش همه‌ی آثار',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else
            SliverLayoutBuilder(
              builder: (context, constraints) {
                final metrics = computeAsbBookGridMetrics(
                  maxWidth: constraints.crossAxisExtent,
                  textScale: MediaQuery.textScalerOf(context).scale(1.0),
                  isMagazine: isMagazine,
                  horizontalPadding: hPad * 2,
                );
                return SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    6,
                    hPad,
                    AsbSpacing.screenBottomClearance,
                  ),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: metrics.crossAxisCount,
                      mainAxisSpacing: metrics.mainAxisSpacing,
                      crossAxisSpacing: metrics.crossAxisSpacing,
                      mainAxisExtent: metrics.mainAxisExtent,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final WorkSummary work = items[index];
                        return WorkCard(
                          work: work,
                          width: null,
                          compact: metrics.compact,
                          pinPillToBottom: true,
                          coverAspectRatio: isMagazine
                              ? 4 / 3
                              : AsbSpacing.bookCoverAspectRatio,
                          isUnlocked: ownedSlugs.contains(work.slug),
                          accessType: ownedAccessTypes[work.slug],
                          onTap: () =>
                              context.push('/work/${work.slug}', extra: work),
                        );
                      },
                      childCount: items.length,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
      ),
    );
  }
}

