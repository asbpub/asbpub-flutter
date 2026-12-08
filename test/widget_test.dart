import 'package:asbpub_app/core/models/series_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() {
    return const CatalogState(
      books: [
        WorkSummary(
          bookId: '1',
          slug: 'dont-look-behind-you',
          title: 'پشت‌سرت را نگاه نکن',
          author: 'فردریک براون',
          translator: 'امیرمحمد شیرازیان',
          url: '/short-story/fredric-brown/dont-look-behind-you',
          key: '/main/short-story/single/fredric-brown/dont-look-behind-you',
          cover: '',
          category: 'short-story/single',
          isPremium: false,
          price: 0,
          isReaderEnabled: true,
        ),
        WorkSummary(
          bookId: '2',
          slug: 'exit-west',
          title: 'خروجی غربی',
          author: 'محسن حامد',
          translator: 'امیرمحمد شیرازیان',
          url: '/novel/mohsin-hamid/exit-west',
          key: '/main/novel/mohsin-hamid/exit-west',
          cover: '',
          category: 'novel',
          isPremium: true,
          price: 90000,
          isReaderEnabled: true,
        ),
      ],
      series: [
        SeriesModel(
          slug: 'nightmares',
          name: 'کابوس‌ها',
          author: 'فردریک براون',
          authorSlug: 'fredric-brown',
          authorCount: 1,
          translator: 'امیرمحمد شیرازیان',
          translatorSlug: 'amirmohammad-shirazian',
          translatorCount: 1,
          works: [],
        ),
      ],
    );
  }

  @override
  Future<void> refresh() async {}
}

void main() {
  test('AsbTheme exposes exact site light, dark, and sepia tokens', () {
    final light = AsbTheme.light();
    final dark = AsbTheme.dark();

    expect(light.scaffoldBackgroundColor, const Color(0xFFF3EFE3));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF121212));
    expect(light.extension<AsbPalette>()?.surface, const Color(0xFFFBF8F0));
    expect(dark.extension<AsbPalette>()?.surface, const Color(0xFF1E1E1E));
    expect(AsbPalette.sepia.body, const Color(0xFFEAE1C9));
    expect(AsbColors.ochre, const Color(0xFFD49A00));
  });

  testWidgets('AsbpubApp renders 5-tab RTL shell and navigates across tabs',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_FakeCatalogNotifier.new),
        ],
        child: const AsbpubApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('نشر اسب'), findsOneWidget);
    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('دسته‌ها'), findsOneWidget);
    expect(find.text('جست‌وجو'), findsOneWidget);
    expect(find.text('کتابخانه'), findsOneWidget);
    expect(find.text('ورود'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('نشر اسب'))),
      TextDirection.rtl,
    );

    // Switch to Categories tab
    await tester.tap(find.text('دسته‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('دسته‌بندی آثار'), findsOneWidget);

    // Switch to Search tab and test ZWNJ-tolerant search
    await tester.tap(find.text('جست‌وجو'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'پشت سرت');
    await tester.pumpAndSettle();
    expect(find.text('پشت‌سرت را نگاه نکن'), findsOneWidget);

    // Switch to Profile tab and verify AuthView renders SMS & Email options
    await tester.tap(find.text('ورود'));
    await tester.pumpAndSettle();
    expect(find.text('ورود به نشر اسب'), findsOneWidget);
    expect(find.text('پیامک'), findsOneWidget);
    expect(find.text('ایمیل'), findsOneWidget);
  });
}
