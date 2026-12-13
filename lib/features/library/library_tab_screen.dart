import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../shell/main_shell.dart';
import 'library_service.dart';
import 'widgets/library_books_view.dart';
import 'widgets/library_gifts_view.dart';
import 'widgets/library_notebook_view.dart';
import 'widgets/library_offline_view.dart';
import 'widgets/library_stats_view.dart';

final libraryActiveSubViewProvider = StateProvider<bool>((ref) => false);
final libraryResetToHomeTickProvider = StateProvider<int>((ref) => 0);
final libraryNavigationCommandProvider =
    StateProvider<({LibraryView view, NotebookFilter? filter, int seq})?>(
  (ref) => null,
);

enum LibraryView {
  home,
  path,
  books,
  read,
  want,
  purchased,
  customShelf,
  notebook,
  stats,
  gifts,
  offline,
}

class LibraryTabScreen extends ConsumerStatefulWidget {
  const LibraryTabScreen({super.key, this.initialViewParam});

  final String? initialViewParam;

  @override
  ConsumerState<LibraryTabScreen> createState() => _LibraryTabScreenState();
}

class _LibraryTabScreenState extends ConsumerState<LibraryTabScreen> {
  final _scrollController = ScrollController();
  LibraryView _view = LibraryView.home;
  String? _selectedShelfId;
  NotebookFilter _notebookFilter = NotebookFilter.all;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _applyInitialView(widget.initialViewParam);
    final pendingCmd = ref.read(libraryNavigationCommandProvider);
    if (pendingCmd != null) {
      _view = pendingCmd.view;
      if (pendingCmd.filter != null) {
        _notebookFilter = pendingCmd.filter!;
      }
      _selectedShelfId = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncSubViewFlag();
      if (pendingCmd != null) {
        ref.read(libraryNavigationCommandProvider.notifier).state = null;
      }
    });
  }

  @override
  void didUpdateWidget(covariant LibraryTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialViewParam != oldWidget.initialViewParam &&
        widget.initialViewParam != null) {
      setState(() {
        _applyInitialView(widget.initialViewParam);
        _selectedShelfId = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncSubViewFlag();
      });
    }
  }

  void _syncSubViewFlag() {
    final active = _view != LibraryView.home;
    if (ref.read(libraryActiveSubViewProvider) != active) {
      ref.read(libraryActiveSubViewProvider.notifier).state = active;
    }
  }

  void _applyInitialView(String? param) {
    final p = (param ?? '').trim().toLowerCase();
    switch (p) {
      case 'books':
        _view = LibraryView.books;
      case 'notebook':
        _view = LibraryView.notebook;
        _notebookFilter = NotebookFilter.all;
      case 'comments':
        _view = LibraryView.notebook;
        _notebookFilter = NotebookFilter.comments;
      case 'stats':
        _view = LibraryView.stats;
      case 'gifts':
        _view = LibraryView.gifts;
      case 'offline':
        _view = LibraryView.offline;
      case 'read':
        _view = LibraryView.read;
      case 'path':
        _view = LibraryView.path;
      default:
        break;
    }
  }

  void _goHome() {
    setState(() {
      _view = LibraryView.home;
      _selectedShelfId = null;
    });
    _syncSubViewFlag();
  }

  Future<void> _openCreateShelfDialog() async {
    final name = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const _CreateShelfDialog(),
    );
    if (!mounted || name == null || name.isEmpty) return;
    await ref.read(libraryServiceProvider).createShelf(name);
    await ref.read(librarySnapshotProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabScrollToTopTickProvider(3), (prev, next) {
      if (prev != next &&
          _view == LibraryView.home &&
          _scrollController.hasClients &&
          _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      }
    });
    ref.listen<({LibraryView view, NotebookFilter? filter, int seq})?>(
      libraryNavigationCommandProvider,
      (prev, next) {
        if (next == null) return;
        setState(() {
          _view = next.view;
          if (next.filter != null) {
            _notebookFilter = next.filter!;
          }
          _selectedShelfId = null;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncSubViewFlag();
          ref.read(libraryNavigationCommandProvider.notifier).state = null;
        });
      },
    );
    final auth = ref.watch(authProvider);
    final palette = context.asb;
    final books = ref.watch(catalogProvider.select((c) => c.books));
    final bookBySlug = {for (final b in books) b.slug: b};

    final header = Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AsbColors.ochre, width: 2)),
      ),
      child: Row(
        children: [
          const AsbSvgIcon(
            AsbIcons.libraryBooks,
            size: 26,
            color: AsbColors.ochre,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'کتابخانه‌ی شخصی',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          if (auth.isLoggedIn && _view != LibraryView.home)
            InkWell(
              onTap: _goHome,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.surface,
                  border: Border.all(color: palette.border),
                ),
                alignment: Alignment.center,
                child: AsbSvgIcon(
                  AsbIcons.chevronRight,
                  size: 16,
                  color: palette.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );

    if (!auth.isLoggedIn) {
      return AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            16,
            18,
            16,
            AsbSpacing.screenBottomClearance,
          ),
          children: [
            header,
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  const AsbSvgIcon(
                    AsbIcons.libraryBooks,
                    size: 40,
                    color: AsbColors.ochre,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'کتابخانه‌ی شخصی شما',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'برای دسترسی به قفسه‌ها، ادامه‌ی مطالعه، دفترچه، کارنامه، هدیه‌ها و آثار آفلاین وارد حساب کاربری خود شوید.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 13.5,
                      height: 1.75,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => showAsbAuthModal(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: const Color(0xFF100F0D),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 12,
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
                        fontWeight: FontWeight.w700,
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

    final snapshotAsync = ref.watch(librarySnapshotProvider);
    final snapshot = snapshotAsync.valueOrNull ?? const LibrarySnapshot();

    ref.listen<int>(libraryResetToHomeTickProvider, (prev, next) {
      if (prev != next && _view != LibraryView.home) {
        _goHome();
      }
    });

    return AsbPullToRefresh(
      onRefresh: () async {
        await Future.wait<void>([
          ref.read(catalogProvider.notifier).refresh(),
          ref.read(librarySnapshotProvider.notifier).refresh(),
        ]);
      },
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          18,
          16,
          AsbSpacing.screenBottomClearance,
        ),
        children: [
          header,
          const SizedBox(height: 18),
          if (snapshotAsync.isLoading && snapshotAsync.valueOrNull == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: AsbColors.ochre),
              ),
            )
          else
            _buildViewBody(snapshot, bookBySlug),
        ],
      ),
    );
  }

  Widget _buildViewBody(
    LibrarySnapshot snapshot,
    Map<String, WorkSummary> bookBySlug,
  ) {
    switch (_view) {
      case LibraryView.home:
        return _LibraryHomeBody(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          onOpenView: (view, {String? shelfId, NotebookFilter? nbFilter}) {
            setState(() {
              _view = view;
              _selectedShelfId = shelfId;
              if (nbFilter != null) _notebookFilter = nbFilter;
            });
            _syncSubViewFlag();
          },
          onNewShelf: _openCreateShelfDialog,
        );
      case LibraryView.path:
        return LibraryReadingPathView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
        );
      case LibraryView.books:
        return LibraryBooksGridView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          headingTitle: 'کتاب‌های من',
          slugs: snapshot.allLibrarySlugs,
          onBackToHome: _goHome,
        );
      case LibraryView.read:
        return LibraryBooksGridView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          headingTitle: 'مطالعه‌شده‌ها',
          slugs: snapshot.finishedSlugs,
          emptyIcon: AsbIcons.libTileRead,
          emptyMessage:
              'قفسه‌ی شما خالی است. هر اثری را که بخوانید و به پایان برسانید در این‌جا ثبت می‌شود.',
          onBackToHome: _goHome,
        );
      case LibraryView.want:
        return LibraryBooksGridView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          headingTitle: 'آن‌چه می‌خواهم مطالعه کنم',
          slugs: snapshot.wantSlugs,
          emptyIcon: AsbIcons.shelfBookmark,
          emptyMessage:
              'آثاری که به کتابخانه اضافه کرده‌اید، اما هنوز سراغ خواندنشان نرفته‌اید در این‌جا می‌نشینند.',
          onBackToHome: _goHome,
        );
      case LibraryView.purchased:
        return LibraryBooksGridView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          headingTitle: 'آثاری که خریده‌ام',
          slugs: snapshot.purchasedSlugs,
          emptyIcon: AsbIcons.purchasedBag,
          emptyMessage:
              'هر اثری را که بخرید یا هدیه بگیرید در این‌جا می‌نشیند.',
          onBackToHome: _goHome,
        );
      case LibraryView.customShelf:
        final shelf = snapshot.customShelves
            .where((s) => s.id == _selectedShelfId)
            .firstOrNull;
        return LibraryBooksGridView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          headingTitle: shelf?.name ?? 'قفسه',
          slugs: shelf?.bookSlugs ?? const [],
          customShelf: shelf,
          emptyIcon: AsbIcons.shelfBooks,
          onBackToHome: _goHome,
        );
      case LibraryView.notebook:
        return LibraryNotebookView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
          initialFilter: _notebookFilter,
        );
      case LibraryView.stats:
        return LibraryStatsView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
        );
      case LibraryView.gifts:
        return LibraryGiftsView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
        );
      case LibraryView.offline:
        return LibraryOfflineView(
          snapshot: snapshot,
          bookBySlug: bookBySlug,
        );
    }
  }
}

