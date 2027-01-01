import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/config/app_config.dart';
import 'core/providers/catalog_providers.dart';
import 'core/providers/core_providers.dart';
import 'core/providers/currency_preference.dart';
import 'core/providers/notifications_inbox_provider.dart';
import 'core/router/app_router.dart';
import 'core/services/active_devices_service.dart';
import 'core/services/app_link_handler.dart';
import 'core/services/install_telemetry_service.dart';
import 'core/services/push_notification_service.dart';
import 'core/theme/asb_scroll_behavior.dart';
import 'core/theme/asb_theme.dart';
import 'core/theme/asb_tokens.dart';
import 'core/theme/theme_controller.dart';
import 'core/utils/orientation_helper.dart';
import 'core/utils/platform_utils.dart';
import 'features/auth/auth_modal.dart';
import 'features/auth/auth_provider.dart';
import 'features/auth/onboarding_modals.dart';
import 'features/commerce/checkout_sheet.dart';
import 'features/commerce/payment_celebrations.dart';
import 'features/commerce/payment_service.dart';
import 'features/gift/gift_card_widget.dart';
import 'features/gift/gift_checkout_sheet.dart';
import 'features/library/library_service.dart';
import 'features/profile/profile_service.dart';
import 'features/shell/launch_horse_overlay.dart';
import 'shared/widgets/asb_active_devices_sheet.dart';
import 'shared/widgets/asb_toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AsbLaunchHorseOverlay.preloadNativeSplashOffset();
  await AsbOrientation.applyAppDefault();
  ThemeMode initialThemeMode = ThemeMode.system;
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('asb_theme_mode');
    if (saved == 'dark') {
      initialThemeMode = ThemeMode.dark;
    } else if (saved == 'light') {
      initialThemeMode = ThemeMode.light;
    }
  } catch (_) {}

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabaseAnonKey,
  );
  runApp(
    ProviderScope(
      overrides: [
        initialThemeModeProvider.overrideWithValue(initialThemeMode),
      ],
      child: const AsbpubApp(),
    ),
  );
}

class AsbpubApp extends ConsumerStatefulWidget {
  const AsbpubApp({super.key});

  @override
  ConsumerState<AsbpubApp> createState() => _AsbpubAppState();
}

