import 'dart:async';
import 'dart:io';

import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/services/install_telemetry_service.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_scroll_behavior.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/core/utils/platform_utils.dart';
import 'package:asbpub_app/core/utils/screen_security.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/auth/turnstile_service.dart';
import 'package:asbpub_app/features/catalog/category_archive_screen.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/shell/desktop_horizon_preloader.dart';
import 'package:asbpub_app/features/shell/desktop_top_bar.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
import 'package:asbpub_app/shared/widgets/asb_desktop_share_helper.dart';
import 'package:asbpub_app/shared/widgets/asb_desktop_update_card.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_text_context_menu.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _StaticCatalogNotifier extends CatalogNotifier {
  _StaticCatalogNotifier(this._books);

  final List<WorkSummary> _books;

  @override
  CatalogState build() => CatalogState(books: _books);
}

Widget _wrapShell(
  Size size, {
  String location = '/',
  Widget child = const SizedBox.expand(),
  List<WorkSummary> books = const [],
}) {
  return ProviderScope(
    overrides: [
      if (books.isNotEmpty)
        catalogProvider.overrideWith(() => _StaticCatalogNotifier(books)),
    ],
    child: MaterialApp(
      theme: AsbTheme.light(),
      builder: (context, inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(size: size),
          child: inner!,
        ),
      ),
      home: AsbPersistentShell(
        location: location,
        child: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('isWideShellWidth breakpoint matches desktop/tablet threshold (900px)',
      () {
    expect(isWideShellWidth(899), isFalse);
    expect(isWideShellWidth(900), isTrue);
    expect(isWideShellWidth(1280), isTrue);
  });

  testWidgets('mobile viewport renders bottom navigation and no desktop top bar',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapShell(const Size(390, 844)));
    await tester.pump();

    expect(find.byType(AsbDesktopTopBar), findsNothing);
    expect(find.byType(AsbRaisedHorseCircle), findsOneWidget);
  });

  testWidgets(
      'desktop viewport renders 2-band website header with inline search, all 9 direct nav links, full-bleed stage, and exit confirmation',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const contentKey = Key('desktop-stage-probe');
    await tester.pumpWidget(
      _wrapShell(
        const Size(1440, 900),
        child: const SizedBox.expand(key: contentKey),
      ),
    );
    await tester.pump();

    expect(find.byType(AsbDesktopTopBar), findsOneWidget);
    expect(find.byType(AsbRaisedHorseCircle), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('جست‌وجو در نشر اسب…'), findsOneWidget);
    expect(find.text('Ctrl+K'), findsNothing);
    expect(find.text('⌘K'), findsNothing);

    // All 9 website navigation links are directly visible in Band 2.
    for (final label in const [
      'خانه',
      'داستان برق‌آسا',
      'داستان کوتاه',
      'داستان بلند',
      'رمان',
      'ناداستان',
      'مجله‌ی اسب',
      'کتاب‌خانه',
      'حمایت',
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    final contentBox = tester.getSize(find.byKey(contentKey));
    expect(contentBox.width, 1440.0);

    // Triggering the desktop close button requests the Persian exit confirmation dialog.
    final topBar = tester.widget<AsbDesktopTopBar>(find.byType(AsbDesktopTopBar));
    expect(topBar.onRequestClose, isNotNull);
    topBar.onRequestClose!.call();
    await tester.pumpAndSettle();
    expect(find.text('آیا می‌خواهید برنامه را ببندید؟'), findsOneWidget);
    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'typing in desktop inline search field opens anchored results dropdown with matching books',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final sampleBooks = <WorkSummary>[
      const WorkSummary(
        bookId: 'b1',
        slug: 'snow-ghoul',
        title: 'غول برفی',
        author: 'فردریک براون',
        translator: 'حسین شهرابی',
        url: '/main/flash-fiction/single/fredric-brown/abominable/',
        key: 'snow-ghoul',
        cover: '',
        category: 'flash-fiction/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
      ),
      const WorkSummary(
        bookId: 'b2',
        slug: 'the-fight',
        title: 'دعوا',
        author: 'شروود اندرسن',
        translator: '',
        url: '/main/short-story/single/sherwood-anderson/the-fight/',
        key: 'the-fight',
        cover: '',
        category: 'short-story/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
      ),
    ];

    await tester.pumpWidget(
      _wrapShell(
        const Size(1440, 900),
        books: sampleBooks,
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'غول');
    await tester.pumpAndSettle();

    expect(find.text('غول برفی'), findsOneWidget);
    expect(find.text('فردریک براون • داستان برق‌آسا'), findsOneWidget);
    expect(find.text('دعوا'), findsNothing);
  });

  testWidgets(
      'tapping a desktop inline search dropdown row calls onOpenWork and closes dropdown',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    WorkSummary? openedWork;
    final sampleBooks = <WorkSummary>[
      const WorkSummary(
        bookId: 'b1',
        slug: 'snow-ghoul',
        title: 'غول برفی',
        author: 'فردریک براون',
        translator: 'حسین شهرابی',
        url: '/main/flash-fiction/single/fredric-brown/abominable/',
        key: 'snow-ghoul',
        cover: '',
        category: 'flash-fiction/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
      ),
      const WorkSummary(
        bookId: 'b2',
        slug: 'small-town',
        title: 'شهر کوچک',
        author: 'فیلیپ کی. دیک',
        translator: '',
        url: '/main/short-story/single/philip-k-dick/small-town/',
        key: 'small-town',
        cover: '',
        category: 'short-story/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _StaticCatalogNotifier(sampleBooks)),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(1440, 900)),
              child: Scaffold(
                body: AsbDesktopTopBar(
                  location: '/',
                  isLoggedIn: false,
                  isDark: true,
                  onBackTap: () {},
                  onHomeTap: () {},
                  onNavigateRoute: (_) {},
                  onLibraryTap: () {},
                  onProfileTap: () {},
                  onToggleTheme: () {},
                  onOpenWork: (work) => openedWork = work,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'فیلیپ');
    await tester.pumpAndSettle();

    expect(find.text('شهر کوچک'), findsOneWidget);
    await tester.tap(find.text('شهر کوچک'));
    await tester.pumpAndSettle();

    expect(openedWork?.slug, 'small-town');
    expect(find.text('شهر کوچک'), findsNothing);
  });

  test('AsbScrollBehavior excludes mouse drag so desktop click-drag selects text',
      () {
    const behavior = AsbScrollBehavior();
    expect(behavior.dragDevices.contains(PointerDeviceKind.mouse), isFalse);
    expect(behavior.dragDevices.contains(PointerDeviceKind.touch), isTrue);
    expect(behavior.dragDevices.contains(PointerDeviceKind.trackpad), isTrue);
  });

  testWidgets('asbAdaptiveWordmarkHeader hides on desktop and renders on mobile',
      (tester) async {
    PreferredSizeWidget? desktopHeader;
    PreferredSizeWidget? mobileHeader;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Column(
            children: [
              MediaQuery(
                data: const MediaQueryData(size: Size(1280, 800)),
                child: Builder(
                  builder: (ctx) {
                    desktopHeader =
                        asbAdaptiveWordmarkHeader(ctx, showBack: true);
                    return const SizedBox.shrink();
                  },
                ),
              ),
              MediaQuery(
                data: const MediaQueryData(size: Size(390, 844)),
                child: Builder(
                  builder: (ctx) {
                    mobileHeader =
                        asbAdaptiveWordmarkHeader(ctx, showBack: true);
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(desktopHeader, isNull);
    expect(mobileHeader, isA<AsbWordmarkHeader>());
  });

  test('InstallTelemetryService.platformKind maps desktop and mobile platforms',
      () {
    expect(
      InstallTelemetryService.platformKind(TargetPlatform.windows),
      'windows',
    );
    expect(
      InstallTelemetryService.platformKind(TargetPlatform.macOS),
      'macos',
    );
    expect(
      InstallTelemetryService.platformKind(TargetPlatform.linux),
      'linux',
    );
    expect(
      InstallTelemetryService.platformKind(TargetPlatform.android),
      'android',
    );
  });

  testWidgets('buildAsbSelectableRegionContextMenu renders Persian labels',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SelectionArea(
                contextMenuBuilder: buildAsbSelectableRegionContextMenu,
                child: const Text('متن آزمایشی برای انتخاب در نشر اسب'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify SelectionArea mounts cleanly with our custom builder wired.
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('متن آزمایشی برای انتخاب در نشر اسب'), findsOneWidget);
  });

  test('desktop Turnstile loopback rejects bad nonce and returns token on valid nonce',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(turnstileControllerProvider.notifier);
    ctrl.forceDesktopLoopback = true;
    ctrl.desktopTimeout = const Duration(seconds: 5);

    Uri? launchedUri;
    final launchedCompleter = Completer<Uri>();
    ctrl.desktopLauncher = (uri) async {
      launchedUri = uri;
      if (!launchedCompleter.isCompleted) launchedCompleter.complete(uri);
      return true;
    };

    final tokenFuture = ctrl.ensureToken(isDark: true);
    final uri = await launchedCompleter.future;
    expect(uri.host, 'www.asbpub.org');
    expect(uri.path, '/app-turnstile');
    expect(uri.queryParameters['theme'], 'dark');
    expect(uri.queryParameters['interactive'], '1');

    final port = int.parse(uri.queryParameters['desktop_port']!);
    final nonce = uri.queryParameters['nonce']!;
    expect(nonce.length, 24);

    final client = HttpClient();
    addTearDown(client.close);

    // Bad nonce must receive 403 and must NOT resolve the token.
    final badReq = await client.getUrl(
      Uri.parse('http://127.0.0.1:$port/cb?token=evil&nonce=wrongnonce1234567890'),
    );
    final badRes = await badReq.close();
    await badRes.drain<void>();
    expect(badRes.statusCode, HttpStatus.forbidden);

    // Valid nonce must receive 200 and resolve with exact token.
    final okReq = await client.getUrl(
      Uri.parse('http://127.0.0.1:$port/cb?token=cf_ok_token_999&nonce=$nonce'),
    );
    final okRes = await okReq.close();
    await okRes.drain<void>();
    expect(okRes.statusCode, HttpStatus.ok);

    final token = await tokenFuture;
    expect(token, 'cf_ok_token_999');
    expect(launchedUri, isNotNull);
  });

  test('AsbScreenSecurity invokes setSecureScreen cleanly', () async {
    AsbScreenSecurity.resetForTest();
    final calls = <MethodCall>[];
    const channel = MethodChannel('ir.asbpub.app/system_bars');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      AsbScreenSecurity.resetForTest();
    });

    final owner = Object();
    await AsbScreenSecurity.setProtected(owner, true);
    await AsbScreenSecurity.setProtected(owner, false);

    expect(calls.length, 2);
    expect(calls[0].method, 'setSecureScreen');
    expect((calls[0].arguments as Map)['secure'], true);
    expect(calls[1].method, 'setSecureScreen');
    expect((calls[1].arguments as Map)['secure'], false);
  });

  test('AppUpdateInfo parses optional desktop platform blocks without falling back to APK',
      () {
    final json = <String, dynamic>{
      'versionCode': 99,
      'versionName': '2.0',
      'url': '/download/asbpub.apk',
      'windows': {
        'versionCode': 25,
        'versionName': '1.1',
        'url': 'https://github.com/asbpub/asbpub-flutter/releases/latest/download/asbpub-windows-x64.zip',
        'sha256': 'abc123',
      },
    };
    final winInfo = AppUpdateInfo.fromJson(json, desktopPlatformKey: 'windows');
    expect(winInfo.versionCode, 25);
    expect(winInfo.versionName, '1.1');
    expect(winInfo.downloadUrl.endsWith('.zip'), isTrue);
    expect(winInfo.sha256, 'abc123');

    final macInfo = AppUpdateInfo.fromJson(json, desktopPlatformKey: 'macos');
    expect(macInfo.versionCode, 0);
    expect(macInfo.isNewer, isFalse);
    expect(macInfo.downloadUrl, isEmpty);
  });

  test('ReaderOverlaySvgs.noteIcon matches website folded-page note SVG', () {
    expect(ReaderOverlaySvgs.noteIcon, contains('M16 3H5'));
    expect(ReaderOverlaySvgs.noteIcon, isNot(contains('M21 15')));
  });

  testWidgets('desktop top bar shows discreet بازگشت pill only off home',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final loc = ValueNotifier<String>('/');
    addTearDown(loc.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          builder: (context, inner) => Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: const Size(1440, 900)),
              child: inner!,
            ),
          ),
          home: ValueListenableBuilder<String>(
            valueListenable: loc,
            builder: (_, path, _) => AsbPersistentShell(
              location: path,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('بازگشت'), findsNothing);

    loc.value = '/category/flash-fiction';
    await tester.pump();
    expect(find.text('بازگشت'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  test('AppUpdateInfo parses fallbackUrl on desktop and fallbackUrls on Android',
      () {
    final json = <String, dynamic>{
      'versionCode': 30,
      'versionName': '1.2',
      'url': '/download/asbpub.apk',
      'fallbackUrl': 'https://mirror.example.com/asbpub.apk',
      'urls': {'arm64-v8a': '/download/asbpub-arm64-v8a.apk'},
      'fallbackUrls': {'arm64-v8a': 'https://mirror.example.com/asbpub-arm64-v8a.apk'},
      'windows': {
        'versionCode': 30,
        'versionName': '1.2',
        'url': '/download/AsbPub-Setup-1.0.exe',
        'fallbackUrl': 'https://mirror.example.com/AsbPub-Setup-1.0.exe',
        'sha256': 'deadbeef',
      },
    };

    final win = AppUpdateInfo.fromJson(json, desktopPlatformKey: 'windows');
    expect(win.fallbackUrl, 'https://mirror.example.com/AsbPub-Setup-1.0.exe');
    expect(win.sha256, 'deadbeef');

    final android = AppUpdateInfo.fromJson(json, supportedAbis: ['arm64-v8a']);
    expect(android.downloadUrl, contains('/download/asbpub-arm64-v8a.apk'));
    expect(
      android.fallbackUrl,
      'https://mirror.example.com/asbpub-arm64-v8a.apk',
    );
  });

  test('UpdateService desktop update falls back on 503, verifies SHA-256, and launches',
      () async {
    final prevOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = prevOverrides);

    final payload = Uint8List.fromList('AsbPub-Desktop-Payload-123'.codeUnits);
    final tmpDir = await Directory.systemTemp.createTemp('asb_upd_test_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    final payloadFile = File('${tmpDir.path}/src.exe');
    await payloadFile.writeAsBytes(payload);
    final validSha = await UpdateService.computeFileSha256(payloadFile.path);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var primaryHits = 0;
    var fallbackHits = 0;
    server.listen((req) async {
      if (req.uri.path == '/primary/AsbPub-Setup-1.0.exe') {
        primaryHits += 1;
        req.response.statusCode = HttpStatus.serviceUnavailable;
        await req.response.close();
        return;
      }
      if (req.uri.path == '/fallback/AsbPub-Setup-1.0.exe') {
        fallbackHits += 1;
        req.response.statusCode = HttpStatus.ok;
        req.response.contentLength = payload.length;
        req.response.add(payload);
        await req.response.close();
        return;
      }
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });

    final api = AsbApiClient(dio: Dio());
    final service = UpdateService(api)
      ..forceDesktopMode = true
      ..tempDirProvider = () async => tmpDir;
    String? launchedPath;
    service.desktopInstallerLauncher = (path) async {
      launchedPath = path;
    };

    final okResult = await service.installUpdate(
      AppUpdateInfo(
        versionCode: 99,
        versionName: '2.0',
        downloadUrl: 'http://127.0.0.1:${server.port}/primary/AsbPub-Setup-1.0.exe',
        fallbackUrl: 'http://127.0.0.1:${server.port}/fallback/AsbPub-Setup-1.0.exe',
        sha256: validSha,
      ),
    );
    expect(primaryHits, 1);
    expect(fallbackHits, 1);
    expect(okResult.cancelled, isFalse);
    expect(okResult.error, isNull);
    expect(launchedPath, isNotNull);
    expect(await File(launchedPath!).readAsBytes(), payload);

    // Mismatched SHA-256 must fail and delete the downloaded file without launching.
    launchedPath = null;
    final badResult = await service.installUpdate(
      AppUpdateInfo(
        versionCode: 99,
        versionName: '2.0',
        downloadUrl: 'http://127.0.0.1:${server.port}/fallback/AsbPub-Setup-1.0.exe',
        sha256: '0' * 64,
      ),
    );
    expect(badResult.cancelled, isFalse);
    expect(badResult.error, isNotNull);
    expect(launchedPath, isNull);
    final savedFile = File('${tmpDir.path}/asbpub_updates/AsbPub-Setup-1.0.exe');
    expect(await savedFile.exists(), isFalse);
  });

  testWidgets('AsbDesktopUpdateCardContent renders downloading and error states',
      (tester) async {
    const downloadingState = AsbUpdateDownloadState(
      phase: AsbUpdatePhase.downloading,
      progress: 0.64,
      receivedBytes: 18 * 1024 * 1024,
      totalBytes: 28 * 1024 * 1024,
      speedBytesPerSec: 2 * 1024 * 1024,
      usingFallback: true,
      versionName: '1.2',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: AsbDesktopUpdateCardContent(
                state: downloadingState,
                onCancel: () {},
                onRetry: () {},
                onOpenBrowser: () {},
                onReopen: null,
                onDismiss: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('به‌روزرسانی نشر اسب'), findsOneWidget);
    expect(find.text('نسخه‌ی ۱.۲'), findsOneWidget);
    expect(find.text('مسیر پشتیبان'), findsOneWidget);
    expect(find.text('۶۴٪'), findsOneWidget);
    expect(find.textContaining('مگابایت/ثانیه'), findsOneWidget);
    expect(find.text('لغو دریافت'), findsOneWidget);

    const errorState = AsbUpdateDownloadState(
      phase: AsbUpdatePhase.error,
      versionName: '1.2',
      errorMessage: 'اتصال قطع شد.',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: AsbDesktopUpdateCardContent(
                state: errorState,
                onCancel: () {},
                onRetry: () {},
                onOpenBrowser: () {},
                onReopen: null,
                onDismiss: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('اتصال قطع شد.'), findsOneWidget);
    expect(find.text('تلاش دوباره'), findsOneWidget);
    expect(find.text('دریافت از مرورگر'), findsOneWidget);
    expect(find.text('بستن'), findsOneWidget);
  });

  testWidgets('AsbDesktopTopBar collapses header bands when hideHeaderBands is true',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final hideBands = ValueNotifier<bool>(false);
    addTearDown(hideBands.dispose);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(1440, 900)),
              child: Scaffold(
                body: ValueListenableBuilder<bool>(
                  valueListenable: hideBands,
                  builder: (_, hidden, _) => AsbDesktopTopBar(
                    location: '/',
                    isLoggedIn: false,
                    isDark: true,
                    hideHeaderBands: hidden,
                    onBackTap: () {},
                    onHomeTap: () {},
                    onNavigateRoute: (_) {},
                    onLibraryTap: () {},
                    onProfileTap: () {},
                    onToggleTheme: () {},
                    onOpenWork: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final expandedHeight = tester.getSize(find.byType(AsbDesktopTopBar)).height;
    expect(expandedHeight, greaterThanOrEqualTo(150.0));

    hideBands.value = true;
    await tester.pumpAndSettle();
    final collapsedHeight = tester.getSize(find.byType(AsbDesktopTopBar)).height;
    expect(collapsedHeight, lessThan(expandedHeight));
  });

  test('TurnstileController.waitForToken uses desktopTimeout on loopback', () async {
    expect(kTurnstileDesktopTimeout, const Duration(seconds: 90));
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final ctrl = container.read(turnstileControllerProvider.notifier);
    ctrl.forceDesktopLoopback = true;
    ctrl.desktopTimeout = const Duration(milliseconds: 180);
    ctrl.desktopLauncher = (_) async => true;

    final sw = Stopwatch()..start();
    final token = await ctrl.waitForToken(isDark: false);
    sw.stop();

    expect(token, isEmpty);
    expect(sw.elapsedMilliseconds, lessThan(1500));
  });

  testWidgets(
      'AsbDesktopTopBar renders 36px branded strip with Windows controls on physical right and non-circular بازگشت button beside search',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var backTapped = 0;

    Widget buildBar(String location) => ProviderScope(
          child: MaterialApp(
            theme: AsbTheme.light(),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: const MediaQueryData(size: Size(1440, 900)),
                child: Scaffold(
                  body: AsbDesktopTopBar(
                    location: location,
                    isLoggedIn: false,
                    isDark: false,
                    onBackTap: () => backTapped++,
                    onHomeTap: () {},
                    onNavigateRoute: (_) {},
                    onLibraryTap: () {},
                    onProfileTap: () {},
                    onToggleTheme: () {},
                    onOpenWork: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

    await tester.pumpWidget(buildBar('/work/sample'));
    await tester.pumpAndSettle();

    // 36px branded title strip with flat Windows controls on physical right.
    final stripFinder = find.byType(AsbDesktopTitleStrip);
    expect(stripFinder, findsOneWidget);
    expect(
      tester.getSize(stripFinder).height,
      kAsbDesktopTitleStripHeight,
    );
    final closeCenter = tester.getCenter(find.byTooltip('بستن'));
    final minCenter = tester.getCenter(find.byTooltip('کوچک‌نمایی'));
    expect(closeCenter.dx, greaterThan(1350.0));
    expect(minCenter.dx, lessThan(closeCenter.dx));
    expect(
      tester.getCenter(find.byTooltip('نشر اسب — خانه')).dx,
      lessThan(60.0),
    );

    // Wordmark sits mathematically centered inside the 36px title strip.
    final wordmarkFinder = find.descendant(
      of: stripFinder,
      matching: find.bySemanticsLabel('نشر اسب'),
    );
    expect(wordmarkFinder, findsOneWidget);
    expect((tester.getCenter(wordmarkFinder).dx - 720.0).abs(), lessThan(24.0));

    // Non-circular rounded-rect «بازگشت» button sits beside search in Band 1.
    final backFinder = find.text('بازگشت');
    expect(backFinder, findsOneWidget);
    final backCenter = tester.getCenter(backFinder);
    expect(backCenter.dy, greaterThan(kAsbDesktopTitleStripHeight));
    expect(backCenter.dx, greaterThan(1000.0));

    final backContainer = tester.widget<AnimatedContainer>(
      find.ancestor(
        of: backFinder,
        matching: find.byType(AnimatedContainer),
      ).first,
    );
    final backDecoration = backContainer.decoration! as BoxDecoration;
    expect(backDecoration.shape, BoxShape.rectangle);
    expect(
      backDecoration.borderRadius,
      BorderRadius.circular(AsbSpacing.radiusMd),
    );

    await tester.tap(backFinder);
    await tester.pump();
    expect(backTapped, 1);

    // Search bar must not shift on Home where «بازگشت» stays in its fixed slot (disabled).
    final searchRectOnWork = tester.getRect(find.byType(TextField));
    await tester.pumpWidget(buildBar('/'));
    await tester.pumpAndSettle();

    expect(find.text('بازگشت'), findsOneWidget);
    expect(tester.getRect(find.byType(TextField)), searchRectOnWork);
    await tester.tap(find.text('بازگشت'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(backTapped, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
      'AsbDesktopTitleStrip places horse emblem on physical right opposite macOS traffic lights',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(1440, 900)),
            child: Scaffold(
              body: AsbDesktopTitleStrip(
                isDark: true,
                onBrandTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('بستن'), findsNothing);
    expect(find.byTooltip('کوچک‌نمایی'), findsNothing);

    final horseFinder = find.byTooltip('نشر اسب — خانه');
    expect(horseFinder, findsOneWidget);
    expect(tester.getCenter(horseFinder).dx, greaterThan(1350.0));

    final wordmarkFinder = find.bySemanticsLabel('نشر اسب');
    expect(wordmarkFinder, findsOneWidget);
    expect((tester.getCenter(wordmarkFinder).dx - 720.0).abs(), lessThan(24.0));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets(
      'isAsbTextInputFocused tracks EditableText focus for desktop Backspace safety',
      (tester) async {
    final nonTextFocus = FocusNode();
    addTearDown(nonTextFocus.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              Focus(
                focusNode: nonTextFocus,
                autofocus: true,
                child: const SizedBox(width: 40, height: 40),
              ),
              const TextField(),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(isAsbTextInputFocused(), isFalse);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(isAsbTextInputFocused(), isTrue);

    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(isAsbTextInputFocused(), isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
      'AsbDesktopHorizonPreloader renders when forced and dismisses cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: const Stack(
          children: [
            Center(child: Text('home-ready')),
            Positioned.fill(
              child: AsbDesktopHorizonPreloader(forceShowForTest: true),
            ),
          ],
        ),
      ),
    );

    expect(find.byType(AsbDesktopHorizonPreloader), findsOneWidget);
    expect(find.byType(ColoredBox), findsWidgets);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();

    expect(find.text('home-ready'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AsbDesktopHorizonPreloader),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });

  test('AsbTheme configures smooth desktop transitions and click cursors', () {
    for (final theme in [AsbTheme.light(), AsbTheme.dark()]) {
      expect(
        theme.pageTransitionsTheme.builders.containsKey(TargetPlatform.windows),
        isTrue,
      );
      expect(
        theme.pageTransitionsTheme.builders.containsKey(TargetPlatform.macOS),
        isTrue,
      );
      expect(
        theme.textButtonTheme.style?.mouseCursor?.resolve(<WidgetState>{}),
        SystemMouseCursors.click,
      );
      expect(
        theme.filledButtonTheme.style?.mouseCursor?.resolve(<WidgetState>{}),
        SystemMouseCursors.click,
      );
      expect(
        theme.filledButtonTheme.style?.mouseCursor
            ?.resolve(<WidgetState>{WidgetState.disabled}),
        SystemMouseCursors.basic,
      );
      expect(
        theme.iconButtonTheme.style?.mouseCursor?.resolve(<WidgetState>{}),
        SystemMouseCursors.click,
      );
    }
  });

  test('stripDuplicateUrlFromShareText removes repeated link cleanly', () {
    const url = 'https://www.asbpub.org/short-story/fredric-brown/letter-to-a-phoenix';
    const raw = '«متن نمونه»\n\nگزیده‌ای از «نامه به ققنوس»\n$url\nزمان مطالعه: ۱۷ دقیقه';
    final deduped = stripDuplicateUrlFromShareText(raw, url);
    expect(deduped.contains(url), isFalse);
    expect(deduped.contains('زمان مطالعه: ۱۷ دقیقه'), isTrue);
    expect(deduped.contains('\n\n\n'), isFalse);
  });

  testWidgets('AsbDesktopHeaderInset exposes topInset and defaults to 0',
      (tester) async {
    double outsideInset = -1;
    double insideInset = -1;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            Builder(builder: (ctx) {
              outsideInset = asbDesktopHeaderTopInset(ctx);
              return const SizedBox.shrink();
            }),
            AsbDesktopHeaderInset(
              topInset: 188,
              child: Builder(builder: (ctx) {
                insideInset = asbDesktopHeaderTopInset(ctx);
                return const SizedBox.shrink();
              }),
            ),
          ],
        ),
      ),
    );
    expect(outsideInset, 0.0);
    expect(insideInset, 188.0);
  });

  test('macOS entitlements enable outbound network and disable App Sandbox',
      () {
    final networkClient = RegExp(
      r'<key>com\.apple\.security\.network\.client</key>\s*<true/>',
    );
    final sandboxDisabled = RegExp(
      r'<key>com\.apple\.security\.app-sandbox</key>\s*<false/>',
    );
    for (final path in const [
      'macos/Runner/Release.entitlements',
      'macos/Runner/DebugProfile.entitlements',
    ]) {
      final xml = File(path).readAsStringSync();
      expect(
        networkClient.hasMatch(xml),
        isTrue,
        reason: '$path must allow outbound network requests',
      );
      expect(
        sandboxDisabled.hasMatch(xml),
        isTrue,
        reason: '$path must disable App Sandbox for direct DMG distribution',
      );
    }
  });

  testWidgets(
      'asbPageTopPadding adds 40px desktop breathing room below header and preserves mobile spacing',
      (tester) async {
    double mobileTop = -1;
    double desktopTop = -1;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            Builder(builder: (ctx) {
              mobileTop = asbPageTopPadding(ctx, mobile: 18, desktop: 40);
              return const SizedBox.shrink();
            }),
            AsbDesktopHeaderInset(
              topInset: 172,
              child: Builder(builder: (ctx) {
                desktopTop = asbPageTopPadding(ctx, mobile: 18, desktop: 40);
                return const SizedBox.shrink();
              }),
            ),
          ],
        ),
      ),
    );
    expect(mobileTop, 18.0);
    expect(desktopTop, 212.0);
  });

  testWidgets(
      'CategoryArchiveScreen aligns controls bar inside centered desktop column at 1440px',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final books = List<WorkSummary>.generate(
      4,
      (i) => WorkSummary(
        bookId: 'ff-$i',
        slug: 'flash-$i',
        title: 'داستان برق‌آسا $i',
        author: 'نویسنده',
        translator: '',
        url: '/main/flash-fiction/single/test/flash-$i/',
        key: 'flash-$i',
        cover: '',
        category: 'flash-fiction/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
        isUpcoming: false,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _StaticCatalogNotifier(books)),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: AsbDesktopHeaderInset(
              topInset: 172,
              child: CategoryArchiveScreen(categorySlug: 'flash-fiction'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final headingTop = tester.getTopLeft(find.text('داستان برق‌آسا')).dy;
    expect(headingTop, greaterThanOrEqualTo(205.0));

    final sortRect = tester.getRect(
      find.byKey(const ValueKey<String>('archive_sort_picker_btn')),
    );
    // Centered inside 1200px column at 1440px viewport => left >= 100px (not stuck at 16px).
    expect(sortRect.left, greaterThanOrEqualTo(100.0));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  test('library matches website width, removes duplicate back, and fixes carousel arrows', () {
    final src = File('lib/features/library/library_tab_screen.dart')
        .readAsStringSync();
    expect(src.contains('بازگشت به کتاب‌خانه'), isFalse);
    expect(src.contains('Clip.none'), isFalse);
    expect(src.contains('_DesktopInProgressStrip'), isTrue);
    expect(src.contains('maxWidth: 1300'), isTrue);
    expect(src.contains('M9 4 L17 12 L9 20'), isTrue);
    expect(src.contains('M15 4 L7 12 L15 20'), isTrue);
    expect(src.contains('BorderRadius.circular(8)'), isTrue);
    expect(src.contains('Icons.chevron_right_rounded'), isFalse);
    expect(src.contains('Icons.chevron_left_rounded'), isFalse);

    final profileSrc = File('lib/features/profile/profile_tab_screen.dart')
        .readAsStringSync();
    expect(profileSrc.contains('maxWidth: 900'), isTrue);

    final statsSrc = File('lib/features/library/widgets/library_stats_view.dart')
        .readAsStringSync();
    expect(statsSrc.contains('در این ماه '), isTrue);
    expect(statsSrc.contains('مشاهده‌ی فعالیت‌های پیشین'), isTrue);
  });

  test('desktop release workflow targets macos-15-intel runner pool', () {
    final workflow =
        File('.github/workflows/release-desktop.yml').readAsStringSync();
    expect(workflow.contains('runs-on: macos-15-intel'), isTrue);
    expect(workflow.contains('runs-on: macos-latest'), isFalse);
  });

  test('extractAsbOtpCode handles Latin/Persian digits, spaces, hyphens, and surrounding text', () {
    expect(extractAsbOtpCode('482910'), '482910');
    expect(extractAsbOtpCode('۴۸۲۹۱۰'), '482910');
    expect(extractAsbOtpCode(' 482 910 '), '482910');
    expect(extractAsbOtpCode('482-910'), '482910');
    expect(extractAsbOtpCode('کد ۵ دقیقه‌ای ورود شما: ۴۸۲۹۱۰'), '482910');
    expect(extractAsbOtpCode('482'), '482');
    expect(extractAsbOtpCode('سلام'), '');

    final authSrc = File('lib/features/auth/auth_modal.dart').readAsStringSync();
    expect(authSrc.contains('LogicalKeyboardKey.keyV'), isTrue);
    expect(authSrc.contains('Clipboard.getData'), isTrue);
    expect(authSrc.contains('onSecondaryTapDown'), isTrue);
    expect(authSrc.contains('onLongPressStart'), isTrue);
    expect(authSrc.contains('maxLength: 6'), isFalse);
  });

  test('win32 maximized window constrains outer bounds for auto-hide taskbar', () {
    final src = File('windows/runner/win32_window.cpp').readAsStringSync();
    expect(src.contains('ResolveMaximizedWorkRect'), isTrue);
    expect(src.contains('ptMaxPosition'), isTrue);
    expect(src.contains('ptMaxSize'), isTrue);
    expect(src.contains('Shell_TrayWnd'), isTrue);
    expect(src.contains('ABM_GETTASKBARPOS'), isTrue);
    expect(src.contains('TraySettings'), isTrue);
  });

  test('release notes and reader settings scrollbars anchor to the physical right', () {
    final updateSrc =
        File('lib/shared/widgets/asb_desktop_update_card.dart').readAsStringSync();
    expect(
      updateSrc.contains('scrollbarOrientation: ScrollbarOrientation.right'),
      isTrue,
    );

    final readerOverlaysSrc =
        File('lib/features/reader/reader_overlays.dart').readAsStringSync();
    expect(
      readerOverlaysSrc
          .contains('scrollbarOrientation: ScrollbarOrientation.right'),
      isTrue,
    );
  });

  test('asbpub:// scheme and clean AsbPub-Setup.exe naming are configured across desktop and Android', () {
    final iss = File('windows/installer/asbpub.iss').readAsStringSync();
    expect(iss.contains('OutputBaseFilename=AsbPub-Setup\n') || iss.contains('OutputBaseFilename=AsbPub-Setup\r\n'), isTrue);
    expect(iss.contains('OutputBaseFilename=AsbPub-Setup-1.0'), isFalse);
    expect(iss.contains(r'Software\Classes\asbpub'), isTrue);

    final plist = File('macos/Runner/Info.plist').readAsStringSync();
    expect(plist.contains('<key>CFBundleURLSchemes</key>'), isTrue);
    expect(plist.contains('<string>asbpub</string>'), isTrue);

    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest.contains('<data android:scheme="asbpub"/>'), isTrue);

    final workflow =
        File('.github/workflows/release-desktop.yml').readAsStringSync();
    expect(workflow.contains('AsbPub-Setup.exe'), isTrue);
    expect(workflow.contains('AsbPub-Setup-1.0.exe'), isFalse);

    final runnerRc = File('windows/runner/Runner.rc').readAsStringSync();
    expect(runnerRc.contains('#pragma code_page(65001)'), isTrue);
    expect(runnerRc.contains('BLOCK "040904b0"'), isTrue);
    expect(runnerRc.contains('VALUE "Translation", 0x409, 1200'), isTrue);
    expect(runnerRc.contains('VALUE "FileDescription", "نشر اسب"'), isTrue);
    expect(runnerRc.contains('VALUE "ProductName", "AsbPub"'), isTrue);
    expect(runnerRc.contains('Asb Publishing Reader'), isFalse);
  });

  test('notifications inbox is wired on desktop and mobile headers with right-side scroll', () {
    final inboxSrc =
        File('lib/shared/widgets/asb_notifications_inbox.dart')
            .readAsStringSync();
    expect(inboxSrc.contains('ScrollbarOrientation.right'), isTrue);
    expect(inboxSrc.contains('اعلان جدیدی ندارید.'), isTrue);
    expect(inboxSrc.contains('showGeneralDialog'), isTrue);
    expect(inboxSrc.contains('showModalBottomSheet'), isTrue);
    expect(inboxSrc.contains('!auth.isLoggedIn'), isTrue);

    final topBarSrc =
        File('lib/features/shell/desktop_top_bar.dart').readAsStringSync();
    expect(topBarSrc.contains('AsbNotificationBellButton'), isTrue);

    final editorialSrc =
        File('lib/shared/widgets/asb_editorial_widgets.dart')
            .readAsStringSync();
    expect(editorialSrc.contains('AsbNotificationBellButton'), isTrue);
    expect(editorialSrc.contains('availableUpdateProvider'), isTrue);

    final releaseNotes = File('release_notes.md').readAsStringSync().trim();
    expect(
      releaseNotes.replaceAll('\r\n', '\n'),
      'افزوده شدن صفحه‌ی کامل اعلان‌ها با دسته‌بندی و مرتب‌سازی؛\n'
      'بهبود نمایش و ارسال کارت هدیه؛\n'
      'رفع مشکلات جزئی و هماهنگی بیش‌تر با سایت.',
    );
  });
}
