import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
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

  _AccessFilter _filter = _AccessFilter.all;
  _ArchiveSort _sort = _ArchiveSort.newest;
  String _latestCategory = 'all';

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

  Future<void> _showSortSheet() async {
    final chosen = await _showArchiveOptionSheet<_ArchiveSort>(
      context: context,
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
  }

  Future<void> _showCategorySheet(
    int totalCount,
    List<({String slug, String label, int count})> categories,
  ) async {
    final chosen = await _showArchiveOptionSheet<String>(
      context: context,
      title: 'دسته‌بندی آثار',
      options: [
        _SheetOption<String>(
          value: 'all',
          label: 'همه‌ی دسته‌ها',
          count: totalCount,
          selected: _latestCategory == 'all',
        ),
        for (final c in categories)
          _SheetOption<String>(
            value: c.slug,
            label: c.label,
            count: c.count,
            selected: _latestCategory == c.slug,
          ),
      ],
    );
    if (chosen != null && mounted) {
      setState(() => _latestCategory = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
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

    final activeCatLabel = _latestCategory == 'all'
        ? 'همه‌ی دسته‌ها'
        : PersianUtils.categoryLabel(_latestCategory);

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: CustomScrollView(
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
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (_isLatest && latestCats.length > 1)
                              _ArchivePickerTrigger(
                                key: const ValueKey<String>(
                                  'archive_cat_picker_btn',
                                ),
                                label: activeCatLabel,
                                onTap: () => _showCategorySheet(
                                  baseItems.length,
                                  latestCats,
                                ),
                              ),
                            if (showAccessFilter)
                              Container(
                                padding: const EdgeInsets.all(3),
                                decoration: BoxDecoration(
                                  color: palette.surfaceHover,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: palette.border.withValues(alpha: 0.7),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _SegmentPillItem(
                                      label: 'همه',
                                      selected: _filter == _AccessFilter.all,
                                      onTap: () => setState(
                                        () => _filter = _AccessFilter.all,
                                      ),
                                    ),
                                    _SegmentPillItem(
                                      label: 'رایگان',
                                      selected: _filter == _AccessFilter.free,
                                      onTap: () => setState(
                                        () => _filter = _AccessFilter.free,
                                      ),
                                    ),
                                    _SegmentPillItem(
                                      label: 'فروشی',
                                      selected: _filter == _AccessFilter.paid,
                                      onTap: () => setState(
                                        () => _filter = _AccessFilter.paid,
                                      ),
                                    ),
                                  ],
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
                              ),
                          ],
                        ),
                        _ArchivePickerTrigger(
                          key: const ValueKey<String>('archive_sort_picker_btn'),
                          leadingSvg: _kSortIconSvg,
                          label: _sortLabel(_sort),
                          onTap: _showSortSheet,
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
                padding: const EdgeInsets.symmetric(vertical: 64),
                child: Center(
                  child: Text(
                    'اثری در این بخش پیدا نشد.',
                    style: TextStyle(color: palette.textMuted),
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
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 48),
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
                          coverAspectRatio: isMagazine ? 4 / 3 : 3 / 4,
                          isUnlocked: ownedSlugs.contains(work.slug),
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
    );
  }
}

class _ArchivePickerTrigger extends StatelessWidget {
  const _ArchivePickerTrigger({
    super.key,
    this.leadingSvg,
    required this.label,
    required this.onTap,
  });

  final String? leadingSvg;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingSvg != null) ...[
                AsbSvgIcon(
                  leadingSvg!,
                  size: 14,
                  color: palette.textSecondary,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(width: 4),
              AsbSvgIcon(
                _kChevronDownSvg,
                size: 14,
                color: palette.textSecondary,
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

Future<T?> _showArchiveOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<_SheetOption<T>> options,
}) {
  final palette = context.asb;
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Divider(height: 1, color: palette.border),
              const SizedBox(height: 6),
              for (final opt in options)
                InkWell(
                  onTap: () => Navigator.of(sheetCtx).pop(opt.value),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: opt.selected
                          ? AsbColors.ochre.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            opt.label,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: opt.selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: opt.selected
                                  ? AsbColors.ochre
                                  : palette.textSecondary,
                            ),
                          ),
                        ),
                        if (opt.count != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 10),
                            child: Text(
                              PersianUtils.toPersianDigits(opt.count!),
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                color: palette.textMuted,
                              ),
                            ),
                          ),
                        if (opt.selected)
                          const Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: AsbColors.ochre,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SegmentPillItem extends StatelessWidget {
  const _SegmentPillItem({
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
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
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.textPrimary : palette.textMuted,
          ),
        ),
      ),
    );
  }
}
