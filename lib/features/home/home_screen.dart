import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/app_database.dart';
import '../../core/models/creator_model.dart';
import '../../core/models/preorder_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/services/spotlight_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/topic_taxonomy.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_site_footer.dart';
import '../../shared/widgets/work_card.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../reader/reader_sync_service.dart';
import '../shell/desktop_top_bar.dart';
import '../shell/main_shell.dart';
import 'widgets/editor_picks_section.dart';
import 'widgets/free_week_widgets.dart';

/// Exact shelf specs mirrored from `asbpub/build.py:101-111`.
const _homeShelvesSpec = [
  (
    title: 'داستان برق‌آسا',
    prefix: 'flash-fiction',
    subtitle: 'جهانی بزرگ در کلماتی اندک',
    svgIcon: AsbIcons.flashFiction,
  ),
  (
    title: 'داستان کوتاه',
    prefix: 'short-story',
    subtitle: 'لمس جهان در مجالی کوتاه',
    svgIcon: AsbIcons.shortStory,
  ),
  (
    title: 'داستان بلند',
    prefix: 'novelette',
    subtitle: 'پرسه در امتداد جهان',
    svgIcon: AsbIcons.novelette,
  ),
  (
    title: 'رمان',
    prefix: 'novel',
    subtitle: 'زیستن دوباره‌ی جهان',
    svgIcon: AsbIcons.novel,
  ),
  (
    title: 'ناداستان',
    prefix: 'non-fiction',
    subtitle: 'کشف جهان واقعی از دریچه‌ی روایت',
    svgIcon: AsbIcons.nonFiction,
  ),
];

