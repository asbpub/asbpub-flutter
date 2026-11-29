import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../catalog/category_screen.dart';
import '../home/home_screen.dart';
import '../library/library_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';

/// Main application shell mirroring Asb Publishing's mobile header,
/// 5-slot bottom navigation bar (with raised horse search button),
/// and the 7-item Categories bottom drawer from templates/_footer.html.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // 0: خانه, 1: کتابخانه, 2: ورود | ثبت‌نام
  int _tabIndex = 0;

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SearchScreen()),
    );
  }

  void _openCategorySheet() {
    final p = context.asb;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'دسته‌بندی‌های نشر',
                  style: TextStyle(
                    fontFamily: AsbTheme.fontDisplay,
                    fontSize: 19,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                _DrawerCategoryTile(
                  icon: Icons.bolt_rounded,
                  title: 'داستان برق‌آسا',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'flash-fiction',
                    'داستان برق‌آسا',
                    'جهانی بزرگ در کلماتی اندک',
                  ),
                ),
                _DrawerCategoryTile(
                  icon: Icons.menu_book_rounded,
                  title: 'داستان کوتاه',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'short-story',
                    'داستان کوتاه',
                    'لمس جهان در مجالی کوتاه',
                  ),
                ),
                _DrawerCategoryTile(
                  icon: Icons.bookmark_border_rounded,
                  title: 'داستان بلند',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'novelette',
                    'داستان بلند',
                    'پرسه در امتداد جهان',
                  ),
                ),
                _DrawerCategoryTile(
                  icon: Icons.auto_stories_rounded,
                  title: 'رمان',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'novel',
                    'رمان',
                    'زیستن دوباره‌ی جهان',
                  ),
                ),
                _DrawerCategoryTile(
                  icon: Icons.edit_note_rounded,
                  title: 'ناداستان',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'non-fiction',
                    'ناداستان',
                    'کشف جهان واقعی از دریچه‌ی روایت',
                  ),
                ),
                _DrawerCategoryTile(
                  icon: Icons.newspaper_rounded,
                  title: 'مجله‌ی اسب',
                  onTap: () => _goCategory(
                    sheetCtx,
                    'magazine',
                    'مجله‌ی اسب',
                    'تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت',
                  ),
                ),
                Divider(height: 16, color: p.border),
                _DrawerCategoryTile(
                  icon: Icons.favorite_border_rounded,
                  title: 'حمایت',
                  accent: true,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    final uri = Uri.tryParse(AsbConfig.supportUrl);
                    if (uri != null) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _goCategory(
    BuildContext sheetCtx,
    String id,
    String title,
    String subtitle,
  ) {
    Navigator.of(sheetCtx).pop();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryScreen(
          title: title,
          subtitle: subtitle,
          categoryId: id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final themeCtrl = context.watch<ThemeController>();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 62,
        leading: IconButton(
          tooltip: 'دسته‌بندی‌ها',
          onPressed: _openCategorySheet,
          icon: Icon(Icons.grid_view_rounded, size: 21, color: p.textPrimary),
        ),
        title: GestureDetector(
          onTap: () => setState(() => _tabIndex = 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbLogoMark(size: 26, color: p.textPrimary),
              const SizedBox(width: 8),
              Text(
                'نشر اسب',
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 21,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: themeCtrl.isDark ? 'حالت روشن' : 'حالت تاریک',
            onPressed: themeCtrl.toggleTheme,
            icon: Icon(
              themeCtrl.isDark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 21,
              color: p.textPrimary,
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          const HomeScreen(),
          LibraryScreen(
            onExploreCatalog: () => setState(() => _tabIndex = 0),
          ),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: _AsbBottomNavBar(
        activeTab: _tabIndex,
        onSelectHome: () => setState(() => _tabIndex = 0),
        onOpenCategories: _openCategorySheet,
        onOpenSearch: _openSearch,
        onSelectLibrary: () => setState(() => _tabIndex = 1),
        onSelectProfile: () => setState(() => _tabIndex = 2),
      ),
    );
  }
}

class _AsbBottomNavBar extends StatelessWidget {
  const _AsbBottomNavBar({
    required this.activeTab,
    required this.onSelectHome,
    required this.onOpenCategories,
    required this.onOpenSearch,
    required this.onSelectLibrary,
    required this.onSelectProfile,
  });

  final int activeTab;
  final VoidCallback onSelectHome;
  final VoidCallback onOpenCategories;
  final VoidCallback onOpenSearch;
  final VoidCallback onSelectLibrary;
  final VoidCallback onSelectProfile;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;

    return Container(
      decoration: BoxDecoration(
        color: p.headerBg,
        border: Border(top: BorderSide(color: p.headerBorder, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              _BottomNavSlot(
                icon: Icons.home_outlined,
                activeIcon: Icons.home_rounded,
                label: 'خانه',
                active: activeTab == 0,
                onTap: onSelectHome,
              ),
              _BottomNavSlot(
                icon: Icons.grid_view_outlined,
                activeIcon: Icons.grid_view_rounded,
                label: 'دسته‌ها',
                active: false,
                onTap: onOpenCategories,
              ),
              // Center raised Horse Search button matching .mobile-nav-search-btn
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onOpenSearch,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AsbColors.accentOchre,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AsbColors.accentOchre.withAlpha(90),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: AsbLogoMark(size: 22, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'جست‌وجو',
                        style: TextStyle(
                          fontFamily: AsbTheme.fontUi,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: p.foldAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _BottomNavSlot(
                icon: Icons.library_books_outlined,
                activeIcon: Icons.library_books_rounded,
                label: 'کتابخانه',
                active: activeTab == 1,
                onTap: onSelectLibrary,
              ),
              _BottomNavSlot(
                icon: Icons.person_outline_rounded,
                activeIcon: Icons.person_rounded,
                label: 'حساب من',
                active: activeTab == 2,
                onTap: onSelectProfile,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavSlot extends StatelessWidget {
  const _BottomNavSlot({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final color = active ? AsbColors.accentOchre : p.textSecondary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(active ? activeIcon : icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbTheme.fontUi,
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerCategoryTile extends StatelessWidget {
  const _DrawerCategoryTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return ListTile(
      dense: true,
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(
        icon,
        size: 20,
        color: accent ? AsbColors.accentOchre : p.textSecondary,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: AsbTheme.fontUi,
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: accent ? AsbColors.accentOchre : p.textPrimary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_left_rounded,
        size: 19,
        color: p.textSecondary,
      ),
    );
  }
}
