import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../auth/auth_provider.dart';

/// Main 5-tab navigation shell matching `asbpub`'s mobile header and bottom tab bar.
///
/// Tabs (in RTL order):
/// 0: خانه
/// 1: دسته‌ها
/// 2: جست‌وجو (center Asb horse icon)
/// 3: کتابخانه
/// 4: حساب من / ورود
class MainShell extends ConsumerWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onTapTab(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
    final themeMode = ref.watch(themeModeProvider);
    final auth = ref.watch(authProvider);
    final isDark = themeMode == ThemeMode.dark;
    final current = navigationShell.currentIndex;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: GestureDetector(
          onTap: () => _onTapTab(0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                'assets/images/favicon.svg',
                width: 28,
                height: 28,
                colorFilter: ColorFilter.mode(
                  palette.textMain,
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'نشر اسب',
                style: TextStyle(
                  fontFamily: AsbFonts.brand,
                  fontSize: 22,
                  color: palette.textMain,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: isDark ? 'حالت روشن' : 'حالت تیره',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
              color: palette.textMain,
            ),
          ),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: palette.border),
        ),
      ),
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          border: Border(top: BorderSide(color: palette.border)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                _NavTabItem(
                  label: 'خانه',
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  selected: current == 0,
                  onTap: () => _onTapTab(0),
                ),
                _NavTabItem(
                  label: 'دسته‌ها',
                  icon: Icons.grid_view_outlined,
                  activeIcon: Icons.grid_view_rounded,
                  selected: current == 1,
                  onTap: () => _onTapTab(1),
                ),
                _CenterSearchTabItem(
                  selected: current == 2,
                  onTap: () => _onTapTab(2),
                ),
                _NavTabItem(
                  label: 'کتابخانه',
                  icon: Icons.auto_stories_outlined,
                  activeIcon: Icons.auto_stories_rounded,
                  selected: current == 3,
                  onTap: () => _onTapTab(3),
                ),
                _NavTabItem(
                  label: auth.shortTabLabel,
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  selected: current == 4,
                  onTap: () => _onTapTab(4),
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
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 11,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterSearchTabItem extends StatelessWidget {
  const _CenterSearchTabItem({
    required this.selected,
    required this.onTap,
  });

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final color = selected ? AsbColors.ochre : palette.textMain;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: selected
                    ? AsbColors.ochre.withValues(alpha: 0.16)
                    : palette.surfaceAlt,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AsbColors.ochre : palette.border,
                ),
              ),
              padding: const EdgeInsets.all(5),
              child: SvgPicture.asset(
                'assets/images/favicon.svg',
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'جست‌وجو',
              maxLines: 1,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AsbColors.ochre : palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
