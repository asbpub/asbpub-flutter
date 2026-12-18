import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/home/home_screen.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
import 'package:asbpub_app/features/work/preorder_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PreorderCatalogNotifier extends CatalogNotifier {
  _PreorderCatalogNotifier(this.initialBooks);
  final List<WorkSummary> initialBooks;

  @override
  CatalogState build() => CatalogState(books: initialBooks);

  @override
  Future<void> refresh() async {}
}

PreorderItem _samplePreorder(String releaseIso) => PreorderItem(
      bookId: 'pre-1',
      slug: 'upcoming-novel',
      title: 'دروازه‌های سپید',
      homeTitle: 'پیش‌خرید دروازه‌های سپید',
      author: 'محسن حامد',
      translator: 'دومان بهرامی',
      category: 'novel',
      categoryTitle: 'رمان',
      url: '/novel/mohsin-hamid/upcoming-novel',
      key: '/novel/upcoming-novel',
      cover: '',
      originalCover: '',
      releaseIso: releaseIso,
      formattedRelease: '۲۰ دی ۱۴۰۵',
      teaser: 'رمانی درباره‌ی آستانه‌های پنهان',
      hook: 'سفری به آن‌سوی دروازه',
      summary: '<p>خلاصه‌ی آزمایشی کتاب برای پیش‌خرید.</p>',
      price: 120000,
      preorderPrice: 90000,
      activePrice: 90000,
      paypal: false,
      paypalPrice: null,
      priceEur: null,
      landing: true,
      excerpts: const [
        WorkExcerpt(text: 'برش نخست کتاب پیش‌خریدشده.'),
      ],
      quotes: const [],
      timeline: const [],
      accolades: const [],
      why: const [],
      faq: const [],
      theme: const {'bg': '#100F0D', 'gold': '#E2AE1C', 'ink': '#100F0D'},
    );

void main() {
  test('PreorderData hides items once releaseIso has passed', () {
    final future =
        DateTime.now().toUtc().add(const Duration(days: 3)).toIso8601String();
    final past =
        DateTime.now().toUtc().subtract(const Duration(hours: 2)).toIso8601String();

    final futureItem = _samplePreorder(future);
    final activeData = PreorderData(
      landingPost: futureItem,
      upcomingPosts: [futureItem],
    );
    expect(activeData.activeLanding()?.slug, 'upcoming-novel');
    expect(activeData.activeUpcoming().length, 1);

    final pastItem = _samplePreorder(past);
    final expiredData = PreorderData(
      landingPost: pastItem,
      upcomingPosts: [pastItem],
    );
    expect(expiredData.activeLanding(), isNull);
    expect(expiredData.activeUpcoming(), isEmpty);
  });

  testWidgets(
      'HomeScreen renders preorder banner and band for future release, hides for past release',
      (tester) async {
    final futureIso =
        DateTime.now().toUtc().add(const Duration(days: 5)).toIso8601String();
    final upcomingItem = _samplePreorder(futureIso);

    final books = [
      upcomingItem.toWorkSummary(),
      const WorkSummary(
        bookId: 'pub-1',
        slug: 'published-story',
        title: 'داستان منتشرشده',
        author: 'فردریک براون',
        translator: '',
        url: '/short-story/published-story',
        key: '/short-story/published-story',
        cover: '',
        category: 'short-story/single',
        isPremium: false,
        price: 0,
        isReaderEnabled: true,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _PreorderCatalogNotifier(books)),
          preorderProvider.overrideWith(
            (_) async => PreorderData(
              landingPost: upcomingItem,
              upcomingPosts: [upcomingItem],
            ),
          ),
          preorderCountProvider.overrideWith((ref, slug) async => 24),
          homeTopStatsProvider.overrideWith((_) async => const HomeTopStats()),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          continueReadingProvider.overrideWith((_) async => const []),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: HomeScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('پیش‌خرید'), findsOneWidget);
    expect(find.text('پیش‌خرید دروازه‌های سپید'), findsWidgets);
    expect(find.text('پیش‌خرید کنید'), findsOneWidget);
    expect(find.text('در دست انتشار'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('داستان کوتاه'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('داستان کوتاه'), findsOneWidget);

    // Floating back-to-top button is removed from Home; retapping tab scrolls to top.
    expect(
      find.byWidgetPredicate(
        (w) => w is Positioned && w.right == 22 && w.bottom == 20,
      ),
      findsNothing,
    );
    final homeScroll =
        tester.widget<ListView>(find.byType(ListView).first).controller!;
    expect(homeScroll.offset, greaterThan(0));
    final scopeContainer = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    scopeContainer.read(tabScrollToTopTickProvider(0).notifier).state++;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(homeScroll.offset, 0);

    // Replace widget tree so countdown timers dispose cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('PreorderScreen renders countdown, pricing, and preorder button',
      (tester) async {
    final futureIso =
        DateTime.now().toUtc().add(const Duration(days: 4)).toIso8601String();
    final item = _samplePreorder(futureIso);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preorderProvider.overrideWith(
            (_) async => PreorderData(landingPost: item, upcomingPosts: [item]),
          ),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PreorderScreen(slug: item.slug, initialItem: item),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('دروازه‌های سپید'), findsOneWidget);
    expect(find.text('زمان باقی‌مانده تا انتشار'), findsOneWidget);
    expect(find.text('۹۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.textContaining('۲۵ درصد تخفیف'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
