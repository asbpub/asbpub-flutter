import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/pages/info_pages_screen.dart';
import 'package:flutter/material.dart';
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
      'versionCode': 13,
      'version': '1.0.1',
      'url': '/download/asbpub-1.0.1.apk',
    });
    expect(newer.isNewer, isTrue);
    expect(newer.downloadUrl, 'https://www.asbpub.ir/download/asbpub-1.0.1.apk');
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
    expect(find.text('درباره‌ی نشر اسب'), findsOneWidget);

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
    await tester.tap(find.text('ارسال پیام'));
    await tester.pumpAndSettle();
    expect(find.text('لطفاً همه‌ی فیلدها را پر کنید.'), findsOneWidget);
  });
}
