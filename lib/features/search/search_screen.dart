import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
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
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            controller: _controller,
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'جست‌وجوی عنوان، نویسنده، مترجم یا دسته…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _controller.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
              filled: true,
              fillColor: palette.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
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
                        'نتیجه‌ای برای «$_query» پیدا نشد.',
                        style: TextStyle(color: palette.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 14,
                        childAspectRatio: 0.50,
                      ),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final work = results[index];
                        return WorkCard(
                          work: work,
                          width: null,
                          showCategoryBadge: true,
                          onTap: () =>
                              context.push('/work/${work.slug}', extra: work),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
