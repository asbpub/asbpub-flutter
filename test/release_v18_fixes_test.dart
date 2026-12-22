import 'dart:io';

import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_gifts_view.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
import 'package:asbpub_app/shared/widgets/asb_update_progress_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}

void main() {
  test('kCurrentAppVersionCode matches pubspec.yaml build number', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*[^\s+]+\+(\d+)',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull);
    final buildNumber = int.parse(match!.group(1)!);
    expect(kCurrentAppVersionCode, buildNumber);
  });

  test('AsbAppLinkHandler rejects /app, /download/*, and dl.asbpub.ir for external browser', () {
    final externalUrls = [
      'https://www.asbpub.ir/app',
      'https://www.asbpub.ir/app/',
      'https://www.asbpub.ir/app.html',
      'https://www.asbpub.ir/download/asbpub.apk',
      'https://www.asbpub.ir/download/asbpub-1.0.apk',
      'https://dl.asbpub.ir/download/asbpub.apk',
      'https://www.asbpub.ir/creators-desk',
      'https://www.asbpub.ir/api/version',
    ];
    for (final raw in externalUrls) {
      final uri = Uri.parse(raw);
      expect(AsbAppLinkHandler.isExternalOnlyUri(uri), isTrue, reason: raw);
      expect(AsbAppLinkHandler.resolveUri(uri), isNull, reason: raw);
    }

    final inApp = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/novel/mohsin-hamid/exit-west'),
    );
    expect(inApp?.routePath, '/novel/mohsin-hamid/exit-west');
  });

  testWidgets('LibraryGiftsView keeps action Wrap aligned start (right in RTL)',
      (tester) async {
    const gift = LibraryGiftItem(
      code: 'ASB-GIFT-1',
      status: 'redeemed',
      contentSlug: 'look-behind-you',
      workTitle: 'پشت‌سرت را نگاه نکن',
      workCreator: 'نویسنده',
      workTranslator: '',
      cover: '',
      senderName: 'امیر',
      recipientName: 'علی',
      message: '',
      cardTheme: 'night',
      isSent: true,
    );
    const snap = LibrarySnapshot(sentGifts: [gift]);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: SingleChildScrollView(
                child: LibraryGiftsView(
                  snapshot: snap,
                  bookBySlug: <String, WorkSummary>{},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final wrap = tester.widget<Wrap>(
      find.ancestor(
        of: find.text('مشاهده‌ی کارت'),
        matching: find.byType(Wrap),
      ),
    );
    expect(wrap.alignment, WrapAlignment.start);
  });

  testWidgets(
      'Bottom nav bar scales without clipping/overflow under 1.6x OS text scale',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_TestAuthNotifier.new),
          availableUpdateProvider.overrideWith((_) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 720),
              textScaler: TextScaler.linear(1.6),
            ),
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: AsbPersistentShell(
                location: '/',
                child: SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('دسته‌ها'), findsOneWidget);
    expect(find.text('جست‌وجو'), findsOneWidget);
    expect(find.text('کتاب‌خانه'), findsOneWidget);

    // Let startup timers cancel cleanly on dispose.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('AsbUpdateProgressBarContent allows 2 lines on error messages',
      (tester) async {
    const err =
        'امضای نسخه‌ی فعلی با فایل تازه هم‌خوانی ندارد؛ نسخه‌ی جدید را از مرورگر دریافت و پس از حذف نسخه‌ی قبلی نصب کنید.';
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: AsbUpdateProgressBarContent(
              state: const AsbUpdateDownloadState(
                phase: AsbUpdatePhase.error,
                errorMessage: err,
              ),
              onCancel: () {},
              onRetry: () {},
              onDismiss: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final errText = tester.widget<Text>(find.text(err));
    expect(errText.maxLines, 2);
  });
}
