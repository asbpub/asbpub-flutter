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

enum _ArchiveSort { newest, popular }

class CategoryArchiveScreen extends ConsumerStatefulWidget {
  const CategoryArchiveScreen({super.key, required this.categorySlug});

  final String categorySlug;

  @override
  ConsumerState<CategoryArchiveScreen> createState() =>
      _CategoryArchiveScreenState();
}

class _CategoryArchiveScreenState extends ConsumerState<CategoryArchiveScreen> {
  _AccessFilter _filter = _AccessFilter.all;
  _ArchiveSort _sort = _ArchiveSort.newest;

  String _categorySvg(String slug) {
    final s = slug.toLowerCase();
    if (s.startsWith('flash-fiction')) return AsbIcons.flashFiction;
    if (s.startsWith('short-story')) return AsbIcons.shortStory;
    if (s.startsWith('novelette')) return AsbIcons.novelette;
    if (s.startsWith('novel')) return AsbIcons.novel;
    if (s.startsWith('non-fiction')) return AsbIcons.nonFiction;
    if (s.startsWith('magazine')) return AsbIcons.magazine;
    return AsbIcons.shortStory;
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final topStats = ref.watch(homeTopStatsProvider).valueOrNull;

    var items = catalog.books.where((b) {
      final matchesCategory = b.category == widget.categorySlug ||
          b.category.startsWith('${widget.categorySlug}/');
      if (!matchesCategory) return false;
      return switch (_filter) {
        _AccessFilter.all => true,
        _AccessFilter.free => !b.isPremium,
        _AccessFilter.paid => b.isPremium,
      };
    }).toList();

    if (_sort == _ArchiveSort.popular && topStats != null) {
      final rankMap = <String, int>{};
      for (var i = 0; i < topStats.topViews.length; i++) {
        rankMap[topStats.topViews[i].slug] = i;
      }
      items.sort((a, b) {
        final ra = rankMap[a.slug] ?? 999;
        final rb = rankMap[b.slug] ?? 999;
        if (ra != rb) return ra.compareTo(rb);
        return items.indexOf(a).compareTo(items.indexOf(b));
      });
    }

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
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _SortUnderlineTab(
                          label: 'تازه‌ترین',
                          selected: _sort == _ArchiveSort.newest,
                          onTap: () => setState(() => _sort = _ArchiveSort.newest),
                        ),
                        const SizedBox(width: 14),
                        _SortUnderlineTab(
                          label: 'پُرخواننده‌ترین',
                          selected: _sort == _ArchiveSort.popular,
                          onTap: () => setState(() => _sort = _ArchiveSort.popular),
                        ),
                      ],
                    ),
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
                            onTap: () =>
                                setState(() => _filter = _AccessFilter.all),
                          ),
                          _SegmentPillItem(
                            label: 'رایگان',
                            selected: _filter == _AccessFilter.free,
                            onTap: () =>
                                setState(() => _filter = _AccessFilter.free),
                          ),
                          _SegmentPillItem(
                            label: 'فروشی',
                            selected: _filter == _AccessFilter.paid,
                            onTap: () =>
                                setState(() => _filter = _AccessFilter.paid),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
                final isMagazine =
                    widget.categorySlug.toLowerCase().startsWith('magazine');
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

class _SortUnderlineTab extends StatelessWidget {
  const _SortUnderlineTab({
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
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AsbColors.ochre : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? palette.textPrimary : palette.textMuted,
          ),
        ),
      ),
    );
  }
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
