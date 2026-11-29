import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../work/work_detail_screen.dart';

/// Archive screen for categories, latest works, or topic tags, with access filters
/// and sort controls mirroring js/src/24-archive-sort-controls.js.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({
    super.key,
    required this.title,
    this.subtitle,
    this.categoryId,
    this.tagFilter,
  });

  final String title;
  final String? subtitle;
  final String? categoryId;
  final String? tagFilter;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  WorkAccessFilter _accessFilter = WorkAccessFilter.all;
  WorkSortOrder _sortOrder = WorkSortOrder.newest;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();

    final baseList = widget.tagFilter != null
        ? catalog.worksForTag(widget.tagFilter!)
        : catalog.worksForCategory(widget.categoryId ?? 'latest');

    final works = CatalogProvider.filterAndSort(
      baseList,
      accessFilter: _accessFilter,
      sortOrder: _sortOrder,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: TextStyle(
            fontFamily: AsbTheme.fontUi,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
          ),
        ),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (widget.categoryId != null &&
                          widget.categoryId != 'latest') ...[
                        Icon(
                          asbCategoryIcon(widget.categoryId!),
                          color: AsbColors.accentOchre,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            fontFamily: AsbTheme.fontDisplay,
                            fontSize: 22,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                      Text(
                        '${PersianUtils.toPersianDigits(works.length)} اثر',
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 12.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.subtitle!,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 13.5,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  const AsbOrnamentRule(),
                  const SizedBox(height: 14),
                  // Access Filter & Sort Controls
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChipButton(
                          label: 'همه',
                          active: _accessFilter == WorkAccessFilter.all,
                          onTap: () => setState(
                            () => _accessFilter = WorkAccessFilter.all,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipButton(
                          label: 'رایگان',
                          active: _accessFilter == WorkAccessFilter.free,
                          onTap: () => setState(
                            () => _accessFilter = WorkAccessFilter.free,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipButton(
                          label: 'پولی',
                          active: _accessFilter == WorkAccessFilter.paid,
                          onTap: () => setState(
                            () => _accessFilter = WorkAccessFilter.paid,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Container(width: 1, height: 22, color: p.border),
                        const SizedBox(width: 14),
                        _FilterChipButton(
                          label: 'تازه‌ترین',
                          active: _sortOrder == WorkSortOrder.newest,
                          onTap: () =>
                              setState(() => _sortOrder = WorkSortOrder.newest),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipButton(
                          label: 'الفبایی',
                          active: _sortOrder == WorkSortOrder.titleAsc,
                          onTap: () => setState(
                            () => _sortOrder = WorkSortOrder.titleAsc,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (works.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AsbLogoMark(
                        size: 40,
                        color: p.textSecondary.withAlpha(110),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'اثری با این فیلتر پیدا نشد.',
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 14.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final work = works[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AsbStoryRowCard(
                        work: work,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => WorkDetailScreen(work: work),
                            ),
                          );
                        },
                      ),
                    );
                  },
                  childCount: works.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Material(
      color: active ? AsbColors.accentOchre : p.bgSurface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? AsbColors.accentOchre : p.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbTheme.fontUi,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
