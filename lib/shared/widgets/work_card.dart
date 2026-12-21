import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_editorial_widgets.dart';

/// Responsive grid metrics mirroring `css/src/17-magazine-auth.css` & `18-utilities.css`.
class AsbBookGridMetrics {
  const AsbBookGridMetrics({
    required this.crossAxisCount,
    required this.crossAxisSpacing,
    required this.mainAxisSpacing,
    required this.mainAxisExtent,
    required this.compact,
  });

  final int crossAxisCount;
  final double crossAxisSpacing;
  final double mainAxisSpacing;
  final double mainAxisExtent;
  final bool compact;
}

/// Computes exact responsive grid column count, gap, and vertical extent so
/// rows stay tight with zero dead space beneath the bottom-pinned access pill.
AsbBookGridMetrics computeAsbBookGridMetrics({
  required double maxWidth,
  double textScale = 1.0,
  bool isMagazine = false,
  bool hasExtraBadge = false,
  double horizontalPadding = 32.0,
}) {
  final innerWidth = (maxWidth - horizontalPadding).clamp(200.0, 2400.0);
  final scale = textScale.clamp(1.0, 1.35);

  if (isMagazine) {
    final isWide = maxWidth > 768;
    final colGap = isWide ? 24.0 : 14.0;
    final rowGap = isWide ? 24.0 : 20.0;
    final minCardW = isWide ? 240.0 : 160.0;
    final cols = ((innerWidth + colGap) ~/ (minCardW + colGap)).clamp(2, 4);
    final colW = (innerWidth - colGap * (cols - 1)) / cols;
    final coverH = colW * (3 / 4);
    final compact = maxWidth < 600;
    final titleSize = compact ? 13.5 : 14.5;
    final authorSize = compact ? 11.2 : 12.0;
    final infoH = (compact ? 8.0 : 10.0) +
        (hasExtraBadge ? 18.0 * scale : 0.0) +
        (2 * titleSize * 1.55 * scale) +
        3.0 +
        (authorSize * 1.55 * scale) +
        7.0 +
        (26.0 * scale);
    return AsbBookGridMetrics(
      crossAxisCount: cols,
      crossAxisSpacing: colGap,
      mainAxisSpacing: rowGap,
      mainAxisExtent: (coverH + infoH).ceilToDouble(),
      compact: compact,
    );
  }

  final double colGap;
  final double rowGap;
  final double minCardW;
  final int minCols;
  final int maxCols;
  if (maxWidth < 600) {
    colGap = 12.0;
    rowGap = 20.0;
    minCardW = 98.0;
    minCols = 2;
    maxCols = 5;
  } else if (maxWidth <= 768) {
    colGap = 16.0;
    rowGap = 16.0;
    minCardW = 120.0;
    minCols = 3;
    maxCols = 6;
  } else {
    colGap = 24.0;
    rowGap = 24.0;
    minCardW = 160.0;
    minCols = 4;
    maxCols = 7;
  }

  final cols =
      ((innerWidth + colGap) ~/ (minCardW + colGap)).clamp(minCols, maxCols);
  final colW = (innerWidth - colGap * (cols - 1)) / cols;
  final coverH = colW / AsbSpacing.bookCoverAspectRatio;
  final compact = maxWidth < 600;
  final titleSize = compact ? 13.5 : 14.5;
  final authorSize = compact ? 11.2 : 12.0;
  final infoH = (compact ? 8.0 : 10.0) +
      (hasExtraBadge ? 18.0 * scale : 0.0) +
      (2 * titleSize * 1.55 * scale) +
      3.0 +
      (authorSize * 1.55 * scale) +
      7.0 +
      (26.0 * scale);

  return AsbBookGridMetrics(
    crossAxisCount: cols,
    crossAxisSpacing: colGap,
    mainAxisSpacing: rowGap,
    mainAxisExtent: (coverH + infoH).ceilToDouble(),
    compact: compact,
  );
}

/// Pure editorial book cover card matching `06-cards-carousels.css:108-279`.
///
/// Covers sit completely unobstructed (`aspectRatio: 1529/2048`, `borderRadius: 8`,
/// 1px border, subtle shadow); title is set in regular `Vazirmatn` so diacritics
/// stay open, author in muted `Arad`, and `AsbAccessPill` cleanly below.
class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.work,
    required this.onTap,
    this.width = 142,
    this.compact = false,
    this.isUnlocked = false,
    this.accessType,
    this.showCategoryBadge = false,
    this.orderBadge,
    this.pinPillToBottom = false,
    this.titleMaxLines = 2,
    this.reserveAuthorLine = false,
    this.coverAspectRatio = AsbSpacing.bookCoverAspectRatio,
  });

  final WorkSummary work;
  final VoidCallback onTap;
  final double? width;
  final bool compact;
  final bool isUnlocked;
  final String? accessType;
  final bool showCategoryBadge;
  final int? orderBadge;
  final bool pinPillToBottom;
  final int titleMaxLines;
  final bool reserveAuthorLine;
  final double coverAspectRatio;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    final infoWidgets = <Widget>[
      if (orderBadge != null || (showCategoryBadge && work.category.isNotEmpty))
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            [
              if (orderBadge != null)
                'شماره‌ی ${PersianUtils.toPersianDigits(orderBadge!)}',
              if (showCategoryBadge && work.category.isNotEmpty)
                PersianUtils.categoryLabel(work.category),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: AsbColors.ochre,
            ),
          ),
        ),
      Text(
        work.title,
        maxLines: titleMaxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AsbFonts.primary,
          fontSize: compact ? 13.5 : 15,
          fontWeight: FontWeight.w400,
          color: palette.textPrimary,
          height: 1.55,
        ),
      ),
      if (work.author.isNotEmpty || reserveAuthorLine) ...[
        const SizedBox(height: 3),
        Text(
          work.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: compact ? 11.2 : 12.2,
            height: 1.5,
            color: palette.textSecondary,
          ),
        ),
      ],
      if (pinPillToBottom) const Spacer() else const SizedBox(height: 7),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: AsbAccessPill(
          work: work,
          isUnlocked: isUnlocked,
          accessType: accessType,
          compact: compact,
        ),
      ),
    ];

    final content = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: pinPillToBottom ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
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
              aspectRatio: coverAspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd - 1),
                child: work.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: AsbImageCacheManager.instance,
                        imageUrl: work.fullCoverUrl,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        placeholder: (_, _) => ColoredBox(
                          color: palette.surfaceAlt,
                          child: Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: palette.textMuted.withValues(alpha: 0.35),
                              size: 28,
                            ),
                          ),
                        ),
                        errorWidget: (_, _, _) => ColoredBox(
                          color: palette.surfaceAlt,
                          child: Center(
                            child: Icon(
                              Icons.menu_book_rounded,
                              color: palette.textMuted,
                              size: 28,
                            ),
                          ),
                        ),
                      )
                    : ColoredBox(
                        color: palette.surfaceAlt,
                        child: Center(
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: palette.textMuted,
                            size: 28,
                          ),
                        ),
                      ),
              ),
            ),
          ),
          SizedBox(height: compact ? 8 : 10),
          if (pinPillToBottom)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: infoWidgets,
              ),
            )
          else
            ...infoWidgets,
        ],
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: content);
    }
    return content;
  }
}
