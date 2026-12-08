import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/models/work_summary.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';

/// Reusable 2:3 book cover card matching `asbpub`'s home shelf and archive cards.
class WorkCard extends StatelessWidget {
  const WorkCard({
    super.key,
    required this.work,
    required this.onTap,
    this.width = 142,
    this.showCategoryBadge = false,
    this.orderBadge,
  });

  final WorkSummary work;
  final VoidCallback onTap;
  final double? width;
  final bool showCategoryBadge;
  final int? orderBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final theme = Theme.of(context);

    final content = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: palette.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => ColoredBox(
                            color: palette.surfaceAlt,
                            child: Center(
                              child: Icon(
                                Icons.menu_book_rounded,
                                color: palette.textMuted.withValues(alpha: 0.4),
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
                      : Center(
                          child: Icon(
                            Icons.menu_book_rounded,
                            color: palette.textMuted,
                            size: 28,
                          ),
                        ),
                ),
                if (orderBadge != null)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AsbColors.ochre,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        PersianUtils.toPersianDigits(orderBadge!),
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  bottom: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: work.isPremium
                          ? const Color(0xD91A1A1A)
                          : const Color(0xD91B5E20),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      work.isPremium
                          ? PersianUtils.formatToman(work.price)
                          : 'رایگان',
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (showCategoryBadge && work.category.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                PersianUtils.categoryLabel(work.category),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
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
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: AsbFonts.reading,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          if (work.author.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              work.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                color: palette.textMuted,
              ),
            ),
          ],
        ],
      ),
    );

    if (width != null) {
      return SizedBox(width: width, child: content);
    }
    return content;
  }
}
