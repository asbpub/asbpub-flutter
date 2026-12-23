import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/creator_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_desktop_share_helper.dart';
import '../../shared/widgets/asb_toast.dart';

/// Craft order ranking mirrored from `asbpub/build.py:CREATOR_ROLES`.
const kAsbCreatorRoleOrder = <String>[
  'نویسنده',
  'مترجم',
  'ویراستار',
  'طراح جلد',
];

class CreatorRoleCount {
  const CreatorRoleCount({required this.role, required this.count});

  final String role;
  final int count;
}

class CreatorPortfolioEntry {
  const CreatorPortfolioEntry({
    required this.ref,
    required this.roles,
    required this.roleLabel,
    required this.byline,
  });

  final CreatorWorkRef ref;
  final List<String> roles;
  final String roleLabel;
  final String byline;

  bool get isCoauthor => byline.isNotEmpty && roles.contains('نویسنده');

  String get bylineLabel => byline.isEmpty
      ? ''
      : (isCoauthor ? 'نوشته‌ی مشترک با $byline' : 'نوشته‌ی $byline');
}

class CreatorPortfolioData {
  const CreatorPortfolioData({
    required this.entries,
    required this.roleCounts,
  });

  final List<CreatorPortfolioEntry> entries;
  final List<CreatorRoleCount> roleCounts;
}

/// Ports `asbpub/build.py:build_creator_portfolio` verbatim:
/// merges a creator's four role lists by work URL/slug, drops the creator's
/// own name from the co-author byline, preserves newest-first ordering, and
/// sorts role counts busiest-craft first.
CreatorPortfolioData buildCreatorPortfolio(
  CreatorModel creator,
  List<WorkSummary> catalogBooks,
) {
  final bySlugIndex = <String, int>{};
  final bySlugBook = <String, WorkSummary>{};
  for (var i = 0; i < catalogBooks.length; i++) {
    final b = catalogBooks[i];
    if (b.slug.isNotEmpty) {
      bySlugIndex[b.slug] = i;
      bySlugBook[b.slug] = b;
    }
  }

  final roleLists = <(String, List<CreatorWorkRef>)>[
    ('نویسنده', creator.authoredWorks),
    ('مترجم', creator.translatedWorks),
    ('ویراستار', creator.editedWorks),
    ('طراح جلد', creator.designedWorks),
  ];

  final merged = <String, _MutablePortfolioRow>{};
  var seq = 0;
  for (final (role, list) in roleLists) {
    for (final work in list) {
      final key = work.url.isNotEmpty
          ? work.url
          : (work.slug.isNotEmpty ? work.slug : work.title);
      final existing = merged[key];
      if (existing != null) {
        if (!existing.roles.contains(role)) {
          existing.roles.add(role);
        }
        continue;
      }

      final book = bySlugBook[work.slug];
      final me = creator.name.trim();
      final sourceList = work.authorList.isNotEmpty
          ? work.authorList
          : (book != null && book.authorList.isNotEmpty
              ? book.authorList
              : const <String>[]);
      final parts = (sourceList.isNotEmpty
              ? sourceList
              : ((book?.authorsPlain ?? '').trim().isNotEmpty
                      ? book!.authorsPlain
                      : (work.authorsPlain.trim().isNotEmpty
                          ? work.authorsPlain
                          : (book?.author ?? '')))
                  .split(RegExp(r'[،,]')))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != me)
          .toList(growable: false);
      final resolvedRef = (work.cover.isEmpty && book != null && book.cover.isNotEmpty)
          ? CreatorWorkRef(
              slug: work.slug,
              title: work.title,
              url: work.url,
              cover: book.cover,
              category: work.category.isNotEmpty ? work.category : book.category,
              authorsPlain: work.authorsPlain.isNotEmpty
                  ? work.authorsPlain
                  : book.authorsPlain,
              authorList: work.authorList.isNotEmpty
                  ? work.authorList
                  : book.authorList,
              isPremium: work.isPremium,
              price: work.price,
            )
          : work;
      merged[key] = _MutablePortfolioRow(
        ref: resolvedRef,
        roles: <String>[role],
        byline: parts.join('، '),
        catalogRank: bySlugIndex[work.slug] ?? 999999,
        insertionRank: seq++,
      );
    }
  }

  final sortedRows = merged.values.toList()
    ..sort((a, b) {
      final cmp = a.catalogRank.compareTo(b.catalogRank);
      return cmp != 0 ? cmp : a.insertionRank.compareTo(b.insertionRank);
    });

  final entries = sortedRows
      .map(
        (r) => CreatorPortfolioEntry(
          ref: r.ref,
          roles: List<String>.unmodifiable(r.roles),
          roleLabel: r.roles.join(' · '),
          byline: r.byline,
        ),
      )
      .toList(growable: false);

  final counts = <CreatorRoleCount>[
    for (final (role, list) in roleLists)
      if (list.isNotEmpty) CreatorRoleCount(role: role, count: list.length),
  ]..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      if (byCount != 0) return byCount;
      return kAsbCreatorRoleOrder
          .indexOf(a.role)
          .compareTo(kAsbCreatorRoleOrder.indexOf(b.role));
    });

  return CreatorPortfolioData(entries: entries, roleCounts: counts);
}

