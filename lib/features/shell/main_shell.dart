import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/core_providers.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/orientation_helper.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../auth/onboarding_modals.dart';
import '../auth/turnstile_service.dart';
import '../gift/gift_card_widget.dart';
import '../library/library_service.dart';
import '../library/library_tab_screen.dart';
import '../search/search_overlay.dart';
import 'categories_drawer.dart';
import 'launch_horse_overlay.dart';

final tabScrollToTopTickProvider =
    StateProvider.family<int, int>((ref, tabIndex) => 0);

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
  static final Set<String> _promptedIncomingGiftCodes = <String>{};

  final GlobalKey _searchHorseKey = GlobalKey();
  bool _searchOpen = false;
  bool _hideSearchHorse = false;
  bool _exitDialogOpen = false;
  bool _checkingIncomingGifts = false;
  Timer? _updateTimer;
  Timer? _turnstileWarmTimer;
  Timer? _incomingGiftTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureNonReaderSystemUi();
      if (!_updatePromptedThisSession) {
        _updateTimer = Timer(const Duration(seconds: 2), _maybePromptUpdate);
      }
      _incomingGiftTimer = Timer(
        const Duration(milliseconds: 1200),
        () {
          if (mounted) unawaited(_checkIncomingGifts());
        },
      );
      _turnstileWarmTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!mounted) return;
        if (!ref.read(authProvider).isLoggedIn) {
          final isDark = Theme.of(context).brightness == Brightness.dark;
          unawaited(
            ref
                .read(turnstileControllerProvider.notifier)
                .prepare(isDark: isDark, allowInteractive: false),
          );
        }
      });
    });
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _turnstileWarmTimer?.cancel();
    _incomingGiftTimer?.cancel();
    super.dispose();
  }

  Future<void> _redeemIncomingGift(LibraryGiftItem gift) async {
    if (!mounted) return;
    final res = await ref.read(libraryServiceProvider).redeemGiftCode(gift.code);
    if (!mounted) return;
    if (res.ok) {
      ref.invalidate(librarySnapshotProvider);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(
          res.ok
              ? 'هدیه به کتابخانه‌ی شما اضافه شد. 💛'
              : (res.message.isNotEmpty ? res.message : 'دریافت هدیه انجام نشد.'),
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
      ),
    );
  }

  void _scheduleIncomingGiftsCheck([
    Duration delay = const Duration(milliseconds: 450),
  ]) {
    _incomingGiftTimer?.cancel();
    _incomingGiftTimer = Timer(delay, () {
      if (mounted) unawaited(_checkIncomingGifts());
    });
  }

  Future<void> _checkIncomingGifts() async {
    final auth = ref.read(authProvider);
    if (!mounted ||
        _checkingIncomingGifts ||
        !auth.isLoggedIn ||
        AsbAuthModalBox.isOpen.value ||
        ref.read(asbOnboardingBusyProvider) ||
        !asbHasDisplayName(auth.user?.userMetadata) ||
        ref.read(readerImmersiveProvider) ||
        widget.location.startsWith('/gift') ||
        _searchOpen) {
      return;
    }
    _checkingIncomingGifts = true;
    try {
      final res = await ref
          .read(apiClientProvider)
          .getApi('/my/gifts')
          .timeout(const Duration(seconds: 8));
      final latestAuth = ref.read(authProvider);
      if (!mounted ||
          !latestAuth.isLoggedIn ||
          AsbAuthModalBox.isOpen.value ||
          ref.read(asbOnboardingBusyProvider) ||
          !asbHasDisplayName(latestAuth.user?.userMetadata) ||
          ref.read(readerImmersiveProvider) ||
          widget.location.startsWith('/gift') ||
          _searchOpen) {
        return;
      }
      final rawWaiting = res['waiting'];
      if (rawWaiting is! List) return;
      LibraryGiftItem? unseen;
      for (final raw in rawWaiting) {
        if (raw is! Map<String, dynamic>) continue;
        final item = LibraryGiftItem.fromJson(
          raw,
          isWaiting: true,
          isSent: false,
        );
        if (item.code.isNotEmpty &&
            !_promptedIncomingGiftCodes.contains(item.code)) {
          unseen = item;
          break;
        }
      }
      if (unseen == null || !mounted) return;
      _promptedIncomingGiftCodes.add(unseen.code);
      final giftToShow = unseen;
      await showAsbGiftCardPreviewSheet(
        context,
        gift: giftToShow,
        readOnly: true,
        onRedeem: () => unawaited(_redeemIncomingGift(giftToShow)),
      );
    } catch (_) {
      // Non-blocking background arrival check.
    } finally {
      _checkingIncomingGifts = false;
    }
  }

  Future<void> _confirmExitApp() async {
    if (_exitDialogOpen || !mounted) return;
    _exitDialogOpen = true;
    final palette = context.asb;
    try {
      final confirm = await showDialog<bool>(
        context: context,
        useRootNavigator: true,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: palette.border),
            ),
            title: Text(
              'آیا می‌خواهید برنامه را ببندید؟',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 15.5,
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
      if (confirm == true) {
        await SystemNavigator.pop();
      }
    } finally {
      _exitDialogOpen = false;
    }
  }

  Future<void> _maybePromptUpdate() async {
    if (!mounted || _updatePromptedThisSession) return;
    final info = await ref.read(availableUpdateProvider.future);
    if (!mounted || info == null || _updatePromptedThisSession) return;
    _updatePromptedThisSession = true;

    final palette = context.asb;
    final accepted = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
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
    if (widget.location != oldWidget.location) {
      if (_searchOpen) {
        _searchOpen = false;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _ensureNonReaderSystemUi();
      });
    }
  }

  void _ensureNonReaderSystemUi() {
    if (ref.read(readerImmersiveProvider)) {
      ref.read(readerImmersiveProvider.notifier).setImmersive(false);
    }
    unawaited(AsbTheme.setImmersive(false));
    unawaited(AsbOrientation.applyAppDefault());
  }

  void _goRoute(String target) {
    if (_searchOpen) setState(() => _searchOpen = false);
    if (target == '/' && widget.location == '/') {
      ref.read(tabScrollToTopTickProvider(0).notifier).state++;
      return;
    }
    if (target == '/library' && widget.location.startsWith('/library')) {
      if (ref.read(libraryActiveSubViewProvider)) {
        ref.read(libraryResetToHomeTickProvider.notifier).state++;
      } else {
        ref.read(tabScrollToTopTickProvider(3).notifier).state++;
      }
      return;
    }
    if (target == '/profile' && widget.location == '/profile') {
      ref.read(tabScrollToTopTickProvider(4).notifier).state++;
      return;
    }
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
    ref.listen<AsbAuthState>(authProvider, (prev, next) {
      if (next.isLoggedIn && prev?.isLoggedIn != true) {
        _scheduleIncomingGiftsCheck();
      }
    });
    ref.listen<int>(asbOnboardingReadyTickProvider, (prev, next) {
      if (next != prev) {
        _scheduleIncomingGiftsCheck();
      }
    });
    final current = resolveAsbBottomNavTabIndex(widget.location);
    final headerBottom = MediaQuery.paddingOf(context).top + 64.0;

    final inLibrarySubView = widget.location.startsWith('/library') &&
        ref.watch(libraryActiveSubViewProvider);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searchOpen) {
          setState(() => _searchOpen = false);
          return;
        }
        if (inLibrarySubView) {
          ref.read(libraryResetToHomeTickProvider.notifier).state++;
          return;
        }
        if (widget.location != '/') {
          context.go('/');
          return;
        }
        unawaited(_confirmExitApp());
      },
      child: Stack(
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
      ),
    );
  }
}

