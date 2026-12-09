import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../auth/auth_provider.dart';
import '../search/search_overlay.dart';
import 'categories_drawer.dart';

/// Main 5-tab navigation shell mirrored 1:1 from `asbpub.ir`:
///
/// Header: centered `typo_part1.svg` wordmark, far-left moon/sun toggle.
/// Bottom bar (RTL): `خانه`, `دسته‌ها` (bottom drawer), raised center horse
/// `جست‌وجو` (slide-down search), `کتابخانه` (custom stacked books SVG),
/// `حساب من` / `ورود | ثبت‌نام`.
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
          border: Border(top: BorderSide(color: palette.border)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    _NavTabItem(
                      label: 'خانه',
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      selected: !_searchOpen && current == 0,
                      onTap: () => _onTapTab(0),
                    ),
                    _NavTabItem(
                      label: 'دسته‌ها',
                      icon: Icons.grid_view_outlined,
                      activeIcon: Icons.grid_view_rounded,
                      selected: !_searchOpen && current == 1,
                      onTap: _openCategoriesDrawer,
                    ),
                    const SizedBox(width: 76),
                    _LibraryNavTabItem(
                      selected: !_searchOpen && current == 3,
                      onTap: () => _onTapTab(3),
                    ),
                    _NavTabItem(
                      label: auth.isLoggedIn ? 'حساب من' : 'ورود | ثبت‌نام',
                      icon: Icons.person_outline_rounded,
                      activeIcon: Icons.person_rounded,
                      selected: !_searchOpen && current == 4,
                      onTap: () => _onTapTab(4),
                    ),
                  ],
                ),
                Positioned(
                  top: -22,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _CenterRaisedHorseSearch(
                      active: _searchOpen || current == 2,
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

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final color = selected ? AsbColors.ochre : palette.textMuted;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(selected ? activeIcon : icon, size: 22, color: color),
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
    final color = selected ? AsbColors.ochre : palette.textMuted;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              'assets/images/icon_books_stack.svg',
              width: 22,
              height: 22,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
            const SizedBox(height: 3),
            Text(
              'کتابخانه',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterRaisedHorseSearch extends StatelessWidget {
  const _CenterRaisedHorseSearch({
    required this.active,
    required this.onTap,
  });

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fgColor = active ? AsbColors.ochre : palette.textMain;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: palette.surface,
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? AsbColors.ochre : palette.border,
                width: active ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: active
                      ? AsbColors.ochre.withValues(alpha: 0.22)
                      : Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            padding: const EdgeInsets.all(11),
            child: SvgPicture.asset(
              'assets/images/favicon.svg',
              colorFilter: ColorFilter.mode(fgColor, BlendMode.srcIn),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'جست‌وجو',
            maxLines: 1,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? AsbColors.ochre : palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
