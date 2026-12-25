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
import '../../core/utils/persian_utils.dart';
import '../../core/utils/topic_taxonomy.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';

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
  bool _isPointerInside = false;
  bool _showSectionsTab = false;
  bool _topicsExpanded = false;
  String? _activeTopic;
  String? _activeSection;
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
          if (!mounted ||
              _isPointerInside ||
              _featuredCount <= 1 ||
              MediaQuery.disableAnimationsOf(context)) {
            return;
          }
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
    final isTwoColGrid = width >= 960;
    final isCompactRow = width <= 700;

    final magazinePosts = catalog.books
        .where((b) => b.category == 'magazine')
        .toList(growable: false);

    final featured = magazinePosts.take(3).toList(growable: false);
    _syncTimer(featured.length);

    final snippets = <String, WorkSnippet?>{};
    final tagsBySlug = <String, List<String>>{};
    final sectionBySlug = <String, String>{};
    for (final post in magazinePosts) {
      final s = ref.watch(workSnippetProvider(post.slug)).valueOrNull;
      snippets[post.slug] = s;
      if (s != null) {
        tagsBySlug[post.slug] = s.tags;
        sectionBySlug[post.slug] = s.section;
      }
    }

    final creatorNames = collectCreatorTagNames(catalog.books);
    final magTopics =
        buildMagazineTopics(magazinePosts, tagsBySlug, creatorNames);
    final magSections = buildMagazineSections(magazinePosts, sectionBySlug);

    final filteredPosts = magazinePosts.where((post) {
      if (_activeTopic != null) {
        final tags = tagsBySlug[post.slug] ?? const <String>[];
        return tags.any((t) => t.trim() == _activeTopic);
      }
      if (_activeSection != null) {
        final sec = (sectionBySlug[post.slug] ?? '').trim();
        final label = sec.isEmpty ? 'یادداشت' : sec;
        return label == _activeSection;
      }
      return true;
    }).toList(growable: false);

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
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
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
        ),
      );
    }

    Widget buildFeatureList() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < featured.length; i++) ...[
            Builder(
              builder: (context) {
                final featAuthor = featured[i].authorsPlain.isNotEmpty
                    ? featured[i].authorsPlain
                    : featured[i].author;
                return MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) {
                    if (_activeFeatureIdx != i) {
                      setState(() => _activeFeatureIdx = i);
                    }
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => context.push(
                      '/work/${featured[i].slug}',
                      extra: featured[i],
                    ),
                    child: AnimatedOpacity(
                      opacity: i == _activeFeatureIdx ? 1.0 : 0.5,
                      duration: const Duration(milliseconds: 400),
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
                            if (featAuthor.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                featAuthor,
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
                );
              },
            ),
            if (i < featured.length - 1)
              Divider(height: 1, color: palette.border),
          ],
        ],
      );
    }

    Widget buildArticlesList() {
      final activeLabel = _activeTopic ?? _activeSection;
      final heading = activeLabel != null
          ? '$activeLabel: ${PersianUtils.toPersianDigits(filteredPosts.length.toString())} اثر'
          : 'همه‌ی نوشته‌ها';

      Widget buildCard(WorkSummary post) {
        final snippet = snippets[post.slug];
        final displayAuthor =
            post.authorsPlain.isNotEmpty ? post.authorsPlain : post.author;
        final bylineParts = [
          if (displayAuthor.isNotEmpty) displayAuthor,
          if (post.translator.isNotEmpty) 'ترجمه‌ی ${post.translator}',
        ];
        final byline = bylineParts.join('، ');
        final excerpt = _cleanSummaryText(snippet?.summary ?? '');
        final thumbUrl = imageFor(post);

        return _HoverMagazineArticleRow(
          post: post,
          kicker: kickerFor(post),
          byline: byline,
          excerpt: excerpt,
          thumbUrl: thumbUrl,
          isFirst: true,
          isCompactRow: isCompactRow,
          isUnlocked: ownedSlugs.contains(post.slug),
          accessType: ownedAccessTypes[post.slug],
          onTap: () => context.push('/work/${post.slug}', extra: post),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 12),
            margin: const EdgeInsets.only(bottom: 18),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.border)),
            ),
            child: Text(
              heading,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 18.4,
                fontWeight: FontWeight.w700,
                color: palette.textSecondary,
              ),
            ),
          ),
          if (filteredPosts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'نوشته‌ای با این انتخاب پیدا نشد.',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14.5,
                  color: palette.textSecondary,
                ),
              ),
            )
          else if (isTwoColGrid)
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 20.0;
                final cardW = (constraints.maxWidth - gap) / 2;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final post in filteredPosts)
                      SizedBox(width: cardW, child: buildCard(post)),
                  ],
                );
              },
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < filteredPosts.length; i++) ...[
                  buildCard(filteredPosts[i]),
                  if (i < filteredPosts.length - 1)
                    const SizedBox(height: 14),
                ],
              ],
            ),
        ],
      );
    }

    Widget buildFilterCard() {
      final hasFilter = _activeTopic != null || _activeSection != null;
      final canExpandTopics = magTopics.length > 8;
      final visibleTopics = (!_topicsExpanded && canExpandTopics)
          ? magTopics.take(8).toList(growable: false)
          : magTopics;

      final resetButton = hasFilter
          ? OutlinedButton(
              onPressed: () => setState(() {
                _activeTopic = null;
                _activeSection = null;
              }),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: palette.border),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 34),
              ),
              child: Text(
                'نمایش همه‌ی نوشته‌ها',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textSecondary,
                ),
              ),
            )
          : null;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isCompactRow) ...[
            Row(
              children: [
                Expanded(
                  child: _MagTabPill(
                    label: 'موضوع‌ها',
                    active: !_showSectionsTab,
                    onTap: () => setState(() => _showSectionsTab = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MagTabPill(
                    label: 'دسته‌بندی‌ها',
                    active: _showSectionsTab,
                    onTap: () => setState(() => _showSectionsTab = true),
                  ),
                ),
              ],
            ),
            if (resetButton != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: resetButton,
              ),
            ],
          ] else
            Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 120),
                  child: _MagTabPill(
                    label: 'موضوع‌ها',
                    active: !_showSectionsTab,
                    onTap: () => setState(() => _showSectionsTab = false),
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 120),
                  child: _MagTabPill(
                    label: 'دسته‌بندی‌ها',
                    active: _showSectionsTab,
                    onTap: () => setState(() => _showSectionsTab = true),
                  ),
                ),
                const Spacer(),
                ?resetButton,
              ],
            ),
          const SizedBox(height: 12),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompactRow ? 16 : 22,
              vertical: isCompactRow ? 16 : 18,
            ),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
              border: Border.all(color: palette.border),
            ),
            child: !_showSectionsTab
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final item in visibleTopics)
                            _HoverTopicPill(
                              label:
                                  '${item.name}: ${PersianUtils.toPersianDigits(item.count.toString())} اثر',
                              active: _activeTopic == item.name,
                              onTap: () => setState(() {
                                _activeSection = null;
                                _activeTopic = _activeTopic == item.name
                                    ? null
                                    : item.name;
                              }),
                            ),
                        ],
                      ),
                      if (canExpandTopics) ...[
                        const SizedBox(height: 14),
                        Divider(height: 1, color: palette.border),
                        const SizedBox(height: 10),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: _MagTopicsMoreButton(
                            expanded: _topicsExpanded,
                            onTap: () => setState(
                              () => _topicsExpanded = !_topicsExpanded,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final sec in magSections)
                        _HoverTopicPill(
                          label:
                              '${sec.name}: ${PersianUtils.toPersianDigits(sec.count.toString())} اثر',
                          active: _activeSection == sec.name,
                          onTap: () => setState(() {
                            _activeTopic = null;
                            _activeSection = _activeSection == sec.name
                                ? null
                                : sec.name;
                          }),
                        ),
                    ],
                  ),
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
                      asbPageTopPadding(context, mobile: 22, desktop: 40),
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

                            // Framed Featured Stage (`.mag-feature--archive`)
                            if (featured.isNotEmpty) ...[
                              MouseRegion(
                                onEnter: (_) => _isPointerInside = true,
                                onExit: (_) => _isPointerInside = false,
                                child: Container(
                                  padding:
                                      EdgeInsets.all(isTwoColFeature ? 28 : 18),
                                  decoration: BoxDecoration(
                                    color: palette.surface,
                                    borderRadius: BorderRadius.circular(
                                      AsbSpacing.radiusLg,
                                    ),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: isTwoColFeature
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
                                            const SizedBox(height: 22),
                                            buildFeatureList(),
                                          ],
                                        ),
                                ),
                              ),
                              SizedBox(height: isTwoColFeature ? 28 : 20),
                            ],

                            // Full-width Filter Card (zero-jump 2-tab)
                            if (magTopics.isNotEmpty ||
                                magSections.isNotEmpty) ...[
                              buildFilterCard(),
                              SizedBox(height: isTwoColFeature ? 32 : 24),
                            ],

                            // Full-width Boxed Articles Grid
                            buildArticlesList(),
                          ],
                        ),
                      ),
                    ),
                  ),
      ),
    );
  }
}

