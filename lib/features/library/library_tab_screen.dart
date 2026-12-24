import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../home/widgets/free_week_widgets.dart';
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
              'کتاب‌خانه‌ی شخصی',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );

    if (!auth.isLoggedIn) {
      final guestScreenW = MediaQuery.sizeOf(context).width;
      final guestHPad = asbCenteredHorizontalPadding(
        guestScreenW,
        maxWidth: 1300,
        minPadding: guestScreenW >= 768 ? 20 : 16,
      );
      return AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            guestHPad,
            asbPageTopPadding(context, mobile: 18, desktop: 40),
            guestHPad,
            AsbSpacing.screenBottomClearance,
          ),
          children: [
            header,
            SizedBox(height: guestScreenW >= 768 ? 44 : 28),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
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
                        'کتاب‌خانه‌ی شخصی شما',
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

    final screenW = MediaQuery.sizeOf(context).width;
    final hPad = asbCenteredHorizontalPadding(
      screenW,
      maxWidth: 1300,
      minPadding: screenW >= 768 ? 20 : 16,
    );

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
        padding: EdgeInsets.fromLTRB(
          hPad,
          asbPageTopPadding(context, mobile: 18, desktop: 40),
          hPad,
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
          emptyIcon: AsbIcons.bookmarkPlus,
          emptyMessage:
              'آثاری که به کتاب‌خانه اضافه کرده‌اید، اما هنوز سراغ خواندنشان نرفته‌اید در این‌جا می‌نشینند.',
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
              AsbSeeAllButton(
                label: 'همه',
                fontSize: 13,
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                onTap: () => onOpenView(LibraryView.path),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (ctx, constraints) {
              if (constraints.maxWidth >= 820) {
                return _DesktopInProgressStrip(
                  items: inProgress,
                  bookBySlug: bookBySlug,
                );
              }
              return SizedBox(
                height: 222,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.hardEdge,
                  itemCount: inProgress.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (ctx, idx) {
                    final row = inProgress[idx];
                    final work = bookBySlug[row.slug];
                    final pct = row.percentage.round().clamp(1, 99);

                    return InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () =>
                          context.push('/reader/${row.slug}', extra: work),
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 132,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AspectRatio(
                              aspectRatio: AsbSpacing.bookCoverAspectRatio,
                              child: AsbRoundedFrame(
                                radius: 8,
                                backgroundColor: palette.surfaceAlt,
                                border: Border.all(color: palette.border),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                                child: work != null &&
                                        work.fullCoverUrl.isNotEmpty
                                    ? CachedNetworkImage(
                                        cacheManager:
                                            AsbImageCacheManager.instance,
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
              );
            },
          ),
          const SizedBox(height: 18),
        ],

        // 2. Tiles Grid (6x1 on desktop matching website, 3x2 on mobile)
        LayoutBuilder(
          builder: (ctx, constraints) {
            final isWideTiles = constraints.maxWidth >= 760;
            return GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: isWideTiles ? 6 : 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: isWideTiles ? 88.0 : 86.0,
              ),
              children: [
                _LibHomeTile(
                  svgIcon: AsbIcons.libTileBooks,
                  label: 'کتاب‌های من',
                  onTap: () => onOpenView(LibraryView.books),
                ),
                _LibHomeTile(
                  svgIcon: AsbIcons.notebook,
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
            );
          },
        ),
        const SizedBox(height: 24),

        // 3. `قفسه‌های من` header + `+ قفسه‌ی جدید` + shelf cards (2-col on desktop)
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
              mouseCursor: SystemMouseCursors.click,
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

        Builder(
          builder: (ctx) {
            final shelfCards = <Widget>[
              _ShelfCardRow(
                title: 'مطالعه‌شده‌ها',
                slugs: snapshot.finishedSlugs,
                bookBySlug: bookBySlug,
                emptyIconSvg: AsbIcons.libTileRead,
                onTap: () => onOpenView(LibraryView.read),
              ),
              _ShelfCardRow(
                title: 'آن‌چه می‌خواهم مطالعه کنم',
                slugs: snapshot.wantSlugs,
                bookBySlug: bookBySlug,
                emptyIconSvg: AsbIcons.bookmarkPlus,
                onTap: () => onOpenView(LibraryView.want),
              ),
              _ShelfCardRow(
                title: 'آثاری که خریده‌ام',
                slugs: snapshot.purchasedSlugs,
                bookBySlug: bookBySlug,
                emptyIconSvg: AsbIcons.purchasedBag,
                onTap: () => onOpenView(LibraryView.purchased),
              ),
              for (final shelf in snapshot.customShelves)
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
            ];
            return LayoutBuilder(
              builder: (ctx, constraints) {
                if (constraints.maxWidth >= 760) {
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      mainAxisExtent: 82,
                    ),
                    itemCount: shelfCards.length,
                    itemBuilder: (_, idx) => shelfCards[idx],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < shelfCards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      shelfCards[i],
                    ],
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

class _DesktopInProgressStrip extends StatefulWidget {
  const _DesktopInProgressStrip({
    required this.items,
    required this.bookBySlug,
  });

  final List<LibraryProgressItem> items;
  final Map<String, WorkSummary> bookBySlug;

  @override
  State<_DesktopInProgressStrip> createState() =>
      _DesktopInProgressStripState();
}

class _DesktopInProgressStripState extends State<_DesktopInProgressStrip> {
  final ScrollController _controller = ScrollController();
  bool _isScrollable = false;
  bool _canScrollStart = false;
  bool _canScrollEnd = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
  }

  @override
  void didUpdateWidget(covariant _DesktopInProgressStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _updateArrows() {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    final nextScrollable = pos.maxScrollExtent > 4.0;
    final nextStart = pos.pixels > 4.0;
    final nextEnd = pos.maxScrollExtent - pos.pixels > 4.0;
    if (nextScrollable != _isScrollable ||
        nextStart != _canScrollStart ||
        nextEnd != _canScrollEnd) {
      setState(() {
        _isScrollable = nextScrollable;
        _canScrollStart = nextStart;
        _canScrollEnd = nextEnd;
      });
    }
  }

  void _scrollBy(double delta) {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: SizedBox(
        height: 104,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cardW = ((constraints.maxWidth - 48.0) / 5.25)
                .clamp(216.0, 248.0);
            return Stack(
              alignment: Alignment.center,
              children: [
                NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    _updateArrows();
                    return false;
                  },
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (_) {
                      _updateArrows();
                      return false;
                    },
                    child: ListView.separated(
                      controller: _controller,
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.hardEdge,
                      itemCount: widget.items.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (ctx, idx) {
                        final row = widget.items[idx];
                        final work = widget.bookBySlug[row.slug];
                        return _DesktopReadingCard(
                          row: row,
                          work: work,
                          width: cardW,
                        );
                      },
                    ),
                  ),
                ),
                if (_isScrollable)
                  PositionedDirectional(
                    start: 4,
                    child: _StripArrowButton(
                      isNext: false,
                      enabled: _canScrollStart,
                      tooltip: 'آثار قبلی',
                      onTap: () => _scrollBy(-520.0),
                    ),
                  ),
                if (_isScrollable)
                  PositionedDirectional(
                    end: 4,
                    child: _StripArrowButton(
                      isNext: true,
                      enabled: _canScrollEnd,
                      tooltip: 'آثار بعدی',
                      onTap: () => _scrollBy(520.0),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StripArrowButton extends StatefulWidget {
  const _StripArrowButton({
    required this.isNext,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
  });

  /// `false` = previous (`>` pointing right on right edge);
  /// `true` = next (`<` pointing left on left edge).
  /// Matches `.carousel-nav` (`asbpub/templates/library_template.html:103-111`).
  final bool isNext;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;

  static const String _prevChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 4 L17 12 L9 20"/>'
      '</svg>';

  static const String _nextChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M15 4 L7 12 L15 20"/>'
      '</svg>';

  @override
  State<_StripArrowButton> createState() => _StripArrowButtonState();
}

class _StripArrowButtonState extends State<_StripArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeHover = _hovered && widget.enabled;
    final restFg = isDark ? AsbColors.ochre : AsbColors.ochreHover;
    final borderColor = AsbColors.ochre.withValues(alpha: 0.45);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: widget.enabled ? 0.92 : 0.25,
      child: Tooltip(
        message: widget.tooltip,
        child: MouseRegion(
          cursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.enabled ? widget.onTap : () {},
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: activeHover ? AsbColors.ochre : palette.surface,
                border: Border.all(
                  color: activeHover ? AsbColors.ochre : borderColor,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: isDark ? 0.35 : 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: AsbSvgIcon(
                widget.isNext
                    ? _StripArrowButton._nextChevronSvg
                    : _StripArrowButton._prevChevronSvg,
                size: 18,
                color: activeHover ? const Color(0xFF1A1408) : restFg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopReadingCard extends StatefulWidget {
  const _DesktopReadingCard({
    required this.row,
    required this.work,
    required this.width,
  });

  final LibraryProgressItem row;
  final WorkSummary? work;
  final double width;

  @override
  State<_DesktopReadingCard> createState() => _DesktopReadingCardState();
}

class _DesktopReadingCardState extends State<_DesktopReadingCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final work = widget.work;
    final row = widget.row;
    final pct = row.percentage.round().clamp(1, 99);
    final author = (work?.author ?? '').trim();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(12),
          onTap: () => context.push('/reader/${row.slug}', extra: work),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: widget.width,
            height: 104,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _hovered ? AsbColors.ochre : palette.border,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 60,
                  child: AspectRatio(
                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                    child: AsbRoundedFrame(
                      radius: 5,
                      backgroundColor: palette.surfaceAlt,
                      border: Border.all(color: palette.border),
                      child: work != null && work.fullCoverUrl.isNotEmpty
                          ? CachedNetworkImage(
                              cacheManager: AsbImageCacheManager.instance,
                              imageUrl: work.fullCoverUrl,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => Center(
                                child: Icon(
                                  Icons.menu_book_rounded,
                                  size: 18,
                                  color: palette.textMuted,
                                ),
                              ),
                            )
                          : Center(
                              child: Icon(
                                Icons.menu_book_rounded,
                                size: 18,
                                color: palette.textMuted,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        work?.title ?? row.slug,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (author.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: pct / 100.0,
                                minHeight: 4,
                                backgroundColor: palette.border,
                                color: AsbColors.ochre,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${PersianUtils.toPersianDigits(pct)}٪',
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.8,
                              fontWeight: FontWeight.w600,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LibHomeTile extends StatefulWidget {
  const _LibHomeTile({
    required this.svgIcon,
    required this.label,
    required this.onTap,
  });

  final String svgIcon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_LibHomeTile> createState() => _LibHomeTileState();
}

class _LibHomeTileState extends State<_LibHomeTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _hovered ? AsbColors.ochre : palette.border,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AsbSvgIcon(widget.svgIcon, size: 22, color: AsbColors.ochre),
                const SizedBox(height: 7),
                Text(
                  widget.label,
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
      ),
    );
  }
}

class _ShelfCardRow extends StatefulWidget {
  const _ShelfCardRow({
    required this.title,
    required this.slugs,
    required this.bookBySlug,
    required this.onTap,
    this.emptyIconSvg = AsbIcons.libTileBooks,
  });

  final String title;
  final List<String> slugs;
  final Map<String, WorkSummary> bookBySlug;
  final VoidCallback onTap;
  final String emptyIconSvg;

  @override
  State<_ShelfCardRow> createState() => _ShelfCardRowState();
}

class _ShelfCardRowState extends State<_ShelfCardRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final previewSlugs = widget.slugs.take(3).toList(growable: false);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            constraints: const BoxConstraints(minHeight: 74),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _hovered ? AsbColors.ochre : palette.border,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.title,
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
                        '${PersianUtils.toPersianDigits(widget.slugs.length)} اثر',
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
                      widget.emptyIconSvg,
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
                            child: AsbRoundedFrame(
                              radius: 4,
                              backgroundColor: palette.surfaceAlt,
                              border:
                                  Border.all(color: palette.surface, width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 4,
                                  offset: const Offset(-1, 1),
                                ),
                              ],
                              child: widget.bookBySlug[previewSlugs[i]] !=
                                          null &&
                                      widget.bookBySlug[previewSlugs[i]]!
                                          .fullCoverUrl
                                          .isNotEmpty
                                  ? CachedNetworkImage(
                                      cacheManager:
                                          AsbImageCacheManager.instance,
                                      imageUrl: widget
                                          .bookBySlug[previewSlugs[i]]!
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
            child: const Text('ایجاد قفسه'),
          ),
        ],
          ),
        ),
      ),
    );
  }
}
