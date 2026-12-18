import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/router/app_router.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/catalog/category_archive_screen.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:asbpub_app/main.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:asbpub_app/shared/widgets/asb_support_animations.dart';
import 'package:asbpub_app/shared/widgets/work_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() => const CatalogState(
        books: [
          WorkSummary(
            bookId: '1',
            slug: 'dont-look-behind-you',
            title: 'پشت‌سرت را نگاه نکن',
            author: 'فردریک براون',
            translator: 'امیرمحمد شیرازیان',
            url: '/short-story/fredric-brown/dont-look-behind-you',
            key: '/short-story/fredric-brown/dont-look-behind-you',
            cover: '',
            category: 'short-story/single',
            isPremium: false,
            price: 0,
            isReaderEnabled: true,
          ),
        ],
      );

  @override
  Future<void> refresh() async {}
}

void main() {
  test('computeAsbBookGridMetrics matches phone and tablet breakpoints without dead vertical space', () {
    final phone407 = computeAsbBookGridMetrics(maxWidth: 407);
    expect(phone407.crossAxisCount, 3);
    expect(phone407.crossAxisSpacing, 12.0);
    expect(phone407.mainAxisSpacing, 20.0);
    expect(phone407.compact, isTrue);

    final narrow320 = computeAsbBookGridMetrics(maxWidth: 320);
    expect(narrow320.crossAxisCount, 2);

    final widePhone490 = computeAsbBookGridMetrics(maxWidth: 490);
    expect(widePhone490.crossAxisCount, 4);

    final tablet700 = computeAsbBookGridMetrics(maxWidth: 700);
    expect(tablet700.crossAxisCount, 5);
    expect(tablet700.compact, isFalse);

    final magPhone = computeAsbBookGridMetrics(maxWidth: 407, isMagazine: true);
    expect(magPhone.crossAxisCount, 2);
  });

  testWidgets('AsbAccessPill fits «دسترسی فعال» and «رایگان بخوانید» cleanly in 98dp column', (tester) async {
    const ownedWork = WorkSummary(
      bookId: '1',
      slug: 'phoenix',
      title: 'نامه به ققنوس',
      author: 'فردریک براون',
      translator: '',
      url: '/short-story/phoenix',
      key: '/short-story/phoenix',
      cover: '',
      category: 'short-story',
      isPremium: true,
      price: 60000,
      isReaderEnabled: true,
    );
    const freeWork = WorkSummary(
      bookId: '2',
      slug: 'little-town',
      title: 'شهر کوچک',
      author: 'فیلیپ کی. دیک',
      translator: '',
      url: '/short-story/little-town',
      key: '/short-story/little-town',
      cover: '',
      category: 'short-story',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 98,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    AsbAccessPill(work: ownedWork, isUnlocked: true, compact: true),
                    SizedBox(height: 8),
                    AsbAccessPill(work: freeWork, compact: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('دسترسی فعال'), findsOneWidget);
    expect(find.text('رایگان بخوانید'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WorkDetailScreen uses libraryBooks for top action and shelfBooks for Add to Shelf', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final detail = WorkDetail.fromJson({
      'slug': 'letter-to-a-phoenix',
      'title': 'نامه به ققنوس',
      'author': 'فردریک براون',
      'translator': 'حسین شهرابی',
      'editor': 'امیرمحمد شیرازیان',
      'designer': 'امین آزادروش',
      'category': 'short-story/single',
      'formatted_date': '۱۳ آذر ۱۴۰۵',
      'reading_time': 17,
      'is_premium': true,
      'price': 120000,
      'is_reader_enabled': true,
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_EmptyCatalogNotifier.new),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'letter-to-a-phoenix',
              initialDetailOverride: detail,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    final libraryBtn = find.byTooltip('افزودن به کتاب‌خانه');
    expect(libraryBtn, findsOneWidget);
    final librarySvg = tester.widget<AsbSvgIcon>(
      find.descendant(of: libraryBtn, matching: find.byType(AsbSvgIcon)),
    );
    expect(librarySvg.svg, AsbIcons.libraryBooks);

    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -350));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final shelfCell = find.ancestor(
      of: find.text('افزودن به قفسه'),
      matching: find.byType(InkWell),
    );
    expect(shelfCell, findsOneWidget);
    final shelfSvg = tester.widget<AsbSvgIcon>(
      find.descendant(of: shelfCell, matching: find.byType(AsbSvgIcon)),
    );
    expect(shelfSvg.svg, AsbIcons.shelfBooks);
    expect(find.byType(SvgPicture), findsWidgets);
  });

  test('resolveAsbBottomNavTabIndex highlights tabs on shell/archive and clears on work pages', () {
    expect(resolveAsbBottomNavTabIndex('/'), 0);
    expect(resolveAsbBottomNavTabIndex('/short-story'), 1);
    expect(resolveAsbBottomNavTabIndex('/magazine'), 1);
    expect(resolveAsbBottomNavTabIndex('/creators'), 1);
    expect(resolveAsbBottomNavTabIndex('/library'), 3);
    expect(resolveAsbBottomNavTabIndex('/profile'), 4);
    expect(resolveAsbBottomNavTabIndex('/work/exit-west'), -1);
    expect(resolveAsbBottomNavTabIndex('/support'), -1);
  });

  testWidgets('AsbAccessPill includes AsbPillSheenOverlay and AsbSupportHeartIcon uses AsbIcons.heartFilled', (tester) async {
    const work = WorkSummary(
      bookId: '1',
      slug: 'solipsist',
      title: 'خودتنهاپندار',
      author: 'فردریک براون',
      translator: '',
      url: '/flash-fiction/solipsist',
      key: '/flash-fiction/solipsist',
      cover: '',
      category: 'flash-fiction',
      isPremium: false,
      price: 0,
      isReaderEnabled: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Column(
              children: [
                AsbAccessPill(work: work),
                AsbSupportHeartIcon(size: 17, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.byType(AsbPillSheenOverlay), findsOneWidget);
    final heartSvgs = tester
        .widgetList<AsbSvgIcon>(
          find.descendant(
            of: find.byType(AsbSupportHeartIcon),
            matching: find.byType(AsbSvgIcon),
          ),
        )
        .map((w) => w.svg)
        .toList();
    expect(heartSvgs, contains(AsbIcons.heart));
    expect(heartSvgs, contains(AsbIcons.heartFilled));
  });

  testWidgets('Persistent bottom nav bar stays visible on Story/Archive (without footer) and hides inside Reader', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_EmptyCatalogNotifier.new),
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

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AsbPersistentShell)),
    );
    final router = container.read(appRouterProvider);

    router.push('/short-story');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(CategoryArchiveScreen), findsOneWidget);
    expect(find.text('پشت‌سرت را نگاه نکن'), findsWidgets);
    expect(
      find.byKey(const ValueKey<String>('archive_sort_picker_btn')),
      findsNothing,
    );
    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('دسته‌ها'), findsOneWidget);
    expect(find.text('کتاب‌خانه'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CategoryArchiveScreen),
        matching: find.byType(AsbSiteFooter),
      ),
      findsNothing,
    );

    router.push('/work/dont-look-behind-you');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('پشت‌سرت را نگاه نکن'), findsWidgets);
    expect(find.text('خانه'), findsOneWidget);
    expect(find.text('دسته‌ها'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(WorkDetailScreen),
        matching: find.byType(AsbSiteFooter),
      ),
      findsNothing,
    );

    router.push('/reader/dont-look-behind-you');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.text('دسته‌ها').hitTestable(), findsNothing);
  });
}
