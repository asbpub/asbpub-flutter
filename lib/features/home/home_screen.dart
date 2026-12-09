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
import '../../shared/widgets/work_card.dart';

const _homeShelvesSpec = [
  (
    title: 'داستان برق‌آسا',
    prefix: 'flash-fiction',
    subtitle: 'در چند دقیقه تا انتهای جهان',
    icon: Icons.bolt_rounded,
  ),
  (
    title: 'داستان کوتاه',
    prefix: 'short-story',
    subtitle: 'برگزیده‌ی داستان‌های کوتاه جهان',
    icon: Icons.menu_book_outlined,
  ),
  (
    title: 'داستان بلند',
    prefix: 'novelette',
    subtitle: 'روایت‌های میانی با نفس بلندتر',
    icon: Icons.bookmark_border_rounded,
  ),
  (
    title: 'رمان',
    prefix: 'novel',
    subtitle: 'آثار بلند داستانی نشر اسب',
    icon: Icons.auto_stories_outlined,
  ),
  (
    title: 'ناداستان',
    prefix: 'non-fiction',
    subtitle: 'جستار، یادداشت و روایت‌های واقعی',
    icon: Icons.history_edu_outlined,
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
  Timer? _heroTimer;
  int _heroPage = 0;
  int _heroCount = 0;
  bool _showBackToTop = false;
  _TopRankTab _topTab = _TopRankTab.views;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _startHeroTimer();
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

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final continueRows =
        ref.watch(continueReadingProvider).valueOrNull ?? const [];
    final topStats = ref.watch(homeTopStatsProvider).valueOrNull;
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
    final latestWorks = stories.take(6).toList(growable: false);
    final magazineWorks = catalog.books
        .where((b) => b.category == 'magazine')
        .take(5)
        .toList(growable: false);
    final allMagazineCount =
        catalog.books.where((b) => b.category == 'magazine').length;
    final featuredCreators = catalog.creators
        .where((c) => c.totalWorksCount > 0)
        .take(12)
        .toList(growable: false);
    final bookBySlug = {for (final b in catalog.books) b.slug: b};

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
              // 1. Full-Bleed Obsidian Hero Carousel (#151515)
              if (heroWorks.isNotEmpty)
                Container(
                  color: AsbColors.charcoalDark,
                  padding: const EdgeInsets.only(top: 28, bottom: 26),
                  child: Column(
                    children: [
                      SizedBox(
                        height: 416,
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
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.14),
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
                                    duration: const Duration(milliseconds: 240),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3.5,
                                    ),
                                    width: active ? 36 : 14,
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? AsbColors.ochre
                                          : Colors.white.withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(999),
                                      boxShadow: active
                                          ? [
                                              BoxShadow(
                                                color: AsbColors.ochre
                                                    .withValues(alpha: 0.6),
                                                blurRadius: 8,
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
                                color: Colors.white.withValues(alpha: 0.14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // 2. Continue Reading strip («در حال مطالعه»)
              if (continueRows.isNotEmpty) ...[
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_stories_outlined,
                        color: AsbColors.ochre,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'در حال مطالعه',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 22,
                            fontWeight: FontWeight.w400,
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
                            fontSize: 12.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: continueRows.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) => _ContinueReadingCard(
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

              // 3. «تازه‌های نشر اسب» — Vertical story rows matching step_8_shot_2.png
              if (latestWorks.isNotEmpty) ...[
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.bookmark_add_outlined,
                        color: AsbColors.ochre,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تازه‌های نشر اسب',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 23,
                            fontWeight: FontWeight.w400,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < latestWorks.length; i++) ...[
                  _LatestStoryRow(
                    work: latestWorks[i],
                    isUnlocked: ownedSlugs.contains(latestWorks[i].slug),
                    onTap: () => context.push(
                      '/work/${latestWorks[i].slug}',
                      extra: latestWorks[i],
                    ),
                  ),
                  if (i < latestWorks.length - 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Divider(height: 1, color: palette.border),
                    ),
                ],
              ],

              // 4. «پُربازدیدها / محبوب‌ها» 2-pill tab rank card
              if (topStats != null &&
                  (topStats.topViews.isNotEmpty ||
                      topStats.topLikes.isNotEmpty)) ...[
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _RankTabButton(
                            label: 'پُربازدیدها',
                            selected: _topTab == _TopRankTab.views,
                            onTap: () =>
                                setState(() => _topTab = _TopRankTab.views),
                          ),
                          const SizedBox(width: 10),
                          _RankTabButton(
                            label: 'محبوب‌ها',
                            selected: _topTab == _TopRankTab.likes,
                            onTap: () =>
                                setState(() => _topTab = _TopRankTab.likes),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _RankedListCard(
                        items: _topTab == _TopRankTab.views
                            ? topStats.topViews
                            : topStats.topLikes,
                        onTap: (item) => context.push(
                          '/work/${item.slug}',
                          extra: bookBySlug[item.slug],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // 5. «موضوع‌ها» Topic tags
              if (topicTags.isNotEmpty) ...[
                const SizedBox(height: 30),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      Text(
                        'موضوع‌ها',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 21,
                          fontWeight: FontWeight.w400,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final tag in topicTags)
                            ActionChip(
                              backgroundColor: palette.surface,
                              side: BorderSide(color: palette.border),
                              shape: const StadiumBorder(),
                              label: Text(
                                '#$tag',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12,
                                  color: palette.textSecondary,
                                ),
                              ),
                              onPressed: () => context.go('/search'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],

              // 6. «مجله‌ی اسب» Dark Editorial Card (matches step_31.png)
              if (magazineWorks.isNotEmpty) ...[
                const SizedBox(height: 36),
                const AsbSectionHeader(
                  icon: Icons.newspaper_outlined,
                  title: 'مجله‌ی اسب',
                  subtitle: 'گفت‌وگوها، یادداشت‌ها و جستارهایی درباره‌ی ادبیات',
                ),
                const SizedBox(height: 18),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161717),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF2B2B2B)),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < magazineWorks.length; i++) ...[
                        InkWell(
                          onTap: () => context.push(
                            '/work/${magazineWorks[i].slug}',
                            extra: magazineWorks[i],
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 16,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'مقاله',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  magazineWorks[i].title,
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.primary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  _byline(magazineWorks[i]),
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.primary,
                                    fontSize: 12.5,
                                    color: Color(0xFF9E9E9E),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (i < magazineWorks.length - 1)
                          const Divider(
                            height: 1,
                            color: Color(0xFF262626),
                            indent: 18,
                            endIndent: 18,
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () => context.push('/category/magazine'),
                    style: TextButton.styleFrom(
                      foregroundColor: AsbColors.ochre,
                    ),
                    child: const Text(
                      'همه‌ی نوشته‌های مجله',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],

              // 7. Genre Shelves (matches step_31.png & step_8_shot_5.png)
              for (final shelf in _homeShelvesSpec) ...[
                Builder(
                  builder: (context) {
                    final items = catalog.books
                        .where((b) =>
                            b.category == shelf.prefix ||
                            b.category.startsWith('${shelf.prefix}/'))
                        .take(10)
                        .toList(growable: false);
                    if (items.isEmpty) return const SizedBox.shrink();
                    return Column(
                      children: [
                        const SizedBox(height: 30),
                        AsbSectionHeader(
                          icon: shelf.icon,
                          title: shelf.title,
                          subtitle: shelf.subtitle,
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 320,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: items.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 14),
                            itemBuilder: (context, index) => WorkCard(
                              work: items[index],
                              width: 146,
                              isUnlocked:
                                  ownedSlugs.contains(items[index].slug),
                              onTap: () => context.push(
                                '/work/${items[index].slug}',
                                extra: items[index],
                              ),
                            ),
                          ),
                        ),
                        Center(
                          child: TextButton(
                            onPressed: () =>
                                context.push('/category/${shelf.prefix}'),
                            style: TextButton.styleFrom(
                              foregroundColor: AsbColors.ochre,
                            ),
                            child: const Text(
                              'مشاهده‌ی همه',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],

              // 8. «پدیدآورندگان» Creators carousel (matches step_8_shot_5.png)
              if (featuredCreators.isNotEmpty) ...[
                const SizedBox(height: 30),
                const AsbSectionHeader(
                  icon: Icons.people_outline_rounded,
                  title: 'پدیدآورندگان',
                  showRule: false,
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 130,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: featuredCreators.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 16),
                    itemBuilder: (context, index) => _CreatorAvatarTile(
                      creator: featuredCreators[index],
                      highlightRing: index == 0,
                      onTap: () => context.push(
                        '/creators/${featuredCreators[index].slug}',
                      ),
                    ),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: () => context.push('/creators'),
                    style: TextButton.styleFrom(
                      foregroundColor: AsbColors.ochre,
                    ),
                    child: const Text(
                      'مشاهده‌ی همه',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],

              // 9. Manifesto, 4 Gold Stats & Dark Support Banner (matches step_16_shot_2.png)
              const SizedBox(height: 28),
              const Center(child: AsbThreeDotRule()),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: از انتخاب میان ده‌ها اثر تا متنی که سطربه‌سطر سنجیده و بارها ویرایش شده و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14,
                    color: palette.textSecondary,
                    height: 2.0,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: _GoldStatCounter(
                        value: PersianUtils.toPersianDigits(
                          catalog.books.isEmpty ? 38 : catalog.books.length,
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
              const SizedBox(height: 30),
              Container(
                color: const Color(0xFF0A0A0A),
                padding: const EdgeInsets.fromLTRB(16, 28, 16, 36),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E0E0E),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AsbColors.ochre.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'با همراه‌یتان اسب چابک‌تر می‌تازد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: 180,
                        height: 1,
                        color: AsbColors.ochre.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'حمایت شما امکان انتشار آثار مستقل و ارزشمند بیشتری را فراهم می‌کند.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 13,
                          color: Color(0xFFBDBDBD),
                          height: 1.75,
                        ),
                      ),
                      const SizedBox(height: 18),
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
                          icon: const Icon(
                            Icons.favorite_border_rounded,
                            size: 18,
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
            left: 16,
            bottom: 16,
            child: Material(
              color: AsbColors.ochre,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutCubic,
                ),
                child: const SizedBox(
                  width: 44,
                  height: 44,
                  child: Icon(
                    Icons.keyboard_arrow_up_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _byline(WorkSummary work) {
    if (work.author.isNotEmpty && work.translator.isNotEmpty) {
      return '${work.author} · ترجمه‌ی ${work.translator}';
    }
    if (work.author.isNotEmpty) return work.author;
    if (work.translator.isNotEmpty) return 'ترجمه‌ی ${work.translator}';
    return '';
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
    final detail = ref.watch(workSummarySnippetProvider(work.slug)).valueOrNull;
    final snippet = (detail?.hook.isNotEmpty == true)
        ? detail!.hook
        : (detail?.summary ?? '');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          GestureDetector(
            onTap: onReadTap,
            child: Container(
              width: 122,
              height: 174,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.65),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: work.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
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
              fontSize: 13,
              fontWeight: FontWeight.w600,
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
              fontWeight: FontWeight.w400,
              fontSize: 26,
              color: Colors.white,
              height: 1.3,
            ),
          ),
          if (work.author.isNotEmpty || work.translator.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                style: const TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 13,
                  color: Colors.white,
                ),
                children: [
                  if (work.author.isNotEmpty)
                    TextSpan(
                      text: work.author,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  if (work.author.isNotEmpty && work.translator.isNotEmpty)
                    const TextSpan(text: '، '),
                  if (work.translator.isNotEmpty)
                    TextSpan(text: 'ترجمه‌ی ${work.translator}'),
                ],
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (snippet.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              snippet,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 12.5,
                color: Color(0xFFC8C2B4),
                height: 1.75,
              ),
            ),
          ],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: onReadTap,
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 11),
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
    required this.row,
    required this.work,
    required this.onTap,
  });

  final LocalProgressData row;
  final WorkSummary? work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final pct = row.scrollPercent.clamp(0.0, 100.0);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 58,
                height: 84,
                child: work != null && work!.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: work!.fullCoverUrl,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(color: palette.surfaceAlt),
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
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: pct / 100.0,
                      minHeight: 4,
                      backgroundColor: palette.surfaceHover,
                      color: AsbColors.ochre,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${PersianUtils.toPersianDigits(pct.round())}٪ مطالعه کرده‌اید',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11,
                      color: palette.textMuted,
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
    required this.isUnlocked,
    required this.onTap,
  });

  final WorkSummary work;
  final bool isUnlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
    final detail = ref.watch(workSummarySnippetProvider(work.slug)).valueOrNull;
    final summary = detail?.summary ?? '';

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 90,
                  height: 128,
                  child: work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : ColoredBox(color: palette.surfaceAlt),
                ),
              ),
            ),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 4),
                  Text(
                    work.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                      height: 1.4,
                    ),
                  ),
                  if (work.author.isNotEmpty || work.translator.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (work.author.isNotEmpty) work.author,
                        if (work.translator.isNotEmpty)
                          'ترجمه‌ی ${work.translator}',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 12.5,
                        color: palette.textSecondary,
                        height: 1.65,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  AsbAccessPill(
                    work: work,
                    isUnlocked: isUnlocked,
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
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AsbColors.ochre : palette.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AsbColors.ochre : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : palette.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _RankedListCard extends StatelessWidget {
  const _RankedListCard({
    required this.items,
    required this.onTap,
  });

  final List<TopRankedWork> items;
  final ValueChanged<TopRankedWork> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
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
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            InkWell(
              onTap: () => onTap(items[i]),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text(
                        PersianUtils.toPersianDigits(
                          (i + 1).toString().padLeft(2, '0'),
                        ),
                        style: const TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 22,
                          fontWeight: FontWeight.w400,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        width: 40,
                        height: 58,
                        child: items[i].fullCoverUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: items[i].fullCoverUrl,
                                fit: BoxFit.cover,
                              )
                            : ColoredBox(color: palette.surfaceAlt),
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
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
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
                                fontSize: 12,
                                color: palette.textMuted,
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
            if (i < items.length - 1)
              Divider(
                height: 1,
                color: palette.border,
                indent: 16,
                endIndent: 16,
              ),
          ],
        ],
      ),
    );
  }
}

class _CreatorAvatarTile extends StatelessWidget {
  const _CreatorAvatarTile({
    required this.creator,
    required this.highlightRing,
    required this.onTap,
  });

  final CreatorModel creator;
  final bool highlightRing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 86,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: highlightRing ? AsbColors.ochre : palette.border,
                  width: highlightRing ? 2 : 1,
                ),
              ),
              child: CircleAvatar(
                radius: 34,
                backgroundColor: palette.surfaceAlt,
                backgroundImage: creator.fullImageUrl.isNotEmpty
                    ? CachedNetworkImageProvider(creator.fullImageUrl)
                    : null,
                child: creator.fullImageUrl.isEmpty
                    ? Icon(Icons.person_rounded, color: palette.textMuted)
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              creator.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12,
                fontWeight: highlightRing ? FontWeight.w600 : FontWeight.w500,
                color: palette.textPrimary,
                height: 1.25,
              ),
            ),
          ],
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
            fontFamily: AsbFonts.display,
            fontSize: 28,
            fontWeight: FontWeight.w400,
            color: AsbColors.ochre,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 11.5,
            color: palette.textMuted,
          ),
        ),
      ],
    );
  }
}
