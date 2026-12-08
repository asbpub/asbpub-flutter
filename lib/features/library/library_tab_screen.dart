import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/work_card.dart';
import '../auth/auth_provider.dart';
import 'library_service.dart';

class LibraryTabScreen extends ConsumerStatefulWidget {
  const LibraryTabScreen({super.key});

  @override
  ConsumerState<LibraryTabScreen> createState() => _LibraryTabScreenState();
}

class _LibraryTabScreenState extends ConsumerState<LibraryTabScreen> {
  LibrarySnapshot _snapshot = const LibrarySnapshot();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final snap = await ref.read(libraryServiceProvider).loadSnapshot();
      if (mounted) {
        setState(() {
          _snapshot = snap;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createShelfDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'قفسه‌ی جدید',
          style: TextStyle(fontFamily: AsbFonts.reading),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'نام قفسه (مثلاً: محبوب‌های من)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
            ),
            child: const Text('ساخت قفسه'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    await ref.read(libraryServiceProvider).createShelf(name);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn && _snapshot.offlineWorks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.auto_stories_outlined,
                size: 52,
                color: AsbColors.ochre,
              ),
              const SizedBox(height: 14),
              Text(
                'کتابخانه‌ی شخصی نشر اسب',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontFamily: AsbFonts.reading,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'برای هم‌گام‌سازی کتاب‌های خریداری‌شده، قفسه‌ها، دفترچه‌ی برجسته‌ها و کارنامه‌ی مطالعه وارد شوید.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textMuted, height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => context.go('/profile'),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                child: const Text('ورود | ثبت‌نام'),
              ),
            ],
          ),
        ),
      );
    }

    final bookBySlug = {for (final b in catalog.books) b.slug: b};
    final ownedBooks = _snapshot.ownedSlugs
        .map((s) => bookBySlug[s])
        .whereType<WorkSummary>()
        .toList(growable: false);

    return RefreshIndicator(
      color: AsbColors.ochre,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  auth.isLoggedIn
                      ? 'کتابخانه‌ی ${auth.displayName}'
                      : 'کتابخانه‌ی آفلاین',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontFamily: AsbFonts.reading,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'دریافت هدیه با کد',
                onPressed: () => context.push('/gift'),
                icon: const Icon(
                  Icons.card_giftcard_rounded,
                  color: AsbColors.ochre,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Stats / Report Card Summary
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.0,
            children: [
              _StatTile(
                icon: Icons.menu_book_rounded,
                label: 'کتاب‌های من',
                value: PersianUtils.toPersianDigits(ownedBooks.length),
              ),
              _StatTile(
                icon: Icons.download_done_rounded,
                label: 'آفلاین',
                value:
                    PersianUtils.toPersianDigits(_snapshot.offlineWorks.length),
              ),
              _StatTile(
                icon: Icons.edit_note_rounded,
                label: 'برجسته و یادداشت',
                value: PersianUtils.toPersianDigits(
                  _snapshot.highlightsCount + _snapshot.notesCount,
                ),
              ),
              _StatTile(
                icon: Icons.local_fire_department_outlined,
                label: 'روزهای مطالعه',
                value: PersianUtils.toPersianDigits(_snapshot.readingDaysCount),
              ),
            ],
          ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(color: AsbColors.ochre),
              ),
            ),

          // Continue reading row
          if (_snapshot.progressRows.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(
              'در حال مطالعه',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 10),
            for (final row in _snapshot.progressRows.take(5))
              Builder(
                builder: (context) {
                  final work = bookBySlug[row.contentSlug];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      tileColor: palette.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(color: palette.border),
                      ),
                      leading: const Icon(
                        Icons.play_circle_outline_rounded,
                        color: AsbColors.ochre,
                        size: 28,
                      ),
                      title: Text(
                        work?.title ?? row.contentSlug,
                        style: const TextStyle(
                          fontFamily: AsbFonts.reading,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: LinearProgressIndicator(
                        value: (row.scrollPercent / 100.0).clamp(0.0, 1.0),
                        color: AsbColors.ochre,
                        backgroundColor: palette.border,
                      ),
                      trailing: Text(
                        '${PersianUtils.toPersianDigits(row.scrollPercent.round())}٪',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AsbColors.ochre,
                        ),
                      ),
                      onTap: () => context.push(
                        '/reader/${row.contentSlug}',
                        extra: work,
                      ),
                    ),
                  );
                },
              ),
          ],

          // Offline works section
          if (_snapshot.offlineWorks.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'ذخیره‌شده برای مطالعه‌ی آفلاین',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 10),
            for (final off in _snapshot.offlineWorks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  tileColor: palette.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: palette.border),
                  ),
                  leading: const Icon(
                    Icons.offline_pin_rounded,
                    color: AsbColors.ochre,
                  ),
                  title: Text(
                    off.title,
                    style: const TextStyle(
                      fontFamily: AsbFonts.reading,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: off.author.isNotEmpty ? Text(off.author) : null,
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => context.push('/reader/${off.slug}'),
                ),
              ),
          ],

          // Owned books horizontal shelf
          if (ownedBooks.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'کتاب‌های من',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 274,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ownedBooks.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) => WorkCard(
                  work: ownedBooks[index],
                  onTap: () => context.push(
                    '/work/${ownedBooks[index].slug}',
                    extra: ownedBooks[index],
                  ),
                ),
              ),
            ),
          ],

          // Custom Shelves
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'قفسه‌های شخصی',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontFamily: AsbFonts.reading,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              TextButton.icon(
                onPressed: _createShelfDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('قفسه‌ی جدید'),
              ),
            ],
          ),
          if (_snapshot.shelves.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                'هنوز قفسه‌ای نساخته‌اید. می‌توانید آثار دلخواه خود را دسته‌بندی کنید.',
                style: TextStyle(fontSize: 13, color: palette.textMuted),
              ),
            )
          else
            for (final shelf in _snapshot.shelves)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  tileColor: palette.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: palette.border),
                  ),
                  leading: const Icon(
                    Icons.folder_outlined,
                    color: AsbColors.ochre,
                  ),
                  title: Text(shelf.name),
                  subtitle: Text(
                    '${PersianUtils.toPersianDigits(shelf.bookSlugs.length)} اثر',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    onPressed: () async {
                      await ref
                          .read(libraryServiceProvider)
                          .deleteShelf(shelf.id);
                      await _load();
                    },
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: AsbColors.ochre, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: palette.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
