import 'dart:async';

import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/features/profile/profile_tab_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}

class _LoggedInTestAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState(
        user: User(
          id: 'u-1',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{'full_name': 'امیر'},
          aud: 'authenticated',
          createdAt: '2026-01-01T00:00:00Z',
          email: 'test@gmail.com',
        ),
      );
}

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService() : super(AsbApiClient());

  @override
  Stream<Map<String, dynamic>> watchDownloadProgress() =>
      const Stream<Map<String, dynamic>>.empty();

  @override
  Future<({bool cancelled, String? error})> installUpdate(AppUpdateInfo info) =>
      Completer<({bool cancelled, String? error})>().future;
}

class _StubDownloadController extends AsbUpdateDownloadController {
  _StubDownloadController(super.service, AsbUpdateDownloadState initial) {
    state = initial;
  }

  void setTestState(AsbUpdateDownloadState next) {
    state = next;
  }
}

class _StubLibrarySnapshotNotifier extends LibrarySnapshotNotifier {
  @override
  Future<LibrarySnapshot> build() async => const LibrarySnapshot();
}

void main() {
  test('translateAuthException distinguishes 502/network, 429, and captcha', () {
    expect(
      translateAuthException(AuthRetryableFetchException(statusCode: '502')),
      'ارتباط با سرور موقتاً با اختلال روبه‌رو شد. لطفاً لحظاتی بعد دوباره تلاش کنید.',
    );
    expect(
      translateAuthException(AuthRetryableFetchException(message: 'Timeout')),
      'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.',
    );
    expect(
      translateAuthException(
        const AuthApiException(
          'For security purposes, you can only request this after 58 seconds.',
          statusCode: '429',
          code: 'over_email_send_rate_limit',
        ),
      ),
      'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.',
    );
    expect(
      translateAuthException(
        const AuthApiException(
          '400: captcha protection: request disallowed (invalid-input-response)',
          statusCode: '400',
          code: 'captcha_failed',
        ),
      ),
      'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.',
    );
  });

  testWidgets(
      'showAsbAuthModal stays below status bar under large textScale and open keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_TestAuthNotifier.new),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              viewPadding: EdgeInsets.only(top: 36),
              padding: EdgeInsets.only(top: 36),
              viewInsets: EdgeInsets.only(bottom: 320),
              textScaler: TextScaler.linear(1.35),
            ),
            child: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showAsbAuthModal(ctx),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final modalRect = tester.getRect(find.byType(AsbAuthModalBox));
    expect(modalRect.top, greaterThanOrEqualTo(36));
    expect(find.text('ورود | ثبت‌نام'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('auth_close_btn')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
      'AsbSiteFooter renders Enamad tile using local asset fallback when network fails',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: const Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              child: AsbSiteFooter(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final assetImages = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == 'assets/images/enamad_seal.png',
    );
    expect(assetImages, findsOneWidget);
  });

  testWidgets(
      'AsbWordmarkHeader does not render top-right download icon when update exists',
      (tester) async {
    const sampleUpdate = AppUpdateInfo(
      versionCode: 99,
      versionName: '1.1',
      downloadUrl: 'https://dl.asbpub.ir/download/asbpub-1.0.apk',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((_) async => sampleUpdate),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Scaffold(
            appBar: AsbWordmarkHeader(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.download_rounded), findsNothing);
  });

  testWidgets(
      'ProfileTabScreen renders update button inside app-info card and hides it once downloading',
      (tester) async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    const sampleUpdate = AppUpdateInfo(
      versionCode: 99,
      versionName: '1.1',
      downloadUrl: 'https://dl.asbpub.ir/download/asbpub-1.0.apk',
    );

    final dlController = _StubDownloadController(
      _FakeUpdateService(),
      const AsbUpdateDownloadState(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_LoggedInTestAuthNotifier.new),
          availableUpdateProvider.overrideWith((_) async => sampleUpdate),
          updateServiceProvider.overrideWithValue(_FakeUpdateService()),
          asbUpdateDownloadProvider.overrideWith((_) => dlController),
          profileNewsletterProvider.overrideWith((_) async => false),
          profileOrdersProvider.overrideWith((_) async => const <UserOrderRecord>[]),
          librarySnapshotProvider.overrideWith(_StubLibrarySnapshotNotifier.new),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: ProfileTabScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('طراح و توسعه‌دهنده: امیرمحمد شیرازیان'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    final updateBtn = find.byKey(const ValueKey<String>('profile_about_update_btn'));
    expect(updateBtn, findsOneWidget);
    expect(find.text('به‌روزرسانی به نسخه‌ی جدید'), findsOneWidget);
    final card = find.ancestor(
      of: find.text('طراح و توسعه‌دهنده: امیرمحمد شیرازیان'),
      matching: find.byType(Container),
    );
    expect(
      find.descendant(of: card.first, matching: updateBtn),
      findsOneWidget,
    );

    dlController.setTestState(
      const AsbUpdateDownloadState(
        phase: AsbUpdatePhase.downloading,
        progress: 0.3,
        versionName: '1.1',
        info: sampleUpdate,
      ),
    );
    await tester.pumpAndSettle();
    expect(updateBtn, findsNothing);
    expect(find.text('به‌روزرسانی به نسخه‌ی جدید'), findsNothing);
  });
}
