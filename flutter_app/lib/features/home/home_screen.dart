import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../catalog/category_screen.dart';
import '../creators/creators_screen.dart';
import '../work/work_detail_screen.dart';

/// Home screen pixel-for-pixel faithful to the mobile web render of https://www.asbpub.ir:
/// 1. Stacked Centered Hero Carousel on #151515 (cover -> category -> title -> byline -> faded summary -> مطالعه -> glowing dashes)
/// 2. «تازه‌های نشر اسب» (ochre vertical bar, 3 items: 1st .is-newest ochre-bordered, 2nd & 3rd frameless with hairline divider)
/// 3. «پُربازدیدها / محبوب‌ها» (pill toggles outside card, 5 ranked items inside bgSurface card) + «موضوع‌ها» single-row swipeable pills
/// 4. «مجله‌ی اسب» (light header + 3-dot rule -> rounded-16 #1A1A1A dark card with clean 4:3 image + 3 hairline rows -> ochre link)
/// 5. Category Shelves (frameless 3:4 covers directly on #F3EFE3, ~2.4 cards visible)
/// 6. «پدیدآورندگان» centered spotlight carousel (active creator 1.0x with ochre ring, flanking 0.78x faded)
/// 7. Manifesto Quote + 4 Big Ochre Stats
/// 8. Horizon Support Bar + Full Dark Footer (2-col links, 3 circular social SVGs, BitPay badge, joined newsletter box)
/// 9. Floating ochre Back-to-Top button
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenSearch,
    required this.onOpenCategories,
  });

  final VoidCallback onOpenSearch;
  final VoidCallback onOpenCategories;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScrollController _scrollController = ScrollController();
  final PageController _heroController = PageController();
  final TextEditingController _newsletterController = TextEditingController();

  int _heroPage = 0;
  Timer? _heroTimer;
  bool _showBackToTop = false;

  int _rankedTab = 0; // 0 = پُربازدیدها, 1 = محبوب‌ها
  int _activeMagIndex = 0;

  bool _submittingNewsletter = false;
  String? _newsletterFeedback;
  bool _newsletterOk = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
    _heroTimer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || !_heroController.hasClients) return;
      final heroCount = context.read<CatalogProvider>().heroWorks.length;
      if (heroCount <= 1) return;
      final next = (_heroPage + 1) % heroCount;
      _heroController.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.offset > 320;
    if (shouldShow != _showBackToTop) {
      setState(() => _showBackToTop = shouldShow);
    }
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _heroTimer?.cancel();
    _heroController.dispose();
    _newsletterController.dispose();
    super.dispose();
  }

  void _openWork(WorkItem work) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => WorkDetailScreen(work: work)),
    );
  }

  void _openCategory(String id, String title, {String? subtitle}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryScreen(
          title: title,
          subtitle: subtitle,
          categoryId: id,
        ),
      ),
    );
  }

  void _openTag(String tag) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryScreen(
          title: tag,
          tagFilter: tag,
        ),
      ),
    );
  }

  void _openCreators() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const CreatorsScreen()),
    );
  }

  Future<void> _launchExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _submitNewsletter() async {
    if (_submittingNewsletter) return;
    setState(() {
      _submittingNewsletter = true;
      _newsletterFeedback = null;
    });
    final api = context.read<CatalogProvider>().api;
    final res = await api.subscribeNewsletter(_newsletterController.text);
    if (!mounted) return;
    setState(() {
      _submittingNewsletter = false;
      _newsletterOk = res.success;
      _newsletterFeedback = res.message;
      if (res.success) {
        _newsletterController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final p = context.asb;

    if (catalog.isLoading && catalog.allWorks.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AsbLogoMark(size: 46, color: AsbColors.accentOchre),
            const SizedBox(height: 16),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: AsbColors.accentOchre,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'در حال بارگذاری آثار نشر اسب…',
              style: TextStyle(
                fontFamily: AsbTheme.fontBody,
                fontSize: 13.5,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (catalog.errorMessage != null && catalog.allWorks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbLogoMark(size: 46, color: p.textSecondary),
              const SizedBox(height: 14),
              Text(
                catalog.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 14,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: catalog.refresh,
                child: const Text('تلاش دوباره'),
              ),
            ],
          ),
        ),
      );
    }

    final heroWorks = catalog.heroWorks;
    // Exact mobile website limit: 3 stories shown in «تازه‌های نشر اسب»
    final latestWorks = catalog.homeLatestWorks.take(3).toList(growable: false);
    final magazineWorks = catalog.magazineWorks.take(3).toList(growable: false);
    final shelves = catalog.homeShelves;
    final tags = catalog.topTags;
    final creators = catalog.creators;
    final stats = catalog.siteStats;

    return Stack(
      children: [
        RefreshIndicator(
          color: AsbColors.accentOchre,
          backgroundColor: p.bgSurface,
          onRefresh: catalog.refresh,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // 1. Stacked Centered Hero Carousel (#151515)
              if (heroWorks.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildHeroCarousel(heroWorks),
                ),

              // 2. «تازه‌های نشر اسب» (3 items: 1st framed ochre, 2nd & 3rd frameless)
              if (latestWorks.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildLatestSection(latestWorks),
                ),

              // 3. «پُربازدیدها / محبوب‌ها» & «موضوع‌ها»
              SliverToBoxAdapter(
                child: _buildRankedAndTopicsSection(catalog, tags),
              ),

              // 4. «مجله‌ی اسب» (Light Header -> Dark Rounded Card -> Ochre Link)
              if (magazineWorks.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildMagazineSection(magazineWorks),
                ),

              // 5. Category Shelves (Frameless 3:4 covers on #F3EFE3)
              for (final shelf in shelves)
                SliverToBoxAdapter(
                  child: _buildCategoryShelf(shelf),
                ),

              // 6. «پدیدآورندگان» Centered Spotlight Carousel
              if (creators.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildCreatorsSpotlightSection(creators),
                ),

              // 7. Editorial Manifesto + 4 Big Ochre Stats
              SliverToBoxAdapter(
                child: _buildStatsManifestoSection(stats),
              ),

              // 8. Horizon Support Bar + Full Dark Footer
              SliverToBoxAdapter(
                child: _buildHorizonAndFooter(),
              ),
            ],
          ),
        ),

        // 9. Floating Ochre Back-to-Top Button (matches mobile-mid1.png & mobile-footer.png)
        Positioned(
          right: 16,
          bottom: 18,
          child: IgnorePointer(
            ignoring: !_showBackToTop,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              opacity: _showBackToTop ? 1.0 : 0.0,
              child: AnimatedScale(
                duration: const Duration(milliseconds: 220),
                scale: _showBackToTop ? 1.0 : 0.85,
                child: Material(
                  color: AsbColors.accentOchre,
                  shape: const CircleBorder(),
                  elevation: 4,
                  shadowColor: Colors.black.withAlpha(70),
                  child: InkWell(
                    onTap: _scrollToTop,
                    customBorder: const CircleBorder(),
                    child: const SizedBox(
                      width: 38,
                      height: 38,
                      child: Icon(
                        Icons.keyboard_arrow_up_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Stacked Centered Hero Carousel (exact match to mobile-top.png)
  // ---------------------------------------------------------------------------
  Widget _buildHeroCarousel(List<WorkItem> heroWorks) {
    return Container(
      color: AsbColors.charcoalDark,
      padding: const EdgeInsets.only(top: 26, bottom: 24),
      child: Column(
        children: [
          SizedBox(
            height: 468,
            child: PageView.builder(
              controller: _heroController,
              itemCount: heroWorks.length,
              onPageChanged: (index) => setState(() => _heroPage = index),
              itemBuilder: (context, index) {
                final work = heroWorks[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      // Centered 3:4 Cover on top
                      GestureDetector(
                        onTap: () => _openWork(work),
                        child: Container(
                          width: 122,
                          height: 162,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: Colors.white.withAlpha(32),
                              width: 1,
                            ),
                          ),
                          child: AsbBookCover(
                            coverUrl: work.coverUrl,
                            title: work.title,
                            width: 122,
                            height: 162,
                            borderRadius: 5.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Ochre Category Kicker
                      Text(
                        work.categoryTitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbTheme.fontDisplay,
                          fontSize: 14,
                          color: AsbColors.accentOchre,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Pure White Display Title
                      Text(
                        work.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: AsbTheme.fontDisplay,
                          fontSize: 27,
                          color: Colors.white,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Byline (bold white author + lighter translator)
                      if (work.displayAuthor.isNotEmpty)
                        RichText(
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(
                              fontFamily: AsbTheme.fontBody,
                              fontSize: 14.5,
                              color: Color(0xFFD5CFC0),
                              height: 1.5,
                            ),
                            children: [
                              TextSpan(
                                text: work.displayAuthor,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                              if (work.translator.isNotEmpty)
                                TextSpan(
                                  text: '، ترجمه‌ی ${work.translator}',
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 14),
                      // Real 2-line Persian summary with smooth bottom fade into #151515
                      if (work.summary.isNotEmpty)
                        SizedBox(
                          height: 54,
                          child: ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: [0.0, 0.52, 1.0],
                              colors: [
                                Colors.white,
                                Color(0xCCFFFFFF),
                                Color(0x40FFFFFF),
                              ],
                            ).createShader(bounds),
                            blendMode: BlendMode.dstIn,
                            child: Text(
                              work.summary,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.clip,
                              style: const TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 13.8,
                                color: AsbColors.heroSummary,
                                height: 1.85,
                              ),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 20),
                      const Spacer(),
                      // Centered Ochre «مطالعه» button
                      SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () => _openWork(work),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AsbColors.accentOchre,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 34),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Text(
                            'مطالعه',
                            style: TextStyle(
                              fontFamily: AsbTheme.fontBody,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // Flanking thin grey fade lines + 5 slim dashes with glowing active gold dash
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 42),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: 1,
                    color: Colors.white.withAlpha(32),
                  ),
                ),
                const SizedBox(width: 14),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(heroWorks.length, (i) {
                    final active = i == _heroPage;
                    return GestureDetector(
                      onTap: () => _heroController.animateToPage(
                        i,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeOut,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3.5,
                          vertical: 6,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          width: active ? 28 : 12,
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: active
                                ? const LinearGradient(
                                    colors: [
                                      Color(0x00F4CC5C),
                                      AsbColors.accentGoldGlow,
                                      Color(0x00F4CC5C),
                                    ],
                                  )
                                : null,
                            color: active ? null : Colors.white.withAlpha(58),
                            boxShadow: active
                                ? [
                                    BoxShadow(
                                      color: AsbColors.accentGoldGlow
                                          .withAlpha(140),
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
                const SizedBox(width: 14),
                Expanded(
                  child: Container(
                    height: 1,
                    color: Colors.white.withAlpha(32),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. «تازه‌های نشر اسب» (exact match to mobile-top.png & mobile-mid1.png)
  // ---------------------------------------------------------------------------
  Widget _buildLatestSection(List<WorkItem> works) {
    final p = context.asb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 30, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Vertical ochre accent pill bar on start (right in RTL)
              Container(
                width: 5,
                height: 22,
                decoration: BoxDecoration(
                  color: AsbColors.accentOchre,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'تازه‌های نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: p.textPrimary,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () => _openCategory('latest', 'تازه‌های نشر اسب'),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Text(
                    'مشاهده‌ی همه',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AsbColors.accentOchre,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, thickness: 1, color: p.border),
          const SizedBox(height: 20),
          for (var i = 0; i < works.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == 0 ? 6 : 0),
              child: AsbStoryRowCard(
                work: works[i],
                highlightNewest: i == 0,
                showDivider: true,
                onTap: () => _openWork(works[i]),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. «پُربازدیدها / محبوب‌ها» & «موضوع‌ها» (exact match to mobile-mid1/2.png)
  // ---------------------------------------------------------------------------
  Widget _buildRankedAndTopicsSection(
    CatalogProvider catalog,
    List<String> tags,
  ) {
    final p = context.asb;
    final ranked = _rankedTab == 0 ? catalog.topViews : catalog.topLikes;
    final fallbackWorks = catalog.literaryWorks.take(5).toList(growable: false);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Two pill toggle buttons sitting OUTSIDE above the card
          Row(
            children: [
              Expanded(
                child: _RankedPillToggle(
                  label: 'پُربازدیدها',
                  active: _rankedTab == 0,
                  onTap: () => setState(() => _rankedTab = 0),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _RankedPillToggle(
                  label: 'محبوب‌ها',
                  active: _rankedTab == 1,
                  onTap: () => setState(() => _rankedTab = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Single rounded-16 bgSurface card with 5 ranked works
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: p.bgSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.border, width: 1),
            ),
            child: ranked.isEmpty && catalog.isLoadingTop
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AsbColors.accentOchre,
                        ),
                      ),
                    ),
                  )
                : Column(
                    children: List.generate(
                      ranked.isNotEmpty ? ranked.length : fallbackWorks.length,
                      (index) {
                        final count = ranked.isNotEmpty
                            ? ranked.length
                            : fallbackWorks.length;
                        final isLast = index == count - 1;
                        final item = ranked.isNotEmpty ? ranked[index] : null;
                        final work = item?.work ??
                            (ranked.isEmpty ? fallbackWorks[index] : null);
                        final title = item?.title ?? work?.title ?? '';
                        final author = item?.author ?? work?.displayAuthor ?? '';
                        final coverUrl =
                            item?.coverUrl ?? work?.coverUrl ?? '';

                        return Column(
                          children: [
                            InkWell(
                              onTap: work != null
                                  ? () => _openWork(work)
                                  : null,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        PersianUtils.formatRank(index + 1),
                                        style: const TextStyle(
                                          fontFamily: AsbTheme.fontBody,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: AsbColors.accentOchre,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    AsbBookCover(
                                      coverUrl: coverUrl,
                                      title: title,
                                      width: 40,
                                      height: 53,
                                      borderRadius: 4,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: AsbTheme.fontBody,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: p.textPrimary,
                                              height: 1.4,
                                            ),
                                          ),
                                          if (author.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              author,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: AsbTheme.fontBody,
                                                fontSize: 12.5,
                                                color: p.textSecondary,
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
                            if (!isLast)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: p.border,
                              ),
                          ],
                        );
                      },
                    ),
                  ),
          ),

          // «موضوع‌ها» Card with single-row horizontally swipeable capsule chips
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
              decoration: BoxDecoration(
                color: p.bgSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.border, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'موضوع‌ها',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w700,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, thickness: 1, color: p.border),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: tags.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final tag = tags[idx];
                        return Material(
                          color: p.bgBody,
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            onTap: () => _openTag(tag),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 7,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: p.border, width: 1),
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontFamily: AsbTheme.fontBody,
                                  fontSize: 13.5,
                                  color: p.textSecondary,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. «مجله‌ی اسب» (exact match to mobile-mid2.png & mobile-shelf.png)
  // ---------------------------------------------------------------------------
  Widget _buildMagazineSection(List<WorkItem> articles) {
    final p = context.asb;
    final safeIdx = _activeMagIndex.clamp(0, articles.length - 1);
    final activeArticle = articles[safeIdx];

    return Padding(
      padding: const EdgeInsets.only(top: 52, bottom: 12),
      child: Column(
        children: [
          // Header on LIGHT #F3EFE3 background!
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const AsbSvgIcon(
                      AsbSvgIcons.newspaper,
                      size: 24,
                      color: AsbColors.accentOchre,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'مجله‌ی اسب',
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 14,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                const AsbOrnamentRule(maxWidth: 220),
              ],
            ),
          ),

          const SizedBox(height: 26),

          // Inner rounded-16 DARK #1A1A1A card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
              decoration: BoxDecoration(
                color: AsbColors.charcoalMain,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Clean 4:3 feature image on top (ZERO text overlays!)
                  GestureDetector(
                    onTap: () => _openWork(activeArticle),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: ClipRRect(
                          key: ValueKey(activeArticle.coverUrl),
                          borderRadius: BorderRadius.circular(10),
                          child: activeArticle.coverUrl.isEmpty
                              ? Container(color: AsbColors.charcoalLight)
                              : CachedNetworkImage(
                                  imageUrl: activeArticle.coverUrl,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: double.infinity,
                                  placeholder: (_, __) => Container(
                                    color: AsbColors.charcoalLight,
                                  ),
                                  errorWidget: (_, __, ___) => Container(
                                    color: AsbColors.charcoalLight,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),

                  // 3 stacked minimal editorial items separated by hairline dividers
                  for (var i = 0; i < articles.length; i++) ...[
                    _MagazineEditorialRow(
                      article: articles[i],
                      active: i == safeIdx,
                      onTap: () {
                        if (i == safeIdx) {
                          _openWork(articles[i]);
                        } else {
                          setState(() => _activeMagIndex = i);
                        }
                      },
                    ),
                    if (i < articles.length - 1)
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: Colors.white.withAlpha(22),
                      ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // Centered ochre text link on LIGHT page background
          GestureDetector(
            onTap: () => _openCategory(
              'magazine',
              'مجله‌ی اسب',
              subtitle: 'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'همه‌ی نوشته‌های مجله',
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AsbColors.accentOchre,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 5. Category Shelves (exact frameless 3:4 covers in mobile-creators-stats.png)
  // ---------------------------------------------------------------------------
  Widget _buildCategoryShelf(HomeShelfData shelf) {
    final p = context.asb;
    final screenWidth = MediaQuery.of(context).size.width;
    // Exact ~36.5vw so ~2.4 books show horizontally and the 3rd peeks in cleanly
    final cardWidth = (screenWidth * 0.365).clamp(134.0, 174.0);
    final coverHeight = cardWidth * (4 / 3);
    final shelfHeight = coverHeight + 102;

    return Padding(
      padding: const EdgeInsets.only(top: 52, bottom: 6),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AsbSvgIcon(
                      AsbSvgIcons.forCategory(shelf.id),
                      size: 24,
                      color: AsbColors.accentOchre,
                    ),
                    const SizedBox(width: 9),
                    Text(
                      shelf.title,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  shelf.subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 14,
                    color: p.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                const AsbOrnamentRule(maxWidth: 220),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: shelfHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: shelf.works.length,
              separatorBuilder: (_, __) => const SizedBox(width: 16),
              itemBuilder: (context, index) {
                final work = shelf.works[index];
                return AsbBookCard(
                  work: work,
                  width: cardWidth,
                  onTap: () => _openWork(work),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          GestureDetector(
            onTap: () => _openCategory(
              shelf.id,
              shelf.title,
              subtitle: shelf.subtitle,
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'مشاهده‌ی همه',
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AsbColors.accentOchre,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. «پدیدآورندگان» Centered Spotlight Carousel (exact match to mobile-footer-top.png)
  // ---------------------------------------------------------------------------
  Widget _buildCreatorsSpotlightSection(List<CreatorItem> creators) {
    final p = context.asb;
    return Padding(
      padding: const EdgeInsets.only(top: 52, bottom: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const AsbSvgIcon(
                AsbSvgIcons.users,
                size: 24,
                color: AsbColors.accentOchre,
              ),
              const SizedBox(width: 9),
              Text(
                'پدیدآورندگان',
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 23,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          _CreatorsSpotlightCarousel(
            creators: creators,
            onTapCreator: (creator) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CreatorDetailScreen(creator: creator),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _openCreators,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(
                'مشاهده‌ی همه',
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AsbColors.accentOchre,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 7. Editorial Manifesto + 4 Big Ochre Stats (exact match to mobile-footer-top.png)
  // ---------------------------------------------------------------------------
  Widget _buildStatsManifestoSection(SiteStats stats) {
    final p = context.asb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 42, 20, 44),
      child: Column(
        children: [
          const AsbOrnamentRule(maxWidth: 220),
          const SizedBox(height: 30),
          Text(
            'هر نوشته‌ای که این‌جا می‌خوانید راهی طولانی را پشت‌سر گذاشته‌است: از انتخاب میان ده‌ها اثر تا متنی که سطربه‌سطر سنجیده و بارها ویرایش شده و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 16,
              color: p.textSecondary,
              height: 2.0,
            ),
          ),
          const SizedBox(height: 34),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 28,
            runSpacing: 22,
            children: [
              _EditorialStatBlock(
                value: PersianUtils.toPersianDigits(stats.worksCount),
                label: 'اثر منتشرشده',
              ),
              _EditorialStatBlock(
                value: PersianUtils.toPersianDigits(stats.creatorsCount),
                label: 'پدیدآورنده',
              ),
              _EditorialStatBlock(
                value: PersianUtils.toPersianDigits(stats.magazineCount),
                label: 'مطلب مجله',
              ),
              _EditorialStatBlock(
                value: PersianUtils.toPersianDigits(stats.supportersCount),
                label: 'حامی مالی',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 8. Horizon Support Bar + Full Dark Footer (exact match to mobile-footer.png)
  // ---------------------------------------------------------------------------
  Widget _buildHorizonAndFooter() {
    return Container(
      color: AsbColors.charcoalMain,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Horizon Gradient & Support Bar (13-footer.css)
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.46, 0.72, 1.0],
                colors: [
                  Color(0xFF080808),
                  Color(0xFF0C0C0C),
                  Color(0xFF121212),
                  AsbColors.charcoalMain,
                ],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 48, 16, 30),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Subtle golden horizon glow behind the card
                Container(
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        AsbColors.accentOchre.withAlpha(0),
                        AsbColors.accentOchre.withAlpha(24),
                        AsbColors.accentOchre.withAlpha(0),
                      ],
                    ),
                  ),
                ),
                // Support card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFF181818), Color(0xFF101010)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AsbColors.accentOchre.withAlpha(78),
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'با همراهی‌تان اسب چابک‌تر می‌تازد',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontDisplay,
                          fontSize: 20,
                          color: Colors.white,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 170,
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
                      const SizedBox(height: 12),
                      const Text(
                        'حمایت شما امکان انتشار آثار مستقل و ارزشمند بیش‌تری را فراهم می‌کند.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 13.5,
                          color: Color(0xFFB4B4B4),
                          height: 1.85,
                        ),
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () =>
                              _launchExternal(AsbConfig.supportUrl),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AsbColors.accentOchre,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AsbSvgIcon(
                                AsbSvgIcons.heartOutline,
                                size: 17,
                                color: Colors.white,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'حمایت مالی',
                                style: TextStyle(
                                  fontFamily: AsbTheme.fontBody,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Footer Sections (separated by 1px #333333 hairlines, exact match to mobile-footer.png)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Brand block
                const SizedBox(height: 10),
                const AsbWordmark(
                  width: 144,
                  height: 40,
                  color: Colors.white,
                ),
                const SizedBox(height: 12),
                const AsbMountainsBanner(width: 124),
                const SizedBox(height: 10),
                const AsbSloganMark(
                  width: 196,
                  height: 32,
                  color: Color(0xFFD8D2C2),
                ),
                const SizedBox(height: 14),
                const Text(
                  'خانه‌ی داستان و ناداستان، و مجله‌ی تخصصی ادبیات.',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 14,
                    color: Color(0xFF9F9F9F),
                    height: 1.9,
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(height: 1, thickness: 1, color: Color(0xFF333333)),

                // «بیش‌تر بدانید» 2-column grid (exact match to mobile-footer.png)
                const SizedBox(height: 24),
                const Text(
                  'بیش‌تر بدانید',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FooterTextLink(
                            label: 'پدیدآورندگان',
                            onTap: _openCreators,
                          ),
                          _FooterTextLink(
                            label: 'دریافت برنامه',
                            onTap: () =>
                                _launchExternal('${AsbConfig.siteOrigin}/app'),
                          ),
                          _FooterTextLink(
                            label: 'ارتباط با ما',
                            onTap: () => _launchExternal(
                              '${AsbConfig.siteOrigin}/contact',
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FooterTextLink(
                            label: 'داستان ما',
                            onTap: () => _launchExternal(
                              '${AsbConfig.siteOrigin}/about',
                            ),
                          ),
                          _FooterTextLink(
                            label: 'همکاری با ما',
                            onTap: () => _launchExternal(
                              '${AsbConfig.siteOrigin}/collab',
                            ),
                          ),
                          _FooterTextLink(
                            label: 'حریم خصوصی',
                            onTap: () => _launchExternal(
                              '${AsbConfig.siteOrigin}/privacy',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, thickness: 1, color: Color(0xFF333333)),

                // «همراه ما باشید» 3 circular social icon buttons
                const SizedBox(height: 24),
                const Text(
                  'همراه ما باشید',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _FooterSocialCircle(
                      svg: AsbSvgIcons.telegram,
                      tooltip: 'تلگرام',
                      onTap: () => _launchExternal(AsbConfig.telegramUrl),
                    ),
                    const SizedBox(width: 12),
                    _FooterSocialCircle(
                      svg: AsbSvgIcons.xBrand,
                      iconSize: 16,
                      tooltip: 'ایکس',
                      onTap: () => _launchExternal(AsbConfig.xUrl),
                    ),
                    const SizedBox(width: 12),
                    _FooterSocialCircle(
                      svg: AsbSvgIcons.instagram,
                      tooltip: 'اینستاگرام',
                      onTap: () => _launchExternal(AsbConfig.instagramUrl),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const Divider(height: 1, thickness: 1, color: Color(0xFF333333)),

                // «نمادها» trust seal card
                const SizedBox(height: 24),
                const Text(
                  'نمادها',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () => _launchExternal(
                    'https://bitpay.ir/certificate-781883-asbpub.ir',
                  ),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 64,
                    height: 64,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.verified_user_outlined,
                          size: 24,
                          color: Color(0xFF1A56DB),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'بیت‌پی',
                          style: TextStyle(
                            fontFamily: AsbTheme.fontBody,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1A1A1A),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Divider(height: 1, thickness: 1, color: Color(0xFF333333)),

                // «خبرنامه‌ی نشر اسب» single joined rounded-8 box (exact match to mobile-footer.png)
                const SizedBox(height: 24),
                const Text(
                  'خبرنامه‌ی نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'تازه‌های نشر اسب را در ایمیل خود بخوانید.',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13.5,
                    color: Color(0xFF9F9F9F),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.white.withAlpha(42),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _newsletterController,
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(
                            fontFamily: AsbTheme.fontBody,
                            fontSize: 13.5,
                            color: Colors.white,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'نشانی ایمیل',
                            hintStyle: TextStyle(
                              fontFamily: AsbTheme.fontBody,
                              fontSize: 13.5,
                              color: Color(0xFF8A8A8A),
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          onSubmitted: (_) => _submitNewsletter(),
                        ),
                      ),
                      Container(
                        width: 1,
                        color: Colors.white.withAlpha(42),
                      ),
                      Material(
                        color: Colors.white.withAlpha(15),
                        child: InkWell(
                          onTap: _submittingNewsletter
                              ? null
                              : _submitNewsletter,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            alignment: Alignment.center,
                            child: _submittingNewsletter
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'عضویت',
                                    style: TextStyle(
                                      fontFamily: AsbTheme.fontBody,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: AsbColors.textMutedOnDark,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_newsletterFeedback != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _newsletterFeedback!,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 12.5,
                      color: _newsletterOk
                          ? const Color(0xFF81C784)
                          : const Color(0xFFE57373),
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                const Divider(height: 1, thickness: 1, color: Color(0xFF2B2B2B)),
                const Padding(
                  padding: EdgeInsets.only(top: 18, bottom: 38),
                  child: Text(
                    '© ۱۴۰۵ نشر اسب. تمامی حقوق محفوظ است.',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 13,
                      color: Color(0xFFA3A3A3),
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

/// Full-pill switch button for «پُربازدیدها» / «محبوب‌ها» matching mobile-mid1.png.
class _RankedPillToggle extends StatelessWidget {
  const _RankedPillToggle({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Material(
      color: active ? AsbColors.accentOchre.withAlpha(36) : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AsbColors.accentOchre : p.border,
              width: active ? 1.2 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 14.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? AsbColors.accentOchre : p.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal hairline-separated editorial row inside the dark Magazine card (mobile-shelf.png).
class _MagazineEditorialRow extends StatelessWidget {
  const _MagazineEditorialRow({
    required this.article,
    required this.active,
    required this.onTap,
  });

  final WorkItem article;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 240),
        opacity: active ? 1.0 : 0.45,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                article.displayKicker,
                style: const TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AsbColors.accentOchre,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                article.title,
                style: const TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  height: 1.45,
                ),
              ),
              if (article.displayAuthor.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  article.displayAuthor,
                  style: const TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13.5,
                    color: Color(0xFFA0A0A0),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Centered spotlight carousel for «پدیدآورندگان» matching mobile-footer-top.png:
/// active creator sits centered at scale 1.0 with an ochre ring; neighbors scale down and fade.
class _CreatorsSpotlightCarousel extends StatefulWidget {
  const _CreatorsSpotlightCarousel({
    required this.creators,
    required this.onTapCreator,
  });

  final List<CreatorItem> creators;
  final ValueChanged<CreatorItem> onTapCreator;

  @override
  State<_CreatorsSpotlightCarousel> createState() =>
      _CreatorsSpotlightCarouselState();
}

class _CreatorsSpotlightCarouselState
    extends State<_CreatorsSpotlightCarousel> {
  static const int _initialMultiplier = 200;
  late PageController _controller;
  double _currentPage = 0;
  Timer? _autoTimer;

  @override
  void initState() {
    super.initState();
    final initialPage = widget.creators.isNotEmpty
        ? widget.creators.length * _initialMultiplier
        : 0;
    _currentPage = initialPage.toDouble();
    _controller = PageController(
      initialPage: initialPage,
      viewportFraction: 0.36,
    );
    _controller.addListener(_onScroll);
    _autoTimer = Timer.periodic(const Duration(milliseconds: 3600), (_) {
      if (!mounted || !_controller.hasClients || widget.creators.length <= 1) {
        return;
      }
      final next = (_controller.page ?? _currentPage).round() + 1;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _onScroll() {
    if (!mounted || !_controller.hasClients) return;
    final page = _controller.page;
    if (page != null && (page - _currentPage).abs() > 0.005) {
      setState(() => _currentPage = page);
    }
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final len = widget.creators.length;
    if (len == 0) return const SizedBox.shrink();

    return SizedBox(
      height: 132,
      child: PageView.builder(
        controller: _controller,
        itemBuilder: (context, index) {
          final creator = widget.creators[index % len];
          final dist = (_currentPage - index).abs();
          final t = (1.0 - dist.clamp(0.0, 1.4) / 1.4).clamp(0.0, 1.0);
          final scale = 0.78 + (0.22 * t);
          final opacity = 0.36 + (0.64 * math.pow(t, 1.3));
          final isCenter = dist < 0.45;

          return GestureDetector(
            onTap: () => widget.onTapCreator(creator),
            child: Opacity(
              opacity: opacity.clamp(0.32, 1.0),
              child: Transform.scale(
                scale: scale,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AsbCreatorAvatar(
                      creator: creator,
                      size: 78,
                      highlighted: isCenter,
                    ),
                    const SizedBox(height: 9),
                    Text(
                      creator.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 12.5,
                        fontWeight:
                            isCenter ? FontWeight.w700 : FontWeight.w500,
                        color: isCenter ? p.textPrimary : p.textSecondary,
                      ),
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
}

class _EditorialStatBlock extends StatelessWidget {
  const _EditorialStatBlock({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return SizedBox(
      width: 90,
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: AsbColors.accentOchre,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 12.5,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _FooterTextLink extends StatelessWidget {
  const _FooterTextLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: AsbTheme.fontBody,
            fontSize: 14.5,
            color: AsbColors.textMutedOnDark,
          ),
        ),
      ),
    );
  }
}

class _FooterSocialCircle extends StatelessWidget {
  const _FooterSocialCircle({
    required this.svg,
    required this.tooltip,
    required this.onTap,
    this.iconSize = 19,
  });

  final String svg;
  final String tooltip;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF333333), width: 1),
            ),
            child: AsbSvgIcon(
              svg,
              size: iconSize,
              color: AsbColors.textMutedOnDark,
            ),
          ),
        ),
      ),
    );
  }
}
