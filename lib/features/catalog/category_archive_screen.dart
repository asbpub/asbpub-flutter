import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/work_card.dart';

enum _AccessFilter { all, free, paid }

enum _ArchiveSort { newest, title }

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

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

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

    if (_sort == _ArchiveSort.title) {
      items.sort((a, b) => a.title.compareTo(b.title));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          PersianUtils.categoryLabel(widget.categorySlug),
          style: const TextStyle(fontFamily: AsbFonts.reading),
        ),
        actions: [
          PopupMenuButton<_ArchiveSort>(
            initialValue: _sort,
            icon: const Icon(Icons.sort_rounded),
            onSelected: (value) => setState(() => _sort = value),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: _ArchiveSort.newest,
                child: Text('تازه‌ترین'),
              ),
              PopupMenuItem(
                value: _ArchiveSort.title,
                child: Text('بر اساس عنوان'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                _FilterChip(
                  label: 'همه',
                  selected: _filter == _AccessFilter.all,
                  onSelected: () => setState(() => _filter = _AccessFilter.all),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'رایگان',
                  selected: _filter == _AccessFilter.free,
                  onSelected: () => setState(() => _filter = _AccessFilter.free),
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'پولی',
                  selected: _filter == _AccessFilter.paid,
                  onSelected: () => setState(() => _filter = _AccessFilter.paid),
                ),
                const Spacer(),
                Text(
                  '${PersianUtils.toPersianDigits(items.length)} اثر',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Text(
                      'اثری در این بخش پیدا نشد.',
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
                      childAspectRatio: 0.52,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final work = items[index];
                      return WorkCard(
                        work: work,
                        width: null,
                        onTap: () =>
                            context.push('/work/${work.slug}', extra: work),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AsbColors.ochre.withValues(alpha: 0.2),
      onSelected: (_) => onSelected(),
    );
  }
}