class _MutablePortfolioRow {
  _MutablePortfolioRow({
    required this.ref,
    required this.roles,
    required this.byline,
    required this.catalogRank,
    required this.insertionRank,
  });

  final CreatorWorkRef ref;
  final List<String> roles;
  final String byline;
  final int catalogRank;
  final int insertionRank;
}

/// Shared unified ochre-outline craft pill (`07-creators.css:218-241`).
class _CreatorRoleBadge extends StatelessWidget {
  const _CreatorRoleBadge({
    required this.label,
    this.large = false,
  });

  final String label;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFF0C24A) : palette.foldForeground;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 14 : 10,
        vertical: large ? 5 : 2,
      ),
      decoration: BoxDecoration(
        color: const Color(0x1AD49A00),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x42D49A00)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: large ? 13 : 11.2,
          fontWeight: FontWeight.w600,
          height: 1.5,
          color: fg,
        ),
      ),
    );
  }
}

/// Creators Directory (`/creators`) mirrored 1:1 from
/// `creators_index_template.html`, `07-creators.css:1-241`, and `43b-creators-filter.js`.
class CreatorsDirectoryScreen extends ConsumerStatefulWidget {
  const CreatorsDirectoryScreen({super.key});

  @override
  ConsumerState<CreatorsDirectoryScreen> createState() =>
      _CreatorsDirectoryScreenState();
}

