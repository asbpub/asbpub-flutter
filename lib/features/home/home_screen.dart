import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/creator_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/work_card.dart';

const _homeShelvesSpec = [
  (
    title: 'داستان برق‌آسا',
    prefix: 'flash-fiction',
    subtitle: 'در چند دقیقه تا انتهای جهان',
  ),
  (
    title: 'داستان کوتاه',
    prefix: 'short-story',
    subtitle: 'برگزیده‌ی داستان‌های کوتاه جهان',
  ),
  (
    title: 'داستان بلند',
    prefix: 'novelette',
    subtitle: 'روایت‌های میانی با نفس بلندتر',
  ),
  (
    title: 'رمان',
    prefix: 'novel',
    subtitle: 'آثار بلند داستانی نشر اسب',
  ),
  (
    title: 'ناداستان',
    prefix: 'non-fiction',
    subtitle: 'جستار، یادداشت و روایت‌های واقعی',
  ),
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _heroController = PageController(viewportFraction: 0.92);
  int _heroPage = 0;

  @override
  void dispose() {
    _heroController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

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
              Text(
                catalog.errorMessage!,
                textAlign: TextAlign.center,
              ),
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
    final magazineWorks = catalog.books
        .where((b) => b.category == 'magazine')
        .take(6)
        .toList(growable: false);
    final featuredCreators = catalog.creators
        .where((c) => c.totalWorksCount > 0)
        .take(12)
        .toList(growable: false);

    return RefreshIndicator(
      color: AsbColors.ochre,
      onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.only(top: 14, bottom: 28),
        children: [
          if (heroWorks.isNotEmpty) ...[
            SizedBox(
              height: 224,
              child: PageView.builder(
                controller: _heroController,
                itemCount: heroWorks.length,
                onPageChanged: (i) => setState(() => _heroPage = i),
                itemBuilder: (context, index) {
                  final work = heroWorks[index];
                  return _HeroSlideCard(
                    work: work,
                    onTap: () => context.push('/work/${work.slug}', extra: work),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(heroWorks.length, (i) {
                final active = i == _heroPage;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 20 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? AsbColors.ochre
                        : palette.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                );
              }),
            ),
            const SizedBox(height: 22),
          ],

          // Latest releases shelf
          if (stories.isNotEmpty)
            _WorkShelfSection(
              title: 'تازه‌های نشر',
              subtitle: 'تازه‌ترین آثار منتشرشده در نشر اسب',
              works: stories.take(10).toList(growable: false),
              onSeeAll: () => context.go('/categories'),
              onTapWork: (w) => context.push('/work/${w.slug}', extra: w),
            ),

          // 5 Category shelves matching build.py HOME_SHELVES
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
                return _WorkShelfSection(
                  title: shelf.title,
                  subtitle: shelf.subtitle,
                  works: items,
                  onSeeAll: () => context.push('/category/${shelf.prefix}'),
                  onTapWork: (w) => context.push('/work/${w.slug}', extra: w),
                );
              },
            ),
          ],

          // Magazine section
          if (magazineWorks.isNotEmpty)
            _WorkShelfSection(
              title: 'مجله‌ی اسب',
              subtitle: 'گفت‌وگوها، یادداشت‌ها و مقالات ادبی',
              works: magazineWorks,
              onSeeAll: () => context.push('/category/magazine'),
              onTapWork: (w) => context.push('/work/${w.slug}', extra: w),
            ),

          // Series strip (if available)
          if (catalog.series.isNotEmpty) ...[
            _SectionHeader(
              title: 'مجموعه‌ها',
              subtitle: 'داستان‌ها و آثار دنباله‌دار',
              onSeeAll: null,
            ),
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: catalog.series.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final s = catalog.series[index];
                  return InkWell(
                    onTap: () => context.push('/series/${s.slug}'),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 210,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AsbFonts.reading,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${PersianUtils.toPersianDigits(s.works.length)} اثر',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              color: AsbColors.ochre,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 22),
          ],

          // Creators carousel
          if (featuredCreators.isNotEmpty) ...[
            _SectionHeader(
              title: 'پدیدآورندگان',
              subtitle: 'نویسندگان، مترجمان و ویراستاران نشر اسب',
              onSeeAll: () => context.push('/creators'),
            ),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: featuredCreators.length,
                separatorBuilder: (_, _) => const SizedBox(width: 14),
                itemBuilder: (context, index) => _CreatorAvatarTile(
                  creator: featuredCreators[index],
                  onTap: () =>
                      context.push('/creators/${featuredCreators[index].slug}'),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroSlideCard extends StatelessWidget {
  const _HeroSlideCard({required this.work, required this.onTap});

  final WorkSummary work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : ColoredBox(color: palette.surfaceAlt),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AsbColors.ochre.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        PersianUtils.categoryLabel(work.category),
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      work.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontFamily: AsbFonts.reading,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                    ),
                    if (work.author.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        work.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          color: palette.textMuted,
                        ),
                      ),
                    ],
                    const Spacer(),
                    Text(
                      work.isPremium
                          ? PersianUtils.formatToman(work.price)
                          : 'مطالعه‌ی رایگان',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: work.isPremium
                            ? AsbColors.ochre
                            : const Color(0xFF2E7D32),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.onSeeAll,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontFamily: AsbFonts.reading,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: AsbColors.ochre,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: const Text('همه'),
            ),
        ],
      ),
    );
  }
}

class _WorkShelfSection extends StatelessWidget {
  const _WorkShelfSection({
    required this.title,
    required this.subtitle,
    required this.works,
    required this.onSeeAll,
    required this.onTapWork,
  });

  final String title;
  final String subtitle;
  final List<WorkSummary> works;
  final VoidCallback onSeeAll;
  final ValueChanged<WorkSummary> onTapWork;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: title,
          subtitle: subtitle,
          onSeeAll: onSeeAll,
        ),
        SizedBox(
          height: 282,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: works.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => WorkCard(
              work: works[index],
              onTap: () => onTapWork(works[index]),
            ),
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _CreatorAvatarTile extends StatelessWidget {
  const _CreatorAvatarTile({required this.creator, required this.onTap});

  final CreatorModel creator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 78,
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: palette.surfaceAlt,
              backgroundImage: creator.fullImageUrl.isNotEmpty
                  ? CachedNetworkImageProvider(creator.fullImageUrl)
                  : null,
              child: creator.fullImageUrl.isEmpty
                  ? Icon(Icons.person_rounded, color: palette.textMuted)
                  : null,
            ),
            const SizedBox(height: 6),
            Text(
              creator.name,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 11.5,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
