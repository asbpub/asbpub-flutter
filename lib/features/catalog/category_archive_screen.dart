import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/work_card.dart';

enum _AccessFilter { all, free, paid }

enum _ArchiveSort { newest, popular, title, author }

const _kLatestClockSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/>'
    '</svg>';

const _kSortIconSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M3 6h18"/><path d="M7 12h10"/><path d="M10 18h4"/>'
    '</svg>';

const _kCategoryGridSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="3" y="3" width="7" height="7" rx="1"/>'
    '<rect x="14" y="3" width="7" height="7" rx="1"/>'
    '<rect x="3" y="14" width="7" height="7" rx="1"/>'
    '<rect x="14" y="14" width="7" height="7" rx="1"/>'
    '</svg>';

const _kChevronDownSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round">'
    '<polyline points="6 9 12 15 18 9"/>'
    '</svg>';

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
  static const double _kControlHeight = 36.0;

  _AccessFilter _filter = _AccessFilter.all;
  _ArchiveSort _sort = _ArchiveSort.newest;
  String _latestCategory = 'all';
  String? _openPicker;

  bool get _isLatest => widget.categorySlug.toLowerCase() == 'latest';

  String _categorySvg(String slug) {
    final s = slug.toLowerCase();
    if (s == 'latest') return _kLatestClockSvg;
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
      final chosen = await _showArchivePickerPopover<_ArchiveSort>(
        context: context,
        anchorContext: anchorContext,
        alignStartInRtl: false,
        title: 'مرتب‌سازی بر اساس',
        options: [
          for (final mode in _ArchiveSort.values)
            _SheetOption<_ArchiveSort>(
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
    final catActive = hasCategoryMenu && _latestCategory != 'all';
    final catLabel = catActive ? PersianUtils.categoryLabel(_latestCategory) : '';
    final accessText = switch (_filter) {
      _AccessFilter.all => '',
      _AccessFilter.free => 'رایگان',
      _AccessFilter.paid => 'فروشی',
    };
    if (catActive && accessText.isNotEmpty) {
      return '$catLabel · $accessText';
    }
    if (catActive) {
      return catLabel;
    }
    if (accessText.isNotEmpty) {
      return hasCategoryMenu ? 'دسته‌بندی · $accessText' : accessText;
    }
    return 'دسته‌بندی';
  }

  Future<void> _showAccessPopover(
    BuildContext anchorContext,
    List<WorkSummary> baseItems,
  ) async {
    setState(() => _openPicker = 'access');
    final palette = context.asb;
    final freeCount = baseItems.where((b) => !b.isUpcoming && !b.isPremium).length;
    final paidCount = baseItems.where((b) => !b.isUpcoming && b.isPremium).length;
    try {
      await _showAnchoredArchiveDialog<void>(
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
                  if (_filter != _AccessFilter.all) ...[
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () {
                        if (mounted) {
                          setState(() => _filter = _AccessFilter.all);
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
                  ],
                ],
              ),
            ),
            Divider(height: 1, color: palette.border),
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
              _ArchiveOptionTile(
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
  ) async {
    setState(() => _openPicker = 'category');
    final palette = context.asb;
    var localCat = _latestCategory;
    var localFilter = _filter;

    void applyCategoryChoice(String slug, BuildContext dialogCtx) {
      if (!mounted) return;
      setState(() {
        _latestCategory = slug;
        if (_filter != _AccessFilter.all) {
          final hasMatch = baseItems.any((b) {
            final catOk = slug == 'all' ||
                b.category.split('/').first.toLowerCase() == slug;
            if (!catOk) return false;
            return switch (_filter) {
              _AccessFilter.all => true,
              _AccessFilter.free => !b.isUpcoming && !b.isPremium,
              _AccessFilter.paid => !b.isUpcoming && b.isPremium,
            };
          });
          if (!hasMatch) {
            _filter = _AccessFilter.all;
          }
        }
      });
      Navigator.of(dialogCtx).pop();
    }

    try {
      await _showAnchoredArchiveDialog<void>(
        context: context,
        anchorContext: anchorContext,
        alignRightEdge: true,
        minWidth: 236.0,
        maxWidthCap: 296.0,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (_, setPopoverState) {
            final hasAnyFilter =
                localCat != 'all' || localFilter != _AccessFilter.all;
            final options = <_SheetOption<String>>[
              _SheetOption<String>(
                value: 'all',
                label: 'همه‌ی دسته‌ها',
                count: baseItems.length,
                selected: localCat == 'all',
              ),
              for (final c in categories)
                _SheetOption<String>(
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
                        GestureDetector(
                          onTap: () {
                            if (mounted) {
                              setState(() {
                                _latestCategory = 'all';
                                _filter = _AccessFilter.all;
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
                      ],
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                if (showAccessFilter) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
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
                              child: _SegmentPillItem(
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
                  Divider(height: 1, color: palette.border),
                ],
                const SizedBox(height: 4),
                for (final opt in options)
                  _ArchiveOptionTile(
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
      if (!showAccessFilter) return true;
      return switch (_filter) {
        _AccessFilter.all => true,
        _AccessFilter.free => !b.isUpcoming && !b.isPremium,
        _AccessFilter.paid => !b.isUpcoming && b.isPremium,
      };
    }).toList();

    final originalIndex = <String, int>{
      for (var i = 0; i < baseItems.length; i++) baseItems[i].slug: i,
    };

    if (_sort == _ArchiveSort.popular && topStats != null) {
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

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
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
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (showCategoryMenu || showAccessFilter)
                          Flexible(
                            child: Builder(
                              builder: (catBtnCtx) => _ArchivePickerTrigger(
                                key: const ValueKey<String>(
                                  'archive_cat_picker_btn',
                                ),
                                leadingSvg: _kCategoryGridSvg,
                                label: _categoryTriggerLabel(
                                  hasCategoryMenu: showCategoryMenu,
                                ),
                                isActive: (showCategoryMenu &&
                                        _latestCategory != 'all') ||
                                    _filter != _AccessFilter.all,
                                isOpen: _openPicker == 'category' ||
                                    _openPicker == 'access',
                                onTap: () => showCategoryMenu
                                    ? _showLatestCategoryPopover(
                                        catBtnCtx,
                                        baseItems,
                                        latestCats,
                                        showAccessFilter,
                                      )
                                    : _showAccessPopover(catBtnCtx, baseItems),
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
                          builder: (sortBtnCtx) => _ArchivePickerTrigger(
                            key: const ValueKey<String>(
                              'archive_sort_picker_btn',
                            ),
                            leadingSvg: _kSortIconSvg,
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
                padding: const EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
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
                        _filter == _AccessFilter.free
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
                  horizontalPadding: 32.0,
                );
                return SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    6,
                    16,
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

class _ArchivePickerTrigger extends StatelessWidget {
  const _ArchivePickerTrigger({
    super.key,
    this.leadingSvg,
    required this.label,
    this.isActive = false,
    required this.isOpen,
    required this.onTap,
  });

  final String? leadingSvg;
  final String label;
  final bool isActive;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final accent = isActive ? AsbColors.ochre : palette.textSecondary;
    return Material(
      color: isActive
          ? AsbColors.ochre.withValues(alpha: 0.1)
          : palette.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: _CategoryArchiveScreenState._kControlHeight,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: (isOpen || isActive) ? AsbColors.ochre : palette.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leadingSvg != null) ...[
                AsbSvgIcon(
                  leadingSvg!,
                  size: 14,
                  color: accent,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    height: 1.0,
                    fontWeight: FontWeight.w500,
                    color: isActive ? AsbColors.ochre : palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 160),
                child: AsbSvgIcon(
                  _kChevronDownSvg,
                  size: 14,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetOption<T> {
  const _SheetOption({
    required this.value,
    required this.label,
    this.count,
    required this.selected,
  });

  final T value;
  final String label;
  final int? count;
  final bool selected;
}

class _ArchiveOptionTile extends StatelessWidget {
  const _ArchiveOptionTile({
    required this.label,
    this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9.5),
        decoration: BoxDecoration(
          color: selected
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? AsbColors.ochre : palette.textSecondary,
                ),
              ),
            ),
            if (count != null)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  PersianUtils.toPersianDigits(count!),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textMuted,
                  ),
                ),
              ),
            if (selected)
              const Icon(
                Icons.check_rounded,
                size: 16,
                color: AsbColors.ochre,
              ),
          ],
        ),
      ),
    );
  }
}

Future<T?> _showAnchoredArchiveDialog<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required bool alignRightEdge,
  required WidgetBuilder builder,
  double minWidth = 210.0,
  double maxWidthCap = 280.0,
}) {
  final palette = context.asb;
  final anchorBox = anchorContext.findRenderObject() as RenderBox?;
  final overlayBox =
      Navigator.of(context, rootNavigator: true).overlay?.context.findRenderObject()
          as RenderBox?;
  final Offset origin = (anchorBox != null && anchorBox.hasSize)
      ? anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox)
      : Offset.zero;
  final Size anchorSize =
      (anchorBox != null && anchorBox.hasSize) ? anchorBox.size : const Size(120, 36);
  final Rect anchorRect = origin & anchorSize;

  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (dialogCtx, _, _) {
      final mq = MediaQuery.of(dialogCtx);
      final maxWidth = math.min(maxWidthCap, mq.size.width - 24.0);
      final maxHeight = math.min(400.0, mq.size.height * 0.65);
      return Material(
        type: MaterialType.transparency,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: CustomSingleChildLayout(
            delegate: _ArchivePopoverDelegate(
              anchorRect: anchorRect,
              alignRightEdge: alignRightEdge,
              safeTop: mq.padding.top,
              safeBottom: mq.padding.bottom,
              minWidth: minWidth,
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: Container(
              key: const ValueKey<String>('archive_picker_popover'),
              constraints: BoxConstraints(
                minWidth: minWidth,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: builder(dialogCtx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          alignment: alignRightEdge ? Alignment.topRight : Alignment.topLeft,
          child: child,
        ),
      );
    },
  );
}

Future<T?> _showArchivePickerPopover<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required bool alignStartInRtl,
  required String title,
  required List<_SheetOption<T>> options,
}) {
  final palette = context.asb;
  return _showAnchoredArchiveDialog<T>(
    context: context,
    anchorContext: anchorContext,
    alignRightEdge: alignStartInRtl,
    builder: (dialogCtx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Text(
            title,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
          ),
        ),
        Divider(height: 1, color: palette.border),
        const SizedBox(height: 4),
        for (final opt in options)
          _ArchiveOptionTile(
            label: opt.label,
            count: opt.count,
            selected: opt.selected,
            onTap: () => Navigator.of(dialogCtx).pop(opt.value),
          ),
      ],
    ),
  );
}

class _ArchivePopoverDelegate extends SingleChildLayoutDelegate {
  _ArchivePopoverDelegate({
    required this.anchorRect,
    required this.alignRightEdge,
    required this.safeTop,
    required this.safeBottom,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
  });

  final Rect anchorRect;
  final bool alignRightEdge;
  final double safeTop;
  final double safeBottom;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;

  static const double _gap = 8.0;
  static const double _edge = 12.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      minWidth: math.min(minWidth, maxWidth),
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final desiredLeft = alignRightEdge
        ? (anchorRect.right - childSize.width)
        : anchorRect.left;
    final left = desiredLeft
        .clamp(_edge, math.max(_edge, size.width - childSize.width - _edge))
        .toDouble();

    final minTop = safeTop + 8.0;
    final maxTop = math.max(
      minTop,
      size.height - safeBottom - childSize.height - 8.0,
    );
    var top = anchorRect.bottom + _gap;
    if (top > maxTop && (anchorRect.top - _gap - childSize.height) >= minTop) {
      top = anchorRect.top - _gap - childSize.height;
    }
    top = top.clamp(minTop, maxTop).toDouble();
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(covariant _ArchivePopoverDelegate oldDelegate) {
    return oldDelegate.anchorRect != anchorRect ||
        oldDelegate.alignRightEdge != alignRightEdge ||
        oldDelegate.safeTop != safeTop ||
        oldDelegate.safeBottom != safeBottom;
  }
}

class _SegmentPillItem extends StatelessWidget {
  const _SegmentPillItem({
    required this.label,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11),
        decoration: BoxDecoration(
          color: selected ? palette.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12,
            height: 1.0,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.textPrimary : palette.textMuted,
          ),
        ),
      ),
    );
  }
}
