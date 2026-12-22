import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_tag_works_sheet.dart';

final _htmlTagStripRe = RegExp(r'<[^>]+>');

String _cleanSummaryText(String raw) {
  if (raw.isEmpty) return '';
  return raw
      .replaceAll(_htmlTagStripRe, ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&zwnj;', '\u200C')
      .replaceAll('&laquo;', '«')
      .replaceAll('&raquo;', '»')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Editorial archive page for «مجله‌ی اسب» mirrored 1:1 from
/// `templates/index_template.html:103-123, 286-369`,
/// `css/src/31-magazine-pages.css:16-176`,
/// `css/src/32-home-sections.css:428-737`, and
/// `js/src/26-magazine-feature-image-swap.js`.
class MagazineArchiveScreen extends ConsumerStatefulWidget {
  const MagazineArchiveScreen({super.key});

  @override
  ConsumerState<MagazineArchiveScreen> createState() =>
      _MagazineArchiveScreenState();
}

class _MagazineArchiveScreenState extends ConsumerState<MagazineArchiveScreen> {
  int _activeFeatureIdx = 0;
  int _featuredCount = 0;
  Timer? _featureTimer;

  @override
  void dispose() {
    _featureTimer?.cancel();
    super.dispose();
  }

  void _syncTimer(int count) {
    if (_featuredCount == count) return;
    _featuredCount = count;
    _featureTimer?.cancel();
    if (_activeFeatureIdx >= count && count > 0) {
      _activeFeatureIdx = 0;
    }
    if (count > 1) {
      _featureTimer = Timer.periodic(
        const Duration(milliseconds: 4500),
        (_) {
          if (!mounted || _featuredCount <= 1) return;
          setState(() {
            _activeFeatureIdx = (_activeFeatureIdx + 1) % _featuredCount;
          });
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final ownedSlugs =
        ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final ownedAccessTypes =
        ref.watch(ownedAccessTypesProvider).valueOrNull ??
            const <String, String>{};
    final width = MediaQuery.sizeOf(context).width;
    final isWideMasthead = width >= 700;
    final isTwoColFeature = width >= 860;
    final isTwoColBody = width >= 900;
    final isCompactRow = width <= 700;

    final magazinePosts = catalog.books
        .where((b) => b.category == 'magazine')
        .toList(growable: false);

    final featured = magazinePosts.take(3).toList(growable: false);
    _syncTimer(featured.length);

    final snippets = <String, WorkSnippet?>{};
    for (final post in magazinePosts) {
      snippets[post.slug] =
          ref.watch(workSnippetProvider(post.slug)).valueOrNull;
    }

    final topics = <String>[];
    final seenTopics = <String>{};
    for (final post in magazinePosts) {
      final snippet = snippets[post.slug];
      if (snippet == null) continue;
      for (final t in snippet.tags) {
        final trimmed = t.trim();
        if (trimmed.isNotEmpty && seenTopics.add(trimmed)) {
          topics.add(trimmed);
        }
      }
    }

    String kickerFor(WorkSummary post) {
      final s = snippets[post.slug];
      if (s != null && s.section.isNotEmpty) return s.section;
      if (s != null && s.tags.isNotEmpty) return s.tags.first;
      return 'یادداشت';
    }

    String imageFor(WorkSummary post) {
      final s = snippets[post.slug];
      if (s != null && s.fullImageUrl.isNotEmpty) return s.fullImageUrl;
      return post.fullCoverUrl;
    }

    Widget buildFeatureStage() {
      final activePost = featured[_activeFeatureIdx];
      return GestureDetector(
        onTap: () => context.push('/work/${activePost.slug}', extra: activePost),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
            child: Container(
              color: palette.surface,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  for (var i = 0; i < featured.length; i++)
                    AnimatedOpacity(
                      opacity: i == _activeFeatureIdx ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 450),
                      curve: Curves.ease,
                      child: imageFor(featured[i]).isNotEmpty
                          ? CachedNetworkImage(
                              cacheManager: AsbImageCacheManager.instance,
                              imageUrl: imageFor(featured[i]),
                              fit: BoxFit.cover,
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget buildFeatureList() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < featured.length; i++) ...[
            AnimatedOpacity(
              opacity: i == _activeFeatureIdx ? 1.0 : 0.5,
              duration: const Duration(milliseconds: 400),
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: () => context.push(
                  '/work/${featured[i].slug}',
                  extra: featured[i],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        kickerFor(featured[i]),
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.84,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                          color: AsbColors.ochre,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        featured[i].title,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: isTwoColFeature ? 23.2 : 19.2,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (featured[i].author.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          featured[i].author,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.76,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (i < featured.length - 1)
              Divider(height: 1, color: palette.border),
          ],
        ],
      );
    }

    Widget buildArticlesList() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: Text(
              'همه‌ی نوشته‌ها',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 18.4,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
            ),
          ),
          for (var i = 0; i < magazinePosts.length; i++) ...[
            Builder(
              builder: (context) {
                final post = magazinePosts[i];
                final snippet = snippets[post.slug];
                final bylineParts = [
                  if (post.author.isNotEmpty) post.author,
                  if (post.translator.isNotEmpty) 'ترجمه‌ی ${post.translator}',
                ];
                final byline = bylineParts.join('، ');
                final excerpt = _cleanSummaryText(snippet?.summary ?? '');
                final thumbUrl = imageFor(post);

                return InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => context.push('/work/${post.slug}', extra: post),
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: i == 0 ? 18 : (isCompactRow ? 14 : 32),
                      bottom: isCompactRow ? 14 : 32,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                kickerFor(post),
                                style: const TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11.84,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                  color: AsbColors.ochre,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                post.title,
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: isCompactRow ? 16.32 : 24.0,
                                  fontWeight: FontWeight.w700,
                                  height: 1.45,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (byline.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  byline,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13.76,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                              if (excerpt.isNotEmpty) ...[
                                const SizedBox(height: 7),
                                AsbFadingText(
                                  excerpt,
                                  maxLines: 2,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.primary,
                                    fontSize: 13.44,
                                    height: 1.65,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                              if (post.isPremium && !post.isUpcoming) ...[
                                const SizedBox(height: 10),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: AsbAccessPill(
                                    work: post,
                                    isUnlocked: ownedSlugs.contains(post.slug),
                                    accessType: ownedAccessTypes[post.slug],
                                    compact: true,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (thumbUrl.isNotEmpty) ...[
                          SizedBox(width: isCompactRow ? 18 : 32),
                          SizedBox(
                            width: isCompactRow ? 92 : 150,
                            child: AspectRatio(
                              aspectRatio: 4 / 3,
                              child: ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(AsbSpacing.radiusMd),
                                child: Container(
                                  color: palette.surface,
                                  child: CachedNetworkImage(
                                    cacheManager: AsbImageCacheManager.instance,
                                    imageUrl: thumbUrl,
                                    fit: BoxFit.cover,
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
            ),
            if (i < magazinePosts.length - 1)
              Divider(height: 1, color: palette.border),
          ],
        ],
      );
    }

    Widget buildTopicsAside() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 11),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: Text(
              'موضوع‌ها',
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 16.8,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final topic in topics)
                InkWell(
                  mouseCursor: SystemMouseCursors.click,
                  onTap: () => showAsbTagWorksSheet(
                    context,
                    ref,
                    tag: topic,
                    allBooks: catalog.books,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13.6,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      topic,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(
        context,
        showBack: true,
        onLogoTap: () => context.go('/'),
      ),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: catalog.isInitialLoading && magazinePosts.isEmpty
            ? const Center(
                child: CircularProgressIndicator(color: AsbColors.ochre),
              )
            : magazinePosts.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      top: asbDesktopHeaderTopInset(context),
                    ),
                    children: [
                      const SizedBox(height: 80),
                      Center(
                        child: Text(
                          'مطلبی در این بخش ثبت نشده است.',
                          style: TextStyle(color: palette.textMuted),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      18,
                      22 + asbDesktopHeaderTopInset(context),
                      18,
                      AsbSpacing.screenBottomClearance,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Masthead (`.mag-masthead`)
                            Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    AsbSvgIcon(
                                      AsbIcons.magazine,
                                      size: isWideMasthead ? 30 : 24,
                                      color: AsbColors.ochre,
                                    ),
                                    const SizedBox(width: 12),
                                    Flexible(
                                      child: Text(
                                        'مجله‌ی اسب',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontFamily: AsbFonts.display,
                                          fontSize:
                                              isWideMasthead ? 48.0 : 30.4,
                                          fontWeight: FontWeight.w700,
                                          color: palette.textPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 14.4,
                                    color: palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                AsbThreeDotRule(
                                  width: isWideMasthead ? 300 : 220,
                                ),
                              ],
                            ),
                            SizedBox(height: isWideMasthead ? 48 : 32),

                            // Featured Stage (`.mag-feature`)
                            if (featured.isNotEmpty) ...[
                              isTwoColFeature
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          flex: 100,
                                          child: buildFeatureStage(),
                                        ),
                                        const SizedBox(width: 48),
                                        Expanded(
                                          flex: 105,
                                          child: buildFeatureList(),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        buildFeatureStage(),
                                        const SizedBox(height: 24),
                                        buildFeatureList(),
                                      ],
                                    ),
                              // Gold gradient rule (`.mag-feature::after`)
                              Container(
                                margin:
                                    const EdgeInsets.only(top: 28, bottom: 32),
                                height: 1,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      AsbColors.ochre.withValues(alpha: 0.0),
                                      const Color(0x8CE2B02A),
                                      AsbColors.ochre.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                            ],

                            // Body: All Articles + Topics Aside (`.mag-body`)
                            isTwoColBody
                                ? Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: buildArticlesList()),
                                      if (topics.isNotEmpty) ...[
                                        const SizedBox(width: 56),
                                        SizedBox(
                                          width: 240,
                                          child: buildTopicsAside(),
                                        ),
                                      ],
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      buildArticlesList(),
                                      if (topics.isNotEmpty) ...[
                                        const SizedBox(height: 36),
                                        buildTopicsAside(),
                                      ],
                                    ],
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
