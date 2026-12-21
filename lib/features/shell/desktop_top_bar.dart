import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_support_animations.dart';
import 'categories_drawer.dart';

/// Unified site-style top navigation header and custom frameless window
/// titlebar for desktop & landscape-tablet screens (`>= 900px`).
///
/// Mirrors `asbpub.org`'s single-row RTL header on the exact same `palette.body`
/// surface so there is zero color mismatch and no duplicate mobile header.
class AsbDesktopTopBar extends StatefulWidget {
  const AsbDesktopTopBar({
    super.key,
    required this.location,
    required this.currentIndex,
    required this.searchOpen,
    required this.isLoggedIn,
    required this.isDark,
    required this.onBackTap,
    required this.onHomeTap,
    required this.onCategorySelected,
    required this.onSearchTap,
    required this.onLibraryTap,
    required this.onProfileTap,
    required this.onToggleTheme,
  });

  final String location;
  final int currentIndex;
  final bool searchOpen;
  final bool isLoggedIn;
  final bool isDark;
  final VoidCallback onBackTap;
  final VoidCallback onHomeTap;
  final ValueChanged<String> onCategorySelected;
  final VoidCallback onSearchTap;
  final VoidCallback onLibraryTap;
  final VoidCallback onProfileTap;
  final VoidCallback onToggleTheme;

  @override
  State<AsbDesktopTopBar> createState() => _AsbDesktopTopBarState();
}