class MainShell extends ConsumerWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inLibrarySubView = navigationShell.currentIndex == 3 &&
        ref.watch(libraryActiveSubViewProvider);
    final showBack = navigationShell.currentIndex != 0;
    return Scaffold(
      appBar: AsbWordmarkHeader(
        showBack: showBack,
        onBack: () {
          if (inLibrarySubView) {
            ref.read(libraryResetToHomeTickProvider.notifier).state++;
          } else {
            navigationShell.goBranch(0);
          }
        },
        onLogoTap: () {
          if (navigationShell.currentIndex == 0) {
            ref.read(tabScrollToTopTickProvider(0).notifier).state++;
          } else {
            navigationShell.goBranch(0, initialLocation: true);
          }
        },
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
            child: SvgPicture.string(
              kAsbBottomNavHorseSvg,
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

/// Exact bottom-nav horse SVG from `asbpub/templates/_footer.html:286`
/// (`viewBox="0 0 1024 1024"`), preserving the website's natural optical framing
/// inside the raised 56x56 search circle.
const String kAsbBottomNavHorseSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">'
    '<path fill="currentColor" d="M378 172.1c-46.5 5.2-97.7 22.5-133.7 45.2-4.6 2.8-8.3 5.4-8.3 5.7s2.2 1.6 4.8 3.1c5.2 2.8 38.5 21.9 39.1 22.5.2.1-1.5 4.5-3.7 9.6-8.7 20.4-13.7 42.7-14.8 66.9-1.1 23.8 1.4 41.8 11.1 80.9 10.2 41.1 14.8 70.3 16.4 105.3 1.2 24.4 1.8 26 12.9 34.8 17.5 14 27.9 19.5 34.5 18.5 7.4-1.2 35.7-20.4 40.4-27.4 3-4.6 4.3-11.6 4.3-23.7 0-27.1 6-45.4 19.5-59.1 5.9-6.1 8.9-8.1 19.4-13.4 20.1-10 27.7-19.9 32.3-41.6 4.3-21.1 0-55.1-9.4-73.7-3.5-7-1.1-5 4.9 4 11.5 17.1 17.2 29.7 21.4 46.4 2 8 2.3 11.9 2.3 25.9 0 17.5-1.3 24.8-8 46.9-7.9 25.9-25.5 56.6-56.5 98.1-37.2 50-56.3 85.3-69.2 128-9.1 29.9-12 51.7-12.1 91l-.1 29.5 2.8 5.7c3.4 6.9 9.2 12 16.2 14.2 4.6 1.5 24.2 1.6 219 1.4l214-.3 5.1-2.7c5.3-2.8 10.1-7.6 13.1-13.1 1.6-2.9 1.8-6.4 1.7-34.7-.1-41.1-2.5-72.6-8.5-113.9-3.7-25.1-11.5-65.5-13.6-69.8-2.7-5.7-6.6-6.7-23.3-5.9-56.7 2.6-120.5 17.1-175.2 40-45.9 19.1-89.6 46.2-126.7 78.2-17.6 15.3-19.3 16.5-9.6 6.5 11.3-11.6 28.3-26.9 43.1-38.7C551 608.5 644.1 570.5 744.5 556c17.2-2.5 20.2-3.2 21.8-5.1.9-1.2 1.7-3 1.7-4 0-2.6-9.5-31.1-18.1-54-50.2-135-106.9-218-185.3-271.4-43.2-29.4-85.2-44.8-135.1-49.5-12.7-1.2-40.6-1.1-51.5.1"/>'
    '</svg>';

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