class _AsbpubAppState extends ConsumerState<AsbpubApp>
    with WidgetsBindingObserver {
  final _linkHandler = AsbAppLinkHandler();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  PushNotificationService? _pushService;
  GoRouter? _router;
  bool? _lastInReader;
  VoidCallback? _routerListener;
  Timer? _onboardingDelayTimer;
  Timer? _pushPromptTimer;
  bool _onboardingActive = false;
  bool _verifyingPendingResume = false;
  DateTime? _lastPaymentVerifyAt;
  String? _promptedNameUserId;

  void _syncRouteSystemPolicies() {
    if (!mounted) return;
    final router = _router;
    if (router == null) return;
    final path = router.routerDelegate.currentConfiguration.uri.path;
    final inReader = path.startsWith('/reader/');
    if (inReader == _lastInReader) return;
    _lastInReader = inReader;
    if (!inReader) {
      if (ref.read(readerImmersiveProvider)) {
        ref.read(readerImmersiveProvider.notifier).setImmersive(false);
      }
      unawaited(AsbTheme.setImmersive(false));
      unawaited(AsbOrientation.applyAppDefault());
    } else {
      unawaited(AsbOrientation.allowAll());
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _linkHandler.start(
        onLink: _handleIncomingLink,
        onExternalUri: _openUriExternally,
      );
      final push = ref.read(pushNotificationServiceProvider);
      push.start(
        onNotificationLink: _handlePushLink,
        onInboxDirty: () => unawaited(
          ref.read(notificationsInboxProvider.notifier).refresh(force: true),
        ),
      );
      _pushService = push;
      final router = ref.read(appRouterProvider);
      _router = router;
      _routerListener = _syncRouteSystemPolicies;
      router.routerDelegate.addListener(_routerListener!);
      _syncRouteSystemPolicies();
      _evaluateOnboarding(ref.read(authProvider).user);
      unawaited(_syncAccountScope(ref.read(authProvider).user));
      unawaited(_verifyActiveDevice(ref.read(authProvider).user, isFreshLogin: false));
      unawaited(_verifyPendingPaymentOnResume());
      unawaited(
        InstallTelemetryService.reportIfNeeded(ref.read(apiClientProvider)),
      );
      unawaited(
        AsbCurrencyPreference.refresh(ref.read(apiClientProvider)),
      );
    });
  }

  VoidCallback? _authModalClosedListener;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _onboardingDelayTimer?.cancel();
    _pushPromptTimer?.cancel();
    if (_authModalClosedListener != null) {
      AsbAuthModalBox.isOpen.removeListener(_authModalClosedListener!);
      _authModalClosedListener = null;
    }
    if (_routerListener != null) {
      _router?.routerDelegate.removeListener(_routerListener!);
    }
    _linkHandler.dispose();
    _pushService?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pushService?.setForegroundState(true);
      unawaited(_verifyPendingPaymentOnResume());
      unawaited(_pushService?.checkDesktopNotificationsNow());
      unawaited(_verifyActiveDevice(ref.read(authProvider).user, isFreshLogin: false));
    } else {
      _pushService?.setForegroundState(false);
    }
  }

  BuildContext? get _rootNavigatorContext =>
      _router?.routerDelegate.navigatorKey.currentContext;

  bool _checkingActiveDevice = false;
  DateTime? _lastDeviceHeartbeatAt;

  Future<void> _verifyActiveDevice(
    User? user, {
    required bool isFreshLogin,
  }) async {
    if (user == null || !mounted || _checkingActiveDevice) return;
    final now = DateTime.now();
    if (!isFreshLogin &&
        _lastDeviceHeartbeatAt != null &&
        now.difference(_lastDeviceHeartbeatAt!) < const Duration(seconds: 60)) {
      return;
    }
    _checkingActiveDevice = true;
    try {
      final svc = ref.read(activeDevicesServiceProvider);
      final res = isFreshLogin
          ? await svc.registerCurrentDevice()
          : await svc.heartbeatCurrentDevice();
      _lastDeviceHeartbeatAt = DateTime.now();
      if (!mounted) return;
      if (res.status == AsbDeviceCheckStatus.revoked) {
        await ref.read(authProvider.notifier).signOut(unregisterDevice: false);
        showAsbToastWithMessenger(
          _messengerKey.currentState,
          kActiveDevicesRevokedToast,
          isError: true,
        );
        return;
      }
      if (res.status == AsbDeviceCheckStatus.limitReached) {
        final navCtx = _rootNavigatorContext;
        if (navCtx != null && navCtx.mounted) {
          final freed = await showAsbActiveDevicesModal(
            navCtx,
            isLimitGate: true,
            initialDevices: res.devices,
          );
          if (freed != true && mounted) {
            await ref.read(authProvider.notifier).signOut(unregisterDevice: false);
          }
        }
        return;
      }
      if (res.status == AsbDeviceCheckStatus.registered) {
        ref
            .read(activeDevicesProvider.notifier)
            .setDevices(res.devices, limit: res.limit);
      }
    } catch (_) {
      // Fail-open when offline.
    } finally {
      _checkingActiveDevice = false;
    }
  }

  Future<void> _verifyPendingPaymentOnResume() async {
    if (_verifyingPendingResume || !mounted) return;
    _verifyingPendingResume = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final payment = ref.read(paymentServiceProvider);

      // 1. Pending paid gift check (BitPay gift return)
      final giftOrderCode =
          prefs.getString(kPendingGiftOrderCodeKey)?.trim() ?? '';
      if (giftOrderCode.isNotEmpty) {
        try {
          final res = await payment.verifyPayment(giftOrderCode);
          final giftCode = (res['giftCode'] ?? '').toString().trim();
          final orderStatus = (res['orderStatus'] ?? '').toString();
          if (res['success'] == true && giftCode.isNotEmpty) {
            Map<String, dynamic> meta = const {};
            final rawMeta = prefs.getString(kPendingGiftOrderMetaKey) ?? '';
            if (rawMeta.isNotEmpty) {
              try {
                final decoded = jsonDecode(rawMeta);
                if (decoded is Map<String, dynamic>) meta = decoded;
              } catch (_) {}
            }
            await prefs.remove(kPendingGiftOrderCodeKey);
            await prefs.remove(kPendingGiftOrderMetaKey);
            ref.invalidate(librarySnapshotProvider);
            final navCtx = _rootNavigatorContext;
            if (navCtx != null && navCtx.mounted) {
              final cover = (res['cover'] ?? meta['cover'] ?? '').toString();
              final giftItem = LibraryGiftItem(
                code: giftCode,
                status: (res['giftStatus'] ?? 'pending').toString(),
                contentSlug: (res['slug'] ?? meta['slug'] ?? '').toString(),
                workTitle: (res['workTitle'] ?? meta['title'] ?? '').toString(),
                workCreator:
                    (res['workCreator'] ?? meta['author'] ?? '').toString(),
                workTranslator:
                    (res['workTranslator'] ?? meta['translator'] ?? '')
                        .toString(),
                cover: cover,
                senderName:
                    (res['senderName'] ?? meta['senderName'] ?? '').toString(),
                recipientName:
                    (res['recipientName'] ?? meta['recipientName'] ?? '')
                        .toString(),
                message:
                    (res['giftMessage'] ?? meta['message'] ?? '').toString(),
                cardTheme: (res['cardTheme'] ?? meta['cardTheme'] ?? 'night')
                    .toString(),
                recipientEmail: (res['recipientEmail'] ?? '').toString(),
                recipientPhone: (res['recipientPhone'] ?? '').toString(),
                recipientIsMember: res['recipientIsMember'] is bool
                    ? res['recipientIsMember'] as bool
                    : null,
                isSent: true,
                canEdit: true,
                canDelete: true,
              );
              unawaited(
                showAsbGiftCardPreviewSheet(
                  navCtx,
                  gift: giftItem,
                  fallbackCoverUrl: cover,
                  readOnly: false,
                ),
              );
            }
          } else if (orderStatus == 'cancelled' ||
              orderStatus == 'failed' ||
              orderStatus == 'expired') {
            await prefs.remove(kPendingGiftOrderCodeKey);
            await prefs.remove(kPendingGiftOrderMetaKey);
          }
        } catch (_) {}
      }

      // 2. Pending purchase check
      final slug = prefs.getString(kPendingPaymentLastSlugKey)?.trim() ?? '';
      if (slug.isEmpty) return;
      final code = prefs.getString(pendingPaymentCodeKey(slug))?.trim() ?? '';
      final now = DateTime.now();
      if (_lastPaymentVerifyAt != null &&
          now.difference(_lastPaymentVerifyAt!) <
              const Duration(milliseconds: 2500)) {
        return;
      }
      _lastPaymentVerifyAt = now;

      var unlocked = false;
      var orderClosed = false;
      if (code.isNotEmpty) {
        try {
          final res = await payment.verifyPayment(code);
          unlocked = res['success'] == true || res['status'] == 'approved';
          final orderStatus = (res['orderStatus'] ?? '').toString();
          orderClosed = orderStatus == 'cancelled' ||
              orderStatus == 'failed' ||
              orderStatus == 'expired';
        } catch (_) {}
      }
      if (!unlocked && !orderClosed) {
        try {
          final own = await payment.checkOwnership(slug);
          unlocked = own.owned;
        } catch (_) {}
      }
      if (orderClosed) {
        await prefs.remove(kPendingPaymentLastSlugKey);
        await prefs.remove(pendingPaymentCodeKey(slug));
        await prefs.remove(pendingPaymentAtKey(slug));
        asbPendingPaymentTickNotifier.value++;
        return;
      }
      if (!unlocked || !mounted) return;

      await prefs.remove(kPendingPaymentLastSlugKey);
      await prefs.remove(pendingPaymentCodeKey(slug));
      await prefs.remove(pendingPaymentAtKey(slug));
      asbPendingPaymentTickNotifier.value++;
      asbWorkOwnershipTickNotifier.value++;
      ref.invalidate(ownedAccessTypesProvider);
      ref.invalidate(ownedSlugsProvider);
      unawaited(ref.read(catalogProvider.notifier).refresh());

      asbUnlockedOrderSlugNotifier.value = slug;
      scheduleMicrotask(() {
        if (asbUnlockedOrderSlugNotifier.value == slug) {
          asbUnlockedOrderSlugNotifier.value = null;
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final navCtx = _rootNavigatorContext;
      if (navCtx != null && navCtx.mounted) {
        unawaited(showAsbPurchaseThanksDialog(navCtx));
      }
    } catch (_) {
    } finally {
      _verifyingPendingResume = false;
    }
  }

  Future<void> _syncAccountScope(User? user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastUid = prefs.getString(kLastSignedInUserIdKey) ?? '';
      final currentUid = user?.id ?? '';
      if (currentUid.isEmpty) {
        if (lastUid.isNotEmpty) {
          await clearLocalAccountCaches(ref.read(appDatabaseProvider));
        }
      } else if (lastUid.isNotEmpty && lastUid != currentUid) {
        await clearLocalAccountCaches(ref.read(appDatabaseProvider));
        await prefs.setString(kLastSignedInUserIdKey, currentUid);
      } else if (lastUid != currentUid) {
        await prefs.setString(kLastSignedInUserIdKey, currentUid);
      }
    } catch (_) {}
    if (user != null) {
      unawaited(
        InstallTelemetryService.syncInstalledPlatformToAccount(
          ref.read(supabaseClientProvider),
          user,
        ),
      );
    }
    if (!mounted) return;
    ref.invalidate(continueReadingProvider);
    ref.invalidate(librarySnapshotProvider);
    ref.invalidate(ownedAccessTypesProvider);
    ref.invalidate(ownedSlugsProvider);
    ref.invalidate(profileNewsletterProvider);
    ref.invalidate(profileOrdersProvider);
  }

  void _evaluateOnboarding(User? user) {
    if (!mounted) return;
    if (_authModalClosedListener != null) {
      AsbAuthModalBox.isOpen.removeListener(_authModalClosedListener!);
      _authModalClosedListener = null;
    }
    if (user == null) {
      _pushPromptTimer?.cancel();
      _onboardingDelayTimer?.cancel();
      _promptedNameUserId = null;
      return;
    }
    if (AsbAuthModalBox.isOpen.value) {
      // Wait for auth dialog pop animation before starting name/welcome onboarding.
      _authModalClosedListener = () {
        if (!AsbAuthModalBox.isOpen.value && mounted) {
          final l = _authModalClosedListener;
          if (l != null) {
            AsbAuthModalBox.isOpen.removeListener(l);
            _authModalClosedListener = null;
          }
          _evaluateOnboarding(ref.read(authProvider).user);
        }
      };
      AsbAuthModalBox.isOpen.addListener(_authModalClosedListener!);
      return;
    }
    final hasName = asbHasDisplayName(user.userMetadata);
    if (!hasName && _promptedNameUserId != user.id) {
      _promptedNameUserId = user.id;
      _onboardingDelayTimer?.cancel();
      _onboardingDelayTimer = Timer(const Duration(milliseconds: 280), () async {
        if (!mounted || _onboardingActive) return;
        final navCtx = _rootNavigatorContext;
        if (navCtx == null || !navCtx.mounted) return;
        _onboardingActive = true;
        ref.read(asbOnboardingBusyProvider.notifier).state = true;
        try {
          final currentPath = ref
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .path;
          await showFirstRunNameModal(
            navCtx,
            ref,
            messenger: _messengerKey.currentState,
            currentLocation: currentPath,
          );
        } finally {
          _onboardingActive = false;
          ref.read(asbOnboardingBusyProvider.notifier).state = false;
          ref.read(asbOnboardingReadyTickProvider.notifier).state++;
        }
        _schedulePushPrompt();
      });
      return;
    }
    ref.read(asbOnboardingReadyTickProvider.notifier).state++;
    _schedulePushPrompt();
  }

  void _schedulePushPrompt() {
    _pushPromptTimer?.cancel();
    _pushPromptTimer = Timer(const Duration(milliseconds: 1500), () async {
      if (!mounted || _onboardingActive) return;
      final user = ref.read(authProvider).user;
      if (user == null || !asbHasDisplayName(user.userMetadata)) return;
      final push = ref.read(pushNotificationServiceProvider);
      await push.ensureDefaultSubscribed();
    });
  }

  Future<void> _openUriExternally(Uri uri) async {
    try {
      const bars = MethodChannel('ir.asbpub.app/system_bars');
      final launched = await bars.invokeMethod<bool>(
        'openExternalBrowser',
        {'url': uri.toString()},
      );
      if (launched == true) return;
    } catch (_) {}
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _handlePushLink(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return;
    final uri = trimmed.startsWith('/')
        ? Uri.tryParse('https://www.asbpub.org$trimmed')
        : Uri.tryParse(trimmed);
    if (uri == null) return;
    final resolved = AsbAppLinkHandler.resolveUri(uri);
    if (resolved != null) {
      _handleIncomingLink(resolved);
      return;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https' || scheme == 'http') {
      unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
    }
  }

  void _handleIncomingLink(AsbAppLinkResult link) {
    if (!mounted) return;
    final router = ref.read(appRouterProvider);
    final currentLoc = router.routerDelegate.currentConfiguration.uri.toString();
    if (currentLoc != link.routePath) {
      router.go(link.routePath);
    }

    if (link.refreshOwnership) {
      ref.invalidate(ownedAccessTypesProvider);
      ref.invalidate(ownedSlugsProvider);
      ref.read(catalogProvider.notifier).refresh();
    }

    final navCtx = _rootNavigatorContext;
    if (link.showTipThanks && navCtx != null && navCtx.mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _rootNavigatorContext;
        if (ctx != null && ctx.mounted) {
          unawaited(showAsbTipThanksOverlay(ctx));
        }
      });
    } else if (link.showPurchaseThanks && navCtx != null && navCtx.mounted) {
      _lastPaymentVerifyAt = DateTime.now();
      unawaited(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          final pendingSlug =
              prefs.getString(kPendingPaymentLastSlugKey)?.trim() ?? '';
          if (pendingSlug.isNotEmpty) {
            await prefs.remove(kPendingPaymentLastSlugKey);
            await prefs.remove(pendingPaymentCodeKey(pendingSlug));
            await prefs.remove(pendingPaymentAtKey(pendingSlug));
            asbUnlockedOrderSlugNotifier.value = pendingSlug;
            scheduleMicrotask(() {
              if (asbUnlockedOrderSlugNotifier.value == pendingSlug) {
                asbUnlockedOrderSlugNotifier.value = null;
              }
            });
          }
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
        asbWorkOwnershipTickNotifier.value++;
      }());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _rootNavigatorContext;
        if (ctx != null && ctx.mounted) {
          unawaited(showAsbPurchaseThanksDialog(ctx));
        }
      });
    } else if (link.toastIsError &&
        link.toastMessage == 'پرداخت کامل نشد یا لغو شد.') {
      _lastPaymentVerifyAt = DateTime.now();
      unawaited(() async {
        try {
          final prefs = await SharedPreferences.getInstance();
          final pendingSlug =
              prefs.getString(kPendingPaymentLastSlugKey)?.trim() ?? '';
          if (pendingSlug.isNotEmpty) {
            await prefs.remove(kPendingPaymentLastSlugKey);
            await prefs.remove(pendingPaymentCodeKey(pendingSlug));
            await prefs.remove(pendingPaymentAtKey(pendingSlug));
          }
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
      }());
    } else if (link.showGiftSuccess) {
      ref.invalidate(librarySnapshotProvider);
      unawaited(_verifyPendingPaymentOnResume());
    } else if (link.routePath.startsWith('/work/') ||
        link.routePath.split('/').length >= 4) {
      unawaited(_verifyPendingPaymentOnResume());
    }

    final toast = link.toastMessage;
    if (toast != null && toast.isNotEmpty) {
      showAsbToastWithMessenger(
        _messengerKey.currentState,
        toast,
        isError: link.toastIsError,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final readerOverride = ref.watch(readerBarColorOverrideProvider);
    final isImmersive = ref.watch(readerImmersiveProvider);
    ref.listen<AsbAuthState>(authProvider, (prev, next) {
      if (prev?.user?.id != next.user?.id) {
        unawaited(_syncAccountScope(next.user));
        if (next.user != null) {
          unawaited(_verifyActiveDevice(next.user, isFreshLogin: true));
        }
      }
      if (prev?.user?.id != next.user?.id ||
          asbHasDisplayName(prev?.user?.userMetadata) !=
              asbHasDisplayName(next.user?.userMetadata)) {
        _evaluateOnboarding(next.user);
      }
    });
    ref.listen<bool>(readerImmersiveProvider, (prev, next) {
      if (prev != next) {
        unawaited(AsbTheme.setImmersive(next));
      }
    });
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final isDark = themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system && platformDark);

    // Every non-reader route shows the persistent surface bottom navigation bar,
    // so Android's system nav bar always blends with #FBF8F0 / #1E1E1E (or the
    // active reader paper surface inside ReaderScreen).
    final effectiveStatusBg =
        readerOverride ?? (isDark ? AsbColors.darkBody : AsbColors.lightBody);
    final effectiveNavBg =
        readerOverride ?? (isDark ? AsbColors.darkSurface : AsbColors.lightSurface);
    final darkStatusIcons = effectiveStatusBg.computeLuminance() > 0.5;
    final darkNavIcons = effectiveNavBg.computeLuminance() > 0.5;

    final overlay = AsbTheme.overlayStyleFor(
      effectiveStatusBg,
      navBarColor: effectiveNavBg,
      darkIcons: darkStatusIcons,
      darkNavIcons: darkNavIcons,
    );
    AsbTheme.applySystemBars(
      effectiveStatusBg,
      navBarColor: effectiveNavBg,
      darkIcons: darkStatusIcons,
      darkNavIcons: darkNavIcons,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: MaterialApp.router(
        title: 'نشر اسب',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const AsbScrollBehavior(),
        scaffoldMessengerKey: _messengerKey,
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: AsbTheme.light(),
        darkTheme: AsbTheme.dark(),
        themeMode: themeMode,
        routerConfig: router,
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final clampedScaler = mq.textScaler.clamp(
            minScaleFactor: 0.88,
            maxScaleFactor: 1.18,
          );
          final desktopZoom =
              isDesktopNative ? ref.watch(desktopZoomProvider) : 1.0;
          final effectiveScaler = desktopZoom == 1.0
              ? clampedScaler
              : TextScaler.linear(clampedScaler.scale(1.0) * desktopZoom);
          return MediaQuery(
            data: mq.copyWith(textScaler: effectiveScaler),
            child: ColoredBox(
              color: effectiveNavBg,
              child: SafeArea(
                top: false,
                bottom: !isImmersive,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}
