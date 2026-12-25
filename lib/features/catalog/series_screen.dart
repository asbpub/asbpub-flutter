import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/landing_model.dart';
import '../../core/models/series_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_landing_blocks_view.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../work/custom_landing_screen.dart';

/// 1:1 mirror of `asbpub/templates/series_template.html` and `css/src/47-series.css`.
class SeriesScreen extends ConsumerWidget {
  const SeriesScreen({
    super.key,
    required this.seriesSlug,
    this.bypassCustomLanding = false,
  });

  final String seriesSlug;
  final bool bypassCustomLanding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final owned = ref.watch(ownedSlugsProvider).valueOrNull ?? const <String>{};
    final ownedAccessTypes =
        ref.watch(ownedAccessTypesProvider).valueOrNull ??
            const <String, String>{};
    final palette = context.asb;
    final screenW = MediaQuery.sizeOf(context).width;
    final isMobile = screenW <= 600;

    SeriesModel? series;
    for (final s in catalog.series) {
      if (s.slug == seriesSlug) {
        series = s;
        break;
      }
    }

    if (!bypassCustomLanding &&
        series != null &&
        AsbLandingUrlPolicy.isTrustedUrl(series.customLandingUrl)) {
      final targetSeries = series;
      return CustomLandingScreen(
        args: AsbCustomLandingArgs(
          url: targetSeries.customLandingUrl,
          title: targetSeries.name,
          fallbackRoute: '/series/${Uri.encodeComponent(targetSeries.slug)}',
          slug: targetSeries.slug,
        ),
        onShowStandardView: () => context.pushReplacement(
          '/series/${Uri.encodeComponent(targetSeries.slug)}?standard=1',
        ),
      );
    }

    final booksBySlug = {for (final b in catalog.books) b.slug: b};

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () async {
          await ref.read(catalogProvider.notifier).refresh();
          ref.invalidate(ownedAccessTypesProvider);
          ref.invalidate(ownedSlugsProvider);
        },
        child: series == null
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(
                  top: asbDesktopHeaderTopInset(context),
                ),
                children: [
                  const SizedBox(height: 140),
                  Center(
                    child: Text(
                      'مجموعه‌ی مورد نظر پیدا نشد.',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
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
                    maxWidth: 820,
                    minPadding: isMobile ? 16 : 24,
                  ),
                  (isMobile
                      ? asbPageTopPadding(context, mobile: 18, desktop: 40)
                      : asbPageTopPadding(context, mobile: 24, desktop: 40)),
                  asbCenteredHorizontalPadding(
                    MediaQuery.sizeOf(context).width,
                    maxWidth: 820,
                    minPadding: isMobile ? 16 : 24,
                  ),
                  AsbSpacing.screenBottomClearance,
                ),
                children: [
                  _SeriesHeader(
                    series: series,
                    isMobile: isMobile,
                  ),
                  if (series.landingBlocks.isNotEmpty) ...[
                    SizedBox(height: isMobile ? 16 : 22),
                    AsbLandingBlocksView(
                      blocks: series.landingBlocks,
                      workTitle: series.name,
                    ),
                  ],
                  SizedBox(height: isMobile ? 20 : 28),
                  if (series.works.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(
                        'هنوز اثری در این مجموعه منتشر نشده‌است.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 15,
                          color: palette.textSecondary,
                        ),
                      ),
                        )
                      else
                        for (var i = 0; i < series.works.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: 1,
                              color: palette.border,
                            ),
                          _SeriesRow(
                            item: series.works[i],
                            displayOrder: series.works[i].order ?? (i + 1),
                            catalogWork: booksBySlug[series.works[i].slug],
                            isFirst: i == 0,
                            isMobile: isMobile,
                            isUnlocked: owned.contains(
                              normalizeWorkSlug(series.works[i].slug),
                            ),
                            accessType: ownedAccessTypes[
                                normalizeWorkSlug(series.works[i].slug)],
                          ),
                        ],
                    ],
                  ),
      ),
    );
  }
}

class _SeriesHeader extends StatelessWidget {
  const _SeriesHeader({
    required this.series,
    required this.isMobile,
  });

  final SeriesModel series;
  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final countText = '${PersianUtils.toPersianDigits(series.works.length)} اثر';

