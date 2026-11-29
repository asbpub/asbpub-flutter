import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/utils/persian_utils.dart';
import '../../data/models/work.dart';

/// SVG silhouette logo of Asb Publishing (assets/images/asblogo.svg).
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
    final tint = color ?? context.asb.textPrimary;
    return SvgPicture.asset(
      'assets/images/asblogo.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );
  }
}

/// Official «نشر اسب» wordmark SVG (typo_part1.svg) matching the mobile header & footer.
class AsbWordmark extends StatelessWidget {
  const AsbWordmark({
    super.key,
    this.width = 76,
    this.height = 21,
    this.color,
  });

  final double width;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.asb.textPrimary;
    return SvgPicture.asset(
      'assets/images/typo_part1.svg',
      width: width,
      height: height,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
    );
  }
}

/// Official «سر در پی افق‌ها» SVG wordmark (typo_part2.svg) used in the footer.
class AsbSloganMark extends StatelessWidget {
  const AsbSloganMark({
    super.key,
    this.width = 196,
    this.height = 32,
    this.color = const Color(0xFFD8D2C2),
  });

  final double width;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/images/typo_part2.svg',
      width: width,
      height: height,
      fit: BoxFit.contain,
      alignment: AlignmentDirectional.centerStart,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Exact SVG icons mirrored directly from templates/_footer.html and index.html.
class AsbSvgIcons {
  AsbSvgIcons._();

  static const String homeOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>'
      '<polyline points="9 22 9 12 15 12 15 22"/>'
      '</svg>';

  static const String homeFilled =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M12 2.2 2.8 9.4A1.5 1.5 0 0 0 2.2 10.6V20a2 2 0 0 0 2 2h15.6a2 2 0 0 0 2-2v-9.4a1.5 1.5 0 0 0-.6-1.2L12 2.2Z"/>'
      '</svg>';

  static const String categoriesGrid =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="3" width="7" height="7" rx="1"/>'
      '<rect x="14" y="3" width="7" height="7" rx="1"/>'
      '<rect x="14" y="14" width="7" height="7" rx="1"/>'
      '<rect x="3" y="14" width="7" height="7" rx="1"/>'
      '</svg>';