class _HoverMagazineArticleRow extends StatefulWidget {
  const _HoverMagazineArticleRow({
    required this.post,
    required this.kicker,
    required this.byline,
    required this.excerpt,
    required this.thumbUrl,
    required this.isFirst,
    required this.isCompactRow,
    required this.isUnlocked,
    this.accessType,
    required this.onTap,
  });

  final WorkSummary post;
  final String kicker;
  final String byline;
  final String excerpt;
  final String thumbUrl;
  final bool isFirst;
  final bool isCompactRow;
  final bool isUnlocked;
  final String? accessType;
  final VoidCallback onTap;

  @override
  State<_HoverMagazineArticleRow> createState() =>
      _HoverMagazineArticleRowState();
}

class _HoverMagazineArticleRowState extends State<_HoverMagazineArticleRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final post = widget.post;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.all(widget.isCompactRow ? 16 : 20),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
            border: Border.all(
              color: _hovered ? AsbColors.ochre : palette.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.kicker,
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.84,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: AsbColors.ochre,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 160),
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: widget.isCompactRow ? 16.32 : 19.2,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                        color:
                            _hovered ? AsbColors.ochre : palette.textPrimary,
                      ),
                      child: Text(post.title),
                    ),
                    if (widget.byline.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        widget.byline,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.76,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    if (widget.excerpt.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      AsbFadingText(
                        widget.excerpt,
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
                          isUnlocked: widget.isUnlocked,
                          accessType: widget.accessType,
                          compact: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.thumbUrl.isNotEmpty) ...[
                SizedBox(width: widget.isCompactRow ? 14 : 20),
                SizedBox(
                  width: widget.isCompactRow ? 92 : 132,
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: ClipRRect(
                      borderRadius:
                          BorderRadius.circular(AsbSpacing.radiusMd),
                      child: Container(
                        color: palette.body,
                        child: CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: widget.thumbUrl,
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
      ),
    );
  }
}

class _MagTabPill extends StatelessWidget {
  const _MagTabPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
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
          color: active
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? AsbColors.ochre : palette.border,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: active ? AsbColors.ochre : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _MagTopicsMoreButton extends StatefulWidget {
  const _MagTopicsMoreButton({
    required this.expanded,
    required this.onTap,
  });

  final bool expanded;
  final VoidCallback onTap;

  @override
  State<_MagTopicsMoreButton> createState() => _MagTopicsMoreButtonState();
}

class _MagTopicsMoreButtonState extends State<_MagTopicsMoreButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = (widget.expanded || _hovered)
        ? AsbColors.ochre
        : palette.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.expanded ? 'نمایش کم‌تر' : 'همه',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
              const SizedBox(width: 5),
              AnimatedRotation(
                turns: widget.expanded ? 0.25 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: AsbSvgIcon(
                  AsbIcons.viewAllArrow,
                  size: 13,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HoverTopicPill extends StatefulWidget {
  const _HoverTopicPill({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_HoverTopicPill> createState() => _HoverTopicPillState();
}

class _HoverTopicPillState extends State<_HoverTopicPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final highlight = widget.active || _hovered;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13.6, vertical: 6.5),
          decoration: BoxDecoration(
            color: widget.active
                ? AsbColors.ochre.withValues(alpha: 0.12)
                : palette.body,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: highlight ? AsbColors.ochre : palette.border,
            ),
          ),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 180),
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.12,
              fontWeight: widget.active ? FontWeight.w600 : FontWeight.w400,
              color: highlight ? AsbColors.ochre : palette.textSecondary,
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}