class _CreatorsDirectoryScreenState
    extends ConsumerState<CreatorsDirectoryScreen> {
  String _selectedCraft = 'all'; // 'all' | 'نویسنده' | 'مترجم'

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final creators = catalog.creators;

    final team = creators
        .where((c) => c.roles.any((r) => r != 'نویسنده'))
        .toList(growable: false);
    final writers = creators
        .where((c) => c.roles.every((r) => r == 'نویسنده'))
        .toList(growable: false);
    final filtered = _selectedCraft == 'all'
        ? const <CreatorModel>[]
        : creators
            .where((c) => c.roles.contains(_selectedCraft))
            .toList(growable: false);

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: creators.isEmpty
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  top: asbDesktopHeaderTopInset(context),
                ),
                children: [
                  const SizedBox(height: 140),
                  Center(
                    child: Text(
                      'فهرست پدیدآورندگان هنوز بارگذاری نشده است.',
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                ],
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  asbCenteredHorizontalPadding(
                    MediaQuery.sizeOf(context).width,
                  ),
                  asbPageTopPadding(context, mobile: 18, desktop: 40),
                  asbCenteredHorizontalPadding(
                    MediaQuery.sizeOf(context).width,
                  ),
                  AsbSpacing.screenBottomClearance,
                ),
              children: [
                // `.page-header`
                Row(
                  children: [
                    const AsbSvgIcon(
                      AsbIcons.creators,
                      size: 25,
                      color: AsbColors.ochre,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'پدیدآورندگان نشر اسب',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(height: 2, color: AsbColors.ochre),
                const SizedBox(height: 16),

                // `.creators-filter` (`43b-creators-filter.js`)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (value, label) in const [
                      ('all', 'همه'),
                      ('نویسنده', 'نویسنده'),
                      ('مترجم', 'مترجم'),
                    ])
                      _CreatorFilterChip(
                        label: label,
                        selected: _selectedCraft == value,
                        onTap: () => setState(() => _selectedCraft = value),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final maxW = constraints.maxWidth;
                    final cols = maxW >= 900
                        ? 4
                        : maxW >= 600
                            ? 3
                            : 2;
                    final colGap = maxW >= 900 ? 24.0 : 16.0;
                    final cardW =
                        ((maxW - colGap * (cols - 1)) / cols).floorToDouble();
                    final avatarSize = maxW >= 768 ? 140.0 : 110.0;

                    Widget buildCenteredGrid(List<CreatorModel> group) {
                      return SizedBox(
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: colGap,
                          runSpacing: maxW >= 900 ? 40.0 : 32.0,
                          children: [
                            for (final c in group)
                              SizedBox(
                                width: cardW,
                                child: _CreatorDirectoryCard(
                                  creator: c,
                                  avatarSize: avatarSize,
                                  onTap: () => context.push('/creators/${c.slug}'),
                                ),
                              ),
                          ],
                        ),
                      );
                    }

                    if (_selectedCraft != 'all') {
                      return buildCenteredGrid(filtered);
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (team.isNotEmpty) ...[
                          const _CreatorsGroupHeading(title: 'همکاران نشر'),
                          const SizedBox(height: 18),
                          buildCenteredGrid(team),
                        ],
                        if (writers.isNotEmpty) ...[
                          if (team.isNotEmpty) const SizedBox(height: 28),
                          const _CreatorsGroupHeading(title: 'نویسندگان'),
                          const SizedBox(height: 18),
                          buildCenteredGrid(writers),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
      ),
    );
  }
}

class _CreatorFilterChip extends StatelessWidget {
  const _CreatorFilterChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AsbColors.ochre : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AsbColors.ochre : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: selected ? const Color(0xFF1A1408) : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CreatorsGroupHeading extends StatelessWidget {
  const _CreatorsGroupHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            height: 1,
            color: palette.border,
          ),
        ),
      ],
    );
  }
}

class _CreatorDirectoryCard extends StatelessWidget {
  const _CreatorDirectoryCard({
    required this.creator,
    required this.avatarSize,
    required this.onTap,
  });

  final CreatorModel creator;
  final double avatarSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final trimmed = creator.name.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0] : 'ا';

    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: avatarSize,
              height: avatarSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.surfaceHover,
                border: Border.all(color: palette.surface, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipOval(
                child: creator.fullImageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: AsbImageCacheManager.instance,
                        imageUrl: creator.fullImageUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => _AvatarInitialFallback(
                          initial: initial,
                          fontSize: avatarSize >= 130 ? 44 : 36,
                        ),
                        errorWidget: (_, _, _) => _AvatarInitialFallback(
                          initial: initial,
                          fontSize: avatarSize >= 130 ? 44 : 36,
                        ),
                      )
                    : _AvatarInitialFallback(
                        initial: initial,
                        fontSize: avatarSize >= 130 ? 44 : 36,
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              creator.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
                height: 1.4,
              ),
            ),
            if (creator.roles.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final role in creator.roles)
                    _CreatorRoleBadge(label: role),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AvatarInitialFallback extends StatelessWidget {
  const _AvatarInitialFallback({
    required this.initial,
    required this.fontSize,
  });

  final String initial;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return ColoredBox(
      color: palette.surfaceHover,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            initial,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              height: 1.0,
              color: AsbColors.ochre,
            ),
          ),
        ),
      ),
    );
  }
}

