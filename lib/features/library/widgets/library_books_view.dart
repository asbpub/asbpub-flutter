import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../core/utils/platform_utils.dart';
import '../../../shared/widgets/asb_adaptive_sheet.dart';
import '../../../shared/widgets/asb_close_button.dart';
import '../../../shared/widgets/asb_confirm_dialog.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_rounded_frame.dart';
import '../../../shared/widgets/asb_text_context_menu.dart';
import '../../../shared/widgets/asb_toast.dart';
import '../library_service.dart';

enum _BooksSortMode { title, dateAdded }

enum _PathSortMode { lastRead, mostProgress, leastProgress, alphabetical }

class LibraryReadingPathView extends StatefulWidget {
  const LibraryReadingPathView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;

  @override
  State<LibraryReadingPathView> createState() => _LibraryReadingPathViewState();
}

class _LibraryReadingPathViewState extends State<LibraryReadingPathView> {
  _PathSortMode _sort = _PathSortMode.lastRead;

  String get _sortLabel => switch (_sort) {
        _PathSortMode.lastRead => 'آخرین مطالعه',
        _PathSortMode.mostProgress => 'بیش‌ترین پیشرفت',
        _PathSortMode.leastProgress => 'کم‌ترین پیشرفت',
        _PathSortMode.alphabetical => 'الفبایی',
      };