  static const String libraryBooks =
      '<svg viewBox="0 0 64 64" fill="currentColor">'
      '<path d="M62.9994125,39.4741516h-1.9568176c-2.3530006-5.0440025-2.3532982-9.9673023,0-15.0459023h1.9568176c0.5526848,0,1-0.4477997,1-1c0-0.5522995-0.4473152-1-1-1H25.8977966v-0.7432003h31.9053001c0.5527,0,1-0.4476986,1-1c0-0.5521984-0.4473-1-1-1h-1.9568024c-2.3532982-5.0436993-2.3522987-9.9664993,0.0003014-15.0463991h1.956501c0.5527,0,1-0.4477,1-1c0-0.5521998-0.4473-1-1-1H5.2444973c-0.3632998,0-0.6981997,0.1973-0.875,0.5152001C0.7366974,9.70895,0.7522975,15.7949495,4.414412,21.2431507c0.1855855,0.2763996,0.4970856,0.4418983,0.8300853,0.4418983h10.1299143v0.7432003h-4.9336147c-0.3632994,0-0.6981993,0.1972008-0.875,0.5151005C5.9319973,29.4980507,5.9475975,35.58395,9.6106968,41.0322495c0.1856003,0.2763023,0.4971008,0.4419022,0.8301001,0.4419022h52.5586166c0.5526848,0,1-0.4478035,1-1C63.9994125,39.9218483,63.5520973,39.4741516,62.9994125,39.4741516z M17.3744125,11.6435499h6.5233841v17.3358994l-2.8486004-1.2915001c-0.2636986-0.1191006-0.5625-0.1191006-0.8261986,0l-2.8485851,1.2915001V11.6435499z M5.7874975,19.6850491c-2.875-4.5765991-2.8574002-9.5087986,0.0537-15.0463991h47.8217964c-2.0849991,5.0116997-2.0861969,10.0642004-0.0029984,15.0463991H25.8977966v-8.0414991h16.0458984c0.552803,0,1-0.4476995,1-1c0-0.5522003-0.447197-1-1-1H12.1126976c-0.5528002,0-1,0.4477997-1,1c0,0.5523005,0.4471998,1,1,1h3.261714v8.0414991H5.7874975z M11.0374975,24.4282494h4.3369141v6.1025009c0,0.3398991,0.1727858,0.6562996,0.4580002,0.8402996c0.2860861,0.1846008,0.6464853,0.2115002,0.9550848,0.0704002l3.8486004-1.7446995l3.8486004,1.7446995c0.1318989,0.0599995,0.2724991,0.0893002,0.4130993,0.0893002c0.1895008,0,0.3780003-0.0536995,0.5419998-0.1597004c0.2852001-0.184,0.4580002-0.5004005,0.4580002-0.8402996v-6.1025009h32.9612007c-2.085701,5.0107002-2.0862007,10.0629997-0.0023994,15.0459023H10.9827976C8.1077976,34.8974495,8.125412,29.9658508,11.0374975,24.4282494z"/>'
      '<path d="M54.1919975,44.3154488h1.9567986c0.5527,0,1-0.4477997,1-1c0-0.5522995-0.4473-1-1-1H3.5901973c-0.3632998,0-0.6982,0.1972008-0.875,0.5151024c-3.6346998,6.5546989-3.6190999,12.6405983,0.0449002,18.0888977c0.1866,0.2764015,0.4970999,0.4419022,0.8300998,0.4419022h52.5585976c0.5527,0,1-0.4477997,1-1c0-0.5522995-0.4473-1-1-1h-1.9567986C51.8389969,54.3168488,51.8387947,49.3940506,54.1919975,44.3154488z M4.1321974,59.361351c-2.8759999-4.5767021-2.8583999-9.5088005,0.0546999-15.0459023h47.8215141c-2.0857162,5.0107002-2.0859146,10.0627022-0.0024147,15.0459023H4.1321974z"/>'
      '</svg>';

  static const String profileOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/>'
      '<circle cx="12" cy="7" r="4"/>'
      '</svg>';

  static const String moonOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>'
      '</svg>';

  static const String sunOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">'
      '<circle cx="12" cy="12" r="4"/>'
      '<path d="M12 2v2"/><path d="M12 20v2"/>'
      '<path d="m4.93 4.93 1.41 1.41"/><path d="m17.66 17.66 1.41 1.41"/>'
      '<path d="M2 12h2"/><path d="M20 12h2"/>'
      '<path d="m6.34 17.66-1.41 1.41"/><path d="m19.07 4.93-1.41 1.41"/>'
      '</svg>';

  static const String lockOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
      '<rect x="3" y="11" width="18" height="11" rx="2" ry="2"/>'
      '<path d="M7 11V7a5 5 0 0 1 10 0v4"/>'
      '</svg>';

  static const String newspaper =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 22h16a2 2 0 0 0 2-2V4a2 2 0 0 0-2-2H8a2 2 0 0 0-2 2v16a2 2 0 0 1-2 2Zm0 0a2 2 0 0 1-2-2v-9c0-1.1.9-2 2-2h2"/>'
      '<path d="M18 14h-8"/><path d="M15 18h-5"/><path d="M10 6h8v4h-8V6Z"/>'
      '</svg>';

  static const String flashBolt =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/>'
      '</svg>';

  static const String openBook =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M12 7v14"/>'
      '<path d="M3 18a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h5a4 4 0 0 1 4 4 4 4 0 0 1 4-4h5a1 1 0 0 1 1 1v13a1 1 0 0 1-1 1h-6a3 3 0 0 0-3 3 3 3 0 0 0-3-3z"/>'
      '</svg>';

  static const String bookBookmark =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '<polyline points="10 2 10 10 13 7 16 10 16 2"/>'
      '</svg>';

  static const String closedBook =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/>'
      '<path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/>'
      '</svg>';

