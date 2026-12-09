import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/work_summary.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_editorial_widgets.dart';

/// Pure editorial 3:4 book cover card matching `06-cards-carousels.css:108-279`.
///
/// Covers sit completely unobstructed (`aspectRatio: 3/4`, `borderRadius: 8`,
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
    this.showCategoryBadge = false,
    this.orderBadge,
    this.pinPillToBottom = false,
  });

  final WorkSummary work;
  final VoidCallback onTap;
  final double? width;
  final bool compact;
  final bool isUnlocked;
  final bool showCategoryBadge;
  final int? orderBadge;
  final bool pinPillToBottom;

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
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AsbFonts.primary,
          fontSize: compact ? 14 : 15,
          fontWeight: FontWeight.w400,
          color: palette.textPrimary,
          height: 1.55,
        ),
      ),
      if (work.author.isNotEmpty) ...[
        const SizedBox(height: 3),
        Text(
          work.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: compact ? 11.5 : 12.2,
            color: palette.textSecondary,
          ),
        ),
      ],
      if (pinPillToBottom) const Spacer() else const SizedBox(height: 7),
      AsbAccessPill(
        work: work,
        isUnlocked: isUnlocked,
        compact: compact,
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
              aspectRatio: 3 / 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AsbSpacing.radiusMd - 1),
                child: work.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: work.fullCoverUrl,
                        fit: BoxFit.cover,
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
          const SizedBox(height: 10),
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
