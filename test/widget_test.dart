import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/series_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/auth/auth_modal.dart';
import 'package:asbpub_app/features/work/excerpt_deck.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:asbpub_app/main.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:asbpub_app/shared/widgets/work_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
        WorkSummary(
          bookId: '3',
          slug: 'antilibrary',
          title: 'پادکتابخانه',
          author: 'امیرمحمد شیرازیان',
          translator: '',
          url: '/main/magazine/amirmohammad-shiraziyan/antilibrary',
          key: '/main/magazine/amirmohammad-shiraziyan/antilibrary',
          cover: '',
          category: 'magazine',
          isPremium: false,
          price: 0,
          isReaderEnabled: false,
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

  testWidgets('WorkCard renders pure portrait cover and bottom AsbAccessPill',
      (tester) async {
    const freeWork = WorkSummary(
      bookId: '1',
      slug: 'free-story',
      title: 'داستان رایگان',
      author: 'نویسنده',
      translator: '',
      url: '/short-story/free-story',
      key: '/short-story/free-story',
      cover: '',
      category: 'short-story/single',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );
    const paidWork = WorkSummary(
      bookId: '2',
      slug: 'paid-story',
      title: 'داستان فروشی',
      author: 'نویسنده',
      translator: '',
      url: '/short-story/paid-story',
      key: '/short-story/paid-story',
      cover: '',
      category: 'short-story/single',
      isPremium: true,
      price: 60000,
      isReaderEnabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Row(
              children: [
                WorkCard(work: freeWork, onTap: () {}),
                WorkCard(work: paidWork, onTap: () {}),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(AsbAccessPill), findsNWidgets(2));
    expect(find.text('رایگان بخوانید'), findsOneWidget);
    expect(find.text('۶۰٬۰۰۰ تومان'), findsOneWidget);
  });

  testWidgets('AsbpubApp renders 1:1 RTL shell, Home sections, Drawer & Search',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_FakeCatalogNotifier.new),
          preorderProvider.overrideWith((_) async => PreorderData.empty),
          homeTopStatsProvider.overrideWith((_) async => const HomeTopStats()),
          searchIndexTagsProvider.overrideWith((_) async => const <String>[]),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          continueReadingProvider.overrideWith((_) async => const []),
        ],
        child: const AsbpubApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Header wordmark & 5 bottom tabs
    expect(find.bySemanticsLabel('نشر اسب'), findsOneWidget);
    expect(find.byType(SvgPicture), findsWidgets);
    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('دسته‌ها'), findsOneWidget);
    expect(find.text('جست‌وجو'), findsOneWidget);
    expect(find.text('کتاب‌خانه'), findsOneWidget);
    expect(find.text('ورود | ثبت‌نام'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('خانه'))),
      TextDirection.rtl,
    );

    // Home 1:1 editorial sections
    expect(find.text('تازه‌های نشر اسب'), findsOneWidget);
    expect(find.text('پشت‌سرت را نگاه نکن'), findsWidgets);

    // Tap Categories -> opens 7-row modal bottom sheet drawer
    await tester.tap(find.text('دسته‌ها'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('داستان برق‌آسا'), findsWidgets);
    expect(find.text('حمایت'), findsOneWidget);
    await tester.tapAt(const Offset(10, 50));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Tap center raised horse Search -> slide-down search + ZWNJ-tolerant lookup
    await tester.tap(find.text('جست‌وجو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byType(TextField), 'پشت سرت');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('پشت‌سرت را نگاه نکن'), findsWidgets);

    // Tap «ورود | ثبت‌نام» as guest -> opens centered 1:1 AsbAuthModalBox
    await tester.tap(find.text('ورود | ثبت‌نام'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(AsbAuthModalBox), findsOneWidget);
    expect(find.text('ایمیل'), findsOneWidget);
    expect(find.text('شماره‌ی همراه'), findsOneWidget);
    expect(find.text('در حال بررسی امنیتی…'), findsOneWidget);
  });

  testWidgets('AsbSiteFooter renders cleanly on phone and tablet widths',
      (tester) async {
    for (final width in [390.0, 760.0]) {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AsbTheme.light(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SingleChildScrollView(child: AsbSiteFooter()),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('حمایت مالی'), findsOneWidget);
      expect(find.text('خبرنامه‌ی نشر اسب'), findsOneWidget);
      expect(find.text('© ۱۴۰۵ نشر اسب. تمامی حقوق محفوظ است.'), findsOneWidget);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets(
      'WorkDetailScreen renders flash-fiction/single & magazine inline without reader button',
      (tester) async {
    const flashSummary = WorkSummary(
      bookId: 'f1',
      slug: 'nightmare-in-gray',
      title: 'کابوس خاکستری',
      author: 'فردریک براون',
      translator: 'امیرمحمد شیرازیان',
      url: '/flash-fiction/nightmare-in-gray',
      key: '/flash-fiction/nightmare-in-gray',
      cover: '',
      category: 'flash-fiction/single',
      isPremium: false,
      price: 0,
      isReaderEnabled: false,
    );
    final flashDetail = WorkDetail.fromJson({
      'slug': 'nightmare-in-gray',
      'title': 'کابوس خاکستری',
      'author': 'فردریک براون',
      'translator': 'امیرمحمد شیرازیان',
      'category': 'flash-fiction/single',
      'is_reader_enabled': false,
      'content_html': '<p>متن کامل داستان برق‌آسا در صفحه.</p>',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_FakeCatalogNotifier.new),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'nightmare-in-gray',
              initialWork: flashSummary,
              initialDetailOverride: flashDetail,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('متن کامل داستان برق‌آسا در صفحه.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('پایان'), findsOneWidget);
    expect(find.text('مطالعه‌ی رایگان'), findsNothing);
    expect(find.text('مطالعه'), findsNothing);
  });

  testWidgets(
      'AsbExcerptDeck renders paper deck, loops cleanly, and opens preview bottom sheet',
      (tester) async {
    const longText =
        'حرف‌های زیادی است که باید برایتان بزنم، آن‌قدر زیاد که واقعاً نمی‌دانم از کجا شروع کنم. '
        'خوش‌بختانه، بیش‌تر اتفاقاتی را که بر من گذشته فراموش کرده‌ام. باز هم یادم هست که نخستین بار '
        'در چه شبی صدای گام‌هایش را پشت دیوار اتاق شنیدم و چگونه چراغ را خاموش کردم تا سایه‌ها بلندتر شوند.';
    final items = [
      const WorkExcerpt(text: longText, source: 'راوی'),
      const WorkExcerpt(text: 'برش دوم کوتاه و خواندنی'),
      const WorkExcerpt(text: 'برش سوم برای چرخش بی‌پایان'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: AsbExcerptDeck(
                workTitle: 'نامه به ققنوس',
                items: items,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('برش‌هایی از «نامه به ققنوس»'), findsOneWidget);
    expect(find.text('۱ از ۳'), findsOneWidget);
    expect(find.text('ادامه'), findsOneWidget);

    // Next loops 1 -> 2 -> 3 -> 1
    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('۲ از ۳'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('۳ از ۳'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('۱ از ۳'), findsOneWidget);

    // Prev wraps around 1 -> 3
    await tester.tap(find.byKey(const ValueKey<String>('excerpt_prev_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('۳ از ۳'), findsOneWidget);

    // Jump back to 1 and open the full-text bottom sheet via «ادامه»
    await tester.tap(find.byKey(const ValueKey<String>('excerpt_next_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('۱ از ۳'), findsOneWidget);

    await tester.tap(find.text('ادامه'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      find.byKey(const ValueKey<String>('excerpt_sheet_close_btn')),
      findsOneWidget,
    );
    expect(find.text(longText), findsAtLeastNWidgets(1));
  });

  testWidgets(
      'WorkDetailScreen renders 1:1 Story card, chronological Prev/Next cards, guest CTA, and comments',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final middleDetail = WorkDetail.fromJson({
      'slug': 'hall-of-mirrors',
      'title': 'تالار آینه',
      'author': 'فردریک براون',
      'translator': 'حسین شهرابی',
      'category': 'short-story/single',
      'is_premium': true,
      'price': 50000,
      'reading_time': 10,
      'formatted_date': '۶ آذر ۱۴۰۵',
      'summary': 'خلاصه‌ای از تالار آینه.',
      'tags': ['علمی‌تخیلی', 'جاودانگی'],
      'is_reader_enabled': true,
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_StoryChainCatalogNotifier.new),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'hall-of-mirrors',
              initialDetailOverride: middleDetail,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('تالار آینه'), findsOneWidget);
    expect(find.text('درباره‌ی «تالار آینه»'), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -520));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(
      find.text('برای مطالعه‌ی نمونه و خرید وارد شوید یا ثبت‌نام کنید.'),
      findsOneWidget,
    );
    expect(find.text('اثر قبلی'), findsOneWidget);
    expect(find.text('پشت‌سرت را نگاه نکن'), findsOneWidget);
    expect(find.text('اثر بعدی'), findsOneWidget);
    expect(find.text('نامه به ققنوس'), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('دیدگاه خوانندگان'), findsOneWidget);
    expect(find.text('نوشتن دیدگاه'), findsOneWidget);
  });
}

class _StoryChainCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() {
    return const CatalogState(
      books: [
        WorkSummary(
          bookId: '3',
          slug: 'letter-to-a-phoenix',
          title: 'نامه به ققنوس',
          author: 'فردریک براون',
          translator: 'حسین شهرابی',
          url: '/short-story/fredric-brown/letter-to-a-phoenix',
          key: '/main/short-story/single/fredric-brown/letter-to-a-phoenix',
          cover: '',
          category: 'short-story/single',
          isPremium: true,
          price: 60000,
          isReaderEnabled: true,
        ),
        WorkSummary(
          bookId: '2',
          slug: 'hall-of-mirrors',
          title: 'تالار آینه',
          author: 'فردریک براون',
          translator: 'حسین شهرابی',
          url: '/short-story/fredric-brown/hall-of-mirrors',
          key: '/main/short-story/single/fredric-brown/hall-of-mirrors',
          cover: '',
          category: 'short-story/single',
          isPremium: true,
          price: 50000,
          isReaderEnabled: true,
        ),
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
          isPremium: true,
          price: 60000,
          isReaderEnabled: true,
        ),
      ],
    );
  }

  @override
  Future<void> refresh() async {}
}