/// Creator Profile (`/creators/:slug`) mirrored 1:1 from
/// `creator_profile_template.html`, `07-creators.css:243-903`,
/// `43-creator-portfolio.js`, and `43a-creator-bio.js`.
class CreatorProfileScreen extends ConsumerStatefulWidget {
  const CreatorProfileScreen({super.key, required this.creatorSlug});

  final String creatorSlug;

  @override
  ConsumerState<CreatorProfileScreen> createState() =>
      _CreatorProfileScreenState();
}

class _CreatorProfileScreenState extends ConsumerState<CreatorProfileScreen> {
  static const int _portfolioCap = 8;

  String _activeRole = 'all';
  bool _unfolded = false;
  bool _bioExpanded = false;

  @override
  void didUpdateWidget(covariant CreatorProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.creatorSlug != oldWidget.creatorSlug) {
      _activeRole = 'all';
      _unfolded = false;
      _bioExpanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;

    CreatorModel? creator;
    for (final c in catalog.creators) {
      if (c.slug == widget.creatorSlug) {
        creator = c;
        break;
      }
    }

    if (creator == null) {
      return Scaffold(
        appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
        body: Center(
          child: Text(
            'پروفایل پدیدآورنده پیدا نشد.',
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: palette.textMuted,
            ),
          ),
        ),
      );
    }

    final currentCreator = creator;
    final portfolioData =
        buildCreatorPortfolio(currentCreator, catalog.books);
    final bioPlain = _formatBioHtml(currentCreator.bioHtml);
    final matching = _activeRole == 'all'
        ? portfolioData.entries
        : portfolioData.entries
            .where((e) => e.roles.contains(_activeRole))
            .toList(growable: false);
    final limit = _unfolded
        ? matching.length
        : (_portfolioCap < matching.length ? _portfolioCap : matching.length);
    final visibleEntries = matching.take(limit).toList(growable: false);
    final remainingCount = matching.length - _portfolioCap;

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: LayoutBuilder(
        builder: (context, outerConstraints) {
          final isPhoneHero = outerConstraints.maxWidth <= 640;
          final isTablet = outerConstraints.maxWidth <= 768;
          final isPortfolioTwoCol = outerConstraints.maxWidth >= 700;

          final horizontalPad = outerConstraints.maxWidth > 1040
              ? (outerConstraints.maxWidth - 1000) / 2
              : 18.0;

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPad,
              asbPageTopPadding(context, mobile: 18, desktop: 40),
              horizontalPad,
              AsbSpacing.screenBottomClearance,
            ),
            children: [
              _CreatorHeroCard(
                creator: currentCreator,
                bioText: bioPlain,
                isPhone: isPhoneHero,
                bioExpanded: _bioExpanded,
                onToggleBio: () => setState(() => _bioExpanded = !_bioExpanded),
              ),
              const SizedBox(height: 24),

              // Role Tabs (`43-creator-portfolio.js`)
              if (portfolioData.roleCounts.length > 1) ...[
                Container(
                  padding: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: palette.border),
                    ),
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _PortfolioRoleTab(
                          label: 'همه‌ی آثار',
                          count: portfolioData.entries.length,
                          selected: _activeRole == 'all',
                          onTap: () => setState(() {
                            _activeRole = 'all';
                            _unfolded = false;
                          }),
                        ),
                        for (final rc in portfolioData.roleCounts) ...[
                          const SizedBox(width: 6),
                          _PortfolioRoleTab(
                            label: rc.role,
                            count: rc.count,
                            selected: _activeRole == rc.role,
                            onTap: () => setState(() {
                              _activeRole = rc.role;
                              _unfolded = false;
                            }),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],

              // Unified Row-Card Grid (`.cp-grid` & `.cp-card`)
              if (matching.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 34,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    'هنوز اثری در این بخش منتشر نشده‌است.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14.5,
                      color: palette.textSecondary,
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, gridConstraints) {
                    const gap = 14.0;
                    final cols = isPortfolioTwoCol ? 2 : 1;
                    final cardW =
                        (gridConstraints.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final entry in visibleEntries)
                          SizedBox(
                            width: cols == 1 ? double.infinity : cardW,
                            child: _CreatorPortfolioRowCard(
                              entry: entry,
                              compact: isTablet,
                              showRolePill: _activeRole == 'all',
                              onTap: () =>
                                  context.push('/work/${entry.ref.slug}'),
                            ),
                          ),
                      ],
                    );
                  },
                ),

