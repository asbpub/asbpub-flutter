import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:asbpub_app/features/catalog/category_archive_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WorkSummary _book({
  required String slug,
  required String title,
  required String author,
  required String category,
  String translator = '',
  bool isPremium = false,
  int price = 0,
}) =>
    WorkSummary(
      bookId: slug,
      slug: slug,
      title: title,
      author: author,
      translator: translator,
      url: '/$category/$slug',
      key: '/$category/$slug',
      cover: '',
      category: category,
      isPremium: isPremium,
      price: price,
      isReaderEnabled: true,
    );

class _StaticCatalogNotifier extends CatalogNotifier {
  _StaticCatalogNotifier(this.initialBooks);
  final List<WorkSummary> initialBooks;

  @override
  CatalogState build() => CatalogState(books: initialBooks);

  @override
  Future<void> refresh() async {}
}

Widget _wrapArchive(String slug, List<WorkSummary> books, [HomeTopStats? stats]) {
  return ProviderScope(
    overrides: [
      catalogProvider.overrideWith(() => _StaticCatalogNotifier(books)),
      ownedSlugsProvider.overrideWith((_) async => const <String>{}),
      homeTopStatsProvider.overrideWith(
        (_) async => stats ?? const HomeTopStats(),
      ),
    ],
    child: MaterialApp(
      theme: AsbTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: CategoryArchiveScreen(categorySlug: slug),
      ),
    ),
  );
}

