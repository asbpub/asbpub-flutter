import 'dart:async';

import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/router/app_router.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/install_telemetry_service.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/auth/turnstile_service.dart';
import 'package:asbpub_app/shared/widgets/asb_pull_to_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AsbAppLinkHandler resolves canonical work URLs, #reader, and payment returns',
      () {
    final story = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/short-story/philip-k-dick/small-town/'),
    );
    expect(story?.routePath, '/short-story/philip-k-dick/small-town');
    expect(story?.refreshOwnership, isFalse);

    final reader = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/short-story/fredric-brown/dont-look-behind-you#reader'),
    );
    expect(reader?.routePath, '/reader/dont-look-behind-you');

    final paid = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/short-story/fredric-brown/dont-look-behind-you?payment=success'),
    );
    expect(paid?.routePath, '/short-story/fredric-brown/dont-look-behind-you');
    expect(paid?.refreshOwnership, isTrue);
    expect(paid?.toastIsError, isFalse);
    expect(paid?.showPurchaseThanks, isTrue);

    final tip = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/?tip=thanks'),
    );
    expect(tip?.routePath, '/');
    expect(tip?.toastIsError, isFalse);
    expect(tip?.showTipThanks, isTrue);

    final failed = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/library?payment=failed'),
    );
    expect(failed?.routePath, '/library');
    expect(failed?.toastIsError, isTrue);

    final legacyEssay = AsbAppLinkHandler.resolveUri(
      Uri.parse(
        'https://www.asbpub.org/non-fiction/essay/single/alberto-manguel/adams-task-a-dictionary-story',
      ),
    );
    expect(
      legacyEssay?.routePath,
      '/non-fiction/alberto-manguel/adams-task-a-dictionary-story',
    );

    final legacyReader = AsbAppLinkHandler.resolveUri(
      Uri.parse(
        'https://www.asbpub.org/main/non-fiction/essay/single/alberto-manguel/adams-task-a-dictionary-story#reader',
      ),
    );
    expect(legacyReader?.routePath, '/reader/adams-task-a-dictionary-story');

    final giftQuery = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/gift?code=GIFT-1234'),
    );
    expect(giftQuery?.routePath, '/gift/GIFT-1234');

    final libraryGiftQuery = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.org/library?gift=GIFT-5678'),
    );
    expect(libraryGiftQuery?.routePath, '/gift/GIFT-5678');
  });

  testWidgets(
      'GoRouter unknown route renders Persian 404 screen with Home & Library actions',
      (tester) async {
    final router = createAsbRouter(initialLocation: '/unknown-404-path');
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_EmptyCatalogNotifier.new),
        ],
        child: MaterialApp.router(
          theme: AsbTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('این صفحه پیدا نشد'), findsOneWidget);
    expect(find.text('بازگشت به خانه'), findsOneWidget);
    expect(find.text('رفتن به کتاب‌خانه'), findsOneWidget);
    expect(find.textContaining('Page Not Found'), findsNothing);
    expect(find.textContaining('GoException'), findsNothing);

    await tester.tap(find.text('رفتن به کتاب‌خانه'));
    await tester.pump();
    expect(router.routerDelegate.currentConfiguration.uri.path, '/library');
  });

  test('AppUpdateInfo compares against v1.0 build 14', () {
    final olderOrSame = AppUpdateInfo.fromJson({
      'versionCode': kCurrentAppVersionCode,
      'versionName': '1.0',
      'url': '/download/asbpub-1.0.apk',
    });
    expect(olderOrSame.isNewer, isFalse);
    expect(
      kCurrentAppVersionLabel,
      PersianUtils.toPersianDigits(kCurrentAppVersionName),
    );

    final newer = AppUpdateInfo.fromJson({
      'versionCode': kCurrentAppVersionCode + 1,
      'versionName': '1.1',
      'url': '/download/asbpub-1.1.apk',
    });
    expect(newer.isNewer, isTrue);
    expect(newer.downloadUrl, 'https://www.asbpub.org/download/asbpub-1.1.apk');
  });

  test('AppUpdateInfo selects matching ABI URL and sha256 from version.json',
      () {
    final payload = {
      'versionCode': kCurrentAppVersionCode + 1,
      'versionName': '1.0',
      'url': '/download/asbpub-1.0.apk',
      'sha256': 'sha-arm64',
      'urls': {
        'arm64-v8a': '/download/asbpub-1.0.apk',
        'armeabi-v7a': '/download/asbpub-1.0-armeabi-v7a.apk',
      },
      'sha256s': {
        'arm64-v8a': 'sha-arm64',
        'armeabi-v7a': 'sha-arm32',
      },
    };

    final arm32 = AppUpdateInfo.fromJson(
      payload,
      supportedAbis: const ['armeabi-v7a', 'armeabi'],
    );
    expect(
      arm32.downloadUrl,
      'https://www.asbpub.org/download/asbpub-1.0-armeabi-v7a.apk',
    );
    expect(arm32.sha256, 'sha-arm32');

    final arm64 = AppUpdateInfo.fromJson(
      payload,
      supportedAbis: const ['arm64-v8a', 'armeabi-v7a'],
    );
    expect(
      arm64.downloadUrl,
      'https://www.asbpub.org/download/asbpub-1.0.apk',
    );
    expect(arm64.sha256, 'sha-arm64');
  });

  testWidgets('AsbPullToRefresh triggers on pull down and displays AsbLoadingDots',
      (tester) async {
    var refreshCalls = 0;
    final completer = Completer<void>();

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: AsbPullToRefresh(
            onRefresh: () {
              refreshCalls += 1;
              return completer.future;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 200, child: Center(child: Text('محتوا'))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Drag down far enough to pass arm threshold (72 / 0.55 ~= 131px -> drag 220px).
    await tester.drag(find.text('محتوا'), const Offset(0, 220));
    await tester.pump();

    expect(refreshCalls, 1);
    expect(find.byType(AsbLoadingDots), findsOneWidget);

    completer.complete();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.byType(AsbLoadingDots), findsNothing);
  });

  testWidgets(
      'TurnstileController silently arms, receives token, and resets when consumed',
      (tester) async {
    const channel = MethodChannel('ir.asbpub.app/turnstile');
    const codec = StandardMethodCodec();
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(turnstileControllerProvider.notifier);
    await ctrl.prepare(isDark: false);

    var state = container.read(turnstileControllerProvider);
    expect(calls, ['prepare']);
    expect(state.hasToken, isFalse);
    expect(state.canSubmit, isFalse);

    // Simulate native silent Turnstile callback firing `onToken`.
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(
        const MethodCall('onToken', {'token': 'silent-tok-123'}),
      ),
      (_) {},
    );

    state = container.read(turnstileControllerProvider);
    expect(state.hasToken, isTrue);
    expect(state.canSubmit, isTrue);
    expect(state.token, 'silent-tok-123');
    expect(state.noticeMessage, isNull);

    await ctrl.consumeTokenAndReset(isDark: false);
    state = container.read(turnstileControllerProvider);
    expect(calls, ['prepare', 'reset']);
    expect(state.hasToken, isFalse);
    expect(state.canSubmit, isFalse);

    // Drain 10s/45s timers before teardown.
    await tester.pump(kTurnstileFailWait);
  });

  testWidgets(
      'TurnstileController matches website 10s slow notice and 45s fail give-up',
      (tester) async {
    const channel = MethodChannel('ir.asbpub.app/turnstile');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(turnstileControllerProvider.notifier);
    await ctrl.prepare(isDark: false);

    expect(container.read(turnstileControllerProvider).noticeMessage, isNull);

    await tester.pump(kTurnstileSlowWait);
    var state = container.read(turnstileControllerProvider);
    expect(state.slowReached, isTrue);
    expect(state.gaveUp, isFalse);
    expect(state.noticeMessage, kTurnstileSlowMsg);
    expect(state.noticeIsError, isFalse);
    expect(state.canSubmit, isFalse);

    await tester.pump(kTurnstileFailWait - kTurnstileSlowWait);
    state = container.read(turnstileControllerProvider);
    expect(state.gaveUp, isTrue);
    expect(state.noticeMessage, kTurnstileFailedMsg);
    expect(state.noticeIsError, isTrue);
    expect(state.canSubmit, isTrue);
  });

  testWidgets(
      'AsbAuthModalBox disables submit while Turnstile checks silently and enables on token',
      (tester) async {
    const channel = MethodChannel('ir.asbpub.app/turnstile');
    const codec = StandardMethodCodec();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SingleChildScrollView(child: AsbAuthModalBox()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('در حال بررسی امنیتی…'), findsOneWidget);
    final disabledBtn = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(disabledBtn.onPressed, isNull);

    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(
        const MethodCall('onToken', {'token': 'ready-token'}),
      ),
      (_) {},
    );
    await tester.pump();

    expect(find.text('ارسال کد تأیید'), findsOneWidget);
    final enabledBtn = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(enabledBtn.onPressed, isNotNull);
  });

  test('PersianUtils.toLocalIranPhone formats E.164 and 98 numbers as 09 mobile',
      () {
    expect(PersianUtils.toLocalIranPhone('+989306477741'), '09306477741');
    expect(PersianUtils.toLocalIranPhone('989306477741'), '09306477741');
    expect(PersianUtils.toLocalIranPhone('00989306477741'), '09306477741');
    expect(PersianUtils.toLocalIranPhone('09306477741'), '09306477741');
  });

  test('AsbAppLinkHandler resolves asbpub:// deep links across platforms and blocks external-only paths', () {
    final openWork = AsbAppLinkHandler.resolveUri(
      Uri.parse('asbpub://open/short-story/philip-k-dick/small-town'),
    );
    expect(openWork?.routePath, '/short-story/philip-k-dick/small-town');

    final openReader = AsbAppLinkHandler.resolveUri(
      Uri.parse('asbpub://open/short-story/fredric-brown/dont-look-behind-you#reader'),
    );
    expect(openReader?.routePath, '/reader/dont-look-behind-you');

    final directHost = AsbAppLinkHandler.resolveUri(
      Uri.parse('asbpub://short-story/philip-k-dick/small-town'),
    );
    expect(directHost?.routePath, '/short-story/philip-k-dick/small-town');

    final blockedDownload = AsbAppLinkHandler.resolveUri(
      Uri.parse('asbpub://open/download/AsbPub-Setup.exe'),
    );
    expect(blockedDownload, isNull);
  });

  test('InstallTelemetryService.nextInstalledPlatforms merges cleanly without duplicates', () {
    expect(
      InstallTelemetryService.nextInstalledPlatforms(null, 'windows'),
      ['windows'],
    );
    expect(
      InstallTelemetryService.nextInstalledPlatforms(
        {'asb_installed_platforms': ['windows']},
        'windows',
      ),
      isNull,
    );
    expect(
      InstallTelemetryService.nextInstalledPlatforms(
        {'asb_installed_platforms': ['android', 'Windows']},
        'macos',
      ),
      ['android', 'windows', 'macos'],
    );
  });

  test('InstallTelemetryService.nextAppVersions records and updates version per platform', () {
    expect(
      InstallTelemetryService.nextAppVersions(null, 'android', '0.2.15'),
      {'android': '0.2.15'},
    );
    expect(
      InstallTelemetryService.nextAppVersions(
        {'asb_app_versions': {'android': '0.2.15'}},
        'android',
        '0.2.15',
      ),
      isNull,
    );
    expect(
      InstallTelemetryService.nextAppVersions(
        {'asb_app_versions': {'Android': '0.2.14', 'windows': '0.2.13'}},
        'android',
        '0.2.15',
      ),
      {'android': '0.2.15', 'windows': '0.2.13'},
    );
  });
}

class _EmptyCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() => const CatalogState();

  @override
  Future<void> refresh() async {}
}
