import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/pages/info_pages_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AppUpdateInfo detects newer version codes accurately', () {
    final older = AppUpdateInfo.fromJson({
      'versionCode': 11,
      'version': '0.6',
      'url': '/download/asbpub-0.6.apk',
    });
    expect(older.isNewer, isFalse);

    final newer = AppUpdateInfo.fromJson({
      'versionCode': kCurrentAppVersionCode + 1,
      'version': '1.0.1',
      'url': '/download/asbpub-1.0.1.apk',
    });
    expect(newer.isNewer, isTrue);
    expect(newer.downloadUrl, 'https://www.asbpub.org/download/asbpub-1.0.1.apk');
  });

  testWidgets('Native info pages and contact form render cleanly in RTL',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: AsbInfoPageScreen(kind: AsbInfoPageKind.about),
          ),
        ),
      ),
    );
    expect(find.text('من رؤیایی دارم'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ContactPageScreen(),
          ),
        ),
      ),
    );
    final sendBtn = find.widgetWithText(InkWell, 'ارسال ایمیل');
    await tester.scrollUntilVisible(
      sendBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(sendBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('لطفاً این بخش را پُر کنید.'), findsOneWidget);
  });

  testWidgets('Support page renders Daramet & USDT QR cards and copy toggle state',
      (tester) async {
    String? copiedText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map?)?['text'] as String?;
          return null;
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: AsbInfoPageScreen(kind: AsbInfoPageKind.support),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حمایت از نشر اسب'), findsOneWidget);
    expect(find.text('حمایت ریالی'), findsOneWidget);
    expect(find.text('حمایت از راه دارمت'), findsOneWidget);
    expect(find.text('حمایت با تتر (USDT)'), findsOneWidget);
    expect(find.text('شبکه‌ی BEP20'), findsOneWidget);
    expect(find.text('0xda3602315A5d363d41B646913Af5D193128171B7'), findsOneWidget);
    expect(find.text('گشودن در تراست‌ولت'), findsOneWidget);
    expect(
      find.text(
        'در کنار حمایت مالی، خواندن، به اشتراک گذاشتن و معرفی آثار هم راهی برای همراهی با اسب است.',
      ),
      findsOneWidget,
    );

    final copyBtn = find.text('برداشتن نشانی');
    await tester.ensureVisible(copyBtn);
    await tester.pumpAndSettle();
    await tester.tap(copyBtn);
    await tester.pumpAndSettle();
    expect(copiedText, '0xda3602315A5d363d41B646913Af5D193128171B7');
    expect(find.text('برداشته شد'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('برداشتن نشانی'), findsOneWidget);
  });
}
