import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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

/// Faithful Flutter home screen mirroring templates/home_template.html & _footer.html.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _heroController = PageController();
  final TextEditingController _newsletterController = TextEditingController();

  Timer? _heroTimer;
  int _heroIndex = 0;
  int _rankTabIndex = 0; // 0: پُربازدیدها, 1: محبوب‌ها
  int _activeMagIndex = 0;

  bool _submittingNewsletter = false;
  String? _newsletterMsg;
  bool _newsletterOk = false;

  @override
  void initState() {
    super.initState();
    _heroTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_heroController.hasClients) return;
      final count = context.read<CatalogProvider>().heroWorks.length;
      if (count <= 1) return;
      final next = (_heroIndex + 1) % count;
      _heroController.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    _newsletterController.dispose();
    super.dispose();
  }

  void _openWork(WorkItem work) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkDetailScreen(work: work),
      ),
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
        builder: (_) => CategoryScreen(title: tag, tagFilter: tag),
      ),
    );
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _submitNewsletter() async {
    if (_submittingNewsletter) return;
    setState(() {
      _submittingNewsletter = true;
      _newsletterMsg = null;
    });

    final result = await context
        .read<CatalogProvider>()
        .api
        .subscribeNewsletter(_newsletterController.text);

    if (!mounted) return;
    setState(() {
      _submittingNewsletter = false;
      _newsletterMsg = result.message;
      _newsletterOk = result.success;
      if (result.success) {
        _newsletterController.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final catalog = context.watch<CatalogProvider>();

    if (catalog.isLoading && catalog.allWorks.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AsbColors.accentOchre),
      );
    }

    if (catalog.errorMessage != null && catalog.allWorks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AsbLogoMark(size: 46, color: AsbColors.accentOchre),
              const SizedBox(height: 14),
              Text(
                catalog.errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  color: p.textSecondary,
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
    final latestWorks = catalog.homeLatestWorks;
    final magazineWorks = catalog.magazineWorks.take(3).toList(growable: false);
    final shelves = catalog.homeShelves;
    final topTags = catalog.topTags;
    final creators = catalog.creators.take(14).toList(growable: false);
    final stats = catalog.siteStats;

    return RefreshIndicator(
      color: AsbColors.accentOchre,
      onRefresh: catalog.refresh,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // 1. Hero Carousel
          if (heroWorks.isNotEmpty) _buildHeroCarousel(heroWorks),

          // 2. Latest Works (تازه‌های نشر اسب)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 26, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'تازه‌های نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontDisplay,
                    fontSize: 21,
                    color: p.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      _openCategory('latest', 'تازه‌های نشر اسب'),
                  child: const Text(
                    'مشاهده‌ی همه',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontUi,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AsbColors.accentOchre,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (var i = 0; i < latestWorks.length; i++) ...[
                  AsbStoryRowCard(
                    work: latestWorks[i],
                    highlightNewest: i == 0,
                    onTap: () => _openWork(latestWorks[i]),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),

          // 3. Ranked Switcher (پُربازدیدها / محبوب‌ها)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _buildRankedSection(catalog),
          ),

          // 4. Topics (موضوع‌ها)
          if (topTags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'موضوع‌ها',
                    style: TextStyle(
                      fontFamily: AsbTheme.fontDisplay,
                      fontSize: 19,
                      color: p.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: topTags.map((tag) {
                      return Material(
                        color: p.bgSurface,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: () => _openTag(tag),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              tag,
                              style: TextStyle(
                                fontFamily: AsbTheme.fontBody,
                                fontSize: 12.5,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),

          // 5. Magazine Showcase (مجله‌ی اسب)
          if (magazineWorks.isNotEmpty) ...[
            const SizedBox(height: 30),
            _buildMagazineSection(magazineWorks),
          ],

          // 6. Category Shelves
          for (final shelf in shelves) ...[
            const SizedBox(height: 30),
            _buildCategoryShelf(shelf),
          ],

          // 7. Creators Strip (پدیدآورندگان)
          if (creators.isNotEmpty) ...[
            const SizedBox(height: 32),
            _buildCreatorsSection(creators),
          ],

          // 8. Editorial Manifesto & Live Publisher Stats
          const SizedBox(height: 34),
          _buildPublisherStats(stats),

          // 9. Support Bar & Full Footer
          const SizedBox(height: 30),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildHeroCarousel(List<WorkItem> heroWorks) {
    return Container(
      color: AsbColors.charcoalDark,
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 18),
      child: Column(
        children: [
          SizedBox(
            height: 290,
            child: PageView.builder(
              controller: _heroController,
              itemCount: heroWorks.length,
              onPageChanged: (index) => setState(() => _heroIndex = index),
              itemBuilder: (context, index) {
                final work = heroWorks[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              work.categoryTitle,
                              style: const TextStyle(
                                fontFamily: AsbTheme.fontDisplay,
                                fontSize: 13,
                                color: AsbColors.accentOchre,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              work.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AsbTheme.fontDisplay,
                                fontSize: 24,
                                color: Colors.white,
                                height: 1.32,
                              ),
                            ),
                            if (work.byline.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                work.byline,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: AsbTheme.fontBody,
                                  fontSize: 12.5,
                                  color: AsbColors.heroCream,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (work.tags.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.only(right: 10),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    right: BorderSide(
                                      color: AsbColors.accentOchre,
                                      width: 2.5,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  work.tags.take(3).join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: AsbTheme.fontBody,
                                    fontSize: 12,
                                    color: AsbColors.heroSummary,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () => _openWork(work),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 10,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text('مشاهده و مطالعه'),
                                  SizedBox(width: 6),
                                  Icon(Icons.arrow_back_rounded, size: 16),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      GestureDetector(
                        onTap: () => _openWork(work),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x66000000),
                                blurRadius: 22,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: AsbBookCover(
                            coverUrl: work.coverUrl,
                            title: work.title,
                            width: 132,
                            height: 198,
                            borderRadius: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(heroWorks.length, (i) {
              final active = i == _heroIndex;
              return GestureDetector(
                onTap: () {
                  _heroController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 360),
                    curve: Curves.easeOut,
                  );
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: active ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: active
                        ? AsbColors.accentOchre
                        : Colors.white.withAlpha(75),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildRankedSection(CatalogProvider catalog) {
    final p = context.asb;
    final items = _rankTabIndex == 0 ? catalog.topViews : catalog.topLikes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _RankSwitchButton(
                  label: 'پُربازدیدها',
                  active: _rankTabIndex == 0,
                  onTap: () => setState(() => _rankTabIndex = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _RankSwitchButton(
                  label: 'محبوب‌ها',
                  active: _rankTabIndex == 1,
                  onTap: () => setState(() => _rankTabIndex = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (catalog.isLoadingTop && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'در حال بارگذاری…',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13,
                    color: p.textSecondary,
                  ),
                ),
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  _rankTabIndex == 0
                      ? 'هنوز آماری ثبت نشده‌است.'
                      : 'هنوز محبوبیتی ثبت نشده‌است.',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13,
                    color: p.textSecondary,
                  ),
                ),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  _buildRankedItemRow(items[i], i + 1),
                  if (i < items.length - 1)
                    Divider(height: 16, color: p.border),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildRankedItemRow(RankedWork item, int rank) {
    final p = context.asb;
    return InkWell(
      onTap: item.work != null ? () => _openWork(item.work!) : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Text(
                PersianUtils.formatRank(rank),
                style: const TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 19,
                  color: AsbColors.accentOchre,
                ),
              ),
            ),
            const SizedBox(width: 8),
            AsbBookCover(
              coverUrl: item.coverUrl,
              title: item.title,
              width: 40,
              height: 58,
              borderRadius: 6,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontUi,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                  if (item.author.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontBody,
                        fontSize: 12,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_left_rounded, size: 18, color: p.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildMagazineSection(List<WorkItem> articles) {
    final safeIndex = _activeMagIndex.clamp(0, articles.length - 1);
    final activeArticle = articles[safeIndex];

    return Container(
      color: AsbColors.charcoalDark,
      padding: const EdgeInsets.fromLTRB(16, 26, 16, 26),
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.newspaper_rounded,
                color: AsbColors.accentOchre,
                size: 22,
              ),
              SizedBox(width: 8),
              Text(
                'مجله‌ی اسب',
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 23,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 13,
              color: AsbColors.heroSummary,
            ),
          ),
          const SizedBox(height: 14),
          const AsbOrnamentRule(lineColor: Color(0xFF343434)),
          const SizedBox(height: 18),

          // Active Magazine Feature Stage
          GestureDetector(
            onTap: () => _openWork(activeArticle),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (activeArticle.coverUrl.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: activeArticle.coverUrl,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            Container(color: AsbColors.charcoalLight),
                      )
                    else
                      Container(color: AsbColors.charcoalLight),
                    Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x22000000),
                            Color(0xCC151515),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      right: 14,
                      left: 14,
                      bottom: 14,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            activeArticle.tags.isNotEmpty
                                ? activeArticle.tags.first
                                : 'یادداشت',
                            style: const TextStyle(
                              fontFamily: AsbTheme.fontUi,
                              fontSize: 11.5,
                              color: AsbColors.accentOchre,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            activeArticle.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AsbTheme.fontDisplay,
                              fontSize: 18,
                              color: Colors.white,
                              height: 1.35,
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

          const SizedBox(height: 14),

          // 3 Magazine Items List
          Column(
            children: List.generate(articles.length, (index) {
              final article = articles[index];
              final isSelected = index == safeIndex;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: isSelected
                      ? AsbColors.charcoalLight
                      : const Color(0xFF1C1C1C),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      if (isSelected) {
                        _openWork(article);
                      } else {
                        setState(() => _activeMagIndex = index);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? AsbColors.accentOchre
                              : const Color(0xFF2E2E2E),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  article.tags.isNotEmpty
                                      ? article.tags.first
                                      : 'یادداشت',
                                  style: const TextStyle(
                                    fontFamily: AsbTheme.fontUi,
                                    fontSize: 11,
                                    color: AsbColors.accentOchre,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  article.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: AsbTheme.fontUi,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                if (article.author.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    article.author,
                                    style: const TextStyle(
                                      fontFamily: AsbTheme.fontBody,
                                      fontSize: 11.5,
                                      color: AsbColors.textMutedOnDark,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => _openWork(article),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                              color: AsbColors.accentOchre,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),

          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _openCategory(
              'magazine',
              'مجله‌ی اسب',
              subtitle: 'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AsbColors.heroCream,
              side: const BorderSide(color: Color(0xFF444444)),
            ),
            child: const Text('همه‌ی نوشته‌های مجله'),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryShelf(HomeShelfData shelf) {
    final p = context.asb;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    asbCategoryIcon(shelf.id),
                    color: AsbColors.accentOchre,
                    size: 21,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    shelf.title,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontDisplay,
                      fontSize: 21,
                      color: p.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                shelf.subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 13,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              const AsbOrnamentRule(),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 300,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: shelf.works.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final work = shelf.works[index];
              return AsbBookCard(
                work: work,
                onTap: () => _openWork(work),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => _openCategory(
            shelf.id,
            shelf.title,
            subtitle: shelf.subtitle,
          ),
          child: const Text(
            'مشاهده‌ی همه',
            style: TextStyle(
              fontFamily: AsbTheme.fontUi,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AsbColors.accentOchre,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCreatorsSection(List<CreatorItem> creators) {
    final p = context.asb;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.groups_outlined,
                color: AsbColors.accentOchre,
                size: 22,
              ),
              const SizedBox(width: 8),
              Text(
                'پدیدآورندگان',
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 21,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 112,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: creators.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final creator = creators[index];
              return GestureDetector(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CreatorDetailScreen(creator: creator),
                    ),
                  );
                },
                child: SizedBox(
                  width: 82,
                  child: Column(
                    children: [
                      CreatorAvatar(creator: creator, radius: 30),
                      const SizedBox(height: 7),
                      Text(
                        creator.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontUi,
                          fontSize: 11.5,
                          color: p.textPrimary,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const CreatorsScreen()),
            );
          },
          child: const Text(
            'مشاهده‌ی همه',
            style: TextStyle(
              fontFamily: AsbTheme.fontUi,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AsbColors.accentOchre,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPublisherStats(SiteStats stats) {
    final p = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          const AsbOrnamentRule(),
          const SizedBox(height: 20),
          Text(
            AsbConfig.manifestoQuote,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 14,
              height: 2.0,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              _PubStatCell(
                value: PersianUtils.toPersianDigits(stats.worksCount),
                label: 'اثر منتشرشده',
              ),
              _PubStatCell(
                value: PersianUtils.toPersianDigits(stats.creatorsCount),
                label: 'پدیدآورنده',
              ),
              _PubStatCell(
                value: PersianUtils.toPersianDigits(stats.magazineCount),
                label: 'مطلب مجله',
              ),
              _PubStatCell(
                value: PersianUtils.toPersianDigits(stats.supportersCount),
                label: 'حامی مالی',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      color: AsbColors.charcoalDark,
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 36),
      child: Column(
        children: [
          // Horizon Support Bar
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AsbColors.charcoalMain,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AsbColors.accentOchre.withAlpha(110)),
            ),
            child: Column(
              children: [
                const Text(
                  'با همراهی‌تان اسب چابک‌تر می‌تازد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontDisplay,
                    fontSize: 18,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'حمایت شما امکان انتشار آثار مستقل و ارزشمند بیش‌تری را فراهم می‌کند.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 12.5,
                    color: AsbColors.heroSummary,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => _openExternal(AsbConfig.supportUrl),
                  icon: const Icon(Icons.favorite_border_rounded, size: 17),
                  label: const Text('حمایت مالی'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 26),

          // Brand Wordmarks + 3-Peak Mountains
          SvgPicture.asset(
            'assets/images/typo_part1.svg',
            height: 34,
            colorFilter:
                const ColorFilter.mode(Colors.white, BlendMode.srcIn),
          ),
          const SizedBox(height: 8),
          const AsbMountainsMark(width: 150, height: 24),
          const SizedBox(height: 8),
          SvgPicture.asset(
            'assets/images/typo_part2.svg',
            height: 22,
            colorFilter:
                const ColorFilter.mode(AsbColors.heroSummary, BlendMode.srcIn),
          ),
          const SizedBox(height: 10),
          const Text(
            AsbConfig.tagline,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 12.5,
              color: AsbColors.textMutedOnDark,
            ),
          ),

          const SizedBox(height: 24),

          // Newsletter Form
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AsbColors.charcoalMain,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF2E2E2E)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'خبرنامه‌ی نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontUi,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'تازه‌های نشر اسب را در ایمیل خود بخوانید.',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 12.5,
                    color: AsbColors.textMutedOnDark,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newsletterController,
                        keyboardType: TextInputType.emailAddress,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                        ),
                        decoration: InputDecoration(
                          hintText: 'نشانی ایمیل',
                          hintStyle: const TextStyle(
                            color: AsbColors.textMutedOnDark,
                            fontSize: 13,
                          ),
                          filled: true,
                          fillColor: AsbColors.charcoalDark,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                const BorderSide(color: Color(0xFF3A3A3A)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide:
                                const BorderSide(color: Color(0xFF3A3A3A)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed:
                          _submittingNewsletter ? null : _submitNewsletter,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                      child: Text(
                        _submittingNewsletter ? 'در حال ثبت…' : 'عضویت',
                      ),
                    ),
                  ],
                ),
                if (_newsletterMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _newsletterMsg!,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 12,
                      color: _newsletterOk
                          ? AsbColors.darkBadgeFreeText
                          : AsbColors.mountainRed,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Social Row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _SocialPill(
                label: 'تلگرام',
                onTap: () => _openExternal(AsbConfig.telegramUrl),
              ),
              const SizedBox(width: 10),
              _SocialPill(
                label: 'ایکس',
                onTap: () => _openExternal(AsbConfig.xUrl),
              ),
              const SizedBox(width: 10),
              _SocialPill(
                label: 'اینستاگرام',
                onTap: () => _openExternal(AsbConfig.instagramUrl),
              ),
            ],
          ),

          const SizedBox(height: 18),
          const Divider(color: Color(0xFF2B2B2B)),
          const SizedBox(height: 10),
          const Text(
            AsbConfig.copyright,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 11.5,
              color: AsbColors.textMutedOnDark,
            ),
          ),
        ],
      ),
    );
  }
}

class _RankSwitchButton extends StatelessWidget {
  const _RankSwitchButton({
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
      color: active ? AsbColors.accentOchre : p.bgBody,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontUi,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : p.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PubStatCell extends StatelessWidget {
  const _PubStatCell({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              fontFamily: AsbTheme.fontDisplay,
              fontSize: 24,
              color: AsbColors.accentOchre,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 11.5,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SocialPill extends StatelessWidget {
  const _SocialPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: AsbColors.heroCream,
        side: const BorderSide(color: Color(0xFF3A3A3A)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: Size.zero,
      ),
      child: Text(label, style: const TextStyle(fontSize: 12.5)),
    );
  }
}
