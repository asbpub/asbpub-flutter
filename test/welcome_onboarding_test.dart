import 'dart:math' as math;

import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/onboarding_modals.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

WorkSummary _makeWork(
  String slug, {
  required String title,
  required String author,
  String translator = '',
  required String category,
  bool isPremium = false,
  int price = 0,
  bool isUpcoming = false,
  String readingTime = 'زمان مطالعه: ۵ دقیقه',
}) {
  return WorkSummary(
    bookId: slug,
    slug: slug,
    title: title,
    author: author,
    translator: translator,
    url: '/$category/$slug',
    key: '/main/$category/$slug',
    cover: '',
    category: category,
    isPremium: isPremium,
    price: price,
    isReaderEnabled: true,
    isUpcoming: isUpcoming,
    readingTime: readingTime,
  );
}

List<WorkSummary> _sampleCatalog() => [
      for (var i = 1; i <= 6; i++)
        _makeWork(
          'flash-$i',
          title: 'داستان برق‌آسای $i',
          author: 'فردریک براون',
          translator: 'امیرمحمد شیرازیان',
          category: 'flash-fiction/single',
          readingTime: 'زمان مطالعه: $i دقیقه',
        ),
      _makeWork(
        'flash-paid',
        title: 'داستان پولی',
        author: 'نویسنده پولی',
        category: 'flash-fiction/single',
        isPremium: true,
        price: 50000,
      ),
      _makeWork(
        'flash-upcoming',
        title: 'پیش‌خرید برق‌آسا',
        author: 'نویسنده آینده',
        category: 'flash-fiction/single',
        isUpcoming: true,
      ),
      for (var i = 1; i <= 4; i++)
        _makeWork(
          'short-$i',
          title: 'داستان کوتاه $i',
          author: 'کورت وانه‌گات',
          translator: 'دلبر یزدان‌پناه',
          category: 'short-story/single',
          readingTime: 'زمان مطالعه: ۱۵ دقیقه',
        ),
      for (var i = 1; i <= 4; i++)
        _makeWork(
          'essay-$i',
          title: 'جستار $i',
          author: 'پال آستر',
          translator: 'امیرمحمد شیرازیان',
          category: 'non-fiction/essay/single',
          readingTime: 'زمان مطالعه: ۸ دقیقه',
        ),
      for (var i = 1; i <= 4; i++)
        _makeWork(
          'mag-$i',
          title: 'یادداشت مجله $i',
          author: 'امیرمحمد شیرازیان',
          category: 'magazine',
          readingTime: 'زمان مطالعه: ۶ دقیقه',
        ),
    ];

