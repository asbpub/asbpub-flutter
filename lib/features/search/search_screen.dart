import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/work_card.dart';

/// Tolerant Persian search helper (matches with or without ZWNJ / Arabic chars).
List<WorkSummary> filterWorksByQuery(List<WorkSummary> books, String query) {
  final norm = PersianUtils.normalizeForSearch(query);
  if (norm.isEmpty) return const [];
  final compact = PersianUtils.normalizeCompact(query);

  return books.where((w) {
    final haystack = PersianUtils.normalizeForSearch(
      '${w.title} ${w.author} ${w.translator} ${PersianUtils.categoryLabel(w.category)}',
    );
    if (haystack.contains(norm)) return true;
    final compactHaystack = haystack.replaceAll(' ', '');
    return compactHaystack.contains(compact);
  }).toList(growable: false);
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final TextEditingController _controller;
  late String _query;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _controller = TextEditingController(text: _query);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final results = filterWorksByQuery(catalog.books, _query);

    final hPad = asbCenteredHorizontalPadding(MediaQuery.sizeOf(context).width);

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            asbPageTopPadding(context, mobile: 14, desktop: 36),
            hPad,
            10,
          ),
          child: TextField(
            controller: _controller,
            contextMenuBuilder: buildAsbTextContextMenu,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'جست‌وجو در نشر اسب…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _controller.clear();
                        setState(() => _query = '');
                      },
                      icon: AsbSvgIcon(
                        AsbIcons.close,
                        size: 20,
                        color: palette.textSecondary,
                      ),
                    )
                  : null,
              filled: true,
              fillColor: palette.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AsbColors.ochre, width: 1.5),
              ),
            ),
          ),
        ),
        Expanded(
          child: _query.trim().isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.search_rounded,
                          size: 44,
                          color: palette.textMuted.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'نام کتاب، نویسنده یا مترجم را بنویسید',
                          style: TextStyle(color: palette.textMuted),
                        ),
                      ],
                    ),
                  ),
                )
              : results.isEmpty
                  ? Center(
                      child: Text(
                        'متأسفانه نتیجه‌ای یافت نشد.',
                        style: TextStyle(color: palette.textMuted),
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final hPad = asbCenteredHorizontalPadding(
                          constraints.maxWidth,
                        );
                        final metrics = computeAsbBookGridMetrics(
                          maxWidth: constraints.maxWidth,
                          textScale: MediaQuery.textScalerOf(context).scale(1.0),
                          hasExtraBadge: true,
                          horizontalPadding: hPad * 2,
                        );
                        return GridView.builder(
                          padding: EdgeInsets.fromLTRB(
                            hPad,
                            16,
                            hPad,
                            AsbSpacing.screenBottomClearance,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: metrics.crossAxisCount,
                            mainAxisSpacing: metrics.mainAxisSpacing,
                            crossAxisSpacing: metrics.crossAxisSpacing,
                            mainAxisExtent: metrics.mainAxisExtent,
                          ),
                          itemCount: results.length,
                          itemBuilder: (context, index) {
                            final work = results[index];
                            return WorkCard(
                              work: work,
                              width: null,
                              compact: metrics.compact,
                              pinPillToBottom: true,
                              showCategoryBadge: true,
                              onTap: () => context.push(
                                '/work/${work.slug}',
                                extra: work,
                              ),
                            );
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