  static const String feather =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M20.24 12.24a6 6 0 0 0-8.49-8.49L5 10.5V19h8.5z"/>'
      '<line x1="16" y1="8" x2="2" y2="22"/>'
      '<line x1="17.5" y1="15" x2="9" y2="15"/>'
      '</svg>';

  static const String users =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/>'
      '<circle cx="9" cy="7" r="4"/>'
      '<path d="M22 21v-2a4 4 0 0 0-3-3.87"/>'
      '<path d="M16 3.13a4 4 0 0 1 0 7.75"/>'
      '</svg>';

  static const String heartOutline =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M19 14c1.49-1.46 3-3.21 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.76 0-3 .5-4.5 2-1.5-1.5-2.74-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4.05 3 5.5l7 7Z"/>'
      '</svg>';

  static const String telegram =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M9.78 18.65l.28-4.23 7.68-6.92c.34-.31-.07-.46-.52-.19L7.74 13.3 3.64 12c-.88-.25-.89-.86.2-1.3l15.97-6.16c.73-.33 1.43.18 1.15 1.3l-2.72 12.81c-.19.91-.74 1.13-1.5.71l-4.14-3.05-2 1.92c-.23.23-.42.42-.83.42z"/>'
      '</svg>';

  static const String xBrand =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M18.9 2H22l-7.6 8.7L23.3 22h-7l-5.5-7.2L4.5 22H1.4l8.1-9.3L1 2h7.2l5 6.6L18.9 2zm-1.2 18h1.7L7.4 3.9H5.6L17.7 20z"/>'
      '</svg>';

  static const String instagram =
      '<svg viewBox="0 0 24 24" fill="currentColor">'
      '<path d="M12 2.163c3.204 0 3.584.012 4.85.07 3.252.148 4.771 1.691 4.919 4.919.058 1.265.069 1.645.069 4.849 0 3.205-.012 3.584-.069 4.849-.149 3.225-1.664 4.771-4.919 4.919-1.266.058-1.644.07-4.85.07-3.204 0-3.584-.012-4.849-.07-3.26-.149-4.771-1.699-4.919-4.92-.058-1.265-.07-1.644-.07-4.849 0-3.204.013-3.583.07-4.849.149-3.227 1.664-4.771 4.919-4.919 1.266-.057 1.645-.069 4.849-.069zm0-2.163c-3.259 0-3.667.014-4.947.072-4.358.2-6.78 2.618-6.98 6.98-.059 1.281-.073 1.689-.073 4.948 0 3.259.014 3.668.072 4.948.2 4.358 2.618 6.78 6.98 6.98 1.281.058 1.689.072 4.948.072 3.259 0 3.668-.014 4.948-.072 4.354-.2 6.782-2.618 6.979-6.98.059-1.28.073-1.689.073-4.948 0-3.259-.014-3.667-.072-4.947-.196-4.354-2.617-6.78-6.979-6.98-1.281-.059-1.69-.073-4.949-.073zm0 5.838c-3.403 0-6.162 2.759-6.162 6.162s2.759 6.163 6.162 6.163 6.162-2.759 6.162-6.163c0-3.403-2.759-6.162-6.162-6.162zm0 10.162c-2.209 0-4-1.79-4-4 0-2.209 1.791-4 4-4s4 1.791 4 4c0 2.21-1.791 4-4 4zm6.406-11.845c-.796 0-1.441.645-1.441 1.44s.645 1.44 1.441 1.44c.795 0 1.439-.645 1.439-1.44s-.644-1.44-1.439-1.44z"/>'
      '</svg>';

  static String forCategory(String categoryId) {
    switch (categoryId) {
      case 'flash-fiction':
        return flashBolt;
      case 'short-story':
        return openBook;
      case 'novelette':
        return bookBookmark;
      case 'novel':
        return closedBook;
      case 'non-fiction':
        return feather;
      case 'magazine':
        return newspaper;
      case 'support':
        return heartOutline;
      case 'creators':
        return users;
      default:
        return openBook;
    }
  }
}

/// Renders an inline SVG icon string with explicit color and size.
class AsbSvgIcon extends StatelessWidget {
  const AsbSvgIcon(
    this.svg, {
    super.key,
    this.size = 22,
    required this.color,
  });

