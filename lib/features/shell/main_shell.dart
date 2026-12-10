import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/update_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../auth/turnstile_service.dart';
import '../search/search_overlay.dart';
import 'categories_drawer.dart';
import 'launch_horse_overlay.dart';

/// Resolves the highlighted bottom-nav tab index for the active [location],
/// returning `-1` on work/info pages where no single tab is active.
int resolveAsbBottomNavTabIndex(String location) {
  final path = location.isEmpty ? '/' : location;
  if (path == '/') return 0;
  if (path == '/categories' ||
      path.startsWith('/category/') ||
      path == '/short-story' ||
      path == '/flash-fiction' ||
      path == '/novelette' ||
      path == '/novel' ||
      path == '/non-fiction' ||
      path == '/magazine' ||
      path.startsWith('/series/') ||
      path.startsWith('/creators')) {
    return 1;
  }
  if (path == '/search') return 2;
  if (path == '/library') return 3;
  if (path == '/profile') return 4;
  return -1;
}

/// Persistent site shell rendered around all non-reader pages so the bottom
/// navigation bar and instant horse search remain accessible everywhere
/// (`templates/_footer.html`, `03-header-nav.css`), hidden only inside the Reader.
class AsbPersistentShell extends ConsumerStatefulWidget {
  const AsbPersistentShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<AsbPersistentShell> createState() => _AsbPersistentShellState();
}

class _AsbPersistentShellState extends ConsumerState<AsbPersistentShell> {
  static bool _updatePromptedThisSession = false;

  final GlobalKey _searchHorseKey = GlobalKey();
  bool _searchOpen = false;
  bool _hideSearchHorse = false;
  Timer? _updateTimer;
  Timer? _turnstileWarmTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_updatePromptedThisSession) {
        _updateTimer = Timer(const Duration(seconds: 2), _maybePromptUpdate);
      }
      _turnstileWarmTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        if (!ref.read(authProvider).isLoggedIn) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          unawaited(
            ref
                .read(turnstileControllerProvider.notifier)
                .prepare(isDark: isDark),
          );
        }
      });
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _turnstileWarmTimer?.cancel();
    super.dispose();
  }

  Future<void> _maybePromptUpdate() async {
    if (!mounted || _updatePromptedThisSession) return;
    final info = await ref.read(availableUpdateProvider.future);
    if (!mounted || info == null || _updatePromptedThisSession) return;
    _updatePromptedThisSession = true;

    final palette = context.asb;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: palette.border),
          ),
          title: Text(
            'نسخه‌ی جدید برنامه‌ی نشر اسب در دسترس است. مایلید به‌روز کنید؟ 💛',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
              height: 1.7,
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.textSecondary,
                side: BorderSide(color: palette.border),
              ),
              child: const Text(
                'خیر',
                style: TextStyle(fontFamily: AsbFonts.ui),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'بله',
                style: TextStyle(fontFamily: AsbFonts.ui),
              ),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'در حال دریافت نسخه‌ی جدید…',
            style: TextStyle(fontFamily: AsbFonts.ui),
          ),
        ),
      );
      final err = await ref.read(updateServiceProvider).installUpdate(info);
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(err, style: const TextStyle(fontFamily: AsbFonts.ui)),
          ),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant AsbPersistentShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location != oldWidget.location && _searchOpen) {
      _searchOpen = false;
    }
  }

  void _goRoute(String target) {
    if (_searchOpen) setState(() => _searchOpen = false);
    context.go(target);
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
    final current = resolveAsbBottomNavTabIndex(widget.location);
    final headerBottom = MediaQuery.paddingOf(context).top + 64.0;

    return Stack(
      children: [
        Scaffold(
          body: Stack(
            children: [
              widget.child,
              AsbSlideDownSearch(
                visible: _searchOpen,
                topOffset: headerBottom,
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
                      onTap: () => _goRoute('/'),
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
                          _goRoute('/library');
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
                          _goRoute('/profile');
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
                      horseKey: _searchHorseKey,
                      hideHorse: _hideSearchHorse,
                      onTap: _toggleSearch,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
        AsbLaunchHorseOverlay(
          targetHorseKey: _searchHorseKey,
          onFlightChanged: (hiding) {
            if (mounted && _hideSearchHorse != hiding) {
              setState(() => _hideSearchHorse = hiding);
            }
          },
        ),
      ],
    );
  }
}

class MainShell extends StatelessWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AsbWordmarkHeader(
        showBack: false,
        onLogoTap: () => navigationShell.goBranch(0, initialLocation: true),
      ),
      body: navigationShell,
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
    required this.horseKey,
    required this.hideHorse,
    required this.onTap,
  });

  final bool active;
  final Color surfaceColor;
  final Color arcColor;
  final Color horseColor;
  final GlobalKey horseKey;
  final bool hideHorse;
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
          child: Opacity(
            opacity: hideHorse ? 0.0 : 1.0,
            child: SvgPicture.asset(
              'assets/images/favicon.svg',
              key: horseKey,
              width: 32,
              height: 32,
              colorFilter: ColorFilter.mode(horseColor, BlendMode.srcIn),
            ),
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