              // `.cp-more` fold pill when > 8 works
              if (matching.length > _portfolioCap) ...[
                const SizedBox(height: 24),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () => setState(() => _unfolded = !_unfolded),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: palette.border),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _unfolded
                                    ? 'نمایش کم‌تر'
                                    : 'نمایش همه‌ی آثار (${PersianUtils.toPersianDigits(remainingCount)} اثر دیگر)',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              AnimatedRotation(
                                turns: _unfolded ? 0.5 : 0.0,
                                duration: const Duration(milliseconds: 200),
                                child: AsbSvgIcon(
                                  AsbIcons.chevronDown,
                                  size: 15,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
        ),
      ),
    );
  }

  static String _formatBioHtml(String html) {
    if (html.trim().isEmpty) return '';
    return html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&zwnj;', '\u200c')
        .replaceAll('&amp;', '&')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}

class _CreatorHeroCard extends StatelessWidget {
  const _CreatorHeroCard({
    required this.creator,
    required this.bioText,
    required this.isPhone,
    required this.bioExpanded,
    required this.onToggleBio,
  });

  final CreatorModel creator;
  final String bioText;
  final bool isPhone;
  final bool bioExpanded;
  final VoidCallback onToggleBio;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final trimmed = creator.name.trim();
    final initial = trimmed.isNotEmpty ? trimmed[0] : 'ا';
    final avatarOuter = isPhone ? 108.0 : 148.0;

