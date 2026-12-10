import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../gift/gift_card_widget.dart';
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
          style: TextStyle(fontFamily: AsbFonts.display, fontSize: 20),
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

  void _openShortcutSheet({
    required String title,
    required WidgetBuilder bodyBuilder,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final palette = ctx.asb;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.78,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 22,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: bodyBuilder(ctx),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn && _snapshot.offlineWorks.isEmpty) {
      return AsbPullToRefresh(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 72, 24, 56),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.asset(
                  'assets/images/icon_books_stack.svg',
                  width: 48,
                  height: 48,
                  colorFilter: const ColorFilter.mode(
                    AsbColors.ochre,
                    BlendMode.srcIn,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'کتابخانه‌ی شخصی نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 23,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'برای هم‌گام‌سازی کتاب‌های خریداری‌شده، قفسه‌ها، دفترچه‌ی برجسته‌ها و کارنامه‌ی مطالعه وارد شوید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    color: palette.textMuted,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => showAsbAuthModal(
                    context,
                    title: 'کتابخانه‌ی شخصی شما',
                    description:
                        'برای استفاده از کتابخانه لطفاً وارد شوید یا ثبت‌نام کنید.',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 13,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'ورود | ثبت‌نام',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        ),
      );
    }

    final bookBySlug = {for (final b in catalog.books) b.slug: b};
    final ownedBooks = _snapshot.ownedSlugs
        .map((s) => bookBySlug[s])
        .whereType<WorkSummary>()
        .toList(growable: false);
    final finishedProgress = _snapshot.progressRows
        .where((r) => r.scrollPercent >= 95)
        .toList(growable: false);
    final inProgress = _snapshot.progressRows
        .where((r) => r.scrollPercent > 0 && r.scrollPercent < 99.5)
        .toList(growable: false);

    return AsbPullToRefresh(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          // Editorial Page H1 Header + Full-Width 2px Ochre Divider (step_49.png)
          Row(
            children: [
              SvgPicture.asset(
                'assets/images/icon_books_stack.svg',
                width: 24,
                height: 24,
                colorFilter: const ColorFilter.mode(
                  AsbColors.ochre,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'کتابخانه‌ی شخصی',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 26,
                    fontWeight: FontWeight.w400,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 2, color: AsbColors.ochre),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: CircularProgressIndicator(color: AsbColors.ochre),
              ),
            ),

          // «در حال مطالعه» horizontal pure 3:4 covers with thin progress bar below
          if (inProgress.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  'در حال مطالعه',
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  'همه',
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 184,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: inProgress.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final row = inProgress[index];
                  final work = bookBySlug[row.contentSlug];
                  final pct = row.scrollPercent.clamp(0.0, 100.0);
                  return GestureDetector(
                    onTap: () => context.push(
                      '/reader/${row.contentSlug}',
                      extra: work,
                    ),
                    child: SizedBox(
                      width: 102,
                      child: Column(
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 102,
                                height: 146,
                                child: work != null &&
                                        work.fullCoverUrl.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: work.fullCoverUrl,
                                        fit: BoxFit.cover,
                                      )
                                    : ColoredBox(color: palette.surfaceAlt),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: pct / 100.0,
                                    minHeight: 4,
                                    backgroundColor: palette.surfaceHover,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                '${PersianUtils.toPersianDigits(pct.round())}٪',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11,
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
            ),
          ],

          // 2x3 Shortcut Grid (matches step_49.png)
          const SizedBox(height: 22),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.48,
            children: [
              _LibraryShortcutCard(
                icon: Icons.library_books_outlined,
                label: 'کتاب‌های من',
                onTap: () => _openShortcutSheet(
                  title: 'کتاب‌های من',
                  bodyBuilder: (_) => ownedBooks.isEmpty
                      ? const Text('هنوز کتاب خریداری‌شده‌ای در کتابخانه نیست.')
                      : Column(
                          children: [
                            for (final w in ownedBooks)
                              ListTile(
                                title: Text(w.title),
                                subtitle: Text(w.author),
                                trailing: const Icon(Icons.chevron_left_rounded),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  context.push('/work/${w.slug}', extra: w);
                                },
                              ),
                          ],
                        ),
                ),
              ),
              _LibraryShortcutCard(
                icon: Icons.sticky_note_2_outlined,
                label: 'دفترچه',
                onTap: () => _openShortcutSheet(
                  title: 'دفترچه‌ی برجسته‌ها و یادداشت‌ها',
                  bodyBuilder: (_) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ReportRow(
                        label: 'بخش‌های برجسته‌شده',
                        value: PersianUtils.toPersianDigits(
                          _snapshot.highlightsCount,
                        ),
                      ),
                      _ReportRow(
                        label: 'یادداشت‌های شخصی',
                        value:
                            PersianUtils.toPersianDigits(_snapshot.notesCount),
                      ),
                      _ReportRow(
                        label: 'نشانک‌ها',
                        value: PersianUtils.toPersianDigits(
                          _snapshot.bookmarksCount,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _LibraryShortcutCard(
                icon: Icons.bar_chart_rounded,
                label: 'کارنامه',
                onTap: () => _openShortcutSheet(
                  title: 'کارنامه‌ی مطالعه',
                  bodyBuilder: (_) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ReportRow(
                        label: 'روزهای مطالعه',
                        value: PersianUtils.toPersianDigits(
                          _snapshot.readingDaysCount,
                        ),
                      ),
                      _ReportRow(
                        label: 'زمان ثبت‌شده (دقیقه)',
                        value: PersianUtils.toPersianDigits(
                          _snapshot.totalReadingMinutes,
                        ),
                      ),
                      _ReportRow(
                        label: 'دیدگاه‌های ثبت‌شده',
                        value: PersianUtils.toPersianDigits(
                          _snapshot.myComments.length,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _LibraryShortcutCard(
                icon: Icons.card_giftcard_outlined,
                label: 'هدیه‌ها',
                onTap: () => _openShortcutSheet(
                  title: 'هدیه‌ها',
                  bodyBuilder: (ctx) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_snapshot.waitingGifts.isNotEmpty) ...[
                        for (final g in _snapshot.waitingGifts) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: AsbColors.ochre.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AsbColors.ochre),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'شما هدیه‌ای از طرف ${g.senderName.isNotEmpty ? g.senderName : 'یک دوست'} دارید',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton(
                                      onPressed: () {
                                        Navigator.of(ctx).pop();
                                        showAsbGiftCardPreviewSheet(
                                          context,
                                          gift: g,
                                          onRedeem: () => context.push(
                                            '/gift/${g.code}',
                                          ),
                                        );
                                      },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AsbColors.ochre,
                                        side: const BorderSide(
                                          color: AsbColors.ochre,
                                        ),
                                      ),
                                      child: const Text('مشاهده‌ی کارت'),
                                    ),
                                    FilledButton(
                                      onPressed: () {
                                        Navigator.of(ctx).pop();
                                        context.push('/gift/${g.code}');
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AsbColors.ochre,
                                        foregroundColor: Colors.white,
                                      ),
                                      child: const Text('دریافت'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                      if (_snapshot.receivedGifts.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'رسیده‌ها (${PersianUtils.toPersianDigits(_snapshot.receivedGifts.length)})',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        for (final g in _snapshot.receivedGifts)
                          _LibraryGiftRowTile(
                            gift: g,
                            subtitle:
                                'از طرف ${g.senderName.isNotEmpty ? g.senderName : 'یک دوست'} · دریافت‌شده',
                            onViewCard: () {
                              Navigator.of(ctx).pop();
                              showAsbGiftCardPreviewSheet(context, gift: g);
                            },
                            onOpenWork: g.contentSlug.isNotEmpty
                                ? () {
                                    Navigator.of(ctx).pop();
                                    context.push('/work/${g.contentSlug}');
                                  }
                                : null,
                          ),
                        const SizedBox(height: 8),
                      ],
                      if (_snapshot.sentGifts.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'فرستاده‌ها (${PersianUtils.toPersianDigits(_snapshot.sentGifts.length)})',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        for (final g in _snapshot.sentGifts)
                          _LibraryGiftRowTile(
                            gift: g,
                            subtitle:
                                'به ${g.recipientName.isNotEmpty ? g.recipientName : 'گیرنده'}',
                            onViewCard: () {
                              Navigator.of(ctx).pop();
                              showAsbGiftCardPreviewSheet(context, gift: g);
                            },
                          ),
                        const SizedBox(height: 8),
                      ],
                      if (_snapshot.totalGiftCount == 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'هنوز هدیه‌ای در کتابخانه‌ی شما ثبت نشده است.',
                            style: TextStyle(color: palette.textMuted),
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          context.push('/gift');
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: AsbColors.ochre,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.redeem_rounded),
                        label: const Text('ثبت کد هدیه‌ی جدید'),
                      ),
                    ],
                  ),
                ),
              ),
              _LibraryShortcutCard(
                icon: Icons.cloud_download_outlined,
                label: 'آفلاین',
                onTap: () => _openShortcutSheet(
                  title: 'ذخیره‌شده برای مطالعه‌ی آفلاین',
                  bodyBuilder: (ctx) => _snapshot.offlineWorks.isEmpty
                      ? const Text('هنوز اثری برای مطالعه‌ی آفلاین ذخیره نکرده‌اید.')
                      : Column(
                          children: [
                            for (final off in _snapshot.offlineWorks)
                              ListTile(
                                title: Text(off.title),
                                subtitle: off.author.isNotEmpty
                                    ? Text(off.author)
                                    : null,
                                trailing: const Icon(Icons.chevron_left_rounded),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  context.push('/reader/${off.slug}');
                                },
                              ),
                          ],
                        ),
                ),
              ),
              _LibraryShortcutCard(
                icon: Icons.check_circle_outline_rounded,
                label: 'مطالعه‌شده',
                onTap: () => _openShortcutSheet(
                  title: 'آثار مطالعه‌شده',
                  bodyBuilder: (ctx) => finishedProgress.isEmpty
                      ? const Text('هنوز مطالعه‌ی اثری به پایان نرسیده است.')
                      : Column(
                          children: [
                            for (final r in finishedProgress)
                              ListTile(
                                title: Text(
                                  bookBySlug[r.contentSlug]?.title ??
                                      r.contentSlug,
                                ),
                                trailing: const Icon(
                                  Icons.check_circle_rounded,
                                  color: AsbColors.ochre,
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  context.push('/work/${r.contentSlug}');
                                },
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),

          // «قفسه‌های من» with overlapping mini stacked covers (matches step_49.png)
          const SizedBox(height: 26),
          Row(
            children: [
              Text(
                'قفسه‌های من',
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _createShelfDialog,
                style: TextButton.styleFrom(foregroundColor: AsbColors.ochre),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'قفسه‌ی جدید',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_snapshot.shelves.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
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
                padding: const EdgeInsets.only(bottom: 12),
                child: _ShelfCard(
                  shelf: shelf,
                  bookBySlug: bookBySlug,
                  onTap: () => _openShortcutSheet(
                    title: shelf.name,
                    bodyBuilder: (ctx) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (shelf.bookSlugs.isEmpty)
                          const Text('این قفسه هنوز خالی است.')
                        else
                          for (final slug in shelf.bookSlugs)
                            ListTile(
                              title: Text(bookBySlug[slug]?.title ?? slug),
                              trailing: const Icon(Icons.chevron_left_rounded),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                context.push('/work/$slug');
                              },
                            ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await ref
                                .read(libraryServiceProvider)
                                .deleteShelf(shelf.id);
                            await _load();
                          },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AsbColors.danger,
                          ),
                          label: const Text(
                            'حذف قفسه',
                            style: TextStyle(color: AsbColors.danger),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AsbColors.danger),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryShortcutCard extends StatelessWidget {
  const _LibraryShortcutCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AsbColors.ochre, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShelfCard extends StatelessWidget {
  const _ShelfCard({
    required this.shelf,
    required this.bookBySlug,
    required this.onTap,
  });

  final ReadingShelf shelf;
  final Map<String, WorkSummary> bookBySlug;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final previewCovers = shelf.bookSlugs
        .map((s) => bookBySlug[s]?.fullCoverUrl ?? '')
        .where((u) => u.isNotEmpty)
        .take(3)
        .toList(growable: false);

    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shelf.name,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${PersianUtils.toPersianDigits(shelf.bookSlugs.length)} اثر',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (previewCovers.isNotEmpty)
                SizedBox(
                  width: 78,
                  height: 52,
                  child: Stack(
                    children: [
                      for (var i = 0; i < previewCovers.length; i++)
                        Positioned(
                          left: i * 18.0,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            width: 36,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: palette.surface,
                                width: 1.5,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: CachedNetworkImage(
                              imageUrl: previewCovers[i],
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                Icon(
                  Icons.chevron_left_rounded,
                  color: palette.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: palette.textSecondary)),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 18,
              color: AsbColors.ochre,
            ),
          ),
        ],
      ),
    );
  }
}

class _LibraryGiftRowTile extends StatelessWidget {
  const _LibraryGiftRowTile({
    required this.gift,
    required this.subtitle,
    required this.onViewCard,
    this.onOpenWork,
  });

  final LibraryGiftItem gift;
  final String subtitle;
  final VoidCallback onViewCard;
  final VoidCallback? onOpenWork;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.body,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpenWork,
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                if (gift.cover.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: CachedNetworkImage(
                      imageUrl: gift.cover.startsWith('http')
                          ? gift.cover
                          : 'https://www.asbpub.ir${gift.cover.startsWith('/') ? gift.cover : '/${gift.cover}'}',
                      width: 42,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gift.workTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 16,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onOpenWork != null)
                  Icon(
                    Icons.chevron_left_rounded,
                    color: palette.textMuted,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: onViewCard,
              style: OutlinedButton.styleFrom(
                foregroundColor: AsbColors.ochre,
                side: const BorderSide(color: AsbColors.ochre),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.card_giftcard_outlined, size: 16),
              label: const Text(
                'مشاهده‌ی کارت',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