/// Top-level Library home mirroring `step_20_shot_1.png` & `step_25_shot_1.png` 1:1.
class _LibraryHomeBody extends StatelessWidget {
  const _LibraryHomeBody({
    required this.snapshot,
    required this.bookBySlug,
    required this.onOpenView,
    required this.onNewShelf,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;
  final void Function(
    LibraryView view, {
    String? shelfId,
    NotebookFilter? nbFilter,
  }) onOpenView;
  final VoidCallback onNewShelf;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final inProgress = snapshot.inProgressItemsForCatalog(bookBySlug);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. `در حال مطالعه` horizontal cover strip (`step_20_shot_1.png`)
        if (inProgress.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  'در حال مطالعه',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => onOpenView(LibraryView.path),
                child: const Text(
                  'همه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 222,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: inProgress.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (ctx, idx) {
                final row = inProgress[idx];
                final work = bookBySlug[row.slug];
                final pct = row.percentage.round().clamp(1, 99);

                return InkWell(
                  onTap: () => context.push('/reader/${row.slug}', extra: work),
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 132,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(
                          aspectRatio: AsbSpacing.bookCoverAspectRatio,
                          child: Container(
                            decoration: BoxDecoration(
                            color: palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: palette.border),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: work != null && work.fullCoverUrl.isNotEmpty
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
                                ),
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
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              '${PersianUtils.toPersianDigits(pct)}٪',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11.8,
                                color: palette.textSecondary,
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
          const SizedBox(height: 18),
        ],

        // 2. Exact 3x2 Tiles Grid (`کتاب‌های من`, `دفترچه`, `کارنامه`, `هدیه‌ها`, `آفلاین`, `مطالعه‌شده`)
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.28,
          children: [
            _LibHomeTile(
              svgIcon: AsbIcons.libTileBooks,
              label: 'کتاب‌های من',
              onTap: () => onOpenView(LibraryView.books),
            ),
            _LibHomeTile(
              svgIcon: AsbIcons.pencil,
              label: 'دفترچه',
              onTap: () => onOpenView(
                LibraryView.notebook,
                nbFilter: NotebookFilter.all,
              ),
            ),
            _LibHomeTile(
              svgIcon: AsbIcons.libTileStats,
              label: 'کارنامه',
              onTap: () => onOpenView(LibraryView.stats),
            ),
            _LibHomeTile(
              svgIcon: AsbIcons.libTileGifts,
              label: 'هدیه‌ها',
              onTap: () => onOpenView(LibraryView.gifts),
            ),
            _LibHomeTile(
              svgIcon: AsbIcons.libTileOffline,
              label: 'آفلاین',
              onTap: () => onOpenView(LibraryView.offline),
            ),
            _LibHomeTile(
              svgIcon: AsbIcons.libTileRead,
              label: 'مطالعه‌شده',
              onTap: () => onOpenView(LibraryView.read),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // 3. `قفسه‌های من` header + `+ قفسه‌ی جدید` + full-width shelf cards (`step_25_shot_1.png`)
        Row(
          children: [
            Expanded(
              child: Text(
                'قفسه‌های من',
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ),
            InkWell(
              onTap: onNewShelf,
              borderRadius: BorderRadius.circular(8),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Text(
                  '+ قفسه‌ی جدید',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        _ShelfCardRow(
          title: 'مطالعه‌شده‌ها',
          slugs: snapshot.finishedSlugs,
          bookBySlug: bookBySlug,
          emptyIconSvg: AsbIcons.libTileRead,
          onTap: () => onOpenView(LibraryView.read),
        ),
        const SizedBox(height: 10),
        _ShelfCardRow(
          title: 'آن‌چه می‌خواهم مطالعه کنم',
          slugs: snapshot.wantSlugs,
          bookBySlug: bookBySlug,
          emptyIconSvg: AsbIcons.shelfBookmark,
          onTap: () => onOpenView(LibraryView.want),
        ),
        const SizedBox(height: 10),
        _ShelfCardRow(
          title: 'آثاری که خریده‌ام',
          slugs: snapshot.purchasedSlugs,
          bookBySlug: bookBySlug,
          emptyIconSvg: AsbIcons.purchasedBag,
          onTap: () => onOpenView(LibraryView.purchased),
        ),
        for (final shelf in snapshot.customShelves) ...[
          const SizedBox(height: 10),
          _ShelfCardRow(
            title: shelf.name,
            slugs: shelf.bookSlugs,
            bookBySlug: bookBySlug,
            emptyIconSvg: AsbIcons.shelfBooks,
            onTap: () => onOpenView(
              LibraryView.customShelf,
              shelfId: shelf.id,
            ),
          ),
        ],
      ],
    );
  }
}

class _LibHomeTile extends StatelessWidget {
  const _LibHomeTile({
    required this.svgIcon,
    required this.label,
    required this.onTap,
  });

  final String svgIcon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AsbSvgIcon(svgIcon, size: 22, color: AsbColors.ochre),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShelfCardRow extends StatelessWidget {
  const _ShelfCardRow({
    required this.title,
    required this.slugs,
    required this.bookBySlug,
    required this.onTap,
    this.emptyIconSvg = AsbIcons.myBooks,
  });

  final String title;
  final List<String> slugs;
  final Map<String, WorkSummary> bookBySlug;
  final VoidCallback onTap;
  final String emptyIconSvg;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final previewSlugs = slugs.take(3).toList(growable: false);

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 74),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${PersianUtils.toPersianDigits(slugs.length)} اثر',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (previewSlugs.isEmpty)
                Container(
                  width: 40,
                  height: 54,
                  decoration: BoxDecoration(
                    color: palette.body.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: palette.border),
                  ),
                  alignment: Alignment.center,
                  child: AsbSvgIcon(
                    emptyIconSvg,
                    size: 16,
                    color: palette.textMuted,
                  ),
                )
              else
                SizedBox(
                  width: 40.0 + (previewSlugs.length - 1) * 24.0,
                  height: 54,
                  child: Stack(
                    children: [
                      for (var i = previewSlugs.length - 1; i >= 0; i--)
                        PositionedDirectional(
                          end: i * 24.0,
                          top: 0,
                          bottom: 0,
                          width: 40,
                          child: Container(
                            decoration: BoxDecoration(
                              color: palette.surfaceAlt,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: palette.surface, width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                  offset: const Offset(-1, 1),
                                ),
                              ],
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: bookBySlug[previewSlugs[i]] != null &&
                                    bookBySlug[previewSlugs[i]]!
                                        .fullCoverUrl
                                        .isNotEmpty
                                ? CachedNetworkImage(
                                    cacheManager: AsbImageCacheManager.instance,
                                    imageUrl: bookBySlug[previewSlugs[i]]!
                                        .fullCoverUrl,
                                    fit: BoxFit.cover,
                                  )
                                : Icon(
                                    Icons.menu_book_rounded,
                                    size: 14,
                                    color: palette.textMuted,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateShelfDialog extends StatefulWidget {
  const _CreateShelfDialog();

  @override
  State<_CreateShelfDialog> createState() => _CreateShelfDialogState();
}

class _CreateShelfDialogState extends State<_CreateShelfDialog> {
  final _ctrl = TextEditingController();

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
      child: AlertDialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.border),
        ),
        title: Text(
          'قفسه‌ی جدید',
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
              'برای قفسه یک عنوان انتخاب کنید.',
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ctrl,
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
            child: const Text('ایجاد قفسه'),
          ),
        ],
      ),
    );
  }
}