    final avatar = Container(
      width: avatarOuter,
      height: avatarOuter,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: SweepGradient(
          startAngle: 200 * 3.14159 / 180,
          colors: [
            AsbColors.ochre,
            palette.border,
            AsbColors.ochre,
          ],
        ),
      ),
      child: ClipOval(
        child: creator.fullImageUrl.isNotEmpty
            ? CachedNetworkImage(
                cacheManager: AsbImageCacheManager.instance,
                imageUrl: creator.fullImageUrl,
                fit: BoxFit.cover,
                placeholder: (_, _) => _AvatarInitialFallback(
                  initial: initial,
                  fontSize: isPhone ? 36 : 48,
                ),
                errorWidget: (_, _, _) => _AvatarInitialFallback(
                  initial: initial,
                  fontSize: isPhone ? 36 : 48,
                ),
              )
            : _AvatarInitialFallback(
                initial: initial,
                fontSize: isPhone ? 36 : 48,
              ),
      ),
    );

    final socialLinks = _collectSocialButtons(creator.socials);

    final bioSection = bioText.isEmpty
        ? const SizedBox.shrink()
        : LayoutBuilder(
            builder: (context, bioConstraints) {
              final bioStyle = TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: isPhone ? 15.0 : 16.0,
                height: 1.9,
                color: palette.textPrimary.withValues(alpha: 0.9),
              );
              final textAvailW = (bioConstraints.maxWidth - 16).clamp(80.0, 900.0);
              final tp = TextPainter(
                text: TextSpan(text: bioText, style: bioStyle),
                textDirection: TextDirection.rtl,
              )..layout(maxWidth: textAvailW);
              final lineCount = tp.computeLineMetrics().length;
              final needsFold = isPhone && lineCount > 6;

              final bioBox = Container(
                width: double.infinity,
                padding: EdgeInsetsDirectional.only(start: isPhone ? 14 : 18),
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(
                      color: AsbColors.ochre.withValues(alpha: 0.35),
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  bioText,
                  textAlign: TextAlign.start,
                  maxLines: (needsFold && !bioExpanded) ? 6 : null,
                  overflow: (needsFold && !bioExpanded)
                      ? TextOverflow.clip
                      : TextOverflow.visible,
                  style: bioStyle,
                ),
              );

              final foldedBio = AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: (needsFold && !bioExpanded)
                    ? ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0.0, 0.70, 1.0],
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                        ).createShader(bounds),
                        blendMode: BlendMode.dstIn,
                        child: bioBox,
                      )
                    : bioBox,
              );

              return Column(
                crossAxisAlignment:
                    isPhone ? CrossAxisAlignment.center : CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 1,
                    width: double.infinity,
                    margin: EdgeInsets.symmetric(vertical: isPhone ? 16 : 20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isPhone
                            ? [
                                Colors.transparent,
                                palette.border,
                                palette.border,
                                Colors.transparent,
                              ]
                            : [
                                Colors.transparent,
                                palette.border,
                              ],
                      ),
                    ),
                  ),
                  foldedBio,
                  if (needsFold) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: onToggleBio,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              bioExpanded ? 'بستن' : 'ادامه',
                              style: const TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AsbColors.ochre,
                              ),
                            ),
                            const SizedBox(width: 4),
                            AnimatedRotation(
                              turns: bioExpanded ? 0.5 : 0.0,
                              duration: const Duration(milliseconds: 200),
                              child: const AsbSvgIcon(
                                AsbIcons.chevronDown,
                                size: 19,
                                color: AsbColors.ochre,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          );

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Top fading ochre line (`profile-header::before`)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Opacity(
              opacity: 0.8,
              child: Container(
                height: 2,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    stops: [0.0, 0.35, 0.65, 1.0],
                    colors: [
                      Colors.transparent,
                      AsbColors.ochre,
                      AsbColors.ochre,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Faint house horse watermark (`profile-header::after`)
          PositionedDirectional(
            bottom: isPhone ? -12 : -24,
            end: isPhone ? -12 : 20,
            child: IgnorePointer(
              child: SvgPicture.asset(
                'assets/images/favicon.svg',
                width: isPhone ? 120 : 168,
                height: isPhone ? 120 : 168,
                colorFilter: ColorFilter.mode(
                  (Theme.of(context).brightness == Brightness.dark
                          ? AsbColors.brandCream
                          : AsbColors.charcoalMain)
                      .withValues(alpha: isPhone ? 0.045 : 0.055),
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
          Padding(
            padding: isPhone
                ? const EdgeInsets.fromLTRB(20, 26, 20, 24)
                : const EdgeInsets.fromLTRB(36, 32, 36, 32),
            child: isPhone
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      avatar,
                      const SizedBox(height: 16),
                      Text(
                        creator.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (creator.roles.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            for (final r in creator.roles)
                              _CreatorRoleBadge(label: r, large: true),
                          ],
                        ),
                      ],
                      if (socialLinks.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: socialLinks,
                        ),
                      ],
                      bioSection,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          avatar,
                          if (socialLinks.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: socialLinks,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(width: 32),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              creator.name,
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                                color: palette.textPrimary,
                              ),
                            ),
                            if (creator.roles.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final r in creator.roles)
                                    _CreatorRoleBadge(label: r, large: true),
                                ],
                              ),
                            ],
                            bioSection,
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          PositionedDirectional(
            top: isPhone ? 12 : 16,
            end: isPhone ? 12 : 16,
            child: Tooltip(
              message: 'اشتراک‌گذاری صفحه‌ی پدیدآورنده',
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                key: const ValueKey<String>('creator_share_btn'),
                onTap: () => _openCreatorShareSheet(context, creator),
                customBorder: const CircleBorder(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.surfaceHover,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.border),
                  ),
                  alignment: Alignment.center,
                  child: AsbSvgIcon(
                    AsbIcons.share,
                    size: 17,
                    color: palette.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _collectSocialButtons(Map<String, String> socials) {
    final entries = <(String, String, String)>[
      if ((socials['website'] ?? '').isNotEmpty)
        (socials['website']!, AsbIcons.globe, 'وب‌سایت'),
      if ((socials['x'] ?? socials['twitter'] ?? '').isNotEmpty)
        ((socials['x'] ?? socials['twitter'])!, AsbIcons.xTwitter, 'ایکس'),
      if ((socials['telegram'] ?? '').isNotEmpty)
        (socials['telegram']!, AsbIcons.telegram, 'تلگرام'),
      if ((socials['instagram'] ?? '').isNotEmpty)
        (socials['instagram']!, AsbIcons.instagram, 'اینستاگرام'),
      if ((socials['facebook'] ?? '').isNotEmpty)
        (socials['facebook']!, AsbIcons.facebook, 'فیسبوک'),
      if ((socials['goodreads'] ?? '').isNotEmpty)
        (socials['goodreads']!, AsbIcons.goodreads, 'گودریدز'),
      if ((socials['linkedin'] ?? '').isNotEmpty)
        (socials['linkedin']!, AsbIcons.linkedin, 'لینکدین'),
    ];
    return [
      for (final (url, iconSvg, tooltip) in entries)
        _SocialCircleButton(url: url, svgIcon: iconSvg, tooltip: tooltip),
    ];
  }
}

class _SocialCircleButton extends StatelessWidget {
  const _SocialCircleButton({
    required this.url,
    required this.svgIcon,
    required this.tooltip,
  });

  final String url;
  final String svgIcon;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: () {
          final uri = Uri.tryParse(url);
          if (uri != null &&
              const {'http', 'https', 'mailto'}.contains(uri.scheme.toLowerCase())) {
            launchUrl(uri, mode: LaunchMode.externalApplication);
          }
        },
        customBorder: const CircleBorder(),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: palette.surfaceHover,
            shape: BoxShape.circle,
            border: Border.all(color: palette.border),
          ),
          alignment: Alignment.center,
          child: AsbSvgIcon(svgIcon, size: 17, color: palette.textSecondary),
        ),
      ),
    );
  }
}

