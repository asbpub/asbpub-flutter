import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/spotlight_service.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/orientation_helper.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_confirm_dialog.dart';
import '../../shared/widgets/asb_desktop_update_card.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_toast.dart';
import '../../shared/widgets/asb_update_progress_bar.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../auth/onboarding_modals.dart';
import '../auth/turnstile_service.dart';
import '../gift/gift_card_widget.dart';
import '../library/library_service.dart';
import '../library/library_tab_screen.dart';
import '../search/search_overlay.dart';
import 'categories_drawer.dart';
import 'desktop_horizon_preloader.dart';
import 'desktop_top_bar.dart';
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

class _AsbPersistentShellState extends ConsumerState<AsbPersistentShell>
    with WidgetsBindingObserver {
  static int? _dismissedUpdateVersionCode;
  static final Set<String> _promptedIncomingGiftCodes = <String>{};

  final GlobalKey _searchHorseKey = GlobalKey();
  final FocusNode _desktopSearchFocusNode = FocusNode();
  bool _searchOpen = false;
  bool _hideSearchHorse = false;
  bool _exitDialogOpen = false;
  bool _checkingIncomingGifts = false;
  bool _checkingForUpdate = false;
  bool _desktopFullscreen = false;
  AppUpdateInfo? _pendingGentleUpdate;
  DateTime _lastUpdateCheckAt = DateTime.fromMillisecondsSinceEpoch(0);
  final ValueNotifier<bool> _desktopHeaderHidden = ValueNotifier<bool>(false);
  double _desktopScrollAccum = 0.0;
  DateTime _desktopHeaderLockUntil = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _updateTimer;
  Timer? _updatePollTimer;
  Timer? _readerExitRevealTimer;
  Timer? _turnstileWarmTimer;
  Timer? _incomingGiftTimer;
  GoRouterDelegate? _routerDelegate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _desktopSearchFocusNode.addListener(_onDesktopSearchFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureNonReaderSystemUi();
      _attachRouterListener();
      _updateTimer = Timer(
        const Duration(seconds: 2),
        () => unawaited(_checkForUpdateLive(force: true)),
      );
      _updatePollTimer = Timer.periodic(
        const Duration(minutes: 10),
        (_) => unawaited(_checkForUpdateLive()),
      );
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

  void _onDesktopSearchFocus() {
    if (_desktopSearchFocusNode.hasFocus && _desktopHeaderHidden.value && mounted) {
      _desktopScrollAccum = 0.0;
      _desktopHeaderLockUntil =
          DateTime.now().add(const Duration(milliseconds: 320));
      _desktopHeaderHidden.value = false;
    }
  }

  bool _onDesktopScrollUpdate(ScrollUpdateNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.metrics.maxScrollExtent < 160) return false;
    if (DateTime.now().isBefore(_desktopHeaderLockUntil)) return false;

    final pixels = notification.metrics.pixels;
    final delta = notification.scrollDelta ?? 0.0;

    if (pixels <= 48) {
      _desktopScrollAccum = 0.0;
      if (_desktopHeaderHidden.value && mounted) {
        _desktopHeaderLockUntil =
            DateTime.now().add(const Duration(milliseconds: 320));
        _desktopHeaderHidden.value = false;
      }
      return false;
    }

    if (delta > 0) {
      if (_desktopScrollAccum < 0) _desktopScrollAccum = 0.0;
      _desktopScrollAccum += delta;
      if (pixels > 120 &&
          _desktopScrollAccum > 24 &&
          !_desktopHeaderHidden.value &&
          !_desktopSearchFocusNode.hasFocus &&
          mounted) {
        _desktopScrollAccum = 0.0;
        _desktopHeaderLockUntil =
            DateTime.now().add(const Duration(milliseconds: 320));
        _desktopHeaderHidden.value = true;
      }
    } else if (delta < 0) {
      if (_desktopScrollAccum > 0) _desktopScrollAccum = 0.0;
      _desktopScrollAccum += delta;
      if (_desktopScrollAccum < -12 && _desktopHeaderHidden.value && mounted) {
        _desktopScrollAccum = 0.0;
        _desktopHeaderLockUntil =
            DateTime.now().add(const Duration(milliseconds: 320));
        _desktopHeaderHidden.value = false;
      }
    }
    return false;
  }

  Future<void> _toggleDesktopFullscreen() async {
    final next = await DesktopWindowControls.toggleFullscreen();
    if (!mounted) return;
    setState(() => _desktopFullscreen = next);
    showAsbToast(
      context,
      next
          ? 'نمای تمام‌صفحه فعال شد؛ برای خروج کلید \u2066Esc\u2069 یا \u2066F11\u2069 را بزنید.'
          : 'از نمای تمام‌صفحه خارج شدید.',
    );
  }

  Future<void> _exitDesktopFullscreenIfActive() async {
    if (!_desktopFullscreen) return;
    final isFs = await DesktopWindowControls.isFullscreen();
    if (!isFs) {
      if (mounted) setState(() => _desktopFullscreen = false);
      return;
    }
    final next = await DesktopWindowControls.toggleFullscreen();
    if (mounted) setState(() => _desktopFullscreen = next);
  }

  Future<void> _refreshDesktopView() async {
    await ref.read(catalogProvider.notifier).refresh();
    ref.invalidate(homeTopStatsProvider);
    ref.invalidate(homeSpotlightProvider);
    ref.invalidate(preorderProvider);
    ref.invalidate(continueReadingProvider);
    if (mounted) {
      showAsbToast(context, 'صفحه تازه‌سازی شد.');
    }
  }

  Future<void> _applyDesktopZoom(Future<double> op) async {
    final next = await op;
    if (!mounted) return;
    final pct = PersianUtils.toPersianDigits((next * 100).round());
    showAsbToast(context, 'بزرگ‌نمایی: $pct٪');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_checkForUpdateLive());
    }
  }

  void _attachRouterListener() {
    try {
      final delegate = GoRouter.of(context).routerDelegate;
      if (_routerDelegate == delegate) return;
      _routerDelegate?.removeListener(_onRouteChangedForUpdate);
      _routerDelegate = delegate;
      delegate.addListener(_onRouteChangedForUpdate);
    } catch (_) {}
  }

  void _onRouteChangedForUpdate() {
    if (!mounted || _pendingGentleUpdate == null) return;
    _readerExitRevealTimer?.cancel();
    if (!_isInReaderOrHidden) {
      _readerExitRevealTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) setState(() {});
      });
    }
  }

  bool get _isInReaderOrHidden {
    if (widget.location.startsWith('/reader')) return true;
    final routePath = _routerDelegate?.currentConfiguration.uri.path ?? '';
    if (routePath.startsWith('/reader')) return true;
    if (mounted) {
      final modalRoute = ModalRoute.of(context);
      if (modalRoute != null && !modalRoute.isCurrent) return true;
    }
    return false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routerDelegate?.removeListener(_onRouteChangedForUpdate);
    _updateTimer?.cancel();
    _updatePollTimer?.cancel();
    _readerExitRevealTimer?.cancel();
    _turnstileWarmTimer?.cancel();
    _incomingGiftTimer?.cancel();
    _desktopHeaderHidden.dispose();
    _desktopSearchFocusNode.removeListener(_onDesktopSearchFocus);
    _desktopSearchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _redeemIncomingGift(LibraryGiftItem gift) async {
    if (!mounted) return;
    final res = await ref.read(libraryServiceProvider).redeemGiftCode(gift.code);
    if (!mounted) return;
    if (res.ok) {
      ref.invalidate(librarySnapshotProvider);
    }
    showAsbToast(
      context,
      res.ok
          ? 'هدیه به کتاب‌خانه‌ی شما اضافه شد. 💛'
          : (res.message.isNotEmpty ? res.message : 'دریافت هدیه انجام نشد.'),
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
    try {
      if (isDesktopNative) {
        final palette = context.asb;
        final choice = await showDialog<String>(
          context: context,
          barrierDismissible: true,
          builder: (ctx) => Dialog(
            backgroundColor: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: palette.border),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'بستن نشر اسب',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'می‌خواهید نشر اسب در سینی سیستم بماند تا اعلان آثار تازه و دیدگاه‌ها را دریافت کنید؟',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14.5,
                        height: 1.85,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: FilledButton(
                              onPressed: () => Navigator.of(ctx).pop('tray'),
                              style: FilledButton.styleFrom(
                                backgroundColor: AsbColors.ochre,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text(
                                'در سینی سیستم بماند',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(ctx).pop('quit'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.textPrimary,
                              side: BorderSide(color: palette.border),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'خروج کامل',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.center,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: TextButton(
                          onPressed: () => Navigator.of(ctx).pop('cancel'),
                          child: Text(
                            'انصراف',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              color: palette.textSecondary,
                            ),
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
        if (choice == 'tray') {
          await DesktopWindowControls.hideToTray();
        } else if (choice == 'quit') {
          await DesktopWindowControls.quitApp();
        }
        return;
      }

      final confirm = await showAsbConfirmDialog(
        context,
        message: 'آیا می‌خواهید برنامه را ببندید؟',
        tone: AsbConfirmTone.safeCancel,
      );
      if (confirm == true) {
        await SystemNavigator.pop();
      }
    } finally {
      _exitDialogOpen = false;
    }
  }

  Future<void> _checkForUpdateLive({bool force = false}) async {
    if (!mounted || _checkingForUpdate) return;
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastUpdateCheckAt) < const Duration(seconds: 90)) {
      return;
    }
    _checkingForUpdate = true;
    _lastUpdateCheckAt = now;
    try {
      final info = await ref.read(updateServiceProvider).checkForUpdate();
      if (!mounted || info == null) return;
      if (info.versionCode == _dismissedUpdateVersionCode) return;
      if (_pendingGentleUpdate?.versionCode != info.versionCode) {
        setState(() => _pendingGentleUpdate = info);
      }
    } catch (_) {
      // Quiet background check.
    } finally {
      _checkingForUpdate = false;
    }
  }

  void _acceptGentleUpdate() {
    final info = _pendingGentleUpdate;
    if (info == null) return;
    setState(() {
      _dismissedUpdateVersionCode = info.versionCode;
      _pendingGentleUpdate = null;
    });
    unawaited(ref.read(asbUpdateDownloadProvider.notifier).startUpdate(info));
  }

  void _dismissGentleUpdate() {
    setState(() {
      _dismissedUpdateVersionCode = _pendingGentleUpdate?.versionCode;
      _pendingGentleUpdate = null;
    });
  }

  Future<void> _handleUpdateOrbTap(AsbUpdateDownloadState updateState) async {
    if (!mounted) return;
    if (updateState.phase == AsbUpdatePhase.downloading) {
      final got = AsbUpdateProgressBar.formatMegabytes(
        updateState.receivedBytes,
      );
      final tot = updateState.totalBytes > 0
          ? AsbUpdateProgressBar.formatMegabytes(updateState.totalBytes)
          : null;
      final sizeText =
          tot != null ? '$got از $tot مگابایت' : '$got مگابایت';
      final cancel = await showAsbConfirmDialog(
        context,
        message:
            'بارگیری نسخه‌ی جدید در جریان است ($sizeText). مایلید لغو شود؟',
        tone: AsbConfirmTone.destructive,
        confirmLabel: 'لغو بارگیری',
        cancelLabel: 'ادامه',
      );
      if (cancel == true && mounted) {
        await ref.read(asbUpdateDownloadProvider.notifier).cancelUpdate();
      }
      return;
    }

    if (updateState.phase == AsbUpdatePhase.error) {
      final msg = (updateState.errorMessage != null &&
              updateState.errorMessage!.isNotEmpty)
          ? updateState.errorMessage!
          : 'دریافت فایل به‌روزرسانی ناموفق بود. دوباره تلاش کنیم؟';
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) {
          final palette = ctx.asb;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 468),
              child: AlertDialog(
            backgroundColor: palette.surface,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: palette.border),
            ),
            content: Text(
              msg,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                height: 1.75,
                color: palette.textPrimary,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop('dismiss'),
                child: Text(
                  'بستن',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    color: palette.textSecondary,
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop('browser'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.textPrimary,
                  side: BorderSide(color: palette.border),
                ),
                child: const Text(
                  'دریافت از مرورگر',
                  style: TextStyle(fontFamily: AsbFonts.ui),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop('retry'),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: const Color(0xFF100F0D),
                ),
                child: const Text(
                  'تلاش مجدد',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
              ),
            ),
          );
        },
      );
      if (!mounted) return;
      final notifier = ref.read(asbUpdateDownloadProvider.notifier);
      if (action == 'retry' && updateState.info != null) {
        unawaited(notifier.startUpdate(updateState.info!));
      } else if (action == 'browser') {
        notifier.dismiss();
        final raw = updateState.info?.downloadUrl ??
            'https://dl.asbpub.ir/download/asbpub-1.0.apk';
        final parsed = Uri.tryParse(raw);
        final dlTarget = (parsed != null &&
                (parsed.host.toLowerCase() == 'www.asbpub.org' ||
                    parsed.host.toLowerCase() == 'asbpub.org' ||
                    parsed.host.toLowerCase() == 'www.asbpub.ir' ||
                    parsed.host.toLowerCase() == 'asbpub.ir'))
            ? Uri.https('dl.asbpub.ir', parsed.path)
            : (parsed ?? Uri.parse('https://dl.asbpub.ir/download/asbpub-1.0.apk'));
        var opened = false;
        try {
          const bars = MethodChannel('ir.asbpub.app/system_bars');
          opened = await bars.invokeMethod<bool>(
                'openExternalBrowser',
                {'url': dlTarget.toString()},
              ) ??
              false;
        } catch (_) {}
        if (!opened) {
          await launchUrl(dlTarget, mode: LaunchMode.externalApplication);
        }
      } else if (action == 'dismiss') {
        notifier.dismiss();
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
      _desktopHeaderHidden.value = false;
      _desktopScrollAccum = 0.0;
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
    final updateState = ref.watch(asbUpdateDownloadProvider);
    final showGentleUpdate = _pendingGentleUpdate != null &&
        _pendingGentleUpdate!.versionCode != _dismissedUpdateVersionCode &&
        !updateState.isVisible &&
        !_searchOpen &&
        !_isInReaderOrHidden;
    final centerOnTap = updateState.isVisible
        ? () => _handleUpdateOrbTap(updateState)
        : _toggleSearch;
    final (String centerLabelText, Color centerLabelColor) = switch (
        updateState.phase) {
      AsbUpdatePhase.idle => (
          'جست‌وجو',
          _searchOpen ? AsbColors.ochre : palette.textSecondary,
        ),
      AsbUpdatePhase.downloading => ('به‌روزرسانی', AsbColors.ochre),
      AsbUpdatePhase.verifying => ('بررسی…', AsbColors.ochre),
      AsbUpdatePhase.installing => ('نصب…', AsbColors.ochre),
      AsbUpdatePhase.error => ('تلاش مجدد', AsbColors.highlightRed),
    };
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
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = isWideShellWidth(screenWidth);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isWide) {
      return CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              _desktopSearchFocusNode.requestFocus(),
          const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
              _desktopSearchFocusNode.requestFocus(),
          const SingleActivator(LogicalKeyboardKey.f11): () =>
              unawaited(_toggleDesktopFullscreen()),
          const SingleActivator(LogicalKeyboardKey.f5): () =>
              unawaited(_refreshDesktopView()),
          const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
              unawaited(_refreshDesktopView()),
          const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () =>
              unawaited(_refreshDesktopView()),
          const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomIn())),
          const SingleActivator(LogicalKeyboardKey.equal, meta: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomIn())),
          const SingleActivator(LogicalKeyboardKey.numpadAdd, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomIn())),
          const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomOut())),
          const SingleActivator(LogicalKeyboardKey.minus, meta: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomOut())),
          const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).zoomOut())),
          const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).reset())),
          const SingleActivator(LogicalKeyboardKey.digit0, meta: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).reset())),
          const SingleActivator(LogicalKeyboardKey.numpad0, control: true): () =>
              unawaited(_applyDesktopZoom(ref.read(desktopZoomProvider.notifier).reset())),
          const SingleActivator(LogicalKeyboardKey.f4, alt: true): () =>
              unawaited(_confirmExitApp()),
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_desktopSearchFocusNode.hasFocus) {
              _desktopSearchFocusNode.unfocus();
            }
            if (_searchOpen) setState(() => _searchOpen = false);
            if (_desktopFullscreen) unawaited(_exitDesktopFullscreenIfActive());
          },
        },
        child: Focus(
          autofocus: false,
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              if (_desktopSearchFocusNode.hasFocus) {
                _desktopSearchFocusNode.unfocus();
                return;
              }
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
                  backgroundColor: palette.body,
                  body: Builder(
                    builder: (context) {
                      final showWinBar = !kIsWeb &&
                          (defaultTargetPlatform == TargetPlatform.windows ||
                              defaultTargetPlatform == TargetPlatform.linux);
                      final topHeaderHeight = showWinBar ? 200.0 : 152.0;
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: AsbDesktopHeaderInset(
                              topInset: topHeaderHeight,
                              child: NotificationListener<
                                  ScrollUpdateNotification>(
                                onNotification: _onDesktopScrollUpdate,
                                child: ColoredBox(
                                  color: palette.body,
                                  child: RepaintBoundary(
                                    child: widget.child,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: RepaintBoundary(
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _desktopHeaderHidden,
                                builder: (context, hidden, _) =>
                                    AsbDesktopTopBar(
                                  location: widget.location,
                                  isLoggedIn: auth.isLoggedIn,
                                  isDark: isDark,
                                  hideHeaderBands: hidden,
                                  searchFocusNode: _desktopSearchFocusNode,
                                  onBackTap: () {
                                    if (_desktopSearchFocusNode.hasFocus) {
                                      _desktopSearchFocusNode.unfocus();
                                    }
                                    if (_searchOpen) {
                                      setState(() => _searchOpen = false);
                                      return;
                                    }
                                    if (inLibrarySubView) {
                                      ref
                                          .read(libraryResetToHomeTickProvider
                                              .notifier)
                                          .state++;
                                      return;
                                    }
                                    final nav = Navigator.of(context);
                                    if (nav.canPop()) {
                                      nav.pop();
                                    } else if (context.canPop()) {
                                      context.pop();
                                    } else {
                                      context.go('/');
                                    }
                                  },
                                  onHomeTap: () => _goRoute('/'),
                                  onNavigateRoute: (route) {
                                    if (_desktopSearchFocusNode.hasFocus) {
                                      _desktopSearchFocusNode.unfocus();
                                    }
                                    if (widget.location != route) {
                                      GoRouter.of(context).push(route);
                                    }
                                  },
                                  onLibraryTap: () {
                                    if (!auth.isLoggedIn) {
                                      if (_desktopSearchFocusNode.hasFocus) {
                                        _desktopSearchFocusNode.unfocus();
                                      }
                                      showAsbAuthModal(
                                        context,
                                        title: 'کتاب‌خانه‌ی شخصی شما',
                                        description:
                                            'برای استفاده از کتاب‌خانه لطفاً وارد شوید یا ثبت‌نام کنید.',
                                      );
                                    } else {
                                      _goRoute('/library');
                                    }
                                  },
                                  onProfileTap: () {
                                    if (!auth.isLoggedIn) {
                                      if (_desktopSearchFocusNode.hasFocus) {
                                        _desktopSearchFocusNode.unfocus();
                                      }
                                      showAsbAuthModal(context);
                                    } else {
                                      _goRoute('/profile');
                                    }
                                  },
                                  onToggleTheme: () => ref
                                      .read(themeModeProvider.notifier)
                                      .toggle(),
                                  onOpenWork: (work) {
                                    if (_desktopSearchFocusNode.hasFocus) {
                                      _desktopSearchFocusNode.unfocus();
                                    }
                                    context.push(
                                      '/work/${work.slug}',
                                      extra: work,
                                    );
                                  },
                                  onRequestClose: () =>
                                      unawaited(_confirmExitApp()),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 24,
                            bottom: 24,
                            child: AsbGentleUpdateBanner(
                              info: _pendingGentleUpdate,
                              visible: showGentleUpdate,
                              isDesktop: true,
                              onAccept: _acceptGentleUpdate,
                              onDismiss: _dismissGentleUpdate,
                            ),
                          ),
                          const Positioned(
                            left: 24,
                            bottom: 24,
                            child: AsbDesktopUpdateCard(),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const Positioned.fill(
                  child: AsbDesktopHorizonPreloader(),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: 0.9,
            maxScaleFactor: 1.0,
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
                          mouseCursor: SystemMouseCursors.click,
                          onTap: centerOnTap,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const SizedBox(width: 24, height: 24),
                              const SizedBox(height: 3),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    centerLabelText,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 11.2,
                                      height: 1.15,
                                      fontWeight: FontWeight.w600,
                                      color: centerLabelColor,
                                    ),
                                  ),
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
                              title: 'کتاب‌خانه‌ی شخصی شما',
                              description:
                                  'برای استفاده از کتاب‌خانه لطفاً وارد شوید یا ثبت‌نام کنید.',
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
                      child: AsbRaisedHorseCircle(
                        active: _searchOpen || current == 2,
                        surfaceColor: palette.surface,
                        arcColor:
                            _searchOpen ? AsbColors.ochre : palette.border,
                        horseColor:
                            _searchOpen ? AsbColors.ochre : palette.textSecondary,
                        horseKey: _searchHorseKey,
                        hideHorse: _hideSearchHorse,
                        updateState: updateState,
                        onTap: centerOnTap,
                      ),
                    ),
                  ),
                ],
              ),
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
        Positioned(
          left: 14,
          right: 14,
          bottom: MediaQuery.paddingOf(context).bottom +
              AsbSpacing.bottomNavHeight +
              12,
          child: AsbGentleUpdateBanner(
            info: _pendingGentleUpdate,
            visible: showGentleUpdate,
            isDesktop: false,
            onAccept: _acceptGentleUpdate,
            onDismiss: _dismissGentleUpdate,
          ),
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
      appBar: asbAdaptiveWordmarkHeader(
        context,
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
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AsbSvgIcon(svg, size: 24, color: color),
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
                    fontSize: 11.2,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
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
        mouseCursor: SystemMouseCursors.click,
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
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'کتاب‌خانه',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.2,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Raised 56x56 center bottom-nav circle that normally hosts the Asb horse
/// search button and morphs cleanly into a 360° progress orb during in-app
/// APK updates (`downloading`, `verifying`, `installing`, `error`).
class AsbRaisedHorseCircle extends StatefulWidget {
  const AsbRaisedHorseCircle({
    super.key,
    required this.active,
    required this.surfaceColor,
    required this.arcColor,
    required this.horseColor,
    required this.horseKey,
    required this.hideHorse,
    required this.onTap,
    this.updateState = const AsbUpdateDownloadState(),
  });

  final bool active;
  final Color surfaceColor;
  final Color arcColor;
  final Color horseColor;
  final Key horseKey;
  final bool hideHorse;
  final VoidCallback onTap;
  final AsbUpdateDownloadState updateState;

  @override
  State<AsbRaisedHorseCircle> createState() => _AsbRaisedHorseCircleState();
}

class _AsbRaisedHorseCircleState extends State<AsbRaisedHorseCircle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;

  bool _needsSpin(AsbUpdateDownloadState s) =>
      s.phase == AsbUpdatePhase.verifying ||
      (s.phase == AsbUpdatePhase.downloading && s.progress == null);

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (_needsSpin(widget.updateState)) {
      _spinCtrl.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AsbRaisedHorseCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shouldSpin = _needsSpin(widget.updateState);
    if (shouldSpin && !_spinCtrl.isAnimating) {
      _spinCtrl.repeat();
    } else if (!shouldSpin && _spinCtrl.isAnimating) {
      _spinCtrl.stop();
    }
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  Widget _buildInner(AsbUpdateDownloadState st) {
    switch (st.phase) {
      case AsbUpdatePhase.idle:
        return Opacity(
          key: const ValueKey('orb-idle'),
          opacity: widget.hideHorse ? 0.0 : 1.0,
          child: SvgPicture.string(
            kAsbBottomNavHorseSvg,
            key: widget.horseKey,
            width: 32,
            height: 32,
            colorFilter: ColorFilter.mode(widget.horseColor, BlendMode.srcIn),
          ),
        );
      case AsbUpdatePhase.downloading:
        if (st.progress == null) {
          return const Icon(
            Icons.arrow_downward_rounded,
            key: ValueKey('orb-dl-indet'),
            size: 22,
            color: AsbColors.ochre,
          );
        }
        final pct = (st.progress! * 100).round().clamp(0, 100);
        return MediaQuery.withNoTextScaling(
          key: const ValueKey('orb-dl-pct'),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: PersianUtils.toPersianDigits(pct),
                  style: const TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14.0,
                    fontWeight: FontWeight.w600,
                    height: 1.0,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: AsbColors.ochre,
                  ),
                ),
                TextSpan(
                  text: '٪',
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 10.0,
                    fontWeight: FontWeight.w500,
                    height: 1.0,
                    color: AsbColors.ochre.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
            textDirection: TextDirection.rtl,
            maxLines: 1,
          ),
        );
      case AsbUpdatePhase.verifying:
        return const Icon(
          Icons.verified_user_outlined,
          key: ValueKey('orb-verify'),
          size: 22,
          color: AsbColors.ochre,
        );
      case AsbUpdatePhase.installing:
        return const Icon(
          Icons.check_rounded,
          key: ValueKey('orb-install'),
          size: 25,
          color: AsbColors.ochre,
        );
      case AsbUpdatePhase.error:
        return const Icon(
          Icons.refresh_rounded,
          key: ValueKey('orb-error'),
          size: 22,
          color: AsbColors.highlightRed,
        );
    }
  }

  Widget _wrapWithRing(Widget circleBody, AsbUpdateDownloadState st) {
    if (!st.isVisible) return circleBody;
    final isError = st.phase == AsbUpdatePhase.error;
    final ringColor = isError ? AsbColors.highlightRed : AsbColors.ochre;

    if (st.phase == AsbUpdatePhase.verifying ||
        (st.phase == AsbUpdatePhase.downloading && st.progress == null)) {
      return AnimatedBuilder(
        animation: _spinCtrl,
        builder: (_, child) => CustomPaint(
          foregroundPainter: _HorseUpdateRingPainter(
            color: ringColor,
            indeterminateAngle: _spinCtrl.value * 2 * math.pi,
          ),
          child: child,
        ),
        child: circleBody,
      );
    }

    if (st.phase == AsbUpdatePhase.downloading && st.progress != null) {
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(end: st.progress!.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        builder: (_, val, child) => CustomPaint(
          foregroundPainter: _HorseUpdateRingPainter(
            color: ringColor,
            progress: val,
          ),
          child: child,
        ),
        child: circleBody,
      );
    }

    return CustomPaint(
      foregroundPainter: _HorseUpdateRingPainter(
        color: ringColor,
        progress: 1.0,
      ),
      child: circleBody,
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.updateState;
    final circleBody = CustomPaint(
      painter: _RaisedTopArcPainter(color: widget.arcColor),
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: widget.surfaceColor,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: _buildInner(st),
        ),
      ),
    );

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: _wrapWithRing(circleBody, st),
    );
  }
}

class _HorseUpdateRingPainter extends CustomPainter {
  const _HorseUpdateRingPainter({
    required this.color,
    this.progress,
    this.indeterminateAngle,
  });

  final Color color;
  final double? progress;
  final double? indeterminateAngle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(2.5, 2.5, size.width - 5.0, size.height - 5.0);
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);

    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    if (indeterminateAngle != null) {
      canvas.drawArc(
        rect,
        -math.pi / 2 + indeterminateAngle!,
        1.9,
        false,
        activePaint,
      );
    } else if (progress != null && progress! > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * progress!.clamp(0.0, 1.0),
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HorseUpdateRingPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.progress != progress ||
      oldDelegate.indeterminateAngle != indeterminateAngle;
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
