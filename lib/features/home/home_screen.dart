import 'dart:async';
import 'dart:ui' show ImageFilter;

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
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_site_footer.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../../shared/widgets/asb_tag_works_sheet.dart';
import '../../shared/widgets/work_card.dart';
import '../reader/reader_sync_service.dart';
import '../shell/main_shell.dart';
import '../work/preorder_screen.dart';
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
  Timer? _heroTimer;
  int _heroPage = _kHeroVirtualBase;
  int _heroCount = 0;
  int _magActiveIndex = 0;
  _TopRankTab _topTab = _TopRankTab.views;
  String? _dismissedPromoKey;
  String? _promptedFreeWeekKey;
  Set<String> _dismissedPersonalIds = <String>{};

  @override
  void initState() {
    super.initState();
    _heroController = PageController(initialPage: _kHeroVirtualBase);
    _startHeroTimer();
    _loadDismissedPersonalOffers();
  }

  Future<void> _loadDismissedPersonalOffers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(asbPersonalOfferDismissPrefsKey);
      if (saved != null && saved.isNotEmpty && mounted) {
        setState(() => _dismissedPersonalIds = saved.toSet());
      }
    } catch (_) {}
  }

  Future<void> _dismissPersonalOffer(String offerId) async {
    if (offerId.isEmpty) return;
    setState(() => _dismissedPersonalIds = {..._dismissedPersonalIds, offerId});
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        asbPersonalOfferDismissPrefsKey,
        _dismissedPersonalIds.toList(growable: false),
      );
    } catch (_) {}
  }

  int _heroLogicalIndex(int virtualPage) {
    if (_heroCount <= 0) return 0;
    return ((virtualPage - _kHeroVirtualBase) % _heroCount + _heroCount) %
        _heroCount;
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    _heroTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || !_heroController.hasClients || _heroCount <= 1) return;
      _heroController.nextPage(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  void _jumpHeroToDot(int targetDot) {
    if (!_heroController.hasClients || _heroCount <= 1) return;
    final currentDot = _heroLogicalIndex(_heroPage);
    final diff = targetDot - currentDot;
    if (diff == 0) return;
    _heroController.animateToPage(
      _heroPage + diff,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
    );
    _startHeroTimer();
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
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
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final continueRows =
        ref.watch(continueReadingProvider).valueOrNull ?? const [];
    final topStatsAsync = ref.watch(homeTopStatsProvider);
    final topStats = topStatsAsync.valueOrNull;
    final communityStats =
        ref.watch(homeCommunityStatsProvider).valueOrNull ??
            const HomeCommunityStats();
    final topicTags =
        ref.watch(searchIndexTagsProvider).valueOrNull ?? const <String>[];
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
    final bookBySlug = {for (final b in catalog.books) b.slug: b};
    final activePromo = (spotlight.promoBanner != null &&
            !spotlight.promoBanner!.isExpiredAt(now) &&
            _dismissedPromoKey != spotlight.promoBanner!.dismissKey)
        ? spotlight.promoBanner
        : null;
    PersonalOffer? activePersonalOffer;
    for (final o in personalOffers) {
      if (!o.isExpiredAt(now) && !_dismissedPersonalIds.contains(o.id)) {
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
    // Matches `26-home-hero.css:897`: 3 latest works on phones
    final latestWorks = stories.take(3).toList(growable: false);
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
    final shelfCardW = (screenW * 0.36).clamp(132.0, 176.0);

    // Pre-warm snippets for Magazine box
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

    return AsbPullToRefresh(
      onRefresh: () async {
        await ref.read(catalogProvider.notifier).refresh();
        ref.invalidate(preorderProvider);
        ref.invalidate(homeSpotlightProvider);
        ref.invalidate(myPersonalOffersProvider);
        ref.invalidate(homeTopStatsProvider);
        ref.invalidate(continueReadingProvider);
      },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            controller: _scrollController,
            padding: EdgeInsets.zero,
            children: [
              // 0. Automatic Preorder Announcement Bar OR Personal Offer OR Public Promo Ribbon
              if (activeLanding != null)
                _PreorderAnnounceBanner(
                  item: activeLanding,
                  onTap: () => context.push(
                    '/preorder/${activeLanding.slug}',
                    extra: activeLanding,
                  ),
                )
              else if (activePersonalOffer != null)
                AsbPersonalOfferRibbon(
                  offer: activePersonalOffer,
                  onDismiss: () => _dismissPersonalOffer(activePersonalOffer!.id),
                )
              else if (activePromo != null)
                AsbPromoDiscountRibbon(
                  offer: activePromo,
                  onDismiss: () => setState(() {
                    _dismissedPromoKey = activePromo.dismissKey;
                  }),
                ),

              // 1. Full-Bleed Obsidian Hero Carousel (Design 2: Soft Cover Aura, enlarged cover, no summary)
              if (heroWorks.isNotEmpty)
                Container(
                  color: AsbColors.charcoalDark,
                  padding: const EdgeInsets.only(top: 18, bottom: 18),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 446,
                        child: PageView.builder(
                          controller: _heroController,
                          itemCount: heroWorks.length <= 1 ? 1 : null,
                          onPageChanged: (i) {
                            setState(() => _heroPage = i);
                            _startHeroTimer();
                          },
                          itemBuilder: (context, index) {
                            final work = heroWorks[_heroLogicalIndex(index)];
                            return _HeroObsidianSlide(
                              work: work,
                              onReadTap: () => context.push(
                                '/work/${work.slug}',
                                extra: work,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 1,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.0),
                                      Colors.white.withValues(alpha: 0.15),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children:
                                    List.generate(heroWorks.length, (index) {
                                  final active =
                                      index == _heroLogicalIndex(_heroPage);
                                  return GestureDetector(
                                    onTap: () => _jumpHeroToDot(index),
                                    behavior: HitTestBehavior.opaque,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                        horizontal: 3.5,
                                      ),
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 260),
                                        width: active ? 28 : 12,
                                        height: 3,
                                        decoration: BoxDecoration(
                                          gradient: active
                                              ? const LinearGradient(
                                                  colors: [
                                                    Color(0x26D49A00),
                                                    Color(0xF2F4CC5C),
                                                    Color(0x26D49A00),
                                                  ],
                                                )
                                              : null,
                                          color: active
                                              ? null
                                              : Colors.white
                                                  .withValues(alpha: 0.22),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          boxShadow: active
                                              ? const [
                                                  BoxShadow(
                                                    color: Color(0x80E2B02A),
                                                    blurRadius: 6,
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 1,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.white.withValues(alpha: 0.15),
                                      Colors.white.withValues(alpha: 0.0),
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

              // 1b. Automatic Preorder Band («در دست انتشار», `32-home-sections.css`)
              if (activeUpcoming.isNotEmpty)
                _PreorderBandSection(
                  items: activeUpcoming,
                  onItemTap: (item) => item.landing
                      ? context.push('/preorder/${item.slug}', extra: item)
                      : context.push(
                          '/work/${item.slug}',
                          extra: item.toWorkSummary(),
                        ),
                ),

              // 2. Continue Reading strip (`24-continue-reading.css`)
              if (continueRows.isNotEmpty) ...[
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      const AsbSvgIcon(
                        AsbIcons.continueReader,
                        size: 26,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'در حال مطالعه',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => context.go('/library'),
                        child: Text(
                          'مشاهده‌ی فهرست کامل',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: continueRows.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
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
                ),
              ],

              if (activeFreeWeek != null &&
                  !ownedSlugs.contains(activeFreeWeek.slug))
                AsbFreeWeekHomeStrip(
                  offer: activeFreeWeek,
                  onOpenWork: () => context.push(
                    '/work/${activeFreeWeek.slug}',
                    extra: bookBySlug[activeFreeWeek.slug] ??
                        activeFreeWeek.toWorkSummary(),
                  ),
                ),

              // 3. «تازه‌های نشر اسب» (6x20 ochre bar + 3 works + bordered top item)
              if (latestWorks.isNotEmpty) ...[
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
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
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'تازه‌های نشر اسب',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => context.push('/latest'),
                          child: const Text(
                            'مشاهده‌ی همه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                for (var i = 0; i < latestWorks.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _LatestStoryRow(
                      work: latestWorks[i],
                      isNewest: i == 0,
                      isUnlocked: ownedSlugs.contains(latestWorks[i].slug),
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

              // 4. «پُربازدیدها / محبوب‌ها» Ranked Block (`29-footer-refinements.css:13-38`, `step_8_shot_2.png`)
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _RankTabButton(
                            label: 'پُربازدیدها',
                            selected: _topTab == _TopRankTab.views,
                            onTap: () =>
                                setState(() => _topTab = _TopRankTab.views),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _RankTabButton(
                            label: 'محبوب‌ها',
                            selected: _topTab == _TopRankTab.likes,
                            onTap: () =>
                                setState(() => _topTab = _TopRankTab.likes),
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
                ),
              ),

              // 5. «موضوع‌ها» Horizontal Swipeable Topics Card (`26-home-hero.css:932-948`)
              if (topicTags.isNotEmpty) ...[
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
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
                            border: Border(
                              bottom: BorderSide(color: palette.border),
                            ),
                          ),
                          child: Text(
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
                        SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: topicTags.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, index) => ActionChip(
                              backgroundColor: palette.body,
                              side: BorderSide(color: palette.border),
                              shape: const StadiumBorder(),
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                topicTags[index],
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12.5,
                                  color: palette.textSecondary,
                                ),
                              ),
                              onPressed: () => showAsbTagWorksSheet(
                                context,
                                ref,
                                tag: topicTags[index],
                                allBooks: catalog.books,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // 5b. «به پیشنهاد سردبیر اسب» Soft-Tilt Coverflow directly below «موضوع‌ها»
              if (spotlight.editorPicksEnabled)
                AsbEditorPicksSection(
                  items: spotlight.editorPicks,
                  ownedSlugs: ownedSlugs,
                  freeWeekSlug: activeFreeWeek?.slug,
                  onOpenWork: (item) => context.push(
                    '/work/${item.slug}',
                    extra: bookBySlug[item.slug] ?? item.toWorkSummary(),
                  ),
                ),

              // 6. «مجله‌ی اسب» Dark Editorial Card (`home_template.html:395-443`, `step_31.png`)
              if (magazineWorks.isNotEmpty) ...[
                const SizedBox(height: 44),
                const AsbSectionHeader(
                  svgIcon: AsbIcons.magazine,
                  title: 'مجله‌ی اسب',
                  subtitle: 'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
                ),
                const SizedBox(height: 22),
                _MagazineDarkFeatureBox(
                  items: magazineWorks,
                  activeIndex: _magActiveIndex.clamp(0, magazineWorks.length - 1),
                  onSelectOrOpen: (i) {
                    if (i != _magActiveIndex) {
                      setState(() => _magActiveIndex = i);
                    } else {
                      context.push(
                        '/work/${magazineWorks[i].slug}',
                        extra: magazineWorks[i],
                      );
                    }
                  },
                  onOpenWork: (w) => context.push('/work/${w.slug}', extra: w),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    onTap: () => context.push('/category/magazine'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                      child: Text(
                        'همه‌ی نوشته‌های مجله',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              // 7. Genre Shelves (exact subtitles & SVGs, pure 3:4 covers peeking 3rd card)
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
                    return Column(
                      children: [
                        const SizedBox(height: 34),
                        AsbSectionHeader(
                          svgIcon: shelf.svgIcon,
                          title: shelf.title,
                          subtitle: shelf.subtitle,
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          height: shelfCardW / AsbSpacing.bookCoverAspectRatio +
                              114,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 16),
                            itemBuilder: (context, index) => WorkCard(
                              work: items[index],
                              width: shelfCardW,
                              pinPillToBottom: true,
                              isUnlocked:
                                  ownedSlugs.contains(items[index].slug),
                              onTap: () => context.push(
                                '/work/${items[index].slug}',
                                extra: items[index],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: GestureDetector(
                            onTap: () =>
                                context.push('/category/${shelf.prefix}'),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 12,
                              ),
                              child: Text(
                                'مشاهده‌ی همه',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AsbColors.ochre,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],

              // 8. «پدیدآورندگان» Creators Stage Carousel (`32-home-sections.css:203-326`, `step_8_shot_5.png`)
              if (featuredCreators.isNotEmpty) ...[
                const SizedBox(height: 36),
                const AsbSectionHeader(
                  svgIcon: AsbIcons.creators,
                  title: 'پدیدآورندگان',
                  showRule: false,
                ),
                const SizedBox(height: 22),
                _AsbCreatorsStage(
                  creators: featuredCreators,
                  onCreatorTap: (creator) =>
                      context.push('/creators/${creator.slug}'),
                ),
                Center(
                  child: GestureDetector(
                    onTap: () => context.push('/creators'),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                      child: Text(
                        'مشاهده‌ی همه',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              // 9. Publisher Stats Band (`32-home-sections.css:331-414`, `step_16_shot_2.png`)
              const SizedBox(height: 36),
              const Center(child: AsbThreeDotRule(width: 240)),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: از انتخاب میان ده‌ها اثر تا متنی که سطربه‌سطر سنجیده و بارها ویرایش شده و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: palette.textSecondary,
                    height: 1.9,
                  ),
                ),
              ),
              const SizedBox(height: 26),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 26,
                  runSpacing: 18,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 92),
                      child: GoldStatCounter(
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
                          value: PersianUtils.toPersianDigits(
                            communityStats.installs.total,
                          ),
                          label: 'نصب برنامه‌ی اسب',
                        ),
                      ),
                  ],
                ),
              ),

              // 10. Full Global Site Footer (`AsbSiteFooter`)
              const AsbSiteFooter(topSpacing: 44),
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

class _HeroObsidianSlide extends StatelessWidget {
  const _HeroObsidianSlide({
    required this.work,
    required this.onReadTap,
  });

  final WorkSummary work;
  final VoidCallback onReadTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (work.fullCoverUrl.isNotEmpty)
          Positioned.fill(
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 46, sigmaY: 46),
                child: Opacity(
                  opacity: 0.24,
                  child: CachedNetworkImage(
                    cacheManager: AsbImageCacheManager.instance,
                    imageUrl: work.fullCoverUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.25),
                radius: 1.05,
                colors: [
                  AsbColors.charcoalDark.withValues(alpha: 0.35),
                  AsbColors.charcoalDark.withValues(alpha: 0.84),
                  AsbColors.charcoalDark.withValues(alpha: 0.96),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: onReadTap,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x88000000),
                        blurRadius: 28,
                        offset: Offset(0, 14),
                      ),
                    ],
                  ),
                  child: AsbRoundedFrame(
                    width: 168,
                    height: 224,
                    radius: 8,
                    backgroundColor: const Color(0xFF202020),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                    child: work.fullCoverUrl.isNotEmpty
                        ? CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: work.fullCoverUrl,
                            fit: BoxFit.cover,
                          )
                        : const ColoredBox(color: Color(0xFF262626)),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                PersianUtils.categoryLabel(work.category),
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: AsbColors.ochre,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                work.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AsbFonts.display,
                  fontWeight: FontWeight.w700,
                  fontSize: 25,
                  color: Colors.white,
                  height: 1.28,
                ),
              ),
              if (work.author.isNotEmpty || work.translator.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                    children: [
                      if (work.author.isNotEmpty)
                        TextSpan(
                          text: work.author,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      if (work.author.isNotEmpty && work.translator.isNotEmpty)
                        const TextSpan(text: '، '),
                      if (work.translator.isNotEmpty)
                        TextSpan(
                          text: 'ترجمه‌ی ${work.translator}',
                          style: const TextStyle(fontWeight: FontWeight.w400),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: onReadTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'مطالعه',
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
    );
  }
}

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({
    required this.width,
    required this.row,
    required this.work,
    required this.onTap,
  });

  final double width;
  final LocalProgressData row;
  final WorkSummary? work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final pct = row.scrollPercent.clamp(0.0, 100.0);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
      child: Container(
        width: width,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 48,
                height: 64,
                child: work != null && work!.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: AsbImageCacheManager.instance,
                        imageUrl: work!.fullCoverUrl,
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
                    work?.title ?? row.contentSlug,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (work != null && work!.author.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      work!.author,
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
    );
  }
}

class _LatestStoryRow extends ConsumerWidget {
  const _LatestStoryRow({
    required this.work,
    required this.isNewest,
    required this.isUnlocked,
    required this.onTap,
  });

  final WorkSummary work;
  final bool isNewest;
  final bool isUnlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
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
              Text(
                work.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                  height: 1.35,
                ),
              ),
              if (work.author.isNotEmpty || work.translator.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    if (work.author.isNotEmpty) work.author,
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
                isUnlocked: isUnlocked,
              ),
            ],
          ),
        ),
      ],
    );

    if (isNewest) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Material(
          color: AsbColors.ochre.withValues(alpha: 0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
            side: const BorderSide(color: AsbColors.ochre, width: 1),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              child: inner,
            ),
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: inner,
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
    required this.isLoading,
    required this.items,
    required this.onTap,
  });

  final bool isLoading;
  final List<TopRankedWork> items;
  final ValueChanged<TopRankedWork> onTap;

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
        child: Text(
          'در حال بارگذاری…',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted),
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
        child: Text(
          'هنوز آماری ثبت نشده‌است.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            InkWell(
              onTap: () => onTap(items[i]),
              child: Padding(
                padding: EdgeInsets.only(
                  top: i == 0 ? 4 : 12,
                  bottom: i == items.length - 1 ? 0 : 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        PersianUtils.toPersianDigits(
                          (i + 1).toString().padLeft(2, '0'),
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
                        child: items[i].fullCoverUrl.isNotEmpty
                            ? CachedNetworkImage(
                                cacheManager: AsbImageCacheManager.instance,
                                imageUrl: items[i].fullCoverUrl,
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
                          Text(
                            items[i].title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 14.4,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                              height: 1.45,
                            ),
                          ),
                          if (items[i].author.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              items[i].author,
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
            if (i < items.length - 1) Divider(height: 1, color: palette.border),
          ],
        ],
      ),
    );
  }
}

class _MagazineDarkFeatureBox extends ConsumerWidget {
  const _MagazineDarkFeatureBox({
    required this.items,
    required this.activeIndex,
    required this.onSelectOrOpen,
    required this.onOpenWork,
  });

  final List<WorkSummary> items;
  final int activeIndex;
  final ValueChanged<int> onSelectOrOpen;
  final ValueChanged<WorkSummary> onOpenWork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeWork = items[activeIndex];
    final activeSnippet =
        ref.watch(workSnippetProvider(activeWork.slug)).valueOrNull;
    final featureImg = (activeSnippet?.fullImageUrl.isNotEmpty == true)
        ? activeSnippet!.fullImageUrl
        : activeWork.fullCoverUrl;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AsbColors.charcoalMain,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (featureImg.isNotEmpty) ...[
            GestureDetector(
              onTap: () => onOpenWork(activeWork),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                  child: Container(
                    color: Colors.white.withValues(alpha: 0.05),
                    child: CachedNetworkImage(
                      cacheManager: AsbImageCacheManager.instance,
                      imageUrl: featureImg,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
          for (var i = 0; i < items.length; i++) ...[
            Builder(
              builder: (context) {
                final item = items[i];
                final snippet =
                    ref.watch(workSnippetProvider(item.slug)).valueOrNull;
                final kicker = (snippet?.section.isNotEmpty == true)
                    ? snippet!.section
                    : (snippet != null && snippet.tags.isNotEmpty
                        ? snippet.tags.first
                        : 'یادداشت');
                final isActive = i == activeIndex;
                return Opacity(
                  opacity: isActive ? 1.0 : 0.55,
                  child: InkWell(
                    onTap: () => onSelectOrOpen(i),
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: i == 0 ? 4 : 16,
                        bottom: i == items.length - 1 ? 4 : 16,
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
                          if (item.author.isNotEmpty ||
                              item.translator.isNotEmpty) ...[
                            const SizedBox(height: 5),
                            Text(
                              item.author.isNotEmpty
                                  ? item.author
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
                );
              },
            ),
            if (i < items.length - 1)
              Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.12),
              ),
          ],
        ],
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

class _AsbCreatorsStageState extends State<_AsbCreatorsStage> {
  static const Duration _kInterval = Duration(milliseconds: 3500);
  static const Duration _kAnim = Duration(milliseconds: 650);
  static const Curve _kCurve = Cubic(0.4, 0, 0.2, 1);

  int _stepIdx = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant _AsbCreatorsStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.creators.length != widget.creators.length) {
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.creators.length <= 1) return;
    _timer = Timer.periodic(_kInterval, (_) {
      if (!mounted || widget.creators.length <= 1) return;
      setState(() => _stepIdx += 1);
    });
  }

  void _step(int delta) {
    final n = widget.creators.length;
    if (n <= 1) return;
    setState(() => _stepIdx += delta);
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final creators = widget.creators;
    final n = creators.length;
    if (n == 0) return const SizedBox.shrink();

    final palette = context.asb;
    final screenW = MediaQuery.sizeOf(context).width;
    final isPhone = screenW < 600;
    final stageHeight = isPhone ? 150.0 : 165.0;
    final avatarSize = isPhone ? 78.0 : 92.0;
    final laneStep = isPhone ? 108.0 : 150.0;
    final sideScale = isPhone ? 0.72 : 0.78;
    const chipWidth = 120.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v.abs() < 80) return;
        _step(v > 0 ? 1 : -1);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final centerLeft = (constraints.maxWidth - chipWidth) / 2;
          final lanes = n == 1
              ? const <int>[0]
              : const <int>[-2, 2, -1, 1, 0];

          return SizedBox(
            height: stageHeight,
            child: ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, 0.1, 0.9, 1.0],
              ).createShader(bounds),
              blendMode: BlendMode.dstIn,
              child: ClipRect(
                child: Stack(
                  children: [
                    for (final lane in lanes)
                      _buildChip(
                        absIdx: _stepIdx + lane,
                        creator: creators[(((_stepIdx + lane) % n) + n) % n],
                        lane: lane,
                        centerLeft: centerLeft,
                        chipWidth: chipWidth,
                        avatarSize: avatarSize,
                        laneStep: laneStep,
                        sideScale: sideScale,
                        palette: palette,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildChip({
    required int absIdx,
    required CreatorModel creator,
    required int lane,
    required double centerLeft,
    required double chipWidth,
    required double avatarSize,
    required double laneStep,
    required double sideScale,
    required AsbPalette palette,
  }) {
    final active = lane == 0;
    final visible = lane.abs() <= 1;
    final dx = -lane * laneStep;
    final targetScale = active ? 1.0 : sideScale;
    final targetOpacity = active ? 1.0 : (visible ? 0.40 : 0.0);

    return AnimatedPositioned(
      key: ValueKey<int>(absIdx),
      duration: _kAnim,
      curve: _kCurve,
      top: 12,
      left: centerLeft + dx,
      width: chipWidth,
      child: IgnorePointer(
        ignoring: !visible,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (active) {
              widget.onCreatorTap(creator);
            } else {
              _step(lane);
            }
          },
          child: AnimatedOpacity(
            duration: _kAnim,
            curve: Curves.ease,
            opacity: targetOpacity,
            child: AnimatedScale(
              duration: _kAnim,
              curve: _kCurve,
              scale: targetScale,
              alignment: Alignment.center,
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
    );
  }
}

class GoldStatCounter extends StatelessWidget {
  const GoldStatCounter({
    super.key,
    required this.value,
    required this.label,
  });

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 27,
            fontWeight: FontWeight.w600,
            color: AsbColors.ochre,
            height: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12.5,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _PreorderAnnounceBanner extends StatelessWidget {
  const _PreorderAnnounceBanner({
    required this.item,
    required this.onTap,
  });

  final PreorderItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFE2AE1C);
    const ink = Color(0xFF100F0D);
    const cream = Color(0xFFF5F1E6);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Material(
        color: AsbColors.charcoalDark,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: gold.withValues(alpha: 0.55),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: Stack(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: gold,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'پیش‌خرید کنید',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                          ),
                          const Positioned.fill(child: AsbPillSheenOverlay()),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: cream,
                        ),
                      ),
                    ),
                  ],
                ),
                if (item.releaseIso.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'تا انتشار نسخه‌ی کامل',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          color: gold.withValues(alpha: 0.9),
                        ),
                      ),
                      PreorderCountdownTiles(
                        releaseIso: item.releaseIso,
                        goldColor: gold,
                        compact: true,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreorderBandSection extends StatelessWidget {
  const _PreorderBandSection({
    required this.items,
    required this.onItemTap,
  });

  final List<PreorderItem> items;
  final ValueChanged<PreorderItem> onItemTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AsbColors.ochre),
              ),
              child: const Text(
                'به‌زودی',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AsbColors.ochre,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'در دست انتشار',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _PreorderBandCard(
              item: items[i],
              onTap: () => onItemTap(items[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreorderBandCard extends StatelessWidget {
  const _PreorderBandCard({
    required this.item,
    required this.onTap,
  });

  final PreorderItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isFeatured = item.landing;
    final cardBg = isFeatured ? AsbColors.charcoalDark : palette.surface;
    final titleColor = isFeatured ? const Color(0xFFF5F1E6) : palette.textPrimary;
    final subColor = isFeatured
        ? const Color(0xFFF5F1E6).withValues(alpha: 0.72)
        : palette.textSecondary;
    const gold = Color(0xFFE2AE1C);

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isFeatured
                  ? gold.withValues(alpha: 0.45)
                  : palette.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 84,
                  height: 112,
                  child: item.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: item.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          color: isFeatured
                              ? const Color(0xFF222222)
                              : palette.surfaceHover,
                          alignment: Alignment.center,
                          child: const Text(
                            'به‌زودی…',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              color: gold,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.categoryTitle.isNotEmpty)
                          Text(
                            item.categoryTitle,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: gold,
                            ),
                          ),
                        if (item.formattedRelease.isNotEmpty)
                          Text(
                            'انتشار: ${item.formattedRelease}',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              color: subColor,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    if (item.author.isNotEmpty || item.translator.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (item.author.isNotEmpty) item.author,
                          if (item.translator.isNotEmpty)
                            'ترجمه‌ی ${item.translator}',
                        ].join('، '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: subColor,
                        ),
                      ),
                    ],
                    if (item.teaser.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.teaser,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 12.5,
                          color: subColor,
                        ),
                      ),
                    ],
                    if (item.effectivePreorderPrice > 0) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (isFeatured)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: gold,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: const Text(
                                'پیش‌خرید کنید',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF100F0D),
                                ),
                              ),
                            ),
                          Text(
                            PersianUtils.formatToman(
                              item.effectivePreorderPrice,
                            ),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: titleColor,
                            ),
                          ),
                        ],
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
