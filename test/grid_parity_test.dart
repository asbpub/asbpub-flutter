import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/work_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmptyCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() => const CatalogState();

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

    final libraryBtn = find.byTooltip('افزودن به کتابخانه');
    expect(libraryBtn, findsOneWidget);
    final librarySvg = tester.widget<AsbSvgIcon>(
      find.descendant(of: libraryBtn, matching: find.byType(AsbSvgIcon)),
    );
    expect(librarySvg.svg, AsbIcons.libraryBooks);

    await tester.drag(find.byType(ListView), const Offset(0, -350));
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
}
