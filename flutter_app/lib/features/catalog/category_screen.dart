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
/// and sort controls mirroring the mobile website.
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
      backgroundColor: p.bgBody,
      appBar: AppBar(
        title: AsbWordmark(width: 72, height: 20, color: p.textPrimary),
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.categoryId != null &&
                          widget.categoryId != 'latest') ...[
                        AsbSvgIcon(
                          AsbSvgIcons.forCategory(widget.categoryId!),
                          color: AsbColors.accentOchre,
                          size: 23,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbTheme.fontBody,
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.subtitle!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 13.5,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '${PersianUtils.toPersianDigits(works.length)} اثر',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 12.5,
                      color: p.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const AsbOrnamentRule(maxWidth: 220),
                  const SizedBox(height: 18),
                  // Access Filter & Sort Controls (capsule pills)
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
                        const SizedBox(width: 12),
                        Container(width: 1, height: 22, color: p.border),
                        const SizedBox(width: 12),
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
                  const SizedBox(height: 10),
                  Divider(height: 1, thickness: 1, color: p.border),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final work = works[index];
                    return AsbStoryRowCard(
                      work: work,
                      showDivider: index < works.length - 1,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => WorkDetailScreen(work: work),
                          ),
                        );
                      },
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
      color: active ? AsbColors.accentOchre.withAlpha(36) : p.bgSurface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AsbColors.accentOchre : p.border,
              width: active ? 1.2 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 12.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AsbColors.accentOchre : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