void main() {
  test('PersianUtils.comparePersian orders Persian alphabet properly', () {
    final words = ['گوزن', 'پروانه', 'باز', 'ژاله', 'چتر'];
    words.sort(PersianUtils.comparePersian);
    expect(words, ['باز', 'پروانه', 'چتر', 'ژاله', 'گوزن']);
  });

  testWidgets('hides sort and access controls when category has <= 2 works',
      (tester) async {
    await tester.pumpWidget(_wrapArchive('novel', [
      _book(slug: 'exit-west', title: 'خروجی غربی', author: 'محسن حامد', category: 'novel'),
      _book(slug: 'second-novel', title: 'دوم', author: 'نویسنده', category: 'novel', isPremium: true, price: 80000),
    ]));
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('archive_sort_picker_btn')), findsNothing);
    expect(find.text('همه'), findsNothing);
  });

  testWidgets('shows sort picker sheet with 5 options including قدیمی‌ترین and omits access switch when uniform',
      (tester) async {
    final books = [
      _book(slug: 'w1', title: 'گورکن', author: 'یاسمن', category: 'short-story/single'),
      _book(slug: 'w2', title: 'آفتاب', author: 'بهرام', category: 'short-story/single'),
      _book(slug: 'w3', title: 'پرواز', author: 'پویا', category: 'short-story/single'),
    ];
    await tester.pumpWidget(_wrapArchive('short-story', books));
    await tester.pump();

    expect(find.byKey(const ValueKey<String>('archive_sort_picker_btn')), findsOneWidget);
    expect(find.text('همه'), findsNothing);
    expect(find.text('۳ اثر'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('archive_sort_picker_btn')));
    await tester.pumpAndSettle();

    expect(find.text('مرتب‌سازی بر اساس'), findsOneWidget);
    expect(find.text('تازه‌ترین'), findsNWidgets(2)); // trigger + option
    expect(find.text('قدیمی‌ترین'), findsOneWidget);
    expect(find.text('پُرخواننده‌ترین'), findsOneWidget);
    expect(find.text('الفبایی (عنوان)'), findsOneWidget);
    expect(find.text('نویسنده'), findsOneWidget);

    // Pick قدیمی‌ترین -> reverses catalog newest-first order: پرواز (w3) -> آفتاب (w2) -> گورکن (w1).
    await tester.tap(find.text('قدیمی‌ترین'));
    await tester.pumpAndSettle();

    final dyParvazOld = tester.getTopLeft(find.text('پرواز')).dy;
    final dyAftabOld = tester.getTopLeft(find.text('آفتاب')).dy;
    final dyGurOld = tester.getTopLeft(find.text('گورکن')).dy;
    expect(dyParvazOld <= dyAftabOld, isTrue);
    expect(dyAftabOld <= dyGurOld, isTrue);

    // Switch to الفبایی (عنوان): آفتاب -> پرواز -> گورکن.
    await tester.tap(find.byKey(const ValueKey<String>('archive_sort_picker_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الفبایی (عنوان)'));
    await tester.pumpAndSettle();

    final dyAftab = tester.getTopLeft(find.text('آفتاب')).dy;
    final dyParvaz = tester.getTopLeft(find.text('پرواز')).dy;
    final dyGur = tester.getTopLeft(find.text('گورکن')).dy;
    expect(dyAftab <= dyParvaz, isTrue);
    expect(dyParvaz <= dyGur, isTrue);
  });

  testWidgets('/latest supports category picker + access filter switch together',
      (tester) async {
    final books = [
      _book(slug: 'n1', title: 'خروجی غربی', author: 'محسن حامد', category: 'novel', isPremium: true, price: 150000),
      _book(slug: 's1', title: 'نامه به ققنوس', author: 'فردریک براون', category: 'short-story/single', isPremium: false),
      _book(slug: 'f1', title: 'کابوس خاکستری', author: 'فردریک براون', category: 'flash-fiction/single', isPremium: false),
    ];
    await tester.pumpWidget(_wrapArchive('latest', books));
    await tester.pump();

    expect(find.text('تازه‌های نشر'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('archive_cat_picker_btn')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('archive_sort_picker_btn')), findsOneWidget);
    expect(find.text('دسته‌بندی'), findsOneWidget);

    // Single-row layout: category and sort pills share 36dp height and identical top dy.
    final catRect = tester.getRect(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    final sortRect = tester.getRect(find.byKey(const ValueKey<String>('archive_sort_picker_btn')));
    expect(catRect.height, 36.0);
    expect(sortRect.height, 36.0);
    expect(catRect.top, sortRect.top);

    // Open category & access popover directly below trigger pill.
    await tester.tap(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    await tester.pumpAndSettle();
    expect(find.text('دسته‌بندی و دسترسی'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('archive_access_filter')), findsOneWidget);
    final popoverTop = tester.getTopLeft(
      find.byKey(const ValueKey<String>('archive_picker_popover')),
    ).dy;
    expect(popoverTop, greaterThanOrEqualTo(catRect.bottom));

    // Filter to رایگان inside popover, then pick رمان -> smart auto-reset to همه so خروجی غربی shows.
    await tester.tap(find.text('رایگان'));
    await tester.pumpAndSettle();
    expect(find.text('خروجی غربی'), findsNothing);

    await tester.tap(find.text('رمان'));
    await tester.pumpAndSettle();

    expect(find.text('خروجی غربی'), findsOneWidget);
    expect(find.text('نامه به ققنوس'), findsNothing);
    expect(find.text('کابوس خاکستری'), findsNothing);
    expect(find.text('رمان'), findsOneWidget);

    // Re-open popover, tap رایگان explicitly -> shows friendly empty state + reset CTA.
    await tester.tap(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رایگان'));
    await tester.pumpAndSettle();
    // Dismiss popover to interact with empty-state reset button.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('اثر رایگانی در این بخش وجود ندارد.'), findsOneWidget);
    await tester.tap(find.text('نمایش همه‌ی آثار'));
    await tester.pumpAndSettle();
    expect(find.text('خروجی غربی'), findsOneWidget);
  });

  testWidgets('category archive uses unified single-row دسته‌بندی and تازه‌ترین bar when mixed access',
      (tester) async {
    final books = [
      _book(slug: 's1', title: 'تالار آینه', author: 'فردریک براون', category: 'short-story/single', isPremium: true, price: 100000),
      _book(slug: 's2', title: 'نامه‌ی رایگان', author: 'فردریک براون', category: 'short-story/single', isPremium: false),
      _book(slug: 's3', title: 'پشت‌سرت', author: 'فردریک براون', category: 'short-story/single', isPremium: true, price: 60000),
    ];
    await tester.pumpWidget(_wrapArchive('short-story', books));
    await tester.pump();

    final catRect = tester.getRect(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    final sortRect = tester.getRect(find.byKey(const ValueKey<String>('archive_sort_picker_btn')));
    expect(catRect.height, 36.0);
    expect(sortRect.height, 36.0);
    expect(catRect.top, sortRect.top);
    expect(find.text('دسته‌بندی'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    await tester.pumpAndSettle();
    expect(find.text('دسته‌بندی و دسترسی'), findsOneWidget);

    await tester.tap(find.text('رایگان'));
    await tester.pumpAndSettle();

    expect(find.text('نامه‌ی رایگان'), findsOneWidget);
    expect(find.text('تالار آینه'), findsNothing);
    expect(find.text('رایگان'), findsOneWidget);
  });

  testWidgets('supports combined تألیفی/ترجمه and رایگان/فروشی filters in category archive',
      (tester) async {
    final books = [
      _book(slug: 'a1', title: 'داستان تألیفی رایگان', author: 'سارا', category: 'short-story/single', translator: '', isPremium: false),
      _book(slug: 'a2', title: 'داستان ترجمه‌ی رایگان', author: 'ادگار', category: 'short-story/single', translator: 'مهدی', isPremium: false),
      _book(slug: 'a3', title: 'داستان تألیفی فروشی', author: 'آرش', category: 'short-story/single', translator: '', isPremium: true, price: 70000),
      _book(slug: 'a4', title: 'داستان ترجمه‌ی فروشی', author: 'فردریک', category: 'short-story/single', translator: 'امیرمحمد', isPremium: true, price: 90000),
    ];
    await tester.pumpWidget(_wrapArchive('short-story', books));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('archive_cat_picker_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('archive_access_filter')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('archive_origin_filter')), findsOneWidget);
    expect(find.text('دسترسی'), findsOneWidget);
    expect(find.text('نوع اثر'), findsOneWidget);

    await tester.tap(find.text('رایگان'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تألیفی'));
    await tester.pumpAndSettle();

    expect(find.text('داستان تألیفی رایگان'), findsOneWidget);
    expect(find.text('داستان ترجمه‌ی رایگان'), findsNothing);
    expect(find.text('داستان تألیفی فروشی'), findsNothing);
    expect(find.text('داستان ترجمه‌ی فروشی'), findsNothing);

    await tester.tap(find.text('فروشی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ترجمه'));
    await tester.pumpAndSettle();

    expect(find.text('داستان ترجمه‌ی فروشی'), findsOneWidget);
    expect(find.text('داستان تألیفی رایگان'), findsNothing);

    await tester.tap(find.text('پاک کردن'));
    await tester.pumpAndSettle();

    expect(find.text('داستان تألیفی رایگان'), findsOneWidget);
    expect(find.text('داستان ترجمه‌ی فروشی'), findsOneWidget);
  });

  testWidgets('empty category displays exact website wording', (tester) async {
    await tester.pumpWidget(_wrapArchive('novel', const []));
    await tester.pump();

    expect(find.text('هنوز اثری در این بخش منتشر نشده‌است.'), findsOneWidget);
  });
}
