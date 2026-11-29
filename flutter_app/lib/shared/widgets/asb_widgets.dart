import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';

/// Asb Publishing horse mark SVG rendered with theme tint.
class AsbLogoMark extends StatelessWidget {
  const AsbLogoMark({
    super.key,
    this.size = 28,
    this.color,
  });

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? context.asb.textPrimary;
    return SvgPicture.asset(
      'assets/images/asblogo.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(resolved, BlendMode.srcIn),
    );
  }
}

/// Editorial 3-dot horizontal divider mirrored from .section-rule / .mag-rule.
class AsbOrnamentRule extends StatelessWidget {
  const AsbOrnamentRule({
    super.key,
    this.lineColor,
    this.dotColor,
  });

  final Color? lineColor;
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    final line = lineColor ?? context.asb.border;
    final dot = dotColor ?? AsbColors.accentOchre;
    return Row(
      children: [
        Expanded(child: Container(height: 1, color: line)),
        const SizedBox(width: 12),
        for (var i = 0; i < 3; i++) ...[
          Container(
            width: i == 1 ? 6 : 4,
            height: i == 1 ? 6 : 4,
            decoration: BoxDecoration(
              color: i == 1 ? dot : dot.withAlpha(150),
              shape: BoxShape.circle,
            ),
          ),
          if (i < 2) const SizedBox(width: 5),
        ],
        const SizedBox(width: 12),
        Expanded(child: Container(height: 1, color: line)),
      ],
    );
  }
}

/// Free or paid Toman price badge matching .access-pill in home_template.html.
class AsbAccessBadge extends StatelessWidget {
  const AsbAccessBadge({
    super.key,
    required this.work,
    this.compact = false,
  });

  final WorkItem work;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final isPaid = work.isPremium && work.price > 0;
    final bg = isPaid ? p.badgePaidBg : p.badgeFreeBg;
    final fg = isPaid ? p.badgePaidText : p.badgeFreeText;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withAlpha(65), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isPaid) ...[
            Icon(Icons.lock_outline_rounded, size: compact ? 12 : 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            isPaid
                ? '${PersianUtils.formatToman(work.price)} تومان'
                : 'رایگان بخوانید',
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: compact ? 10.5 : 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Book cover image (2:3 aspect ratio) with graceful typographic fallback.
class AsbBookCover extends StatelessWidget {
  const AsbBookCover({
    super.key,
    required this.coverUrl,
    required this.title,
    this.width,
    this.height,
    this.borderRadius = 8,
  });

  final String coverUrl;
  final String title;
  final double? width;
  final double? height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AsbColors.charcoalMain,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AsbColors.accentOchre.withAlpha(110)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const AsbLogoMark(size: 22, color: AsbColors.accentOchre),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AsbTheme.fontDisplay,
              fontSize: 12,
              color: AsbColors.heroCream,
              height: 1.4,
            ),
          ),
        ],
      ),
    );

    if (coverUrl.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: CachedNetworkImage(
        imageUrl: coverUrl,
        width: width,
        height: height,
        fit: BoxFit.cover,
        placeholder: (context, _) => Container(
          width: width,
          height: height,
          color: context.asb.bgSurfaceHover,
        ),
        errorWidget: (_, __, ___) => fallback,
      ),
    );
  }
}

/// Vertical book card used in horizontal shelves and category grids.
class AsbBookCard extends StatelessWidget {
  const AsbBookCard({
    super.key,
    required this.work,
    required this.onTap,
    this.width = 148,
  });

  final WorkItem work;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return SizedBox(
      width: width,
      child: Material(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.border, width: 1),
            ),
            padding: const EdgeInsets.all(9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 2 / 3,
                  child: AsbBookCover(
                    coverUrl: work.coverUrl,
                    title: work.title,
                    borderRadius: 8,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  work.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontUi,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                    height: 1.4,
                  ),
                ),
                if (work.author.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    work.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbTheme.fontBody,
                      fontSize: 11.5,
                      color: p.textSecondary,
                    ),
                  ),
                ],
                const Spacer(),
                const SizedBox(height: 6),
                AsbAccessBadge(work: work, compact: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial horizontal row card matching .story-row on the Home screen.
class AsbStoryRowCard extends StatelessWidget {
  const AsbStoryRowCard({
    super.key,
    required this.work,
    required this.onTap,
    this.highlightNewest = false,
  });

  final WorkItem work;
  final VoidCallback onTap;
  final bool highlightNewest;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Material(
      color: p.bgSurface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highlightNewest
                  ? AsbColors.accentOchre.withAlpha(160)
                  : p.border,
              width: highlightNewest ? 1.3 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AsbBookCover(
                coverUrl: work.coverUrl,
                title: work.title,
                width: 78,
                height: 116,
                borderRadius: 8,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      work.categoryTitle,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontUi,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: p.foldAccent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      work.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbTheme.fontDisplay,
                        fontSize: 17,
                        color: p.textPrimary,
                        height: 1.35,
                      ),
                    ),
                    if (work.byline.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        work.byline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 12.5,
                          color: p.textSecondary,
                        ),
                      ),
                    ],
                    if (work.tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        work.tags.take(3).join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbTheme.fontBody,
                          fontSize: 11.5,
                          color: p.textSecondary.withAlpha(200),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    AsbAccessBadge(work: work),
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

/// Custom painter for the signature 3-peak mountain mark in Asb Publishing's footer.
class AsbMountainsMark extends StatelessWidget {
  const AsbMountainsMark({super.key, this.width = 160, this.height = 26});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _MountainsPainter(),
    );
  }
}

class _MountainsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 300.0;
    final sy = size.height / 46.0;

    Path tri(double x1, double y1, double x2, double y2, double x3, double y3) {
      return Path()
        ..moveTo(x1 * sx, y1 * sy)
        ..lineTo(x2 * sx, y2 * sy)
        ..lineTo(x3 * sx, y3 * sy)
        ..close();
    }

    canvas.drawPath(
      tri(10, 46, 60, 12, 110, 46),
      Paint()..color = AsbColors.mountainBlue,
    );
    canvas.drawPath(
      tri(88, 46, 128, 20, 168, 46),
      Paint()..color = AsbColors.mountainRed,
    );
    canvas.drawPath(
      tri(146, 46, 216, 4, 286, 46),
      Paint()..color = AsbColors.accentOchre,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Maps shelf/category IDs to icons matching _footer.html and home_template.html.
IconData asbCategoryIcon(String categoryId) {
  switch (categoryId) {
    case 'flash-fiction':
      return Icons.bolt_rounded;
    case 'short-story':
      return Icons.menu_book_rounded;
    case 'novelette':
      return Icons.bookmark_border_rounded;
    case 'novel':
      return Icons.auto_stories_rounded;
    case 'non-fiction':
      return Icons.edit_note_rounded;
    case 'magazine':
      return Icons.newspaper_rounded;
    default:
      return Icons.book_outlined;
  }
}