void main() {
  group('WorkSummary readingTime serialization', () {
    test('parses and preserves reading_time', () {
      final work = WorkSummary.fromJson({
        'book_id': 'b1',
        'slug': 's1',
        'title': 'تست',
        'author': 'نویسنده',
        'translator': 'مترجم',
        'url': '/flash-fiction/a/s1',
        'key': '/main/flash-fiction/single/a/s1',
        'cover': '',
        'category': 'flash-fiction/single',
        'is_premium': false,
        'price': 0,
        'is_reader_enabled': true,
        'reading_time': 'زمان مطالعه: ۳ دقیقه',
      });
      expect(work.readingTime, 'زمان مطالعه: ۳ دقیقه');
      expect(work.toJson()['reading_time'], 'زمان مطالعه: ۳ دقیقه');
    });
  });

  group('onboarding helpers', () {
    test('formats greeting with first name and fallback when empty', () {
      expect(asbWelcomeGreeting('سارا محمدی'), 'سارا جان، به نشر اسب خوش آمدید');
      expect(asbWelcomeGreeting('  '), 'به نشر اسب خوش آمدید');
      expect(asbWelcomeGreeting(null), 'به نشر اسب خوش آمدید');
    });

    test('formats author and translator with Persian comma', () {
      final withTr = _makeWork(
        'w1',
        title: 'کابوس خاکستری',
        author: 'فردریک براون',
        translator: 'امیرمحمد شیرازیان',
        category: 'flash-fiction/single',
      );
      expect(
        asbFormatAuthorTranslator(withTr),
        'فردریک براون، ترجمه‌ی امیرمحمد شیرازیان',
      );
      final noTr = _makeWork(
        'w2',
        title: 'پادکتاب‌خانه',
        author: 'امیرمحمد شیرازیان',
        category: 'magazine',
      );
      expect(asbFormatAuthorTranslator(noTr), 'امیرمحمد شیرازیان');
    });

    test('pickRandomWelcomeWorks filters free published items and varies by seed', () {
      final books = _sampleCatalog();
      final a = pickRandomWelcomeWorks(books, 'flash', random: math.Random(1));
      final b = pickRandomWelcomeWorks(books, 'flash', random: math.Random(99));
      expect(a.length, 3);
      expect(b.length, 3);
      expect(a.any((w) => w.isPremium || w.isUpcoming || w.price > 0), isFalse);
      expect(
        a.map((w) => w.slug).join(','),
        isNot(equals(b.map((w) => w.slug).join(','))),
      );
    });
  });

  group('AsbWelcomeDialogBox widget', () {
    Future<void> pumpModal(
      WidgetTester tester, {
      required Size size,
      required Brightness brightness,
      String displayName = 'سارا محمدی',
      String currentLocation = '/',
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith(() => _FakeCatalogNotifier(_sampleCatalog())),
          ],
          child: MaterialApp(
            theme: brightness == Brightness.dark ? AsbTheme.dark() : AsbTheme.light(),
            home: Scaffold(
              body: Center(
                child: SingleChildScrollView(
                  child: AsbWelcomeDialogBox(
                    displayName: displayName,
                    currentLocation: currentLocation,
                    randomSeed: 7,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('desktop light mode renders Delbar copy, tabs, taglines, comma meta, and charcoal horse',
        (tester) async {
      await pumpModal(tester, size: const Size(900, 900), brightness: Brightness.light);

      expect(find.text('سارا جان، به نشر اسب خوش آمدید'), findsOneWidget);
      expect(
        find.text(
          'خوش‌حالیم که به جمع خوانندگان نشر اسب پیوسته‌اید. برای شروع، می‌توانید یکی از آثار رایگان زیر را باز کنید و با حال‌وهوای آثار ما آشنا شوید.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('بچشید'), findsNothing);
      expect(find.text('رایگان'), findsNothing);
      expect(find.text('داستان برق‌آسا: جهانی بزرگ در کلماتی اندک'), findsOneWidget);

      // Brand horse color in light mode: #1A1A1A
      final horse = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).firstWhere(
        (w) => (w.bytesLoader is SvgAssetLoader) &&
            (w.bytesLoader as SvgAssetLoader).assetName == 'assets/images/favicon.svg',
      );
      expect(horse.colorFilter, const ColorFilter.mode(Color(0xFF1A1A1A), BlendMode.srcIn));

      // Switch to ناداستان tab
      await tester.tap(find.text('ناداستان'));
      await tester.pumpAndSettle();
      expect(find.text('ناداستان: کشف جهان واقعی از دریچه‌ی روایت'), findsOneWidget);

      // Switch to مجله‌ی اسب tab
      await tester.tap(find.text('مجله‌ی اسب'));
      await tester.pumpAndSettle();
      expect(
        find.text('مجله‌ی اسب: تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('mobile dark mode renders without overflow and uses cream horse color',
        (tester) async {
      await pumpModal(
        tester,
        size: const Size(360, 800),
        brightness: Brightness.dark,
        displayName: '',
        currentLocation: '/novel/mohsin-hamid/exit-west',
      );

      expect(find.text('به نشر اسب خوش آمدید'), findsOneWidget);
      expect(find.text('ادامه در همین صفحه'), findsOneWidget);

      final horse = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).firstWhere(
        (w) => (w.bytesLoader is SvgAssetLoader) &&
            (w.bytesLoader as SvgAssetLoader).assetName == 'assets/images/favicon.svg',
      );
      expect(horse.colorFilter, const ColorFilter.mode(Color(0xFFF3EFE3), BlendMode.srcIn));
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeCatalogNotifier extends CatalogNotifier {
  _FakeCatalogNotifier(this._initialBooks);

  final List<WorkSummary> _initialBooks;

  @override
  CatalogState build() => CatalogState(books: _initialBooks);
}
