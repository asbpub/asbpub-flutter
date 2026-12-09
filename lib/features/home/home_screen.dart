import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/database/app_database.dart';
import '../../core/models/creator_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/work_card.dart';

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
  final _scrollController = ScrollController();
  final _heroController = PageController();
  late final PageController _creatorsController;
  Timer? _heroTimer;
  Timer? _creatorsTimer;
  int _heroPage = 0;
  int _heroCount = 0;
  int _creatorPage = 1;
  int _creatorCount = 0;
  int _magActiveIndex = 0;
  bool _showBackToTop = false;
  _TopRankTab _topTab = _TopRankTab.views;

  @override
  void initState() {
    super.initState();
    _creatorsController = PageController(
      initialPage: 1,
      viewportFraction: 0.36,
    );
    _scrollController.addListener(_onScroll);
    _startHeroTimer();
    _startCreatorsTimer();
  }

  void _onScroll() {
    final next = _scrollController.hasClients && _scrollController.offset > 420;
    if (next != _showBackToTop && mounted) {
      setState(() => _showBackToTop = next);
    }
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    _heroTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_heroController.hasClients || _heroCount <= 1) return;
      final nextPage = (_heroPage + 1) % _heroCount;
      _heroController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  void _startCreatorsTimer() {
    _creatorsTimer?.cancel();
    _creatorsTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_creatorsController.hasClients || _creatorCount <= 1) {
        return;
      }
      final nextPage = (_creatorPage + 1) % _creatorCount;
      _creatorsController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _creatorsTimer?.cancel();
    _heroController.dispose();
    _creatorsController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final screenW = MediaQuery.sizeOf(context).width;
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final continueRows =
        ref.watch(continueReadingProvider).valueOrNull ?? const [];
    final topStatsAsync = ref.watch(homeTopStatsProvider);
    final topStats = topStatsAsync.valueOrNull;
    final topicTags =
        ref.watch(searchIndexTagsProvider).valueOrNull ?? const <String>[];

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
        .where((b) => b.category != 'magazine' && b.category != 'creators')
        .toList(growable: false);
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
        .take(12)
        .toList(growable: false);
    _creatorCount = featuredCreators.length;
    final bookBySlug = {for (final b in catalog.books) b.slug: b};
    final shelfCardW = (screenW * 0.36).clamp(132.0, 176.0);

    // Pre-warm snippets for Hero / Latest / Magazine immediately so summaries appear cleanly
    for (final w in heroWorks) {
      ref.watch(workSnippetProvider(w.slug));
    }
    for (final w in magazineWorks) {
      ref.watch(workSnippetProvider(w.slug));
    }

    return Stack(
      children: [
        RefreshIndicator(
          color: AsbColors.ochre,
          onRefresh: () async {
            await ref.read(catalogProvider.notifier).refresh();
            ref.invalidate(homeTopStatsProvider);
            ref.invalidate(continueReadingProvider);
          },
          child: ListView(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            children: [
              // 1. Full-Bleed Obsidian Hero Carousel (`#151515`, `26-home-hero.css:868-890`)
              if (heroWorks.isNotEmpty)
                Container(
                  color: AsbColors.charcoalDark,
                  padding: const EdgeInsets.only(top: 24, bottom: 20),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 448,
                        child: PageView.builder(
                          controller: _heroController,
                          itemCount: heroWorks.length,
                          onPageChanged: (i) {
                            setState(() => _heroPage = i);
                            _startHeroTimer();
                          },
                          itemBuilder: (context, index) => _HeroObsidianSlide(
                            work: heroWorks[index],
                            onReadTap: () => context.push(
                              '/work/${heroWorks[index].slug}',
                              extra: heroWorks[index],
                            ),
                          ),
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
                                  final active = index == _heroPage;
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 260),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3.5,
                                    ),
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
                                      borderRadius: BorderRadius.circular(999),
                                      boxShadow: active
                                          ? const [
                                              BoxShadow(
                                                color: Color(0x80E2B02A),
                                                blurRadius: 6,
                                              ),
                                            ]
                                          : null,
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
                  height: 100,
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
                          onTap: () => context.push('/category/short-story'),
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
                              onPressed: () => context.go('/search'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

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
                          height: shelfCardW / 0.75 + 114,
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
                SizedBox(
                  height: 146,
                  child: PageView.builder(
                    controller: _creatorsController,
                    itemCount: featuredCreators.length,
                    onPageChanged: (i) {
                      setState(() => _creatorPage = i);
                      _startCreatorsTimer();
                    },
                    itemBuilder: (context, index) {
                      final active = index == _creatorPage;
                      return _CreatorStageTile(
                        creator: featuredCreators[index],
                        active: active,
                        onTap: () => context.push(
                          '/creators/${featuredCreators[index].slug}',
                        ),
                      );
                    },
                  ),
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
                child: Row(
                  children: [
                    Expanded(
                      child: _GoldStatCounter(
                        value: PersianUtils.toPersianDigits(
                          catalog.books.isEmpty ? 38 : stories.length,
                        ),
                        label: 'اثر منتشرشده',
                      ),
                    ),
                    Expanded(
                      child: _GoldStatCounter(
                        value: PersianUtils.toPersianDigits(
                          catalog.creators.isEmpty
                              ? 33
                              : catalog.creators.length,
                        ),
                        label: 'پدیدآورنده',
                      ),
                    ),
                    Expanded(
                      child: _GoldStatCounter(
                        value: PersianUtils.toPersianDigits(
                          allMagazineCount == 0 ? 8 : allMagazineCount,
                        ),
                        label: 'مطلب مجله',
                      ),
                    ),
                    Expanded(
                      child: _GoldStatCounter(
                        value: PersianUtils.toPersianDigits(69),
                        label: 'حامی مالی',
                      ),
                    ),
                  ],
                ),
              ),

              // 10. Dark Horizon Support Band (`13-footer.css:16-180`, `step_16_shot_2.png`)
              const SizedBox(height: 44),
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF080808),
                      Color(0xFF0C0C0C),
                      Color(0xFF121212),
                      Color(0xFF1A1A1A),
                    ],
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(20, 44, 20, 48),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF181818), Color(0xFF101010)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AsbColors.ochre.withValues(alpha: 0.30),
                    ),
                  ),
                  child: Column(
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'با همراه‌یتان اسب چابک‌تر می‌تازد',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: 240,
                            height: 1,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0x47D49A00),
                                  Color(0xFFFADE8C),
                                  Color(0x47D49A00),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'حمایت شما امکان انتشار آثار مستقل و ارزشمند بیشتری را فراهم می‌کند.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 14,
                          color: Color(0xFFB4B4B4),
                          height: 1.85,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () => context.push('/support'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const AsbSvgIcon(
                            AsbIcons.heart,
                            size: 18,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'حمایت مالی',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_showBackToTop)
          Positioned(
            right: 16,
            bottom: 18,
            child: Material(
              color: AsbColors.ochre,
              shape: const CircleBorder(),
              elevation: 3,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                ),
                child: const SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: AsbSvgIcon(
                      AsbIcons.chevronUp,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _HeroObsidianSlide extends ConsumerWidget {
  const _HeroObsidianSlide({
    required this.work,
    required this.onReadTap,
  });

  final WorkSummary work;
  final VoidCallback onReadTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snippet = ref.watch(workSnippetProvider(work.slug)).valueOrNull;
    final summaryText = (snippet?.hook.isNotEmpty == true)
        ? snippet!.hook
        : (snippet?.summary ?? '');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onReadTap,
            child: Container(
              width: 118,
              height: 157.3,
              decoration: BoxDecoration(
                color: const Color(0xFF202020),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: work.fullCoverUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: work.fullCoverUrl,
                      fit: BoxFit.cover,
                    )
                  : const ColoredBox(color: Color(0xFF262626)),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            PersianUtils.categoryLabel(work.category),
            style: const TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            work.title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontWeight: FontWeight.w700,
              fontSize: 27,
              color: Colors.white,
              height: 1.3,
            ),
          ),
          if (work.author.isNotEmpty || work.translator.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14.5,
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
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            child: summaryText.isNotEmpty
                ? Text(
                    summaryText,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      color: Color(0xFFC9C1AE),
                      height: 1.78,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onReadTap,
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 10),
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
        Container(
          width: 78,
          height: 104,
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(3),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: work.fullCoverUrl.isNotEmpty
              ? CachedNetworkImage(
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
                Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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

class _CreatorStageTile extends StatelessWidget {
  const _CreatorStageTile({
    required this.creator,
    required this.active,
    required this.onTap,
  });

  final CreatorModel creator;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 280),
        opacity: active ? 1.0 : 0.42,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 280),
          scale: active ? 1.0 : 0.74,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.surface,
                  border: Border.all(
                    color: active ? AsbColors.ochre : palette.border,
                    width: 2,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: creator.fullImageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: creator.fullImageUrl,
                        fit: BoxFit.cover,
                      )
                    : Icon(Icons.person_rounded, color: palette.textMuted),
              ),
              const SizedBox(height: 10),
              Text(
                creator.name,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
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

class _GoldStatCounter extends StatelessWidget {
  const _GoldStatCounter({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Column(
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
