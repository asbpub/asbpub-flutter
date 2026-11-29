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
  final FocusNode _focusNode = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();
    final trimmed = _query.trim();
    final results =
        trimmed.isEmpty ? const <WorkItem>[] : catalog.searchWorks(trimmed);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: TextField(
          controller: _controller,
          focusNode: _focusNode,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: 'جست‌وجوی عنوان، نویسنده، مترجم یا موضوع…',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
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
      body: trimmed.isEmpty
          ? ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
              children: [
                Text(
                  'موضوع‌های پرطرفدار',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontUi,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: catalog.topTags.map((tag) {
                    return ActionChip(
                      label: Text(
                        tag,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 13,
                          color: p.textPrimary,
                        ),
                      ),
                      backgroundColor: p.bgSurface,
                      side: BorderSide(color: p.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CategoryScreen(
                              title: tag,
                              tagFilter: tag,
                            ),
                          ),
                        );
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 28),
                Text(
                  'پیشنهاد برای شروع',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontUi,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final work in catalog.homeLatestWorks.take(4)) ...[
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
                  const SizedBox(height: 10),
                ],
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
                            fontFamily: AsbTheme.fontUi,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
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
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
                  itemCount: results.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Text(
                        '${PersianUtils.toPersianDigits(results.length)} نتیجه یافت شد',
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 12.5,
                          color: p.textSecondary,
                        ),
                      );
                    }
                    final work = results[index - 1];
                    return AsbStoryRowCard(
                      work: work,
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
    );
  }
}
