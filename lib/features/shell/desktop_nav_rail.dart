import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';

/// Adaptive RTL side navigation rail for tablets (`840..1159px`, compact
/// `88px`) and desktop monitors (`>= 1160px`, expanded `224px`).
class AsbDesktopNavRail extends StatelessWidget {
  const AsbDesktopNavRail({
    super.key,
    required this.expanded,
    required this.currentIndex,
    required this.searchOpen,
    required this.isLoggedIn,
    required this.isDark,
    required this.onHomeTap,
    required this.onCategoriesTap,
    required this.onSearchTap,
    required this.onLibraryTap,
    required this.onProfileTap,
    required this.onToggleTheme,
  });

  final bool expanded;
  final int currentIndex;
  final bool searchOpen;
  final bool isLoggedIn;
  final bool isDark;
  final VoidCallback onHomeTap;
  final VoidCallback onCategoriesTap;
  final VoidCallback onSearchTap;
  final VoidCallback onLibraryTap;
  final VoidCallback onProfileTap;
  final VoidCallback onToggleTheme;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final railWidth =
        expanded ? kAsbExpandedRailWidth : kAsbCompactRailWidth;
    final shortcutLabel =
        defaultTargetPlatform == TargetPlatform.macOS ? '⌘K' : 'Ctrl+K';

    return Container(
      width: railWidth,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(
          left: BorderSide(color: palette.border, width: 1),
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: expanded ? 14 : 10,
            vertical: 16,
          ),
          child: Column(
            crossAxisAlignment: expanded
                ? CrossAxisAlignment.stretch
                : CrossAxisAlignment.center,
            children: [
              // Brand header (horse emblem + wordmark when expanded)
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onHomeTap,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: expanded ? 10 : 8,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisAlignment: expanded
                          ? MainAxisAlignment.start
                          : MainAxisAlignment.center,
                      children: [
                        SvgPicture.asset(
                          'assets/images/favicon.svg',
                          width: 30,
                          height: 30,
                          colorFilter: const ColorFilter.mode(
                            AsbColors.ochre,
                            BlendMode.srcIn,
                          ),
                        ),
                        if (expanded) ...[
                          const SizedBox(width: 12),
                          Text(
                            'نشر اسب',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: palette.textPrimary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _RailItem(
                expanded: expanded,
                label: 'خانه',
                svg: (!searchOpen && currentIndex == 0)
                    ? AsbIcons.homeFilled
                    : AsbIcons.homeOutline,
                selected: !searchOpen && currentIndex == 0,
                onTap: onHomeTap,
              ),
              const SizedBox(height: 6),
              _RailItem(
                expanded: expanded,
                label: 'دسته‌ها',
                svg: (!searchOpen && currentIndex == 1)
                    ? AsbIcons.categoriesFilled
                    : AsbIcons.categoriesOutline,
                selected: !searchOpen && currentIndex == 1,
                onTap: onCategoriesTap,
              ),
              const SizedBox(height: 6),
              _RailItem(
                expanded: expanded,
                label: 'جست‌وجو',
                assetPath: 'assets/images/favicon.svg',
                selected: searchOpen || currentIndex == 2,
                trailingBadge: expanded ? shortcutLabel : null,
                onTap: onSearchTap,
              ),
              const SizedBox(height: 6),
              _RailItem(
                expanded: expanded,
                label: 'کتاب‌خانه',
                assetPath: 'assets/images/icon_books_stack.svg',
                selected: !searchOpen && currentIndex == 3,
                onTap: onLibraryTap,
              ),
              const SizedBox(height: 6),
              _RailItem(
                expanded: expanded,
                label: isLoggedIn ? 'حساب من' : 'ورود | ثبت‌نام',
                svg: (!searchOpen && currentIndex == 4)
                    ? AsbIcons.profileFilled
                    : AsbIcons.profileOutline,
                selected: !searchOpen && currentIndex == 4,
                onTap: onProfileTap,
              ),
              const Spacer(),
              Divider(color: palette.border, height: 24),
              _RailItem(
                expanded: expanded,
                label: isDark ? 'حالت روشن' : 'حالت تاریک',
                svg: isDark ? AsbIcons.sun : AsbIcons.moon,
                selected: false,
                onTap: onToggleTheme,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.expanded,
    required this.label,
    required this.selected,
    required this.onTap,
    this.svg,
    this.assetPath,
    this.trailingBadge,
  });

  final bool expanded;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? svg;
  final String? assetPath;
  final String? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = selected ? AsbColors.ochre : palette.textSecondary;
    final bg = selected
        ? AsbColors.ochre.withValues(alpha: 0.12)
        : Colors.transparent;

    final iconWidget = assetPath != null
        ? SvgPicture.asset(
            assetPath!,
            width: 22,
            height: 22,
            colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
          )
        : AsbSvgIcon(svg!, size: 22, color: fg);

    if (!expanded) {
      return Tooltip(
        message: label,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 54,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  iconWidget,
                  const SizedBox(height: 3),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 10.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              iconWidget,
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? AsbColors.ochre : palette.textPrimary,
                  ),
                ),
              ),
              if (trailingBadge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.border, width: 1),
                  ),
                  child: Text(
                    trailingBadge!,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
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
