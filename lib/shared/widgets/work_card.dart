import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/work_summary.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_editorial_widgets.dart';

/// Pure editorial 3:4 book cover card matching `asbpub.ir` shelves and archives.
///
/// Covers remain completely unobstructed (no stamped badges/prices over artwork);
/// access/price pills sit cleanly beneath the title and author.
class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.work,
    required this.onTap,
    this.width = 146,
    this.compact = false,
    this.isUnlocked = false,
    this.showCategoryBadge = false,
    this.orderBadge,
  });

  final WorkSummary work;
  final VoidCallback onTap;
  final double? width;
  final bool compact;
  final bool isUnlocked;
  final bool showCategoryBadge;
  final int? orderBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    final content = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.13),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: AspectRatio(
              aspectRatio: 0.70,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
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
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
              height: 1.38,
            ),
          ),
          if (work.author.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              work.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: compact ? 11.5 : 12,
                color: palette.textMuted,
              ),
            ),
          ],
          const SizedBox(height: 8),
          AsbAccessPill(
            work: work,
            isUnlocked: isUnlocked,
            compact: compact,
          ),
        ],
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: content);
    }
    return content;
  }
}
