import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';

const _categoryEntries = [
  (slug: 'flash-fiction', title: 'داستان برق‌آسا', icon: Icons.bolt_rounded),
  (slug: 'short-story', title: 'داستان کوتاه', icon: Icons.menu_book_rounded),
  (slug: 'novelette', title: 'داستان بلند', icon: Icons.bookmark_border_rounded),
  (slug: 'novel', title: 'رمان', icon: Icons.auto_stories_rounded),
  (slug: 'non-fiction', title: 'ناداستان', icon: Icons.edit_note_rounded),
  (slug: 'magazine', title: 'مجله‌ی اسب', icon: Icons.newspaper_rounded),
];

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'دسته‌بندی آثار',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontFamily: AsbFonts.reading,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.55,
          ),
          itemCount: _categoryEntries.length,
          itemBuilder: (context, index) {
            final entry = _categoryEntries[index];
            final count = catalog.books
                .where((b) =>
                    b.category == entry.slug ||
                    b.category.startsWith('${entry.slug}/'))
                .length;
            return InkWell(
              onTap: () => context.push('/category/${entry.slug}'),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(entry.icon, color: AsbColors.ochre, size: 26),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          style: const TextStyle(
                            fontFamily: AsbFonts.reading,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${PersianUtils.toPersianDigits(count)} اثر',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 20),
        ListTile(
          tileColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          leading: const Icon(Icons.people_outline_rounded, color: AsbColors.ochre),
          title: const Text(
            'پدیدآورندگان',
            style: TextStyle(
              fontFamily: AsbFonts.reading,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            'فهرست نویسندگان، مترجمان، ویراستاران و طراحان',
            style: TextStyle(fontSize: 12, color: palette.textMuted),
          ),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => context.push('/creators'),
        ),
        if (catalog.series.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'مجموعه‌ها',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontFamily: AsbFonts.reading,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 10),
          for (final s in catalog.series)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                tileColor: palette.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: palette.border),
                ),
                leading: const Icon(Icons.collections_bookmark_outlined,
                    color: AsbColors.ochre),
                title: Text(
                  s.name,
                  style: const TextStyle(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '${PersianUtils.toPersianDigits(s.works.length)} اثر',
                  style: TextStyle(fontSize: 12, color: palette.textMuted),
                ),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => context.push('/series/${s.slug}'),
              ),
            ),
        ],
      ],
    );
  }
}