    final authorWidget = series.author.isNotEmpty
        ? _SeriesCreatorPart(
            prefix: 'نوشته‌ی ',
            name: series.author,
            creatorSlug: series.authorSlug,
          )
        : (series.authorCount > 1
            ? Text(
                '${PersianUtils.toPersianDigits(series.authorCount)} نویسنده',
                style: _submetaStyle(palette),
              )
            : null);

    final translatorWidget = series.translator.isNotEmpty
        ? _SeriesCreatorPart(
            prefix: 'ترجمه‌ی ',
            name: series.translator,
            creatorSlug: series.translatorSlug,
          )
        : (series.translatorCount > 0
            ? Text(
                '${PersianUtils.toPersianDigits(series.translatorCount)} مترجم',
                style: _submetaStyle(palette),
              )
            : null);

    final metaParts = <Widget>[
      Text(
        countText,
        style: _submetaStyle(palette).copyWith(
          fontWeight: FontWeight.w500,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      ?authorWidget,
      ?translatorWidget,
    ];

    return Container(
      padding: const EdgeInsets.only(bottom: 24),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AsbColors.ochre, width: 2),
        ),
      ),
      child: Column(
        crossAxisAlignment:
            isMobile ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AsbSvgIcon(
                AsbIcons.seriesStack,
                size: 17,
                color: AsbColors.ochre,
              ),
              const SizedBox(width: 6),
              Text(
                'مجموعه',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.1,
                  fontWeight: FontWeight.w600,
                  color: palette.foldForeground,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            series.name,
            textAlign: isMobile ? TextAlign.center : TextAlign.start,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: isMobile ? 24 : 30,
              fontWeight: FontWeight.w700,
              height: 1.45,
              color: palette.textPrimary,
            ),
          ),
          if (series.tagline.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              series.tagline,
              textAlign: isMobile ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: isMobile ? 13.5 : 15,
                fontWeight: FontWeight.w600,
                color: palette.foldForeground,
              ),
            ),
          ],
          if (series.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              series.description,
              textAlign: isMobile ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: isMobile ? 13.5 : 14.5,
                height: 1.85,
                color: palette.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 9),
          if (isMobile)
            Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < metaParts.length; i++) ...[
                  if (i > 0) const SizedBox(height: 5.5),
                  metaParts[i],
                ],
              ],
            )
          else
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 6,
              children: [
                for (var i = 0; i < metaParts.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 1,
                      height: 13,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      color: palette.border,
                    ),
                  metaParts[i],
                ],
              ],
            ),
        ],
      ),
    );
  }

  TextStyle _submetaStyle(AsbPalette palette) => TextStyle(
        fontFamily: AsbFonts.ui,
        fontSize: 14.4,
        fontWeight: FontWeight.w400,
        color: palette.textSecondary,
      );
}

class _SeriesCreatorPart extends StatelessWidget {
  const _SeriesCreatorPart({
    required this.prefix,
    required this.name,
    required this.creatorSlug,
  });

  final String prefix;
  final String name;
  final String creatorSlug;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final hasLink = creatorSlug.trim().isNotEmpty;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          prefix,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 14.4,
            color: palette.textSecondary,
          ),
        ),
        if (hasLink)
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: () => context.push('/creators/${creatorSlug.trim()}'),
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: palette.border, width: 1),
                  ),
                ),
                child: Text(
                  name,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14.4,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          )
        else
          Text(
            name,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 14.4,
              color: palette.textPrimary,
            ),
          ),
      ],
    );
  }
}

class _SeriesRow extends ConsumerWidget {
  const _SeriesRow({
    required this.item,
    required this.displayOrder,
    required this.catalogWork,
    required this.isFirst,
    required this.isMobile,
    required this.isUnlocked,
    this.accessType,
  });

  final SeriesWorkItem item;
  final int displayOrder;
  final WorkSummary? catalogWork;
  final bool isFirst;
  final bool isMobile;
  final bool isUnlocked;
  final String? accessType;

  static String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&zwnj;', '\u200c')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
    final snippet = ref.watch(workSnippetProvider(item.slug)).valueOrNull;