  final String svg;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// Three-peak publisher mountain emblem matching templates/_footer.html.
class AsbMountainsBanner extends StatelessWidget {
  const AsbMountainsBanner({super.key, this.width = 126});

  final double width;

  @override
  Widget build(BuildContext context) {
    const svg = '''
<svg viewBox="0 0 300 46" xmlns="http://www.w3.org/2000/svg">
  <polygon points="10,46 60,12 110,46" fill="#34AAE1" />
  <polygon points="88,46 128,20 168,46" fill="#D94848" />
  <polygon points="146,46 216,4 286,46" fill="#D49A00" />
</svg>
''';
    return SvgPicture.string(
      svg,
      width: width,
      height: width * (46 / 300),
      fit: BoxFit.contain,
    );
  }
}

/// Golden fading rule with 3 center ochre dots matching .section-ornament in 32-home-sections.css.
class AsbOrnamentRule extends StatelessWidget {
  const AsbOrnamentRule({super.key, this.maxWidth = 220});

  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AsbColors.accentOchre.withAlpha(0),
                      AsbColors.accentOchre.withAlpha(115),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _dot(),
            const SizedBox(width: 7),
            _dot(),
            const SizedBox(width: 7),
            _dot(),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AsbColors.accentOchre.withAlpha(115),
                      AsbColors.accentOchre.withAlpha(0),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot() {
    return Container(
      width: 4.5,
      height: 4.5,
      decoration: const BoxDecoration(
        color: AsbColors.accentOchre,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Exact capsule pill (.access-pill) matching mobile-mid1.png and mobile-creators-stats.png.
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
    final borderColor = isPaid ? p.badgePaidBorder : p.badgeFreeBorder;
    final label = isPaid
        ? PersianUtils.formatToman(work.price)
        : 'رایگان بخوانید';

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 11 : 14,
        vertical: compact ? 4.5 : 5.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isPaid) ...[
            AsbSvgIcon(
              AsbSvgIcons.lockOutline,
              size: compact ? 11.5 : 12.5,
              color: fg,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: compact ? 11.5 : 12,
              fontWeight: FontWeight.w600,
              color: fg,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

/// Network book cover with clean editorial placeholder and smooth fade-in.
class AsbBookCover extends StatelessWidget {
  const AsbBookCover({
    super.key,
    required this.coverUrl,
    required this.title,
    this.width,
    this.height,
    this.borderRadius = 8,
    this.fit = BoxFit.cover,
  });

  final String coverUrl;
  final String title;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: coverUrl.isEmpty
            ? _placeholder(p)
            : CachedNetworkImage(
                imageUrl: coverUrl,
                fit: fit,
                fadeInDuration: const Duration(milliseconds: 220),
                placeholder: (_, __) => _placeholder(p),
                errorWidget: (_, __, ___) => _placeholder(p),
              ),
      ),
    );
  }

  Widget _placeholder(AsbPalette p) {
    return Container(
      color: p.bgSurfaceHover,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AsbLogoMark(
            size: 26,
            color: p.textSecondary.withAlpha(110),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbTheme.fontDisplay,
              fontSize: 11,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Frameless editorial book card for horizontal shelves — exact match to
/// .book-card in mobile-creators-stats.png (NO white box/border around text!).
class AsbBookCard extends StatelessWidget {
  const AsbBookCard({
    super.key,
    required this.work,
    required this.onTap,
    this.width = 142,
  });

  final WorkItem work;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final coverHeight = width * (4 / 3); // exact 3:4 aspect ratio

    return SizedBox(
      width: width,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: width,
              height: coverHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: p.border.withAlpha(180),
                  width: 0.8,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(24),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: AsbBookCover(
                coverUrl: work.coverUrl,
                title: work.title,
                width: width,
                height: coverHeight,
                borderRadius: 7.5,
              ),
            ),
            const SizedBox(height: 11),
            Text(
              work.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbTheme.fontBody,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                color: p.textPrimary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              work.displayAuthor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbTheme.fontBody,
                fontSize: 12,
                color: p.textSecondary,
                height: 1.4,
              ),
            ),
            const Spacer(),
            AsbAccessBadge(work: work, compact: true),
          ],
        ),
      ),
    );
  }
}

/// Editorial horizontal story row for «تازه‌های نشر اسب» and archives.
/// Matches mobile-top.png & mobile-mid1.png:
/// - highlightNewest == true: soft ochre-tinted rounded-16 card with 1px ochre border.
/// - highlightNewest == false: frameless row directly on page bg with hairline divider.
class AsbStoryRowCard extends StatelessWidget {
  const AsbStoryRowCard({
    super.key,
    required this.work,
    required this.onTap,
    this.highlightNewest = false,
    this.showDivider = true,
  });

