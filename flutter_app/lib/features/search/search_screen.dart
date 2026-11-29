import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../catalog/category_screen.dart';
import '../work/work_detail_screen.dart';

/// Live Persian-normalized search screen mirroring 06-inline-smart-search-system.js.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();
    final trimmed = _query.trim();
    final results =
        trimmed.isEmpty ? const <WorkItem>[] : catalog.searchWorks(trimmed);

    return Column(
      children: [
        Container(
          color: p.bgSurface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'جست‌وجوی عنوان، نویسنده، مترجم یا موضوع…',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              suffixIcon: trimmed.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _controller.clear();
                        setState(() => _query = '');
                      },
                    )
                  : const Icon(Icons.search_rounded, size: 20),
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: p.border),
        Expanded(
          child: trimmed.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
                  children: [
                    Text(
                      'موضوع‌های پرطرفدار',
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: catalog.topTags.map((tag) {
                        return Material(
                          color: p.bgSurface,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => CategoryScreen(
                                    title: tag,
                                    tagFilter: tag,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.border),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontFamily: AsbTheme.fontBody,
                                  fontSize: 13,
                                  color: p.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 28),
                    Text(
                      'پیشنهاد برای شروع',
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final work in catalog.homeLatestWorks.take(4))
                      AsbStoryRowCard(
                        work: work,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => WorkDetailScreen(work: work),
                            ),
                          );
                        },
                      ),
                  ],
                )
              : results.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AsbLogoMark(
                              size: 42,
                              color: AsbColors.accentOchre,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'متأسفانه نتیجه‌ای یافت نشد.',
                              style: TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'واژه‌ی دیگری را امتحان کنید یا میان موضوع‌ها بگردید.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 13,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                      itemCount: results.length + 1,
                      itemBuilder: (context, index) {
                        if (index == 0) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Text(
                              '${PersianUtils.toPersianDigits(results.length)} نتیجه یافت شد',
                              style: TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 12.5,
                                color: p.textSecondary,
                              ),
                            ),
                          );
                        }
                        final work = results[index - 1];
                        return AsbStoryRowCard(
                          work: work,
                          showDivider: index < results.length,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => WorkDetailScreen(work: work),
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