    final summary = catalogWork ??
        WorkSummary(
          bookId: item.bookId,
          slug: item.slug,
          title: item.title,
          author: item.author,
          translator: item.translator,
          url: item.url,
          key: item.key,
          cover: item.cover,
          category: item.category,
          isPremium: item.isPremium,
          price: item.price,
          isReaderEnabled: true,
        );

    final excerpt = _stripHtml(
      snippet?.summary.isNotEmpty == true ? snippet!.summary : summary.teaser,
    );
    final categoryTitle = item.category.trim().isNotEmpty
        ? PersianUtils.categoryLabel(item.category)
        : '';
    final coverWidth = isMobile ? 84.0 : 104.0;
    final topPad = isFirst ? 6.0 : (isMobile ? 18.4 : 23.2);
    final bottomPad = isMobile ? 18.4 : 23.2;

    final hasAuthor = item.author.trim().isNotEmpty;
    final hasTranslator = item.translator.trim().isNotEmpty;

    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: () => context.push('/work/${summary.slug}', extra: summary),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.only(top: topPad, bottom: bottomPad),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: coverWidth,
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: item.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: item.fullCoverUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => ColoredBox(
                            color: palette.surfaceAlt,
                          ),
                          errorWidget: (_, _, _) => _BlankSeriesCover(
                            title: item.title,
                          ),
                        )
                      : _BlankSeriesCover(title: item.title),
                ),
              ),
            ),
            SizedBox(width: isMobile ? 15.2 : 21.6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (categoryTitle.isNotEmpty) ...[
                        Container(
                          width: 14,
                          height: 2,
                          decoration: BoxDecoration(
                            color: AsbColors.ochre,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            categoryTitle,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.1,
                              fontWeight: FontWeight.w600,
                              color: palette.foldForeground,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8.8,
                          vertical: 2.2,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: palette.border),
                        ),
                        child: Text(
                          'شماره‌ی ${PersianUtils.toPersianDigits(displayOrder)}',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            height: 1.5,
                            color: palette.foldForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.title,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: isMobile ? 17.9 : 21.1,
                      fontWeight: FontWeight.w700,
                      height: 1.45,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (hasAuthor || hasTranslator) ...[
                    const SizedBox(height: 4),
                    if (isMobile)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasAuthor)
                            Text(
                              item.author,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.4,
                                color: palette.textSecondary,
                              ),
                            ),
                          if (hasTranslator)
                            Text(
                              'ترجمه‌ی ${item.translator}',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.4,
                                color: palette.textSecondary,
                              ),
                            ),
                        ],
                      )
                    else
                      Text.rich(
                        TextSpan(
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.4,
                            color: palette.textSecondary,
                          ),
                          children: [
                            if (hasAuthor) TextSpan(text: item.author),
                            if (hasAuthor && hasTranslator)
                              const TextSpan(text: '، '),
                            if (hasTranslator)
                              TextSpan(text: 'ترجمه‌ی ${item.translator}'),
                          ],
                        ),
                      ),
                  ],
                  if (excerpt.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    AsbFadingText(
                      excerpt,
                      maxLines: 2,
                      style: TextStyle(
                        fontFamily: AsbFonts.reading,
                        fontSize: isMobile ? 13.4 : 14.4,
                        height: 1.75,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 11),
                  if (isMobile)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AsbAccessPill(
                          work: summary,
                          isUnlocked: isUnlocked,
                          accessType: accessType,
                          compact: false,
                        ),
                        if (item.readingTime > 0) ...[
                          const SizedBox(height: 7),
                          Text(
                            '${PersianUtils.toPersianDigits(item.readingTime)} دقیقه مطالعه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.8,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    )
                  else
                    Wrap(
                      spacing: 14.4,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AsbAccessPill(
                          work: summary,
                          isUnlocked: isUnlocked,
                          accessType: accessType,
                          compact: false,
                        ),
                        if (item.readingTime > 0)
                          Text(
                            '${PersianUtils.toPersianDigits(item.readingTime)} دقیقه مطالعه',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.8,
                              color: palette.textSecondary,
                            ),
                          ),
                      ],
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

class _BlankSeriesCover extends StatelessWidget {
  const _BlankSeriesCover({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return ColoredBox(
      color: palette.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
