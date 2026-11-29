import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../data/providers/catalog_provider.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../catalog/category_screen.dart';
import '../home/home_screen.dart';
import '../library/library_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';

/// Root navigation shell mirroring the mobile website of https://www.asbpub.ir:
/// - Exact mobile header: centered typo_part1.svg wordmark + theme toggle ONLY
/// - Exact mobile bottom nav: خانه | دسته‌ها | [raised circular horse جست‌وجو] | کتابخانه | ورود | ثبت‌نام
/// - Exact rounded-top categories drawer with 7 bordered full-width rows
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Active tab index: 0 = Home, 1 = Search, 2 = Library, 3 = Profile.
  int _activeTab = 0;

  void _selectTab(int index) {
    if (_activeTab == index) return;
    setState(() => _activeTab = index);
  }

  void _openCategoriesDrawer() {
    final p = context.asb;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bgSurface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ...AsbConfig.drawerCategories.map((cat) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: p.bgBody,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          if (cat.isExternalSupport) {
                            _openSupportLink();
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => CategoryScreen(
                                title: cat.title,
                                subtitle: cat.subtitle,
                                categoryId: cat.id,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: p.border, width: 1),
                          ),
                          child: Row(
                            children: [
                              AsbSvgIcon(
                                AsbSvgIcons.forCategory(cat.id),
                                size: 20,
                                color: AsbColors.accentOchre,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  cat.title,
                                  style: TextStyle(
                                    fontFamily: AsbTheme.fontBody,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSupportLink() async {
    final uri = Uri.parse(AsbConfig.supportUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final themeCtrl = context.watch<ThemeController>();
    final catalog = context.watch<CatalogProvider>();

    return Scaffold(
      backgroundColor: p.bgBody,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(60),
        child: Container(
          decoration: BoxDecoration(
            color: p.headerBg,
            border: Border(
              bottom: BorderSide(color: p.headerBorder, width: 1),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  // Leading slot kept empty on home (mirrors installed PWA header)
                  const SizedBox(width: 52),
                  // Dead-center «نشر اسب» wordmark ONLY (matches mobile-top.png)
                  Expanded(
                    child: Center(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _selectTab(0),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: AsbWordmark(
                            width: 78,
                            height: 22,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Trailing slot: Moon / Sun theme toggle button
                  SizedBox(
                    width: 52,
                    child: IconButton(
                      tooltip: themeCtrl.isDark ? 'حالت روز' : 'حالت شب',
                      onPressed: themeCtrl.toggleTheme,
                      icon: AsbSvgIcon(
                        themeCtrl.isDark
                            ? AsbSvgIcons.sunOutline
                            : AsbSvgIcons.moonOutline,
                        size: 21,
                        color: p.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _activeTab,
        children: [
          HomeScreen(
            onOpenSearch: () => _selectTab(1),
            onOpenCategories: _openCategoriesDrawer,
          ),
          const SearchScreen(),
          LibraryScreen(
            onOpenAuthTab: () => _selectTab(3),
            onBrowseHome: () => _selectTab(0),
          ),
          ProfileScreen(catalog: catalog),
        ],
      ),
      bottomNavigationBar: _AsbMobileBottomNav(
        activeTab: _activeTab,
        onTapHome: () => _selectTab(0),
        onTapCategories: _openCategoriesDrawer,
        onTapSearch: () => _selectTab(1),
        onTapLibrary: () => _selectTab(2),
        onTapProfile: () => _selectTab(3),
      ),
    );
  }
}

/// Exact pixel-for-pixel mobile bottom navigation bar mirroring 03-header-nav.css:
/// - 64px height + safe area bottom, bgSurface, 1px top hairline, zero heavy shadow
/// - Center raised 56x56 circular surface dome rising 22px above the bar with 1px hairline arc
///   holding the 30x30 horse SVG (asblogo.svg) and «جست‌وجو» below
/// - Tabs (RTL right-to-left): خانه | دسته‌ها | جست‌وجو | کتابخانه | ورود | ثبت‌نام
class _AsbMobileBottomNav extends StatelessWidget {
  const _AsbMobileBottomNav({
    required this.activeTab,
    required this.onTapHome,
    required this.onTapCategories,
    required this.onTapSearch,
    required this.onTapLibrary,
    required this.onTapProfile,
  });

  final int activeTab;
  final VoidCallback onTapHome;
  final VoidCallback onTapCategories;
  final VoidCallback onTapSearch;
  final VoidCallback onTapLibrary;
  final VoidCallback onTapProfile;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final isSearchActive = activeTab == 1;

    return Container(
      color: p.bgSurface,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          // Top hairline + 5-column row
          Container(
            height: 64 + bottomInset,
            padding: EdgeInsets.only(bottom: bottomInset),
            decoration: BoxDecoration(
              color: p.bgSurface,
              border: Border(
                top: BorderSide(color: p.border, width: 1),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _BottomNavTab(
                    svg: activeTab == 0
                        ? AsbSvgIcons.homeFilled
                        : AsbSvgIcons.homeOutline,
                    label: 'خانه',
                    active: activeTab == 0,
                    onTap: onTapHome,
                  ),
                ),
                Expanded(
                  child: _BottomNavTab(
                    svg: AsbSvgIcons.categoriesGrid,
                    label: 'دسته‌ها',
                    active: false,
                    onTap: onTapCategories,
                  ),
                ),
                // Center placeholder aligning «جست‌وجو» label with the other 4 tabs
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTapSearch,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Text(
                          'جست‌وجو',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbTheme.fontBody,
                            fontSize: 10.5,
                            fontWeight: isSearchActive
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSearchActive
                                ? AsbColors.accentOchre
                                : p.textSecondary,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _BottomNavTab(
                    svg: AsbSvgIcons.libraryBooks,
                    iconSize: 22,
                    label: 'کتابخانه',
                    active: activeTab == 2,
                    onTap: onTapLibrary,
                  ),
                ),
                Expanded(
                  child: _BottomNavTab(
                    svg: AsbSvgIcons.profileOutline,
                    label: 'ورود | ثبت‌نام',
                    active: activeTab == 3,
                    onTap: onTapProfile,
                  ),
                ),
              ],
            ),
          ),

          // Raised circular surface dome rising 22px above the bottom bar
          Positioned(
            top: -22,
            child: GestureDetector(
              onTap: onTapSearch,
              child: SizedBox(
                width: 58,
                height: 58,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Subtle top hairline arc matching box-shadow: 0 -1px 0 0 var(--border-color)
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: p.bgSurface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSearchActive
                              ? AsbColors.accentOchre
                              : p.border.withAlpha(170),
                          width: isSearchActive ? 1.4 : 0.9,
                        ),
                      ),
                    ),
                    // Mask lower half of dome border seamlessly into bar surface
                    Positioned(
                      bottom: 0,
                      child: Container(
                        width: 58,
                        height: 22,
                        color: p.bgSurface,
                      ),
                    ),
                    // Horse silhouette icon (30x30)
                    AsbLogoMark(
                      size: 30,
                      color: isSearchActive
                          ? AsbColors.accentOchre
                          : p.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavTab extends StatelessWidget {
  const _BottomNavTab({
    required this.svg,
    required this.label,
    required this.active,
    required this.onTap,
    this.iconSize = 21,
  });

  final String svg;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final color = active ? AsbColors.accentOchre : p.textSecondary;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AsbSvgIcon(svg, size: iconSize, color: color),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbTheme.fontBody,
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: color,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 7),
        ],
      ),
    );
  }
}
