import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../search/search_overlay.dart';
import 'categories_drawer.dart';

/// Main 5-tab navigation shell mirrored 1:1 from `asbpub.ir`
/// (`templates/_header.html`, `templates/_footer.html`, `03-header-nav.css`):
///
/// Header: height 64px, centered `typo_part1.svg` (72x20), far-left moon/sun SVG.
/// Bottom bar: height 64px, 1px top hairline (NO shadow), exact 24px SVGs,
/// seamless raised 56x56 horse search button with top arc only.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  bool _searchOpen = false;

  void _onTapTab(int index) {
    if (_searchOpen) setState(() => _searchOpen = false);
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  void _toggleSearch() {
    setState(() => _searchOpen = !_searchOpen);
  }

  void _openCategoriesDrawer() {
    if (_searchOpen) setState(() => _searchOpen = false);
    showAsbCategoriesDrawer(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);
    final current = widget.navigationShell.currentIndex;

    return Scaffold(
      appBar: AsbWordmarkHeader(
        showBack: false,
        onLogoTap: () => _onTapTab(0),
      ),
      body: Stack(
        children: [
          widget.navigationShell,
          AsbSlideDownSearch(
            visible: _searchOpen,
            onClose: () => setState(() => _searchOpen = false),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(top: BorderSide(color: palette.border, width: 1)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: AsbSpacing.bottomNavHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    _SvgNavTabItem(
                      label: 'خانه',
                      svg: (!_searchOpen && current == 0)
                          ? AsbIcons.homeFilled
                          : AsbIcons.homeOutline,
                      selected: !_searchOpen && current == 0,
                      onTap: () => _onTapTab(0),
                    ),
                    _SvgNavTabItem(
                      label: 'دسته‌ها',
                      svg: (!_searchOpen && current == 1)
                          ? AsbIcons.categoriesFilled
                          : AsbIcons.categoriesOutline,
                      selected: !_searchOpen && current == 1,
                      onTap: _openCategoriesDrawer,
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: _toggleSearch,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(width: 24, height: 24),
                            const SizedBox(height: 4),
                            Text(
                              'جست‌وجو',
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 11.2,
                                fontWeight: FontWeight.w600,
                                color: _searchOpen
                                    ? AsbColors.ochre
                                    : palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _LibraryNavTabItem(
                      selected: !_searchOpen && current == 3,
                      onTap: () {
                        if (!auth.isLoggedIn) {
                          if (_searchOpen) setState(() => _searchOpen = false);
                          showAsbAuthModal(
                            context,
                            title: 'کتابخانه‌ی شخصی شما',
                            description:
                                'برای استفاده از کتابخانه لطفاً وارد شوید یا ثبت‌نام کنید.',
                          );
                        } else {
                          _onTapTab(3);
                        }
                      },
                    ),
                    _SvgNavTabItem(
                      label: auth.isLoggedIn ? 'حساب من' : 'ورود | ثبت‌نام',
                      svg: (!_searchOpen && current == 4)
                          ? AsbIcons.profileFilled
                          : AsbIcons.profileOutline,
                      selected: !_searchOpen && current == 4,
                      onTap: () {
                        if (!auth.isLoggedIn) {
                          if (_searchOpen) setState(() => _searchOpen = false);
                          showAsbAuthModal(context);
                        } else {
                          _onTapTab(4);
                        }
                      },
                    ),
                  ],
                ),
                Positioned(
                  top: -24,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _RaisedHorseCircle(
                      active: _searchOpen || current == 2,
                      surfaceColor: palette.surface,
                      arcColor:
                          _searchOpen ? AsbColors.ochre : palette.border,
                      horseColor:
                          _searchOpen ? AsbColors.ochre : palette.textSecondary,
                      onTap: _toggleSearch,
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
}

class _SvgNavTabItem extends StatelessWidget {
  const _SvgNavTabItem({
    required this.label,
    required this.svg,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String svg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final color = selected ? AsbColors.ochre : palette.textSecondary;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AsbSvgIcon(svg, size: 24, color: color),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.2,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryNavTabItem extends StatelessWidget {
  const _LibraryNavTabItem({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final color = selected ? AsbColors.ochre : palette.textSecondary;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              'assets/images/icon_books_stack.svg',
              width: 24,
              height: 24,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
            const SizedBox(height: 4),
            Text(
              'کتابخانه',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RaisedHorseCircle extends StatelessWidget {
  const _RaisedHorseCircle({
    required this.active,
    required this.surfaceColor,
    required this.arcColor,
    required this.horseColor,
    required this.onTap,
  });

  final bool active;
  final Color surfaceColor;
  final Color arcColor;
  final Color horseColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: CustomPaint(
        painter: _RaisedTopArcPainter(color: arcColor),
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: surfaceColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: SvgPicture.asset(
            'assets/images/favicon.svg',
            width: 32,
            height: 32,
            colorFilter: ColorFilter.mode(horseColor, BlendMode.srcIn),
          ),
        ),
      ),
    );
  }
}

/// Draws ONLY the upper 180-degree hairline arc (`box-shadow: 0 -1px 0 0`) so
/// the raised circle merges cleanly into the bottom navigation bar.
class _RaisedTopArcPainter extends CustomPainter {
  const _RaisedTopArcPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    canvas.drawArc(rect, math.pi, math.pi, false, paint);
  }

  @override
  bool shouldRepaint(covariant _RaisedTopArcPainter oldDelegate) =>
      oldDelegate.color != color;
}