  final WorkItem work;
  final VoidCallback onTap;
  final bool highlightNewest;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;

    final rowContent = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 82,
          height: 109, // exact 3:4
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(22),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: AsbBookCover(
            coverUrl: work.coverUrl,
            title: work.title,
            width: 82,
            height: 109,
            borderRadius: 4,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                work.displayKicker,
                style: const TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AsbColors.accentOchre,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                work.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 20,
                  color: p.textPrimary,
                  height: 1.35,
                ),
              ),
              if (work.byline.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  work.byline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13,
                    color: p.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
              if (work.summary.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  work.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbTheme.fontBody,
                    fontSize: 13.2,
                    color: p.textSecondary,
                    height: 1.75,
                  ),
                ),
              ],
              const SizedBox(height: 11),
              AsbAccessBadge(work: work),
            ],
          ),
        ),
      ],
    );

    if (highlightNewest) {
      return Material(
        color: AsbColors.accentOchre.withAlpha(14),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AsbColors.accentOchre, width: 1),
            ),
            child: rowContent,
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 2),
            child: rowContent,
          ),
          if (showDivider) Divider(height: 1, thickness: 1, color: p.border),
        ],
      ),
    );
  }
}

/// Circular portrait for creators with graceful monogram fallback.
class AsbCreatorAvatar extends StatelessWidget {
  const AsbCreatorAvatar({
    super.key,
    required this.creator,
    this.size = 76,
    this.highlighted = false,
  });

  final CreatorItem creator;
  final double size;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final initial =
        creator.name.trim().isNotEmpty ? creator.name.trim()[0] : 'ا';

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: highlighted ? AsbColors.accentOchre : p.border,
          width: highlighted ? 1.8 : 1.2,
        ),
        color: p.bgSurface,
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: AsbColors.accentOchre.withAlpha(42),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: ClipOval(
        child: creator.imageUrl.isEmpty
            ? _fallback(p, initial)
            : CachedNetworkImage(
                imageUrl: creator.imageUrl,
                fit: BoxFit.cover,
                placeholder: (_, __) => _fallback(p, initial),
                errorWidget: (_, __, ___) => _fallback(p, initial),
              ),
      ),
    );
  }

  Widget _fallback(AsbPalette p, String initial) {
    return Container(
      color: p.bgSurfaceHover,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: AsbTheme.fontDisplay,
          fontSize: size * 0.36,
          color: AsbColors.accentOchre,
        ),
      ),
    );
  }
}

/// Maps Asb category IDs to clean Material fallback icons where needed.
IconData asbCategoryIcon(String categoryId) {
  switch (categoryId) {
    case 'flash-fiction':
      return Icons.bolt_rounded;
    case 'short-story':
      return Icons.menu_book_outlined;
    case 'novelette':
      return Icons.bookmark_border_rounded;
    case 'novel':
      return Icons.book_outlined;
    case 'non-fiction':
      return Icons.edit_outlined;
    case 'magazine':
      return Icons.newspaper_outlined;
    case 'support':
      return Icons.favorite_border_rounded;
    default:
      return Icons.auto_stories_outlined;
  }
}