enum _TopRankTab { views, likes }

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const int _kHeroVirtualBase = 6000;

  final _scrollController = ScrollController();
  late final PageController _heroController;
  final ValueNotifier<int> _heroPageNotifier =
      ValueNotifier<int>(_kHeroVirtualBase);
  Timer? _heroTimer;
  int _heroCount = 0;
  int _heroDirection = 1;
  bool _heroPaused = false;
  _TopRankTab _topTab = _TopRankTab.views;
  String? _promptedFreeWeekKey;
  final Set<String> _precachedHeroUrls = <String>{};
  final Set<String> _prefetchedHeroSnippets = <String>{};

  void _precacheHeroCovers(List<WorkSummary> heroWorks, bool isWide) {
    final maxW = isWide ? 480 : 300;
    final pendingUrls = <String>[];
    final pendingSlugs = <String>[];
    for (final w in heroWorks) {
      final url = w.fullCoverUrl;
      if (url.isNotEmpty && _precachedHeroUrls.add(url)) {
        pendingUrls.add(url);
      }
      if (w.slug.isNotEmpty && _prefetchedHeroSnippets.add(w.slug)) {
        pendingSlugs.add(w.slug);
      }
    }
    if (pendingUrls.isEmpty && pendingSlugs.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final url in pendingUrls) {
        precacheImage(
          CachedNetworkImageProvider(
            url,
            cacheManager: AsbImageCacheManager.instance,
            maxWidth: maxW,
          ),
          context,
        );
        precacheImage(
          CachedNetworkImageProvider(
            url,
            cacheManager: AsbImageCacheManager.instance,
            maxWidth: 24,
          ),
          context,
        );
      }
      for (final slug in pendingSlugs) {
        ref.read(workSnippetProvider(slug));
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _heroController = PageController(initialPage: _kHeroVirtualBase);
    _startHeroTimer();
  }

  int _heroLogicalIndex(int virtualPage) {
    if (_heroCount <= 0) return 0;
    return ((virtualPage - _kHeroVirtualBase) % _heroCount + _heroCount) %
        _heroCount;
  }

  void _goHeroBy(int delta) {
    if (_heroCount <= 1 || delta == 0) return;
    _heroDirection = delta >= 0 ? 1 : -1;
    if (_heroController.hasClients) {
      _heroController.animateToPage(
        _heroPageNotifier.value + delta,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    } else {
      _heroPageNotifier.value = _heroPageNotifier.value + delta;
    }
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    _heroTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || _heroCount <= 1 || _heroPaused) return;
      _goHeroBy(1);
    });
  }

  void _jumpHeroToDot(int targetDot) {
    if (_heroCount <= 1) return;
    final currentPage = _heroPageNotifier.value;
    final currentDot = _heroLogicalIndex(currentPage);
    final diff = targetDot - currentDot;
    if (diff == 0) return;
    _goHeroBy(diff);
    _startHeroTimer();
  }

  Future<void> _openContinueLibrary(BuildContext context) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final signedIn = await showAsbAuthModal(
        context,
        title: 'کتاب‌خانه‌ی شخصی شما',
        description: 'برای استفاده از کتاب‌خانه لطفاً وارد شوید یا ثبت‌نام کنید.',
      );
      if (!mounted || !signedIn) return;
    }
    if (!context.mounted) return;
    context.go('/library');
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    _heroPageNotifier.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(tabScrollToTopTickProvider(0), (prev, next) {
      if (prev != next &&
          _scrollController.hasClients &&
          _scrollController.offset > 0) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
        );
      }
    });
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final screenW = MediaQuery.sizeOf(context).width;
    final isWide = isWideShellWidth(screenW);
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.25);
    final compactPhone = screenW < 370;
    final heroCoverW = isWide ? 232.0 : (compactPhone ? 100.0 : 114.0);
    final heroCoverH =
        (heroCoverW / AsbSpacing.bookCoverAspectRatio).roundToDouble();
    final heroHeight = isWide
        ? 464.0
        : ((compactPhone ? 190.0 : 204.0) + (textScale - 1.0) * 32.0)
            .ceilToDouble();
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final ownedAccessTypes =
        ref.watch(ownedAccessTypesProvider).valueOrNull ??
            const <String, String>{};
    final isLoggedIn = ref.watch(authProvider.select((a) => a.isLoggedIn));
    final continueRows = isLoggedIn
        ? (ref.watch(continueReadingProvider).valueOrNull ?? const [])
        : const [];
    final topStatsAsync = ref.watch(homeTopStatsProvider);
    final topStats = topStatsAsync.valueOrNull;
    final communityStats =
        ref.watch(homeCommunityStatsProvider).valueOrNull ??
            const HomeCommunityStats();
    final slugTags =
        ref.watch(searchIndexBySlugTagsProvider).valueOrNull ??
            const <String, List<String>>{};
    final topicBuckets = buildHomeTopicBuckets(catalog.books, slugTags);
    final hasTopicsCard =
        topicBuckets.topics.isNotEmpty || topicBuckets.geography.isNotEmpty;
    final spotlight =
        ref.watch(homeSpotlightProvider).valueOrNull ?? HomeSpotlightData.empty;
    final personalOffers =
        ref.watch(myPersonalOffersProvider).valueOrNull ??
            const <PersonalOffer>[];

    if (catalog.isInitialLoading && catalog.books.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AsbColors.ochre),
      );
    }

    if (catalog.errorMessage != null && catalog.books.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded, size: 42, color: palette.textMuted),
              const SizedBox(height: 12),
              Text(catalog.errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => ref.read(catalogProvider.notifier).refresh(),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                ),
                child: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      );
    }

    final stories = catalog.books
        .where(
          (b) =>
              b.category != 'magazine' &&
              b.category != 'creators' &&
              !b.isUpcoming,
        )
        .toList(growable: false);
    final preorder =
        ref.watch(preorderProvider).valueOrNull ?? PreorderData.empty;
    final now = DateTime.now();
    final activeLanding = preorder.activeLanding(now);
    final activeUpcoming = preorder.activeUpcoming(now);
    final PreorderItem? featuredPreorder =
        activeLanding ?? (activeUpcoming.isNotEmpty ? activeUpcoming.first : null);
    final preorderSoldCount = featuredPreorder != null
        ? (ref.watch(preorderCountProvider(featuredPreorder.slug)).valueOrNull ??
            0)
        : 0;
    final bookBySlug = {for (final b in catalog.books) b.slug: b};
    final activePromo = (spotlight.promoBanner != null &&
            !spotlight.promoBanner!.isExpiredAt(now))
        ? spotlight.promoBanner
        : null;
    PersonalOffer? activePersonalOffer;
    for (final o in personalOffers) {
      if (!o.isExpiredAt(now)) {
        activePersonalOffer = o;
        break;
      }
    }
    final activeFreeWeek = (spotlight.freeWeek != null &&
            !spotlight.freeWeek!.isExpiredAt(now))
        ? spotlight.freeWeek
        : null;
    if (activeFreeWeek != null &&
        !ownedSlugs.contains(activeFreeWeek.slug) &&
        _promptedFreeWeekKey != activeFreeWeek.dismissKey) {
      _promptedFreeWeekKey = activeFreeWeek.dismissKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _maybeShowFreeWeekModal(activeFreeWeek, bookBySlug);
      });
    }
    final heroWorks = stories.take(5).toList(growable: false);
    _heroCount = heroWorks.length;
    _precacheHeroCovers(heroWorks, isWide);
    // Matches `home_template.html:280` (6 on desktop) & `26-home-hero.css:897` (3 on phones)
    final latestWorks =
        stories.take(isWide ? 6 : 3).toList(growable: false);
    // Matches `home_template.html:420-439`: 3 magazine entries in featured dark box
    final magazineWorks = catalog.books
        .where((b) => b.category == 'magazine')
        .take(3)
        .toList(growable: false);
    final allMagazineCount =
        catalog.books.where((b) => b.category == 'magazine').length;
    final featuredCreators = catalog.creators
        .where((c) => c.totalWorksCount > 0)
        .toList(growable: false)
      ..sort((a, b) => b.totalWorksCount.compareTo(a.totalWorksCount));
    final shelfCardW =
        isWide ? 176.0 : (screenW * 0.36).clamp(132.0, 176.0);

    // Pre-warm snippets for Hero meta/summary & Magazine box on both mobile and desktop
    for (final w in heroWorks) {
      ref.watch(workSnippetProvider(w.slug));
    }
    for (final w in magazineWorks) {
      ref.watch(workSnippetProvider(w.slug));
    }

    var prewarmedCount = 0;
    for (final row in continueRows) {
      if (prewarmedCount >= 2) break;
      final w = bookBySlug[row.contentSlug];
      if (w != null &&
          w.isPremium &&
          w.isReaderEnabled &&
          ownedSlugs.contains(w.slug)) {
        prewarmedCount += 1;
        unawaited(ref.read(readerSyncServiceProvider).prewarmPaidWork(w.slug));
      }
    }

    Widget desktopStage(Widget child, {double maxWidth = 1200.0}) {
      if (!isWide) return child;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        ),
      );
    }

    Widget buildLatestHeader() => Container(
          padding: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.border),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 20,
                decoration: BoxDecoration(
                  color: AsbColors.ochre,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'تازه‌های نشر اسب',
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: compactPhone ? 17.5 : 19.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AsbSeeAllButton(
                label: 'همه',
                fontSize: compactPhone ? 12.2 : 13.0,
                onTap: () => context.push('/latest'),
                padding: const EdgeInsets.symmetric(
                  vertical: 4,
                  horizontal: 4,
                ),
              ),
            ],
          ),
        );

    Widget buildRankedBlock() => Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _RankTabButton(
                    label: 'پُربازدیدها',
                    selected: _topTab == _TopRankTab.views,
                    onTap: () => setState(() => _topTab = _TopRankTab.views),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _RankTabButton(
                    label: 'محبوب‌ها',
                    selected: _topTab == _TopRankTab.likes,
                    onTap: () => setState(() => _topTab = _TopRankTab.likes),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _RankedListCard(
              isLoading: topStatsAsync.isLoading && topStats == null,
              items: topStats == null
                  ? const []
                  : (_topTab == _TopRankTab.views
                      ? topStats.topViews
                      : topStats.topLikes),
              onTap: (item) => context.push(
                '/work/${item.slug}',
                extra: bookBySlug[item.slug],
              ),
            ),
          ],
        );

    Widget buildTopicsCard() => _HomeTopicsCard(
          topics: topicBuckets.topics,
          geography: topicBuckets.geography,
          onOpenTag: (tag) =>
              context.push('/tags/${Uri.encodeComponent(tag)}'),
          onSeeAll: () => context.push('/tags'),
        );

    return AsbPullToRefresh(
      onRefresh: () async {
        await ref.read(catalogProvider.notifier).refresh();
        ref.invalidate(preorderProvider);
        if (featuredPreorder != null) {
          ref.invalidate(preorderCountProvider(featuredPreorder.slug));
        }
        ref.invalidate(homeSpotlightProvider);
        ref.invalidate(myPersonalOffersProvider);
        ref.invalidate(homeTopStatsProvider);
        ref.invalidate(continueReadingProvider);
      },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            controller: _scrollController,
            cacheExtent: 600,
            padding: EdgeInsets.only(top: asbDesktopHeaderTopInset(context)),
            children: [
              // 0. Automatic Single Unified Preorder Card OR Personal Offer OR Public Promo Ribbon
              if (featuredPreorder != null)
                AsbPreorderHomeCard(
                  item: featuredPreorder,
                  soldCount: preorderSoldCount,
                  onTap: () => featuredPreorder.landing
                      ? context.push(
                          '/preorder/${featuredPreorder.slug}',
                          extra: featuredPreorder,
                        )
                      : context.push(
                          '/work/${featuredPreorder.slug}',
                          extra: featuredPreorder.toWorkSummary(),
                        ),
                )
              else if (activePersonalOffer != null)
                AsbPersonalOfferRibbon(
                  offer: activePersonalOffer,
                  onOpenWork: activePersonalOffer.hasTargetWork
                      ? () {
                          final slug = activePersonalOffer!.targetSlug;
                          context.push(
                            '/work/$slug',
                            extra: bookBySlug[slug],
                          );
                        }
                      : null,
                )
              else if (activePromo != null)
                AsbPromoDiscountRibbon(
                  offer: activePromo,
                  onOpenWork: activePromo.hasTargetWork
                      ? () {
                          final w = bookBySlug[activePromo.targetSlug];
                          context.push(
                            '/work/${activePromo.targetSlug}',
                            extra: w,
                          );
                        }
                      : null,
                ),

              // 1. Compact Full-Bleed Obsidian Hero Carousel (seamless edge-to-edge aura)
              if (heroWorks.isNotEmpty)
                RepaintBoundary(
                  child: ClipRect(
                    child: Container(
                      color: AsbColors.charcoalDark,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  child: ValueListenableBuilder<int>(
                                    valueListenable: _heroPageNotifier,
                                    builder: (_, page, _) {
                                      final activeLogical =
                                          _heroLogicalIndex(page);
                                      return Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          for (var i = 0;
                                              i < heroWorks.length;
                                              i++)
                                            if (heroWorks[i]
                                                .fullCoverUrl
                                                .isNotEmpty)
                                              RepaintBoundary(
                                                child: AnimatedOpacity(
                                                  duration: const Duration(
                                                    milliseconds: 420,
                                                  ),
                                                  curve: Curves.easeOutCubic,
                                                  opacity: i == activeLogical
                                                      ? 0.28
                                                      : 0.0,
                                                  child: CachedNetworkImage(
                                                    cacheManager:
                                                        AsbImageCacheManager
                                                            .instance,
                                                    imageUrl: heroWorks[i]
                                                        .fullCoverUrl,
                                                    memCacheWidth: 24,
                                                    fit: BoxFit.cover,
                                                    filterQuality:
                                                        FilterQuality.low,
                                                  ),
                                                ),
                                              ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                                RepaintBoundary(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: RadialGradient(
                                            center: const Alignment(-0.44, -0.06),
                                            radius: 1.18,
                                            stops: const [
                                              0.0,
                                              0.14,
                                              0.28,
                                              0.42,
                                              0.56,
                                              0.70,
                                              0.82,
                                              0.92,
                                              1.0,
                                            ],
                                            colors: [
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.16),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.22),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.34),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.48),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.62),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.76),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.88),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.95),
                                              AsbColors.charcoalDark,
                                            ],
                                          ),
                                        ),
                                      ),
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            stops: const [0.0, 0.16, 0.76, 1.0],
                                            colors: [
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.34),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.0),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.0),
                                              AsbColors.charcoalDark
                                                  .withValues(alpha: 0.72),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const DecoratedBox(
                                        decoration: BoxDecoration(
                                          image: DecorationImage(
                                            image: AssetImage(
                                              'assets/images/hero_grain.png',
                                            ),
                                            repeat: ImageRepeat.repeat,
                                            filterQuality: FilterQuality.none,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 16),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: heroHeight,
                                  child: Stack(
                                    children: [
                                      if (isWide)
                                        MouseRegion(
                                          onEnter: (_) => _heroPaused = true,
                                          onExit: (_) => _heroPaused = false,
                                          child: GestureDetector(
                                            behavior:
                                                HitTestBehavior.translucent,
                                            onHorizontalDragEnd: (details) {
                                              if (heroWorks.length <= 1) return;
                                              final v =
                                                  details.primaryVelocity ?? 0;
                                              if (v.abs() < 160) return;
                                              // RTL: swipe right (v > 0) advances next; left goes prev.
                                              _goHeroBy(v > 0 ? 1 : -1);
                                              _startHeroTimer();
                                            },
                                            child: ValueListenableBuilder<int>(
                                              valueListenable:
                                                  _heroPageNotifier,
                                              builder: (_, page, _) {
                                                final logicalIdx =
                                                    _heroLogicalIndex(page);
                                                final work =
                                                    heroWorks[logicalIdx];
                                                final dir = _heroDirection;
                                                return AnimatedSwitcher(
                                                  duration: const Duration(
                                                    milliseconds: 400,
                                                  ),
                                                  reverseDuration:
                                                      const Duration(
                                                    milliseconds: 320,
                                                  ),
                                                  switchInCurve:
                                                      Curves.easeOutCubic,
                                                  switchOutCurve:
                                                      Curves.easeInCubic,
                                                  layoutBuilder: (current, prev) =>
                                                      Stack(
                                                    fit: StackFit.expand,
                                                    alignment: Alignment.center,
                                                    children: [
                                                      ...prev,
                                                      if (current != null)
                                                        current,
                                                    ],
                                                  ),
                                                  transitionBuilder:
                                                      (child, animation) {
                                                    final isIncoming =
                                                        child.key ==
                                                            ValueKey(
                                                              'hero-desktop-${work.slug}',
                                                            );
                                                    final beginX = isIncoming
                                                        ? 0.025 * dir
                                                        : -0.025 * dir;
                                                    return FadeTransition(
                                                      opacity: animation,
                                                      child: SlideTransition(
                                                        position: Tween<Offset>(
                                                          begin: Offset(
                                                            beginX,
                                                            0,
                                                          ),
                                                          end: Offset.zero,
                                                        ).animate(animation),
                                                        child: child,
                                                      ),
                                                    );
                                                  },
                                                  child: RepaintBoundary(
                                                    key: ValueKey(
                                                      'hero-desktop-${work.slug}',
                                                    ),
                                                    child: _HeroObsidianSlide(
                                                      work: work,
                                                      isWide: true,
                                                      isActive: true,
                                                      coverWidth: heroCoverW,
                                                      coverHeight: heroCoverH,
                                                      compactPhone:
                                                          compactPhone,
                                                      onReadTap: () =>
                                                          context.push(
                                                        '/work/${work.slug}',
                                                        extra: work,
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        )
                                      else
                                        PageView.builder(
                                          controller: _heroController,
                                          itemCount:
                                              heroWorks.length <= 1 ? 1 : null,
                                          onPageChanged: (i) {
                                            _heroPageNotifier.value = i;
                                            _startHeroTimer();
                                          },
                                          itemBuilder: (context, index) {
                                            final logicalIdx =
                                                _heroLogicalIndex(index);
                                            final work = heroWorks[logicalIdx];
                                            return RepaintBoundary(
                                              child: _HeroObsidianSlide(
                                                work: work,
                                                isWide: false,
                                                heroPageNotifier:
                                                    _heroPageNotifier,
                                                logicalIndex: logicalIdx,
                                                logicalIndexResolver:
                                                    _heroLogicalIndex,
                                                coverWidth: heroCoverW,
                                                coverHeight: heroCoverH,
                                                compactPhone: compactPhone,
                                                onReadTap: () => context.push(
                                                  '/work/${work.slug}',
                                                  extra: work,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      if (isWide && heroWorks.length > 1) ...[
                                        Positioned(
                                          right: 20,
                                          top: 0,
                                          bottom: 0,
                                          child: Center(
                                            child: _HeroArrowButton(
                                              isNext: false,
                                              onDarkSurface: true,
                                              tooltip: 'اثر قبلی',
                                              onTap: () {
                                                _goHeroBy(-1);
                                                _startHeroTimer();
                                              },
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          left: 20,
                                          top: 0,
                                          bottom: 0,
                                          child: Center(
                                            child: _HeroArrowButton(
                                              isNext: true,
                                              onDarkSurface: true,
                                              tooltip: 'اثر بعدی',
                                              onTap: () {
                                                _goHeroBy(1);
                                                _startHeroTimer();
                                              },
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                  const SizedBox(height: 8),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 28,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Container(
                                            height: 1,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.white
                                                      .withValues(alpha: 0.0),
                                                  Colors.white
                                                      .withValues(alpha: 0.15),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          child: ValueListenableBuilder<int>(
                                            valueListenable: _heroPageNotifier,
                                            builder: (_, page, _) {
                                              final activeLogical =
                                                  _heroLogicalIndex(page);
                                              return Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: List.generate(
                                                    heroWorks.length, (index) {
                                                  final active =
                                                      index == activeLogical;
                                                  return MouseRegion(
                                                    cursor: SystemMouseCursors
                                                        .click,
                                                    child: GestureDetector(
                                                      onTap: () =>
                                                          _jumpHeroToDot(index),
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          vertical: 8,
                                                          horizontal: 3.5,
                                                        ),
                                                        child:
                                                            AnimatedContainer(
                                                          duration:
                                                              const Duration(
                                                            milliseconds: 260,
                                                          ),
                                                          width:
                                                              active ? 28 : 12,
                                                          height: 3,
                                                          decoration:
                                                              BoxDecoration(
                                                            gradient: active
                                                                ? const LinearGradient(
                                                                    colors: [
                                                                      Color(
                                                                        0x26D49A00,
                                                                      ),
                                                                      Color(
                                                                        0xF2F4CC5C,
                                                                      ),
                                                                      Color(
                                                                        0x26D49A00,
                                                                      ),
                                                                    ],
                                                                  )
                                                                : null,
                                                            color: active
                                                                ? null
                                                                : Colors.white
                                                                    .withValues(
                                                                      alpha:
                                                                          0.22,
                                                                    ),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              999,
                                                            ),
                                                            boxShadow: active
                                                                ? const [
                                                                    BoxShadow(
                                                                      color:
                                                                          Color(
                                                                        0x80E2B02A,
                                                                      ),
                                                                      blurRadius:
                                                                          6,
                                                                    ),
                                                                  ]
                                                                : null,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                }),
                                              );
                                            },
                                          ),
                                        ),
                                        Expanded(
                                          child: Container(
                                            height: 1,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  Colors.white
                                                      .withValues(alpha: 0.15),
                                                  Colors.white
                                                      .withValues(alpha: 0.0),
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
                            ),
                          ],
                        ),
                      ),
                    ),
                ),

              // 2. Continue Reading strip (`24-continue-reading.css`)
              if (isLoggedIn && continueRows.isNotEmpty) ...[
                const SizedBox(height: 30),
                desktopStage(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: [
                            AsbSvgIcon(
                              AsbIcons.continueReader,
                              size: compactPhone ? 22 : 25,
                              color: AsbColors.ochre,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    'در حال مطالعه',
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.display,
                                      fontSize: compactPhone ? 17.5 : 19.0,
                                      fontWeight: FontWeight.w600,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isWide)
                              _ContinueSeeAllLink(
                                label: 'مشاهده‌ی فهرست کامل',
                                onTap: () => _openContinueLibrary(context),
                              )
                            else
                              AsbSeeAllButton(
                                label: 'مشاهده‌ی فهرست کامل',
                                fontSize: compactPhone ? 11.8 : 12.6,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                  horizontal: 2,
                                ),
                                onTap: () => _openContinueLibrary(context),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (isWide)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              for (var i = 0; i < 3; i++) ...[
                                if (i > 0) const SizedBox(width: 16),
                                Expanded(
                                  child: i < continueRows.length
                                      ? _ContinueReadingCard(
                                          row: continueRows[i],
                                          work: bookBySlug[
                                              continueRows[i].contentSlug],
                                          onTap: () {
                                            final work = bookBySlug[
                                                continueRows[i].contentSlug];
                                            context.push(
                                              '/reader/${continueRows[i].contentSlug}',
                                              extra: work,
                                            );
                                          },
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        _DesktopHorizontalShelf(
                          isWide: false,
                          height: (110.0 * textScale)
                              .clamp(112.0, 140.0)
                              .ceilToDouble(),
                          itemCount: math.min(3, continueRows.length),
                          itemWidth: screenW * 0.80,
                          gap: 12,
                          itemBuilder: (context, index) => _ContinueReadingCard(
                            width: screenW * 0.80,
                            row: continueRows[index],
                            work: bookBySlug[continueRows[index].contentSlug],
                            onTap: () {
                              final work =
                                  bookBySlug[continueRows[index].contentSlug];
                              context.push(
                                '/reader/${continueRows[index].contentSlug}',
                                extra: work,
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],

              if (activeFreeWeek != null &&
                  !ownedSlugs.contains(activeFreeWeek.slug))
                desktopStage(
                  AsbFreeWeekHomeStrip(
                    offer: activeFreeWeek,
                    onOpenWork: () => context.push(
                      '/work/${activeFreeWeek.slug}',
                      extra: bookBySlug[activeFreeWeek.slug] ??
                          activeFreeWeek.toWorkSummary(),
                    ),
                  ),
                ),

              // 3–5. Editorial Grid on Desktop (6 latest works + 320px sidebar),
              //      stacked single column on phones.
              if (isWide) ...[
                const SizedBox(height: 36),
                desktopStage(
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (latestWorks.isNotEmpty)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                buildLatestHeader(),
                                const SizedBox(height: 18),
                                for (var i = 0; i < latestWorks.length; i++) ...[
                                  _LatestStoryRow(
                                    work: latestWorks[i],
                                    isNewest: i == 0,
                                    isUnlocked:
                                        ownedSlugs.contains(latestWorks[i].slug),
                                    accessType:
                                        ownedAccessTypes[latestWorks[i].slug],
                                    onTap: () => context.push(
                                      '/work/${latestWorks[i].slug}',
                                      extra: latestWorks[i],
                                    ),
                                  ),
                                  if (i > 0 && i < latestWorks.length - 1)
                                    Divider(height: 1, color: palette.border),
                                ],
                              ],
                            ),
                          ),
                        if (latestWorks.isNotEmpty) const SizedBox(width: 44),
                        SizedBox(
                          width: 352,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _RankedListCard(
                                title: 'پُربازدیدها',
                                isLoading:
                                    topStatsAsync.isLoading && topStats == null,
                                items: topStats?.topViews ?? const [],
                                onTap: (item) => context.push(
                                  '/work/${item.slug}',
                                  extra: bookBySlug[item.slug],
                                ),
                              ),
                              const SizedBox(height: 28),
                              _RankedListCard(
                                title: 'محبوب‌ها',
                                isLoading:
                                    topStatsAsync.isLoading && topStats == null,
                                items: topStats?.topLikes ?? const [],
                                onTap: (item) => context.push(
                                  '/work/${item.slug}',
                                  extra: bookBySlug[item.slug],
                                ),
                              ),
                              if (hasTopicsCard) ...[
                                const SizedBox(height: 28),
                                buildTopicsCard(),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                // 3. «تازه‌های نشر اسب» (6x20 ochre bar + 3 works + bordered top item)
                if (latestWorks.isNotEmpty) ...[
                  const SizedBox(height: 30),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: buildLatestHeader(),
                  ),
                  const SizedBox(height: 18),
                  for (var i = 0; i < latestWorks.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _LatestStoryRow(
                        work: latestWorks[i],
                        isNewest: i == 0,
                        isUnlocked: ownedSlugs.contains(latestWorks[i].slug),
                        accessType: ownedAccessTypes[latestWorks[i].slug],
                        onTap: () => context.push(
                          '/work/${latestWorks[i].slug}',
                          extra: latestWorks[i],
                        ),
                      ),
                    ),
                    if (i > 0 && i < latestWorks.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Divider(height: 1, color: palette.border),
                      ),
                  ],
                ],

                // 4. «پُربازدیدها / محبوب‌ها» Ranked Block
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: buildRankedBlock(),
                ),

                // 5. «موضوع‌ها / جغرافیای ادبی» Card (wrapped chips, 0px jump)
                if (hasTopicsCard) ...[
                  const SizedBox(height: 22),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: buildTopicsCard(),
                  ),
                ],
              ],

              // 5b. «به پیشنهاد سردبیر اسب» Soft-Tilt Coverflow directly below «موضوع‌ها»
              if (spotlight.editorPicksEnabled)
                desktopStage(
                  AsbEditorPicksSection(
                    items: spotlight.editorPicks,
                    ownedSlugs: ownedSlugs,
                    ownedAccessTypes: ownedAccessTypes,
                    freeWeekSlug: activeFreeWeek?.slug,
                    onOpenWork: (item) => context.push(
                      '/work/${item.slug}',
                      extra: bookBySlug[item.slug] ?? item.toWorkSummary(),
                    ),
                  ),
                ),

              // 6. «مجله‌ی اسب» Dark Editorial Card
              if (magazineWorks.isNotEmpty) ...[
                SizedBox(height: isWide ? 64 : 44),
                desktopStage(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AsbSectionHeader(
                        svgIcon: AsbIcons.magazine,
                        title: 'مجله‌ی اسب',
                        subtitle: 'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
                        onSeeAll: () => context.push('/category/magazine'),
                      ),
                      const SizedBox(height: 18),
                      _MagazineDarkFeatureBox(
                        items: magazineWorks,
                        onOpenWork: (w) =>
                            context.push('/work/${w.slug}', extra: w),
                      ),
                    ],
                  ),
                ),
              ],

              // 7. Genre Shelves
              for (final shelf in _homeShelvesSpec) ...[
                Builder(
                  builder: (context) {
                    final items = catalog.books
                        .where((b) =>
                            b.category == shelf.prefix ||
                            b.category.startsWith('${shelf.prefix}/'))
                        .take(10)
                        .toList(growable: false);
                    if (items.length < 2) return const SizedBox.shrink();
                    return desktopStage(
                      maxWidth: 1300.0,
                      Column(
                        children: [
                          SizedBox(height: isWide ? 56 : 34),
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: isWide ? 20 : 0,
                            ),
                            child: AsbSectionHeader(
                              svgIcon: shelf.svgIcon,
                              title: shelf.title,
                              subtitle: shelf.subtitle,
                              onSeeAll: () =>
                                  context.push('/category/${shelf.prefix}'),
                            ),
                          ),
                          const SizedBox(height: 16),
                          _DesktopHorizontalShelf(
                            isWide: isWide,
                            height: shelfCardW / AsbSpacing.bookCoverAspectRatio +
                                (16.0 + 82.0 * textScale).ceilToDouble(),
                            itemCount: items.length,
                            itemWidth: shelfCardW,
                            gap: isWide ? 24 : 16,
                            arrowCenterY: (shelfCardW /
                                    AsbSpacing.bookCoverAspectRatio) *
                                0.50,
                            itemBuilder: (context, index) => WorkCard(
                              work: items[index],
                              width: shelfCardW,
                              titleMaxLines: 1,
                              reserveAuthorLine: true,
                              isUnlocked:
                                  ownedSlugs.contains(items[index].slug),
                              accessType: ownedAccessTypes[items[index].slug],
                              onTap: () => context.push(
                                '/work/${items[index].slug}',
                                extra: items[index],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              // 8. «پدیدآورندگان» Creators Stage Carousel
              if (featuredCreators.isNotEmpty) ...[
                SizedBox(height: isWide ? 60 : 36),
                desktopStage(
                  Column(
                    children: [
                      AsbSectionHeader(
                        svgIcon: AsbIcons.creators,
                        title: 'پدیدآورندگان',
                        showRule: false,
                        onSeeAll: () => context.push('/creators'),
                      ),
                      const SizedBox(height: 18),
                      _AsbCreatorsStage(
                        creators: featuredCreators,
                        onCreatorTap: (creator) =>
                            context.push('/creators/${creator.slug}'),
                      ),
                    ],
                  ),
                ),
              ],

              // 9. Publisher Stats Band
              SizedBox(height: isWide ? 64 : 36),
              desktopStage(
                Column(
                  children: [
                    Center(
                      child: AsbThreeDotRule(width: isWide ? 260 : 240),
                    ),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: isWide ? 640 : 780),
                        child: Text(
                          'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: از انتخاب میان ده‌ها اثر تا متنی که سطربه‌سطر سنجیده و بارها ویرایش شده و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: isWide ? 18.8 : 16,
                            fontWeight: FontWeight.w400,
                            color: palette.textSecondary,
                            height: 1.9,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        spacing: isWide ? 64 : 26,
                        runSpacing: isWide ? 24 : 18,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 92),
                            child: GoldStatCounter(
                              isWide: isWide,
                              value: PersianUtils.toPersianDigits(
                                catalog.books.isEmpty
                                    ? 46
                                    : (stories.length + allMagazineCount),
                              ),
                              label: 'اثر منتشرشده',
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 92),
                            child: GoldStatCounter(
                              isWide: isWide,
                              value: PersianUtils.toPersianDigits(
                                catalog.creators.isEmpty
                                    ? 33
                                    : catalog.creators.length,
                              ),
                              label: 'پدیدآورنده',
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 92),
                            child: GoldStatCounter(
                              isWide: isWide,
                              value: PersianUtils.toPersianDigits(
                                communityStats.supporters,
                              ),
                              label: 'حامی مالی',
                            ),
                          ),
                          if (communityStats.installs.total > 0)
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 110),
                              child: GoldStatCounter(
                                isWide: isWide,
                                value: PersianUtils.toPersianDigits(
                                  communityStats.installs.total,
                                ),
                                label: 'نصب برنامه‌ی اسب',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 10. Full Global Site Footer (`AsbSiteFooter`)
              AsbSiteFooter(topSpacing: isWide ? 64 : 44),
            ],
          ),
        );
  }
  Future<void> _maybeShowFreeWeekModal(
    FreeWeekOffer offer,
    Map<String, WorkSummary> bookBySlug,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    if (ref.read(ownedSlugsProvider).valueOrNull?.contains(offer.slug) == true) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(asbFreeWeekDismissPrefsKey) == offer.dismissKey) {
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    await showAsbFreeWeekModal(
      context,
      offer: offer,
      onClaimedOpenWork: () {
        if (!mounted) return;
        context.push(
          '/work/${offer.slug}',
          extra: bookBySlug[offer.slug] ?? offer.toWorkSummary(),
        );
      },
    );
  }
}

class _HeroArrowButton extends StatefulWidget {
  const _HeroArrowButton({
    required this.isNext,
    required this.tooltip,
    required this.onTap,
    this.onDarkSurface = false,
    this.enabled = true,
  });

  /// `false` = previous (`>` pointing right on right edge);
  /// `true` = next (`<` pointing left on left edge).
  /// Matches `asbpub/templates/home_template.html:220,225`.
  final bool isNext;
  final String tooltip;
  final VoidCallback onTap;
  final bool onDarkSurface;
  final bool enabled;

  static const String _prevChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M9 4 L17 12 L9 20"/>'
      '</svg>';

  static const String _nextChevronSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M15 4 L7 12 L15 20"/>'
      '</svg>';

  @override
  State<_HeroArrowButton> createState() => _HeroArrowButtonState();
}

class _HeroArrowButtonState extends State<_HeroArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeHover = _hovered && widget.enabled;
    final restBg =
        widget.onDarkSurface ? const Color(0xFF22201C) : palette.surface;
    final restFg = widget.onDarkSurface
        ? AsbColors.ochre
        : (isDark ? AsbColors.ochre : AsbColors.ochreHover);
    final borderColor = AsbColors.ochre.withValues(alpha: 0.45);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 160),
      opacity: widget.enabled ? 1.0 : 0.25,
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
              width: widget.onDarkSurface ? 42 : 40,
              height: widget.onDarkSurface ? 42 : 40,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                color: activeHover ? AsbColors.ochre : restBg,
                border: Border.all(
                  color: activeHover ? AsbColors.ochre : borderColor,
                ),
                boxShadow: widget.onDarkSurface
                    ? null
                    : [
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
                    ? _HeroArrowButton._nextChevronSvg
                    : _HeroArrowButton._prevChevronSvg,
                size: 19,
                color: activeHover ? const Color(0xFF1A1408) : restFg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShelfMouseDragScrollBehavior extends MaterialScrollBehavior {
  const _ShelfMouseDragScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) =>
      child;
}

class _DesktopHorizontalShelf extends StatefulWidget {
  const _DesktopHorizontalShelf({
    required this.isWide,
    required this.height,
    required this.itemCount,
    required this.itemWidth,
    required this.gap,
    required this.itemBuilder,
    this.arrowCenterY,
  });

  final bool isWide;
  final double height;
  final int itemCount;
  final double itemWidth;
  final double gap;
  final IndexedWidgetBuilder itemBuilder;
  final double? arrowCenterY;

  @override
  State<_DesktopHorizontalShelf> createState() =>
      _DesktopHorizontalShelfState();
}

class _DesktopHorizontalShelfState extends State<_DesktopHorizontalShelf> {
  final ScrollController _controller = ScrollController();
  bool _canPrev = false;
  bool _canNext = false;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncScrollState);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollState());
  }

  @override
  void didUpdateWidget(covariant _DesktopHorizontalShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount ||
        oldWidget.itemWidth != widget.itemWidth ||
        oldWidget.isWide != widget.isWide) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncScrollState());
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_syncScrollState);
    _controller.dispose();
    super.dispose();
  }

  void _syncScrollState() {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    if (!pos.haveDimensions) return;
    final prev = pos.pixels > 1.0;
    final next = pos.pixels < pos.maxScrollExtent - 1.0;
    if (prev != _canPrev || next != _canNext) {
      setState(() {
        _canPrev = prev;
        _canNext = next;
      });
    }
  }

  void _scrollBy(bool towardsEnd) {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final step = (widget.itemWidth + widget.gap) * 2.5;
    final target = (pos.pixels + (towardsEnd ? step : -step))
        .clamp(0.0, pos.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final paddedHeight = widget.height + 20.0;

    if (!widget.isWide) {
      return SizedBox(
        height: paddedHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          itemCount: widget.itemCount,
          separatorBuilder: (_, _) => SizedBox(width: widget.gap),
          itemBuilder: widget.itemBuilder,
        ),
      );
    }

    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = (widget.itemCount * widget.itemWidth) +
              ((widget.itemCount > 1 ? widget.itemCount - 1 : 0) * widget.gap);
          if (totalWidth <= constraints.maxWidth - 8) {
            return SizedBox(
              height: paddedHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < widget.itemCount; i++) ...[
                      if (i > 0) SizedBox(width: widget.gap),
                      widget.itemBuilder(context, i),
                    ],
                  ],
                ),
              ),
            );
          }

          final arrowTop =
              (((widget.arrowCenterY ?? (widget.height / 2)) + 10.0) - 20.0)
                  .clamp(
                    0.0,
                    (paddedHeight - 40.0).clamp(0.0, double.infinity),
                  );

          return SizedBox(
            height: paddedHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    _syncScrollState();
                    return false;
                  },
                  child: Listener(
                    onPointerDown: (_) {
                      if (!_isDragging) setState(() => _isDragging = true);
                    },
                    onPointerUp: (_) {
                      if (_isDragging) setState(() => _isDragging = false);
                    },
                    onPointerCancel: (_) {
                      if (_isDragging) setState(() => _isDragging = false);
                    },
                    child: MouseRegion(
                      cursor: _isDragging
                          ? SystemMouseCursors.grabbing
                          : SystemMouseCursors.grab,
                      child: ScrollConfiguration(
                        behavior: const _ShelfMouseDragScrollBehavior(),
                        child: ListView.separated(
                          controller: _controller,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                          itemCount: widget.itemCount,
                          separatorBuilder: (_, _) =>
                              SizedBox(width: widget.gap),
                          itemBuilder: widget.itemBuilder,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_canPrev)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: 34,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerRight,
                            end: Alignment.centerLeft,
                            colors: [
                              palette.body,
                              palette.body.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_canNext)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 34,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              palette.body,
                              palette.body.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: -6,
                  top: arrowTop,
                  child: _HeroArrowButton(
                    isNext: false,
                    onDarkSurface: false,
                    enabled: _canPrev,
                    tooltip: 'موارد قبلی',
                    onTap: () => _scrollBy(false),
                  ),
                ),
                Positioned(
                  left: -6,
                  top: arrowTop,
                  child: _HeroArrowButton(
                    isNext: true,
                    onDarkSurface: false,
                    enabled: _canNext,
                    tooltip: 'موارد بعدی',
                    onTap: () => _scrollBy(true),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _HeroCoverFrame extends StatefulWidget {
  const _HeroCoverFrame({
    required this.work,
    required this.coverWidth,
    required this.coverHeight,
    required this.isWide,
    required this.onTap,
  });

  final WorkSummary work;
  final double coverWidth;
  final double coverHeight;
  final bool isWide;
  final VoidCallback onTap;

  @override
  State<_HeroCoverFrame> createState() => _HeroCoverFrameState();
}

class _HeroCoverFrameState extends State<_HeroCoverFrame> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeHover = widget.isWide && _hovered;
    final radius = widget.isWide ? 8.0 : 10.0;
    final coverContent = AsbRoundedFrame(
      width: widget.coverWidth,
      height: widget.coverHeight,
      radius: radius,
      backgroundColor: const Color(0xFF202020),
      border: Border.all(
        color: activeHover
            ? AsbColors.ochre.withValues(alpha: 0.60)
            : Colors.white.withValues(alpha: 0.14),
      ),
      child: widget.work.fullCoverUrl.isNotEmpty
          ? CachedNetworkImage(
              cacheManager: AsbImageCacheManager.instance,
              imageUrl: widget.work.fullCoverUrl,
              memCacheWidth: widget.isWide ? 480 : 300,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            )
          : const ColoredBox(color: Color(0xFF262626)),
    );

    return RepaintBoundary(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: widget.isWide ? (_) => setState(() => _hovered = true) : null,
        onExit: widget.isWide ? (_) => setState(() => _hovered = false) : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: widget.isWide
              ? AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  transform: Matrix4.translationValues(
                    0,
                    activeHover ? -5.0 : 0.0,
                    0,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    boxShadow: activeHover
                        ? const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 22,
                              offset: Offset(0, 10),
                            ),
                            BoxShadow(
                              color: Color(0x22D49A00),
                              blurRadius: 14,
                              spreadRadius: -2,
                            ),
                          ]
                        : null,
                  ),
                  child: coverContent,
                )
              : coverContent,
        ),
      ),
    );
  }
}

class _HeroObsidianSlide extends ConsumerWidget {
  const _HeroObsidianSlide({
    required this.work,
    required this.onReadTap,
    this.isWide = false,
    this.isActive = false,
    this.heroPageNotifier,
    this.logicalIndex,
    this.logicalIndexResolver,
    this.coverWidth = 114,
    this.coverHeight = 152,
    this.compactPhone = false,
  });

  final WorkSummary work;
  final VoidCallback onReadTap;
  final bool isWide;
  final bool isActive;
  final ValueNotifier<int>? heroPageNotifier;
  final int? logicalIndex;
  final int Function(int virtualPage)? logicalIndexResolver;
  final double coverWidth;
  final double coverHeight;
  final bool compactPhone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snippet = ref.watch(workSnippetProvider(work.slug)).valueOrNull;
    final desktopSummary = (snippet?.summary ?? '').trim();
    final rawReadingTime = (snippet?.readingTime ?? '').trim();
    final metaReadingTime = rawReadingTime.isEmpty
        ? ''
        : (rawReadingTime.startsWith('زمان مطالعه')
            ? rawReadingTime
            : 'زمان مطالعه: $rawReadingTime');
    final priceLabel = work.isPremium && work.price > 0
        ? PersianUtils.formatTomanCompact(work.price)
        : 'رایگان';
    final coverWidget = _HeroCoverFrame(
      work: work,
      coverWidth: coverWidth,
      coverHeight: coverHeight,
      isWide: isWide,
      onTap: onReadTap,
    );

    if (isWide) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 48),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          PersianUtils.categoryLabel(work.category),
                          style: const TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AsbColors.ochre,
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Fixed 2-line title slot so short and long titles never shift the hero.
                        SizedBox(
                          height: 94,
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              work.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AsbFonts.display,
                                fontWeight: FontWeight.w700,
                                fontSize: 36,
                                color: Colors.white,
                                height: 1.28,
                              ),
                            ),
                          ),
                        ),
                        if ((work.authorsPlain.isNotEmpty
                                ? work.authorsPlain
                                : work.author)
                            .isNotEmpty ||
                            work.translator.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text.rich(
                            TextSpan(
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 15.0,
                                color: Colors.white.withValues(alpha: 0.94),
                              ),
                              children: [
                                if ((work.authorsPlain.isNotEmpty
                                        ? work.authorsPlain
                                        : work.author)
                                    .isNotEmpty)
                                  TextSpan(
                                    text: work.authorsPlain.isNotEmpty
                                        ? work.authorsPlain
                                        : work.author,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                if ((work.authorsPlain.isNotEmpty
                                            ? work.authorsPlain
                                            : work.author)
                                        .isNotEmpty &&
                                    work.translator.isNotEmpty)
                                  const TextSpan(text: '، '),
                                if (work.translator.isNotEmpty)
                                  TextSpan(
                                    text: 'ترجمه‌ی ${work.translator}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 14),
                        Container(
                          width: 40,
                          height: 2,
                          decoration: BoxDecoration(
                            color: AsbColors.ochre,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 9,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (metaReadingTime.isNotEmpty) ...[
                              Text(
                                metaReadingTime,
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white.withValues(alpha: 0.78),
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 12,
                                color: Colors.white.withValues(alpha: 0.28),
                              ),
                            ],
                            Text(
                              priceLabel,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        // Fixed-height desktop-only summary slot so «مطالعه» never shifts.
                        SizedBox(
                          height: 108,
                          child: desktopSummary.isNotEmpty
                              ? Align(
                                  alignment: AlignmentDirectional.topStart,
                                  child: Container(
                                    padding: const EdgeInsets.only(right: 14),
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        right: BorderSide(
                                          color: AsbColors.ochre,
                                          width: 3,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      desktopSummary,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: AsbFonts.primary,
                                        fontSize: 14.0,
                                        color: Color(0xFFD2CBB9),
                                        height: 1.78,
                                      ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: onReadTap,
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'مطالعه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 56),
                coverWidget,
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          coverWidget,
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  PersianUtils.categoryLabel(work.category),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                    color: AsbColors.ochre,
                  ),
                ),
                const SizedBox(height: 3),
                if (heroPageNotifier != null &&
                    logicalIndex != null &&
                    logicalIndexResolver != null)
                  ValueListenableBuilder<int>(
                    valueListenable: heroPageNotifier!,
                    builder: (_, page, _) => _HeroMarqueeTitle(
                      title: work.title,
                      active: logicalIndex == logicalIndexResolver!(page),
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontWeight: FontWeight.w700,
                        fontSize: compactPhone ? 17.5 : 19.0,
                        color: Colors.white,
                        height: 1.35,
                      ),
                    ),
                  )
                else
                  _HeroMarqueeTitle(
                    title: work.title,
                    active: isActive,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontWeight: FontWeight.w700,
                      fontSize: compactPhone ? 17.5 : 19.0,
                      color: Colors.white,
                      height: 1.35,
                    ),
                  ),
                if ((work.authorsPlain.isNotEmpty
                        ? work.authorsPlain
                        : work.author)
                    .isNotEmpty ||
                    work.translator.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.90),
                      ),
                      children: [
                        if ((work.authorsPlain.isNotEmpty
                                ? work.authorsPlain
                                : work.author)
                            .isNotEmpty)
                          TextSpan(
                            text: work.authorsPlain.isNotEmpty
                                ? work.authorsPlain
                                : work.author,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        if ((work.authorsPlain.isNotEmpty
                                    ? work.authorsPlain
                                    : work.author)
                                .isNotEmpty &&
                            work.translator.isNotEmpty)
                          const TextSpan(text: '، '),
                        if (work.translator.isNotEmpty)
                          TextSpan(
                            text: 'ترجمه‌ی ${work.translator}',
                            style: const TextStyle(fontWeight: FontWeight.w400),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (metaReadingTime.isNotEmpty) ...[
                        Text(
                          metaReadingTime,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.76),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          width: 1,
                          height: 11,
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                        const SizedBox(width: 7),
                      ],
                      Text(
                        priceLabel,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.76),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: onReadTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 7,
                    ),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'مطالعه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.0,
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
}

/// Calm single-line RTL ping-pong marquee for overflowing mobile hero titles.
class _HeroMarqueeTitle extends StatefulWidget {
  const _HeroMarqueeTitle({
    required this.title,
    required this.style,
    required this.active,
  });

  final String title;
  final TextStyle style;
  final bool active;

  @override
  State<_HeroMarqueeTitle> createState() => _HeroMarqueeTitleState();
}

class _HeroMarqueeTitleState extends State<_HeroMarqueeTitle>
    with SingleTickerProviderStateMixin {
  static const int _pauseStartMs = 2000;
  static const int _pauseEndMs = 1600;
  static const double _speedPxPerSec = 22.0;
  static const double _minOverflowPx = 3.0;
  static const double _extraPadPx = 10.0;

  late final AnimationController _controller;
  double _distance = 0;
  int _moveMs = 1000;
  double _lastMaxW = -1;
  double _lastScale = -1;
  bool _pendingSync = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    );
  }

  @override
  void didUpdateWidget(covariant _HeroMarqueeTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title ||
        oldWidget.style != widget.style ||
        oldWidget.active != widget.active) {
      _lastMaxW = -1;
      _scheduleSync();
    }
  }

  void _scheduleSync() {
    if (_pendingSync) return;
    _pendingSync = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pendingSync = false;
      if (!mounted) return;
      _applyPlayback();
    });
  }

  void _applyPlayback() {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!widget.active || _distance <= 0 || disableAnimations) {
      if (_controller.isAnimating || _controller.value != 0) {
        _controller.stop();
        _controller.value = 0;
      }
      return;
    }
    final totalMs = _pauseStartMs + _moveMs + _pauseEndMs + _moveMs;
    _controller.duration = Duration(milliseconds: totalMs);
    if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  double _currentOffset() {
    if (_distance <= 0) return 0;
    final totalMs = _pauseStartMs + _moveMs + _pauseEndMs + _moveMs;
    final elapsed = _controller.value * totalMs;
    if (elapsed < _pauseStartMs) return 0;
    if (elapsed < _pauseStartMs + _moveMs) {
      final p = ((elapsed - _pauseStartMs) / _moveMs).clamp(0.0, 1.0);
      return _distance * Curves.easeInOutSine.transform(p);
    }
    if (elapsed < _pauseStartMs + _moveMs + _pauseEndMs) return _distance;
    final p =
        ((elapsed - _pauseStartMs - _moveMs - _pauseEndMs) / _moveMs)
            .clamp(0.0, 1.0);
    return _distance * (1.0 - Curves.easeInOutSine.transform(p));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final scaleVal = textScaler.scale(1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final painter = TextPainter(
          text: TextSpan(text: widget.title, style: widget.style),
          textDirection: TextDirection.rtl,
          maxLines: 1,
          textScaler: textScaler,
        )..layout();
        final textW = painter.width;
        final lineH = painter.height.ceilToDouble();
        painter.dispose();

        final overflow = textW - maxW;
        final hasOverflow = maxW > 0 && overflow > _minOverflowPx;
        final nextDistance = hasOverflow ? (overflow + _extraPadPx) : 0.0;
        final nextMoveMs = hasOverflow
            ? (nextDistance / _speedPxPerSec * 1000).round().clamp(900, 20000)
            : 1000;

        if (_lastMaxW != maxW ||
            _lastScale != scaleVal ||
            _distance != nextDistance ||
            _moveMs != nextMoveMs) {
          _lastMaxW = maxW;
          _lastScale = scaleVal;
          _distance = nextDistance;
          _moveMs = nextMoveMs;
          _scheduleSync();
        }

        if (!hasOverflow) {
          return SizedBox(
            width: maxW,
            height: lineH,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                widget.title,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: widget.style,
              ),
            ),
          );
        }

        return SizedBox(
          width: maxW,
          height: lineH,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (bounds) => const LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              stops: [0.0, 0.84, 1.0],
              colors: [Colors.black, Colors.black, Colors.transparent],
            ).createShader(bounds),
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerRight,
                minWidth: 0,
                maxWidth: double.infinity,
                minHeight: 0,
                maxHeight: double.infinity,
                child: disableAnimations
                    ? Text(
                        widget.title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        style: widget.style,
                      )
                    : AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(_currentOffset(), 0),
                          child: child,
                        ),
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.visible,
                          style: widget.style,
                        ),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ContinueSeeAllLink extends StatefulWidget {
  const _ContinueSeeAllLink({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  State<_ContinueSeeAllLink> createState() => _ContinueSeeAllLinkState();
}

class _ContinueSeeAllLinkState extends State<_ContinueSeeAllLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = _hovered ? AsbColors.ochre : palette.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 160),
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
                child: Text(widget.label),
              ),
              const SizedBox(width: 4),
              AsbSvgIcon(
                AsbIcons.viewAllArrow,
                size: 13,
                color: fg,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeTopicsCard extends StatefulWidget {
  const _HomeTopicsCard({
    required this.topics,
    required this.geography,
    required this.onOpenTag,
    required this.onSeeAll,
  });

  final List<AsbTopicItem> topics;
  final List<AsbTopicItem> geography;
  final ValueChanged<String> onOpenTag;
  final VoidCallback onSeeAll;

  @override
  State<_HomeTopicsCard> createState() => _HomeTopicsCardState();
}

class _HomeTopicsCardState extends State<_HomeTopicsCard> {
  bool _showGeography = false;

  Widget _buildTab(String label, bool active, VoidCallback onTap) {
    final palette = context.asb;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? AsbColors.ochre.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AsbColors.ochre : Colors.transparent,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: active ? AsbColors.ochre : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChipWrap(List<AsbTopicItem> items) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          _HomeTopicPill(
            label:
                '${item.name}: ${PersianUtils.toPersianDigits(item.count.toString())} اثر',
            onTap: () => widget.onOpenTag(item.name),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final hasGeo = widget.geography.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: hasGeo
                ? Row(
                    children: [
                      _buildTab(
                        'موضوع‌ها',
                        !_showGeography,
                        () => setState(() => _showGeography = false),
                      ),
                      const SizedBox(width: 8),
                      _buildTab(
                        'جغرافیای ادبی',
                        _showGeography,
                        () => setState(() => _showGeography = true),
                      ),
                    ],
                  )
                : Text(
                    'موضوع‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          if (hasGeo)
            Stack(
              alignment: AlignmentDirectional.topStart,
              children: [
                Visibility(
                  visible: !_showGeography,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: _buildChipWrap(widget.topics),
                ),
                Visibility(
                  visible: _showGeography,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: _buildChipWrap(widget.geography),
                ),
              ],
            )
          else
            _buildChipWrap(widget.topics),
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.only(top: 10),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: palette.border)),
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: _ContinueSeeAllLink(
                label: 'همه',
                onTap: widget.onSeeAll,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeTopicPill extends StatefulWidget {
  const _HomeTopicPill({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  State<_HomeTopicPill> createState() => _HomeTopicPillState();
}

class _HomeTopicPillState extends State<_HomeTopicPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: ShapeDecoration(
            color: _hovered
                ? AsbColors.ochre.withValues(alpha: 0.08)
                : palette.body,
            shape: StadiumBorder(
              side: BorderSide(
                color: _hovered ? AsbColors.ochre : palette.border,
              ),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12.6,
              color: _hovered ? AsbColors.ochre : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueReadingCard extends StatefulWidget {
  const _ContinueReadingCard({
    this.width,
    required this.row,
    required this.work,
    required this.onTap,
  });

  final double? width;
  final LocalProgressData row;
  final WorkSummary? work;
  final VoidCallback onTap;

  @override
  State<_ContinueReadingCard> createState() => _ContinueReadingCardState();
}

class _ContinueReadingCardState extends State<_ContinueReadingCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final pct = widget.row.scrollPercent.clamp(0.0, 100.0);
    final work = widget.work;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          width: widget.width,
          transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
            border: Border.all(
              color: _hovered
                  ? AsbColors.ochre.withValues(alpha: 0.65)
                  : palette.border,
            ),
            boxShadow: _hovered
                ? [
                    BoxShadow(
                      color: AsbColors.ochre.withValues(alpha: 0.12),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 48,
                  height: 68,
                  child: work != null && work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : ColoredBox(color: palette.surfaceHover),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      work?.title ?? widget.row.contentSlug,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (work != null &&
                        (work.authorsPlain.isNotEmpty
                                ? work.authorsPlain
                                : work.author)
                            .isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        work.authorsPlain.isNotEmpty
                            ? work.authorsPlain
                            : work.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearProgressIndicator(
                        value: pct / 100.0,
                        minHeight: 4,
                        backgroundColor: palette.surfaceHover,
                        color: AsbColors.ochre,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${PersianUtils.toPersianDigits(pct.round())}٪ مطالعه کرده‌اید',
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
            ],
          ),
        ),
      ),
    );
  }
}

class _LatestStoryRow extends ConsumerStatefulWidget {
  const _LatestStoryRow({
    required this.work,
    required this.isNewest,
    required this.isUnlocked,
    this.accessType,
    required this.onTap,
  });

  final WorkSummary work;
  final bool isNewest;
  final bool isUnlocked;
  final String? accessType;
  final VoidCallback onTap;

  @override
  ConsumerState<_LatestStoryRow> createState() => _LatestStoryRowState();
}

class _LatestStoryRowState extends ConsumerState<_LatestStoryRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final work = widget.work;
    final snippet = ref.watch(workSnippetProvider(work.slug)).valueOrNull;
    final summary = snippet?.summary ?? '';

    final inner = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AsbRoundedFrame(
          width: 78,
          height: 104,
          radius: 3,
          backgroundColor: palette.surface,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
          child: work.fullCoverUrl.isNotEmpty
              ? CachedNetworkImage(
                  cacheManager: AsbImageCacheManager.instance,
                  imageUrl: work.fullCoverUrl,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                )
              : ColoredBox(color: palette.surfaceAlt),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                PersianUtils.categoryLabel(work.category),
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AsbColors.ochre,
                ),
              ),
              const SizedBox(height: 5),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 160),
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: _hovered ? AsbColors.ochre : palette.textPrimary,
                  height: 1.35,
                ),
                child: Text(
                  work.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if ((work.authorsPlain.isNotEmpty
                          ? work.authorsPlain
                          : work.author)
                      .isNotEmpty ||
                  work.translator.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if ((work.authorsPlain.isNotEmpty
                            ? work.authorsPlain
                            : work.author)
                        .isNotEmpty)
                      (work.authorsPlain.isNotEmpty
                          ? work.authorsPlain
                          : work.author),
                    if (work.translator.isNotEmpty)
                      'ترجمه‌ی ${work.translator}',
                  ].join('، '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
              ],
              if (summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                AsbFadingText(
                  summary,
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 13.5,
                    color: palette.textSecondary,
                    height: 1.85,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              AsbAccessPill(
                work: work,
                isUnlocked: widget.isUnlocked,
                accessType: widget.accessType,
              ),
            ],
          ),
        ),
      ],
    );

    final content = widget.isNewest
        ? Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                color: AsbColors.ochre
                    .withValues(alpha: _hovered ? 0.10 : 0.06),
                borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
                border: Border.all(color: AsbColors.ochre, width: 1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: inner,
            ),
          )
        : AnimatedOpacity(
            duration: const Duration(milliseconds: 160),
            opacity: _hovered ? 0.84 : 1.0,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: inner,
            ),
          );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: content,
      ),
    );
  }
}

class _RankTabButton extends StatelessWidget {
  const _RankTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AsbColors.ochre : palette.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? AsbColors.ochre : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _RankedListCard extends StatelessWidget {
  const _RankedListCard({
    this.title,
    required this.isLoading,
    required this.items,
    required this.onTap,
  });

  final String? title;
  final bool isLoading;
  final List<TopRankedWork> items;
  final ValueChanged<TopRankedWork> onTap;

  Widget _buildTitleHeader(AsbPalette palette) {
    final t = title;
    if (t == null || t.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(bottom: 12),
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Text(
        t,
        style: TextStyle(
          fontFamily: AsbFonts.display,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          color: palette.textPrimary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    if (isLoading && items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTitleHeader(palette),
            Text(
              'در حال بارگذاری…',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textMuted),
            ),
          ],
        ),
      );
    }

    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTitleHeader(palette),
            Text(
              'هنوز آماری ثبت نشده‌است.',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textMuted),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTitleHeader(palette),
          for (var i = 0; i < items.length; i++) ...[
            _HoverRankedRow(
              rank: i + 1,
              item: items[i],
              isFirst: i == 0,
              isLast: i == items.length - 1,
              onTap: () => onTap(items[i]),
            ),
            if (i < items.length - 1) Divider(height: 1, color: palette.border),
          ],
        ],
      ),
    );
  }
}

class _HoverRankedRow extends StatefulWidget {
  const _HoverRankedRow({
    required this.rank,
    required this.item,
    required this.isFirst,
    required this.isLast,
    required this.onTap,
  });

  final int rank;
  final TopRankedWork item;
  final bool isFirst;
  final bool isLast;
  final VoidCallback onTap;

  @override
  State<_HoverRankedRow> createState() => _HoverRankedRowState();
}

class _HoverRankedRowState extends State<_HoverRankedRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final item = widget.item;
    final displayAuthor =
        item.authorsPlain.isNotEmpty ? item.authorsPlain : item.author;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.only(
            top: widget.isFirst ? 4 : 12,
            bottom: widget.isLast ? 0 : 12,
          ),
          color: _hovered
              ? AsbColors.ochre.withValues(alpha: 0.04)
              : Colors.transparent,
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  PersianUtils.toPersianDigits(
                    widget.rank.toString().padLeft(2, '0'),
                  ),
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  width: 38,
                  height: 50.6,
                  child: item.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: item.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : ColoredBox(color: palette.body),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 160),
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14.4,
                        fontWeight: FontWeight.w700,
                        color:
                            _hovered ? AsbColors.ochre : palette.textPrimary,
                        height: 1.45,
                      ),
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (displayAuthor.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        displayAuthor,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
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

class _MagazineDarkFeatureBox extends ConsumerStatefulWidget {
  const _MagazineDarkFeatureBox({
    required this.items,
    required this.onOpenWork,
  });

  final List<WorkSummary> items;
  final ValueChanged<WorkSummary> onOpenWork;

  @override
  ConsumerState<_MagazineDarkFeatureBox> createState() =>
      _MagazineDarkFeatureBoxState();
}

class _MagazineDarkFeatureBoxState
    extends ConsumerState<_MagazineDarkFeatureBox> {
  int _activeIndex = 0;
  bool _isPointerInside = false;
  Timer? _autoTimer;
  int _trackedCount = 0;

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  void _syncTimer(int count) {
    if (_trackedCount == count) return;
    _trackedCount = count;
    _autoTimer?.cancel();
    if (_activeIndex >= count && count > 0) {
      _activeIndex = 0;
    }
    if (count > 1) {
      _autoTimer = Timer.periodic(
        const Duration(milliseconds: 4500),
        (_) {
          if (!mounted ||
              _isPointerInside ||
              _trackedCount <= 1 ||
              MediaQuery.disableAnimationsOf(context)) {
            return;
          }
          setState(() {
            _activeIndex = (_activeIndex + 1) % _trackedCount;
          });
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.items.take(3).toList(growable: false);
    if (shown.isEmpty) return const SizedBox.shrink();
    _syncTimer(shown.length);
    final activeIdx = _activeIndex.clamp(0, shown.length - 1);
    final activeWork = shown[activeIdx];
    final isWide = isWideShellWidth(MediaQuery.sizeOf(context).width);

    final snippets = [
      for (final item in shown)
        ref.watch(workSnippetProvider(item.slug)).valueOrNull,
    ];
    String imageFor(int idx) {
      final s = snippets[idx];
      if (s != null && s.fullImageUrl.isNotEmpty) return s.fullImageUrl;
      return shown[idx].fullCoverUrl;
    }

    final hasAnyImage = List.generate(shown.length, imageFor)
        .any((url) => url.isNotEmpty);

    final imageStage = hasAnyImage
        ? MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => widget.onOpenWork(activeWork),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: isWide ? 380 : double.infinity,
                ),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      color: Colors.white.withValues(alpha: 0.05),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          for (var i = 0; i < shown.length; i++)
                            AnimatedOpacity(
                              opacity: i == activeIdx ? 1.0 : 0.0,
                              duration: const Duration(milliseconds: 450),
                              curve: Curves.easeOutCubic,
                              child: imageFor(i).isNotEmpty
                                  ? CachedNetworkImage(
                                      cacheManager:
                                          AsbImageCacheManager.instance,
                                      imageUrl: imageFor(i),
                                      fit: BoxFit.cover,
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        : null;

    final listWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          Builder(
            builder: (context) {
              final item = shown[i];
              final snippet = snippets[i];
              final kicker = (snippet?.section.isNotEmpty == true)
                  ? snippet!.section
                  : (snippet != null && snippet.tags.isNotEmpty
                      ? snippet.tags.first
                      : 'یادداشت');
              final displayAuthor = item.authorsPlain.isNotEmpty
                  ? item.authorsPlain
                  : item.author;
              final isActive = i == activeIdx;
              return MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) {
                  if (_activeIndex != i) {
                    setState(() => _activeIndex = i);
                  }
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onOpenWork(item),
                  child: AnimatedOpacity(
                    opacity: isActive ? 1.0 : 0.48,
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: i == 0 ? 4 : 16,
                        bottom: i == shown.length - 1 ? 4 : 16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            kicker,
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AsbColors.ochre,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.title,
                            style: const TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.45,
                            ),
                          ),
                          if (displayAuthor.isNotEmpty ||
                              item.translator.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              displayAuthor.isNotEmpty
                                  ? displayAuthor
                                  : 'ترجمه‌ی ${item.translator}',
                              style: const TextStyle(
                                fontFamily: AsbFonts.primary,
                                fontSize: 13,
                                color: Color(0xFFB0B0B0),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (i < shown.length - 1)
            Divider(
              height: 1,
              color: Colors.white.withValues(alpha: 0.12),
            ),
        ],
      ],
    );

    return MouseRegion(
      onEnter: (_) => _isPointerInside = true,
      onExit: (_) => _isPointerInside = false,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: EdgeInsets.all(isWide ? 40 : 24),
        decoration: BoxDecoration(
          color: AsbColors.charcoalMain,
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
        ),
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (imageStage != null) ...[
                    Expanded(flex: 100, child: imageStage),
                    const SizedBox(width: 48),
                  ],
                  Expanded(flex: 105, child: listWidget),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (imageStage != null) ...[
                    imageStage,
                    const SizedBox(height: 20),
                  ],
                  listWidget,
                ],
              ),
      ),
    );
  }
}

class _AsbCreatorsStage extends StatefulWidget {
  const _AsbCreatorsStage({
    required this.creators,
    required this.onCreatorTap,
  });

  final List<CreatorModel> creators;
  final void Function(CreatorModel creator) onCreatorTap;

  @override
  State<_AsbCreatorsStage> createState() => _AsbCreatorsStageState();
}

class _AsbCreatorsStageState extends State<_AsbCreatorsStage>
    with SingleTickerProviderStateMixin {
  static const Duration _kInterval = Duration(milliseconds: 3500);
  static const Duration _kAnim = Duration(milliseconds: 600);
  static const Curve _kCurve = Cubic(0.22, 1, 0.36, 1);

  late final AnimationController _controller;
  late final Animation<double> _curved;
  double _startPos = 0.0;
  double _targetPos = 0.0;
  double _position = 0.0;
  Timer? _timer;

  double get _currentPos {
    if (!_controller.isAnimating) return _position;
    return _startPos + (_targetPos - _startPos) * _curved.value;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _kAnim)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _position = _targetPos;
        }
      });
    _curved = CurvedAnimation(parent: _controller, curve: _kCurve);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _AsbCreatorsStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.creators.length != widget.creators.length) {
      _controller.stop();
      _position = 0.0;
      _startPos = 0.0;
      _targetPos = 0.0;
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.creators.length <= 1) return;
    _timer = Timer.periodic(_kInterval, (_) {
      if (!mounted || widget.creators.length <= 1) return;
      _animateTo(_currentPos.roundToDouble() + 1.0, resetTimer: false);
    });
  }

  void _animateTo(double nextTarget, {bool resetTimer = true}) {
    if (widget.creators.length <= 1) return;
    final from = _currentPos;
    _startPos = from;
    _targetPos = nextTarget;
    _position = from;
    _controller
      ..value = 0.0
      ..forward();
    if (resetTimer) _startTimer();
  }

  void _step(int delta) {
    if (widget.creators.length <= 1) return;
    _animateTo(_currentPos.roundToDouble() + delta);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  double _chipOpacity(double absOff) {
    if (absOff <= 1.0) return 1.0 - (absOff * 0.60);
    if (absOff <= 1.85) {
      return (0.40 * (1.0 - ((absOff - 1.0) / 0.85))).clamp(0.0, 0.40);
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final creators = widget.creators;
    final n = creators.length;
    if (n == 0) return const SizedBox.shrink();

    final palette = context.asb;
    final screenW = MediaQuery.sizeOf(context).width;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.25);
    final isPhone = screenW < 600;
    final stageHeight =
        (isPhone ? 150.0 : 165.0) + ((textScale - 1.0) * 34.0);
    final avatarSize = isPhone ? 78.0 : 92.0;
    final laneStep = isPhone ? 108.0 : 150.0;
    final sideScale = isPhone ? 0.72 : 0.78;
    const chipWidth = 120.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: n > 1
          ? (_) {
              _timer?.cancel();
              _position = _currentPos;
              _controller.stop();
            }
          : null,
      onHorizontalDragUpdate: n > 1
          ? (details) {
              setState(() {
                _position += details.delta.dx / laneStep;
              });
            }
          : null,
      onHorizontalDragEnd: n > 1
          ? (details) {
              final v = details.primaryVelocity ?? 0;
              double snapped;
              if (v.abs() >= 160) {
                snapped = (v > 0
                        ? (_position + 0.35).ceil()
                        : (_position - 0.35).floor())
                    .toDouble();
              } else {
                snapped = _position.roundToDouble();
              }
              _animateTo(snapped);
            }
          : null,
      onHorizontalDragCancel:
          n > 1 ? () => _animateTo(_position.roundToDouble()) : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centerLeft = (constraints.maxWidth - chipWidth) / 2;
          final fadeWidth = (constraints.maxWidth * 0.12).clamp(24.0, 64.0);

          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final pos = _currentPos;
              final baseIdx = pos.floor();
              final frac = pos - baseIdx;
              final lanes = n == 1
                  ? const <int>[0]
                  : const <int>[-2, -1, 0, 1, 2];

              final entries = <({int lane, double offset, int creatorIdx})>[];
              for (final lane in lanes) {
                final offset = lane - frac;
                if (offset.abs() > 1.85 && n > 1) continue;
                final creatorIdx = (((baseIdx + lane) % n) + n) % n;
                entries.add((
                  lane: lane,
                  offset: offset,
                  creatorIdx: creatorIdx,
                ));
              }
              entries.sort((a, b) => b.offset.abs().compareTo(a.offset.abs()));

              return SizedBox(
                height: stageHeight,
                child: ClipRect(
                  child: Stack(
                    children: [
                      for (final entry in entries)
                        _buildChip(
                          absIdx: baseIdx + entry.lane,
                          creator: creators[entry.creatorIdx],
                          offset: entry.offset,
                          centerLeft: centerLeft,
                          chipWidth: chipWidth,
                          avatarSize: avatarSize,
                          laneStep: laneStep,
                          sideScale: sideScale,
                          palette: palette,
                        ),
                      if (n > 1) ...[
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: fadeWidth,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    palette.body,
                                    palette.body.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          width: fadeWidth,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.centerRight,
                                  end: Alignment.centerLeft,
                                  colors: [
                                    palette.body,
                                    palette.body.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildChip({
    required int absIdx,
    required CreatorModel creator,
    required double offset,
    required double centerLeft,
    required double chipWidth,
    required double avatarSize,
    required double laneStep,
    required double sideScale,
    required AsbPalette palette,
  }) {
    final absOff = offset.abs();
    final active = absOff < 0.35;
    final visible = absOff <= 1.85;
    final dx = -offset * laneStep;
    final scaleT = absOff.clamp(0.0, 1.0);
    final targetScale = 1.0 + (sideScale - 1.0) * scaleT;
    final targetOpacity = _chipOpacity(absOff);
    final stepDelta = offset.round();

    return Positioned(
      key: ValueKey<int>(absIdx),
      top: 12,
      left: centerLeft,
      width: chipWidth,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.scale(
          scale: targetScale,
          alignment: Alignment.center,
          child: Opacity(
            opacity: targetOpacity,
            child: IgnorePointer(
              ignoring: !visible,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (active) {
                      widget.onCreatorTap(creator);
                    } else if (stepDelta != 0) {
                      _step(stepDelta);
                    }
                  },
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: avatarSize,
                      height: avatarSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: palette.surface,
                      ),
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? AsbColors.ochre : palette.border,
                          width: 2,
                        ),
                      ),
                      child: ClipOval(
                        child: creator.fullImageUrl.isNotEmpty
                            ? CachedNetworkImage(
                                cacheManager: AsbImageCacheManager.instance,
                                imageUrl: creator.fullImageUrl,
                                memCacheWidth: 220,
                                fit: BoxFit.cover,
                              )
                            : Center(
                                child: AsbSvgIcon(
                                  AsbIcons.profileOutline,
                                  size: avatarSize * 0.44,
                                  color: palette.textMuted,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Text(
                      creator.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.1,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GoldStatCounter extends StatelessWidget {
  const GoldStatCounter({
    super.key,
    required this.value,
    required this.label,
    this.isWide = false,
  });

  final String value;
  final String label;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: isWide ? 35.0 : 27.0,
            fontWeight: FontWeight.w600,
            color: AsbColors.ochre,
            height: 1.0,
          ),
        ),
        SizedBox(height: isWide ? 8 : 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: isWide ? 13.2 : 12.5,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}