class _AsbDesktopTopBarState extends State<AsbDesktopTopBar> {
  final MenuController _categoriesMenuController = MenuController();
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    if (isDesktopNative) {
      unawaited(_syncMaximizedState());
    }
  }

  Future<void> _syncMaximizedState() async {
    final maximized = await DesktopWindowControls.isMaximized();
    if (mounted && maximized != _isMaximized) {
      setState(() => _isMaximized = maximized);
    }
  }

  Future<void> _handleToggleMaximize() async {
    final next = await DesktopWindowControls.toggleMaximize();
    if (mounted) {
      setState(() => _isMaximized = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final width = MediaQuery.sizeOf(context).width;
    final showWindowsControls = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.linux);
    final reserveMacTrafficLights =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
    final showShortcutBadge = width >= 1060;
    final shortcutLabel =
        defaultTargetPlatform == TargetPlatform.macOS ? '⌘K' : 'Ctrl+K';
    final canGoBack = widget.location != '/' && widget.location.isNotEmpty;
    final brandColor =
        widget.isDark ? AsbColors.brandCream : palette.textPrimary;

    return Container(
      height: kAsbDesktopTopBarHeight + 1,
      decoration: BoxDecoration(
        color: palette.body,
        border: Border(
          bottom: BorderSide(color: palette.border, width: 1),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Drag & double-click-to-maximize only on empty titlebar space,
          // never competing with interactive nav buttons or MenuAnchor.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => unawaited(DesktopWindowControls.startDrag()),
              onDoubleTap: () => unawaited(_handleToggleMaximize()),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.only(
              start: 18,
              end: showWindowsControls
                  ? 8
                  : (reserveMacTrafficLights ? 76 : 16),
            ),
            child: Row(
              children: [
                // Far right (RTL start): optional Back arrow + monochrome brand mark
                if (canGoBack) ...[
                  _TopBarIconButton(
                    tooltip: 'بازگشت',
                    onTap: widget.onBackTap,
                    child: AsbSvgIcon(
                      AsbIcons.backArrow,
                      size: 20,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: widget.onHomeTap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Semantics(
                        label: 'نشر اسب',
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SvgPicture.asset(
                              'assets/images/favicon.svg',
                              width: 24,
                              height: 24,
                              colorFilter: ColorFilter.mode(
                                brandColor,
                                BlendMode.srcIn,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SvgPicture.asset(
                              'assets/images/typo_part1.svg',
                              width: 68,
                              height: 19,
                              colorFilter: ColorFilter.mode(
                                brandColor,
                                BlendMode.srcIn,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Center navigation links
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _TopBarNavLink(
                            label: 'خانه',
                            selected: !widget.searchOpen &&
                                widget.currentIndex == 0,
                            onTap: widget.onHomeTap,
                          ),
                          const SizedBox(width: 6),
                          _CategoriesDropdownButton(
                            controller: _categoriesMenuController,
                            selected: !widget.searchOpen &&
                                widget.currentIndex == 1,
                            onCategorySelected: widget.onCategorySelected,
                          ),
                          const SizedBox(width: 6),
                          _TopBarNavLink(
                            label: 'جست‌وجو',
                            selected:
                                widget.searchOpen || widget.currentIndex == 2,
                            trailingBadge:
                                showShortcutBadge ? shortcutLabel : null,
                            onTap: widget.onSearchTap,
                          ),
                          const SizedBox(width: 6),
                          _TopBarNavLink(
                            label: 'کتاب‌خانه',
                            selected: !widget.searchOpen &&
                                widget.currentIndex == 3,
                            onTap: widget.onLibraryTap,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Far left (RTL end): Account + Theme toggle + Custom window buttons
                _AccountPillButton(
                  isLoggedIn: widget.isLoggedIn,
                  selected: !widget.searchOpen && widget.currentIndex == 4,
                  onTap: widget.onProfileTap,
                ),
                const SizedBox(width: 6),
                _TopBarIconButton(
                  tooltip: widget.isDark ? 'حالت روشن' : 'حالت تاریک',
                  onTap: widget.onToggleTheme,
                  child: AsbSvgIcon(
                    widget.isDark ? AsbIcons.sun : AsbIcons.moon,
                    size: 20,
                    color: palette.textPrimary,
                  ),
                ),
                if (showWindowsControls) ...[
                  Container(
                    width: 1,
                    height: 20,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: palette.border,
                  ),
                  _WindowControlButton(
                    tooltip: 'کوچک کردن',
                    onTap: () => unawaited(DesktopWindowControls.minimize()),
                    icon: _WindowControlIcon.minimize,
                  ),
                  const SizedBox(width: 2),
                  _WindowControlButton(
                    tooltip: _isMaximized ? 'بازیابی اندازه' : 'بزرگ‌نمایی',
                    onTap: () => unawaited(_handleToggleMaximize()),
                    icon: _isMaximized
                        ? _WindowControlIcon.restore
                        : _WindowControlIcon.maximize,
                  ),
                  const SizedBox(width: 2),
                  _WindowControlButton(
                    tooltip: 'بستن',
                    isClose: true,
                    onTap: () => unawaited(DesktopWindowControls.close()),
                    icon: _WindowControlIcon.close,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBarNavLink extends StatelessWidget {
  const _TopBarNavLink({
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailingBadge,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? trailingBadge;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = selected ? AsbColors.ochre : palette.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? AsbColors.ochre : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: fg,
                ),
              ),
              if (trailingBadge != null) ...[
                const SizedBox(width: 7),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    trailingBadge!,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: palette.textSecondary,
                      height: 1.1,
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

class _CategoriesDropdownButton extends StatelessWidget {
  const _CategoriesDropdownButton({
    required this.controller,
    required this.selected,
    required this.onCategorySelected,
  });

  final MenuController controller;
  final bool selected;
  final ValueChanged<String> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = selected ? AsbColors.ochre : palette.textPrimary;

    return MenuAnchor(
      controller: controller,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll<Color>(palette.surface),
        elevation: const WidgetStatePropertyAll<double>(10),
        shadowColor: const WidgetStatePropertyAll<Color>(Color(0x38000000)),
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
        ),
      ),
      menuChildren: [
        for (final entry in kAsbCategoryDrawerEntries)
          MenuItemButton(
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll<Size>(Size(200, 42)),
              padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              shape: WidgetStatePropertyAll<OutlinedBorder>(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              overlayColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.hovered) ||
                    states.contains(WidgetState.focused)) {
                  return AsbColors.ochre.withValues(alpha: 0.10);
                }
                return Colors.transparent;
              }),
            ),
            onPressed: () => onCategorySelected(entry.route),
            leadingIcon: entry.route == '/support'
                ? const AsbSupportHeartIcon(
                    size: 18,
                    color: AsbColors.ochre,
                  )
                : AsbSvgIcon(
                    entry.svgIcon,
                    size: 18,
                    color: AsbColors.ochre,
                  ),
            child: Text(
              entry.title,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
      ],
      builder: (context, menuController, child) {
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
            onTap: () {
              if (menuController.isOpen) {
                menuController.close();
              } else {
                menuController.open();
              }
            },
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected ? AsbColors.ochre : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'دسته‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    menuController.isOpen
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: fg,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AccountPillButton extends StatelessWidget {
  const _AccountPillButton({
    required this.isLoggedIn,
    required this.selected,
    required this.onTap,
  });

  final bool isLoggedIn;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = selected ? AsbColors.ochre : palette.textPrimary;

    return Material(
      color: selected
          ? AsbColors.ochre.withValues(alpha: 0.10)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AsbColors.ochre.withValues(alpha: 0.55)
                  : palette.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(
                selected ? AsbIcons.profileFilled : AsbIcons.profileOutline,
                size: 17,
                color: fg,
              ),
              const SizedBox(width: 7),
              Text(
                isLoggedIn ? 'حساب من' : 'ورود | ثبت‌نام',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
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

class _TopBarIconButton extends StatelessWidget {
  const _TopBarIconButton({
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}

enum _WindowControlIcon { minimize, maximize, restore, close }

class _WindowControlButton extends StatefulWidget {
  const _WindowControlButton({
    required this.tooltip,
    required this.onTap,
    required this.icon,
    this.isClose = false,
  });

  final String tooltip;
  final VoidCallback onTap;
  final _WindowControlIcon icon;
  final bool isClose;

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final bg = _hovered
        ? (widget.isClose
            ? const Color(0xFFC93B3B)
            : palette.surfaceHover)
        : Colors.transparent;
    final fg = _hovered && widget.isClose ? Colors.white : palette.textPrimary;

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 36,
            height: 34,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: CustomPaint(
                size: const Size(11, 11),
                painter: _WindowControlGlyphPainter(
                  icon: widget.icon,
                  color: fg,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WindowControlGlyphPainter extends CustomPainter {
  const _WindowControlGlyphPainter({
    required this.icon,
    required this.color,
  });

  final _WindowControlIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (icon) {
      case _WindowControlIcon.minimize:
        canvas.drawLine(
          Offset(0.5, size.height * 0.55),
          Offset(size.width - 0.5, size.height * 0.55),
          paint,
        );
      case _WindowControlIcon.maximize:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.8, 0.8, size.width - 1.6, size.height - 1.6),
            const Radius.circular(1.5),
          ),
          paint,
        );
      case _WindowControlIcon.restore:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0.6, 2.8, size.width - 3.4, size.height - 3.4),
            const Radius.circular(1.2),
          ),
          paint,
        );
        final backPath = Path()
          ..moveTo(2.8, 2.8)
          ..lineTo(2.8, 0.8)
          ..lineTo(size.width - 0.8, 0.8)
          ..lineTo(size.width - 0.8, size.height - 2.8)
          ..lineTo(size.width - 2.8, size.height - 2.8);
        canvas.drawPath(backPath, paint);
      case _WindowControlIcon.close:
        canvas.drawLine(
          const Offset(1, 1),
          Offset(size.width - 1, size.height - 1),
          paint,
        );
        canvas.drawLine(
          Offset(size.width - 1, 1),
          Offset(1, size.height - 1),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _WindowControlGlyphPainter oldDelegate) {
    return oldDelegate.icon != icon || oldDelegate.color != color;
  }
}