  Future<void> _pickSort() async {
    final chosen = await showAsbAdaptiveSheet<_PathSortMode>(
      context: context,
      useRootNavigator: true,
      desktopMaxWidth: 420.0,
      builder: (ctx) {
        final palette = ctx.asb;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: isDesktopNative
                  ? BorderRadius.circular(20)
                  : const BorderRadius.vertical(top: Radius.circular(20)),
              border: isDesktopNative ? Border.all(color: palette.border) : null,
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              isDesktopNative ? 16 : 12,
              16,
              (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(ctx).bottom) + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'مرتب‌سازی مسیر مطالعه',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    AsbCloseButton(
                      color: palette.textSecondary,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (final mode in _PathSortMode.values)
                  ListTile(
                    title: Text(
                      switch (mode) {
                        _PathSortMode.lastRead => 'آخرین مطالعه',
                        _PathSortMode.mostProgress => 'بیش‌ترین پیشرفت',
                        _PathSortMode.leastProgress => 'کم‌ترین پیشرفت',
                        _PathSortMode.alphabetical => 'الفبایی',
                      },
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: mode == _sort
                            ? AsbColors.ochre
                            : palette.textPrimary,
                        fontWeight:
                            mode == _sort ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    trailing: mode == _sort
                        ? const Icon(Icons.check_rounded, color: AsbColors.ochre)
                        : null,
                    onTap: () => Navigator.of(ctx).pop(mode),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null && mounted) setState(() => _sort = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final items =
        widget.snapshot.inProgressItemsForCatalog(widget.bookBySlug).toList();
    switch (_sort) {
      case _PathSortMode.lastRead:
        items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      case _PathSortMode.mostProgress:
        items.sort((a, b) => b.percentage.compareTo(a.percentage));
      case _PathSortMode.leastProgress:
        items.sort((a, b) => a.percentage.compareTo(b.percentage));
      case _PathSortMode.alphabetical:
        items.sort(
          (a, b) => PersianUtils.comparePersian(
            widget.bookBySlug[a.slug]?.title ?? a.slug,
            widget.bookBySlug[b.slug]?.title ?? b.slug,
          ),
        );
    }

    if (items.isEmpty) {
      return _LibraryEmptyCard(
        svgIcon: AsbIcons.continueReader,
        title: 'اثری در حال مطالعه ندارید.',
        description:
            'هر اثری را که در کتاب‌خوان باز کنید و بخوانید، این‌جا نمایش داده می‌شود.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'در حال مطالعه',
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _pickSort,
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.textPrimary,
                side: BorderSide(color: palette.border),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              icon: AsbSvgIcon(
                AsbIcons.sortLines,
                size: 16,
                color: palette.textPrimary,
              ),
              label: Text(
                _sortLabel,
                style: const TextStyle(fontFamily: AsbFonts.ui, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (ctx, constraints) {
            final maxW = constraints.maxWidth;
            final cols = maxW < 560
                ? 2
                : ((maxW + 16) ~/ (172 + 16)).clamp(3, 6);
            final gap = maxW < 560 ? 12.0 : 16.0;
            final colW = (maxW - gap * (cols - 1)) / cols;
            final coverH = (colW - 20) / AsbSpacing.bookCoverAspectRatio;
            final textScale =
                MediaQuery.textScalerOf(ctx).scale(1.0).clamp(1.0, 1.3);
            final mainAxisExtent = (coverH + 108 * textScale).ceilToDouble();

            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: gap,
                mainAxisSpacing: maxW < 560 ? 14 : 18,
                mainAxisExtent: mainAxisExtent,
              ),
              itemCount: items.length,
              itemBuilder: (ctx, idx) {
                final row = items[idx];
                final work = widget.bookBySlug[row.slug];
                final pct = row.percentage.round().clamp(1, 99);
                return Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () =>
                        context.push('/reader/${row.slug}', extra: work),
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AspectRatio(
                            aspectRatio: AsbSpacing.bookCoverAspectRatio,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: work != null && work.fullCoverUrl.isNotEmpty
                                  ? CachedNetworkImage(
                                      cacheManager: AsbImageCacheManager.instance,
                                      imageUrl: work.fullCoverUrl,
                                      fit: BoxFit.cover,
                                    errorWidget: (_, _, _) =>
                                        ColoredBox(color: palette.surfaceAlt),
                                  )
                                : ColoredBox(color: palette.surfaceAlt),
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: pct / 100.0,
                            minHeight: 4,
                            backgroundColor: palette.border,
                            color: AsbColors.ochre,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              '${PersianUtils.toPersianDigits(pct)}٪',
                              style: const TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AsbColors.ochre,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          work?.title ?? row.slug,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        if (work?.author.isNotEmpty == true)
                          Text(
                            work!.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              color: palette.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

class LibraryBooksGridView extends ConsumerStatefulWidget {
  const LibraryBooksGridView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
    required this.headingTitle,
    required this.slugs,
    this.customShelf,
    this.emptyIcon = AsbIcons.libTileBooks,
    this.emptyMessage,
    required this.onBackToHome,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;
  final String headingTitle;
  final List<String> slugs;
  final ReadingShelf? customShelf;
  final String emptyIcon;
  final String? emptyMessage;
  final VoidCallback onBackToHome;

  @override
  ConsumerState<LibraryBooksGridView> createState() =>
      _LibraryBooksGridViewState();
}

class _LibraryBooksGridViewState extends ConsumerState<LibraryBooksGridView> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _BooksSortMode _sort = _BooksSortMode.title;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openSortSheet() async {
    final chosen = await showAsbAdaptiveSheet<_BooksSortMode>(
      context: context,
      useRootNavigator: true,
      desktopMaxWidth: 420.0,
      builder: (ctx) {
        final palette = ctx.asb;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: isDesktopNative
                  ? BorderRadius.circular(20)
                  : const BorderRadius.vertical(top: Radius.circular(20)),
              border: isDesktopNative ? Border.all(color: palette.border) : null,
            ),
            padding: EdgeInsets.fromLTRB(
              16,
              isDesktopNative ? 16 : 12,
              16,
              (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(ctx).bottom) + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'مرتب‌سازی',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    AsbCloseButton(
                      color: palette.textSecondary,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ListTile(
                  title: Text(
                    'نام اثر',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: _sort == _BooksSortMode.title
                          ? AsbColors.ochre
                          : palette.textPrimary,
                    ),
                  ),
                  trailing: _sort == _BooksSortMode.title
                      ? const Icon(Icons.check_rounded, color: AsbColors.ochre)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(_BooksSortMode.title),
                ),
                ListTile(
                  title: Text(
                    'تاریخ افزودن',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: _sort == _BooksSortMode.dateAdded
                          ? AsbColors.ochre
                          : palette.textPrimary,
                    ),
                  ),
                  trailing: _sort == _BooksSortMode.dateAdded
                      ? const Icon(Icons.check_rounded, color: AsbColors.ochre)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(_BooksSortMode.dateAdded),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null && mounted) setState(() => _sort = chosen);
  }

  Future<void> _openShelfMenu(ReadingShelf shelf) async {
    final palette = context.asb;
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      desktopMaxWidth: 440.0,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: isDesktopNative
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(20)),
            border: isDesktopNative ? Border.all(color: palette.border) : null,
          ),
          padding: EdgeInsets.fromLTRB(
            16,
            isDesktopNative ? 14 : 12,
            16,
            (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(ctx).bottom) + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isDesktopNative) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        shelf.name,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    AsbCloseButton(
                      color: palette.textSecondary,
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: palette.border),
              ],
              ListTile(
                leading: AsbSvgIcon(
                  AsbIcons.pencil,
                  size: 19,
                  color: palette.textPrimary,
                ),
                title: const Text(
                  'تغییر نام قفسه',
                  style: TextStyle(fontFamily: AsbFonts.ui),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _renameShelfDialog(shelf);
                },
              ),
              Divider(height: 1, color: palette.border),
              ListTile(
                leading: AsbSvgIcon(
                  AsbIcons.privacyTrash,
                  size: 19,
                  color: AsbColors.danger,
                ),
                title: const Text(
                  'حذف قفسه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    color: AsbColors.danger,
                  ),
                ),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  if (!mounted) return;
                  final ok = await showAsbConfirmDialog(
                    context,
                    message: 'آیا از حذف این قفسه مطمئن هستید؟',
                  );
                  if (ok != true || !mounted) return;
                  await ref.read(libraryServiceProvider).deleteShelf(shelf.id);
                  if (!mounted) return;
                  await ref.read(librarySnapshotProvider.notifier).refresh();
                  if (!mounted) return;
                  widget.onBackToHome();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _renameShelfDialog(ReadingShelf shelf) async {
    final nextName = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _RenameShelfDialog(initialName: shelf.name),
    );
    if (!mounted || nextName == null || nextName.isEmpty) return;
    await ref.read(libraryServiceProvider).renameShelf(shelf.id, nextName);
    await ref.read(librarySnapshotProvider.notifier).refresh();
  }

  Future<void> _openWorkMenu(String slug, WorkSummary? work) async {
    final lib = ref.read(libraryServiceProvider);
    final isOwned = widget.snapshot.ownedSlugs.contains(slug);

    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      desktopMaxWidth: 460.0,
      builder: (ctx) {
        return Consumer(
          builder: (ctx, ref, _) {
            final snap =
                ref.watch(librarySnapshotProvider).valueOrNull ?? widget.snapshot;
            final palette = ctx.asb;
            final isFinished = snap.progressBySlug[slug]?.isFinished == true;
            final inWant = snap.wantSlugs.contains(slug);

            return Directionality(
              textDirection: TextDirection.rtl,
              child: Container(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: isDesktopNative
                      ? BorderRadius.circular(20)
                      : const BorderRadius.vertical(top: Radius.circular(20)),
                  border: isDesktopNative
                      ? Border.all(color: palette.border)
                      : null,
                ),
                padding: EdgeInsets.fromLTRB(
                  18,
                  isDesktopNative ? 16 : 10,
                  18,
                  (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(ctx).bottom) +
                      16,
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isDesktopNative) ...[
                          Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: palette.border,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                work?.title ?? slug,
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            AsbCloseButton(
                              color: palette.textSecondary,
                              onPressed: () => Navigator.of(ctx).pop(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Divider(height: 1, color: palette.border),
                        const SizedBox(height: 10),
                      if (!isFinished || snap.customShelves.isNotEmpty) ...[
                        Text(
                          'افزودن به قفسه',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                        if (!isFinished)
                          CheckboxListTile(
                            activeColor: AsbColors.ochre,
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'آن‌چه می‌خواهم مطالعه کنم',
                              style: TextStyle(
                                  fontFamily: AsbFonts.ui, fontSize: 13.5),
                            ),
                            value: inWant,
                            onChanged: (_) async {
                              await lib.toggleWorkInShelf(
                                shelfId: kWantShelfId,
                                slug: slug,
                              );
                              await ref
                                  .read(librarySnapshotProvider.notifier)
                                  .refresh();
                            },
                          ),
                        for (final shelf in snap.customShelves)
                          CheckboxListTile(
                            activeColor: AsbColors.ochre,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              shelf.name,
                              style: const TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                              ),
                            ),
                            value: shelf.bookSlugs.contains(slug),
                            onChanged: (_) async {
                              await lib.toggleWorkInShelf(
                                shelfId: shelf.id,
                                slug: slug,
                              );
                              await ref
                                  .read(librarySnapshotProvider.notifier)
                                  .refresh();
                            },
                          ),
                        Divider(height: 1, color: palette.border),
                      ],
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: isFinished
                            ? const Icon(
                                Icons.replay_rounded,
                                size: 20,
                                color: AsbColors.ochre,
                              )
                            : AsbSvgIcon(
                                AsbIcons.libTileRead,
                                size: 20,
                                color: palette.textSecondary,
                              ),
                        title: Text(
                          isFinished ? 'مطالعه‌ی دوباره' : 'مطالعه کرده‌ام',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 14,
                            fontWeight:
                                isFinished ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        subtitle: isFinished
                            ? Text(
                                'حذف از مطالعه‌شده‌ها و بازگشت به در حال مطالعه',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11.5,
                                  color: palette.textMuted,
                                ),
                              )
                            : null,
                        onTap: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.of(ctx).pop();
                          await lib.toggleWorkFinished(
                            slug: slug,
                            finished: !isFinished,
                            startReadingAgain: isFinished,
                          );
                          await ref
                              .read(librarySnapshotProvider.notifier)
                              .refresh();
                          ref.invalidate(continueReadingProvider);
                          if (!mounted) return;
                          showAsbToastWithMessenger(
                            messenger,
                            isFinished
                                ? 'به «در حال مطالعه» بازگشت.'
                                : 'در مطالعه‌شده‌ها ثبت شد.',
                            duration: const Duration(seconds: 2),
                          );
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: AsbSvgIcon(
                          AsbIcons.clock,
                          size: 20,
                          color: palette.textSecondary,
                        ),
                        title: const Text(
                          'تاریخچه‌ی مطالعه',
                          style: TextStyle(fontFamily: AsbFonts.ui, fontSize: 14),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _openWorkHistorySheet(slug, work);
                        },
                      ),
                      if (!isOwned) ...[
                        Divider(height: 1, color: palette.border),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: AsbSvgIcon(
                            AsbIcons.privacyTrash,
                            size: 20,
                            color: AsbColors.danger,
                          ),
                          title: const Text(
                            'حذف از کتاب‌خانه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              color: AsbColors.danger,
                            ),
                          ),
                          onTap: () async {
                            Navigator.of(ctx).pop();
                            if (!mounted) return;
                            final ok = await showAsbConfirmDialog(
                              context,
                              message:
                                  'آیا از حذف این اثر از کتاب‌خانه‌ی خود مطمئن هستید؟',
                            );
                            if (ok != true || !mounted) return;
                            await lib.removeSavedWorkFromLibrary(slug);
                            if (!mounted) return;
                            await ref
                                .read(librarySnapshotProvider.notifier)
                                .refresh();
                          },
                        ),
                      ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openWorkHistorySheet(String slug, WorkSummary? work) async {
    final palette = context.asb;
    final events = widget.snapshot
        .buildTimelineEvents()
        .where((e) => e.slug == slug)
        .toList(growable: false);

    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      desktopMaxWidth: 440.0,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: isDesktopNative
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(20)),
            border: isDesktopNative ? Border.all(color: palette.border) : null,
          ),
          padding: EdgeInsets.fromLTRB(
            18,
            isDesktopNative ? 16 : 14,
            18,
            (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(ctx).bottom) + 18,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'تاریخچه‌ی مطالعه‌ی ${work?.title ?? slug}',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  AsbCloseButton(
                    color: palette.textSecondary,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (events.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'هنوز فعالیتی برای این اثر ثبت نشده‌است.',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      color: palette.textMuted,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: events.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.border),
                    itemBuilder: (_, i) {
                      final ev = events[i];
                      final desc = switch (ev.type) {
                        'read' => ev.percentage >= 100
                            ? 'پایان مطالعه‌ی اثر'
                            : 'ادامه‌ی مطالعه تا ${PersianUtils.toPersianDigits(ev.percentage.round())}٪',
                        'saved' => 'به کتاب‌خانه افزوده شد.',
                        'highlight' => 'برجسته‌سازی: «${ev.text}»',
                        'note' => 'یادداشت: ${ev.text}',
                        _ => '',
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                desc,
                                style: TextStyle(
                                  fontFamily: AsbFonts.primary,
                                  fontSize: 13,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              PersianUtils.formatRelativePersian(ev.dateIso),
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11.5,
                                color: palette.textMuted,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final normQuery = PersianUtils.normalizeForSearch(_query);
    final filtered = widget.slugs.where((slug) {
      if (normQuery.isEmpty) return true;
      final w = widget.bookBySlug[slug];
      final hay = PersianUtils.normalizeForSearch(
        '${w?.title ?? slug} ${w?.author ?? ''} ${w?.translator ?? ''}',
      );
      return hay.contains(normQuery);
    }).toList();

    if (_sort == _BooksSortMode.title) {
      filtered.sort(
        (a, b) => PersianUtils.comparePersian(
          widget.bookBySlug[a]?.title ?? a,
          widget.bookBySlug[b]?.title ?? b,
        ),
      );
    } else {
      filtered.sort((a, b) {
        final da = widget.snapshot.grantedAtBySlug[a] ?? '';
        final db = widget.snapshot.grantedAtBySlug[b] ?? '';
        return db.compareTo(da);
      });
    }

    final isWideBar = MediaQuery.sizeOf(context).width >= 560;
    final sortLabel =
        _sort == _BooksSortMode.title ? 'نام اثر' : 'تاریخ افزودن';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Full-width search pill + sort trigger matching website `.lib-books-bar`
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 44,
                child: TextField(
                  controller: _searchCtrl,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: palette.surface,
                    hintText: 'جست‌وجوی اثر در کتاب‌خانه',
                    hintStyle: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: palette.textMuted,
                    ),
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      11,
                      12,
                      11,
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_query.isNotEmpty)
                          AsbCloseButton(
                            tooltip: 'پاک کردن',
                            size: 28,
                            iconSize: 16,
                            borderRadius: 7,
                            color: palette.textMuted,
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            end: 14,
                            start: 4,
                          ),
                          child: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minHeight: 44,
                      minWidth: 40,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: AsbColors.ochre),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (isWideBar)
              InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: _openSortSheet,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.border),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AsbSvgIcon(
                        AsbIcons.sortLines,
                        size: 16,
                        color: palette.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        sortLabel,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: palette.textMuted,
                      ),
                    ],
                  ),
                ),
              )
            else
              InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: _openSortSheet,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.border),
                  ),
                  alignment: Alignment.center,
                  child: AsbSvgIcon(
                    AsbIcons.sortLines,
                    size: 18,
                    color: palette.textPrimary,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                widget.headingTitle,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
            if (widget.customShelf != null)
              IconButton(
                onPressed: () => _openShelfMenu(widget.customShelf!),
                icon: const Icon(Icons.more_horiz_rounded),
                tooltip: 'مدیریت قفسه',
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          _LibraryEmptyCard(
            svgIcon: widget.emptyIcon,
            title: _query.isEmpty
                ? 'این قفسه هنوز خالی است.'
                : 'اثری با این جست‌وجو پیدا نشد.',
            description: _query.isEmpty
                ? (widget.emptyMessage ??
                    'آثار مورد علاقه‌تان را می‌توانید از صفحه‌ی هر کتاب به کتاب‌خانه یا این قفسه اضافه کنید.')
                : 'واژه‌ی دیگری را امتحان کنید.',
          )
        else
          LayoutBuilder(
            builder: (ctx, constraints) {
              final maxW = constraints.maxWidth;
              final cols = maxW < 560
                  ? 3
                  : ((maxW + 18) ~/ (162 + 18)).clamp(4, 6);
              final gap = maxW < 560 ? 12.0 : 18.0;
              final colW = (maxW - gap * (cols - 1)) / cols;
              final coverH = colW / AsbSpacing.bookCoverAspectRatio;
              final textScale =
                  MediaQuery.textScalerOf(ctx).scale(1.0).clamp(1.0, 1.3);
              final mainAxisExtent = (coverH + 76 * textScale).ceilToDouble();

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: maxW < 560 ? 18 : 22,
                  mainAxisExtent: mainAxisExtent,
                ),
                itemCount: filtered.length,
                itemBuilder: (ctx, idx) {
                  final slug = filtered[idx];
                  final work = widget.bookBySlug[slug];
                  final prog = widget.snapshot.progressBySlug[slug];
                  final pct = prog?.percentage ?? 0;
                  final isFlash = work?.category == 'flash-fiction';
                  final isCompleted =
                      prog?.isCompleted == true || pct >= 99.5;
                  String? stateLabel;
                  if (!isCompleted && !isFlash && pct > 0) {
                    final clamped = pct.round().clamp(1, 99);
                    stateLabel = '${PersianUtils.toPersianDigits(clamped)}٪';
                  }

                  final coverWidget = work != null && work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: palette.textMuted,
                            ),
                          ),
                        )
                      : Center(
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: palette.textMuted,
                          ),
                        );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AspectRatio(
                        aspectRatio: AsbSpacing.bookCoverAspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AsbRoundedFrame(
                              radius: 8,
                              backgroundColor: palette.surfaceAlt,
                              border: Border.all(color: palette.border),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  coverWidget,
                                if (isCompleted)
                                  PositionedDirectional(
                                    start: 5,
                                    bottom: 5,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xD6151515),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: AsbColors.ochre
                                              .withValues(alpha: 0.50),
                                          width: 0.9,
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.check_rounded,
                                            size: 11,
                                            color: AsbColors.ochre,
                                          ),
                                          SizedBox(width: 3),
                                          Text(
                                            'مطالعه‌شده',
                                            style: TextStyle(
                                              fontFamily: AsbFonts.ui,
                                              fontSize: 9.8,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFFF5EFE2),
                                              height: 1.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Positioned.fill(
                            child: Material(
                              type: MaterialType.transparency,
                              borderRadius: BorderRadius.circular(8),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                mouseCursor: SystemMouseCursors.click,
                                borderRadius: BorderRadius.circular(8),
                                hoverColor:
                                    AsbColors.ochre.withValues(alpha: 0.14),
                                splashColor:
                                    AsbColors.ochre.withValues(alpha: 0.18),
                                onTap: () =>
                                    context.push('/work/$slug', extra: work),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                      const SizedBox(height: 6),
                      Text(
                        work?.title ?? slug,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: palette.textPrimary,
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              work?.author ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11.2,
                                color: palette.textMuted,
                              ),
                            ),
                          ),
                          InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => _openWorkMenu(slug, work),
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.more_horiz_rounded,
                                size: 18,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (stateLabel != null)
                        Text(
                          stateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.2,
                            fontWeight: FontWeight.w500,
                            color: AsbColors.ochre,
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
      ],
    );
  }
}

class _LibraryEmptyCard extends StatelessWidget {
  const _LibraryEmptyCard({
    required this.svgIcon,
    required this.title,
    required this.description,
  });

  final String svgIcon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.body,
              border: Border.all(color: palette.border),
            ),
            alignment: Alignment.center,
            child: AsbSvgIcon(svgIcon, size: 22, color: AsbColors.ochre),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 13,
              height: 1.7,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _RenameShelfDialog extends StatefulWidget {
  const _RenameShelfDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameShelfDialog> createState() => _RenameShelfDialogState();
}

class _RenameShelfDialogState extends State<_RenameShelfDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: AlertDialog(
        backgroundColor: palette.surface,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.border),
        ),
        title: Text(
          'تغییر نام قفسه',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'عنوان جدید قفسه را بنویسید.',
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
              contextMenuBuilder: buildAsbTextContextMenu,
              autofocus: true,
              maxLength: 60,
              onChanged: (_) => setState(() {}),
              buildCounter: (
                context, {
                required currentLength,
                required isFocused,
                required maxLength,
              }) =>
                  Text(
                '${PersianUtils.toPersianDigits(currentLength)} از ${PersianUtils.toPersianDigits(maxLength ?? 60)}',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.5,
                  color: palette.textSecondary.withValues(alpha: 0.72),
                ),
              ),
              decoration: InputDecoration(
                hintText: 'نام قفسه',
                hintStyle: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14,
                  color: palette.textSecondary.withValues(alpha: 0.42),
                ),
                filled: true,
                fillColor: palette.body,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  borderSide: const BorderSide(color: AsbColors.ochre),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: _ctrl.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(_ctrl.text.trim()),
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: const Color(0xFF100F0D),
            ),
            child: const Text('ذخیره'),
          ),
        ],
          ),
        ),
      ),
    );
  }
}