void _openCreatorShareSheet(BuildContext context, CreatorModel creator) {
  final cleanUrl = 'https://www.asbpub.org/creators/${creator.slug}';
  final caption = 'صفحه‌ی ${creator.name} در نشر اسب:';
  final encodedUrl = Uri.encodeComponent(cleanUrl);
  final encodedSentence = Uri.encodeComponent(caption);
  final palette = context.asb;

  showDialog<void>(
    context: context,
    useRootNavigator: true,
    builder: (dlgCtx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: palette.border),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'اشتراک‌گذاری',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'بستن',
                      onPressed: () => Navigator.of(dlgCtx).pop(),
                      icon: AsbSvgIcon(
                        AsbIcons.close,
                        size: 19,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
                Text(
                  'صفحه‌ی ${creator.name} در نشر اسب',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                      if (isDesktopNative) {
                        await showAsbDesktopLinkShareDialog(
                          context,
                          title: 'اشتراک‌گذاری صفحه‌ی ${creator.name}',
                          url: cleanUrl,
                          text: caption,
                        );
                        return;
                      }
                      try {
                        await SharePlus.instance.share(
                          ShareParams(
                            text: '$caption\n$cleanUrl',
                            title: '${creator.name} | نشر اسب',
                          ),
                        );
                      } catch (_) {
                        if (context.mounted) {
                          showAsbToast(context, 'اشتراک‌گذاری انجام نشد.');
                        }
                      }
                    },
                    icon: AsbSvgIcon(
                      AsbIcons.share,
                      size: 16,
                      color: palette.textPrimary,
                    ),
                    label: Text(
                      'اشتراک‌گذاری در برنامه‌ها',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: palette.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _SocialCircleButton(
                      url: 'https://twitter.com/intent/tweet?text=$encodedSentence&url=$encodedUrl',
                      svgIcon: AsbIcons.xTwitter,
                      tooltip: 'ارسال به ایکس',
                    ),
                    const SizedBox(width: 12),
                    _SocialCircleButton(
                      url: 'https://t.me/share/url?url=$encodedUrl&text=$encodedSentence',
                      svgIcon: AsbIcons.telegram,
                      tooltip: 'ارسال به تلگرام',
                    ),
                    const SizedBox(width: 12),
                    Tooltip(
                      message: 'کپی پیوند برای اینستاگرام',
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () async {
                          await Clipboard.setData(ClipboardData(text: cleanUrl));
                          if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                          if (context.mounted) {
                            showAsbToast(context, 'پیوند برای اینستاگرام کپی شد.');
                          }
                        },
                        customBorder: const CircleBorder(),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: palette.surfaceHover,
                            shape: BoxShape.circle,
                            border: Border.all(color: palette.border),
                          ),
                          alignment: Alignment.center,
                          child: AsbSvgIcon(
                            AsbIcons.instagram,
                            size: 17,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _SocialCircleButton(
                      url: 'https://www.linkedin.com/sharing/share-offsite/?url=$encodedUrl',
                      svgIcon: AsbIcons.linkedin,
                      tooltip: 'ارسال به لینکدین',
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: cleanUrl));
                      if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                      if (context.mounted) {
                        showAsbToast(context, 'پیوند صفحه‌ی پدیدآورنده کپی شد.');
                      }
                    },
                    icon: AsbSvgIcon(
                      AsbIcons.linkChain,
                      size: 16,
                      color: palette.textPrimary,
                    ),
                    label: Text(
                      'کپی پیوند',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: palette.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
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

class _PortfolioRoleTab extends StatelessWidget {
  const _PortfolioRoleTab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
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
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? palette.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? AsbColors.ochre.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? AsbColors.ochre : palette.textSecondary,
              ),
            ),
            const SizedBox(width: 7),
            Container(
              constraints: const BoxConstraints(minWidth: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? AsbColors.ochre.withValues(alpha: 0.12)
                    : palette.body,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                PersianUtils.toPersianDigits(count),
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected ? AsbColors.ochre : palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorPortfolioRowCard extends StatelessWidget {
  const _CreatorPortfolioRowCard({
    required this.entry,
    required this.compact,
    required this.showRolePill,
    required this.onTap,
  });

  final CreatorPortfolioEntry entry;
  final bool compact;
  final bool showRolePill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final work = entry.ref;
    final coverW = compact ? 54.0 : 62.0;

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: EdgeInsets.all(compact ? 12 : 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: coverW,
                child: AsbRoundedFrame(
                  radius: 8,
                  backgroundColor: palette.body,
                  border: Border.all(color: palette.border),
                  child: AspectRatio(
                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                    child: work.fullCoverUrl.isNotEmpty
                        ? CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: work.fullCoverUrl,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => _BlankSpineCover(),
                            errorWidget: (_, _, _) => _BlankSpineCover(),
                          )
                        : const _BlankSpineCover(),
                  ),
                ),
              ),
              SizedBox(width: compact ? 12 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      work.title,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.6,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (entry.bylineLabel.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        entry.bylineLabel,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 12,
                          height: 1.6,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (work.category.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: palette.border),
                            ),
                            child: Text(
                              PersianUtils.categoryLabel(work.category),
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: palette.textSecondary,
                              ),
                            ),
                          ),
                        if (showRolePill && entry.roleLabel.isNotEmpty)
                          _CreatorRoleBadge(label: entry.roleLabel),
                      ],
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

class _BlankSpineCover extends StatelessWidget {
  const _BlankSpineCover();

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return ColoredBox(
      color: palette.body,
      child: Center(
        child: AsbSvgIcon(
          AsbIcons.novel,
          size: 22,
          color: palette.textSecondary.withValues(alpha: 0.45),
        ),
      ),
    );
  }
}
