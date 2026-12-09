import 'package:asbpub_app/core/models/creator_model.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/catalog/creators_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestCreatorsCatalogNotifier extends CatalogNotifier {
  @override
  CatalogState build() {
    final manyTranslated = <CreatorWorkRef>[
      for (var i = 1; i <= 9; i++)
        CreatorWorkRef(
          slug: 'work-$i',
          title: 'اثر شماره‌ی $i',
          url: '/short-story/fredric-brown/work-$i',
          cover: '',
          category: 'short-story',
          isPremium: i.isOdd,
          price: i.isOdd ? 60000 : 0,
        ),
    ];

    final teamCreator = CreatorModel(
      name: 'امیرمحمد شیرازیان',
      slug: 'amirmohammad-shiraziyan',
      image: '',
      roles: const ['نویسنده', 'مترجم', 'ویراستار'],
      socials: const {
        'website': 'https://www.asbpub.ir',
        'x': 'https://x.com/asbpub',
        'telegram': 'https://t.me/asbpub',
      },
      bioHtml: '<p>${List.filled(12, 'جمله‌ی طولانی برای آزمایش تاخوردن متن.').join(' ')}</p>',
      authoredWorks: const [
        CreatorWorkRef(
          slug: 'antilibrary',
          title: 'پادکتابخانه',
          url: '/magazine/amirmohammad-shiraziyan/antilibrary',
          cover: '',
          category: 'magazine',
          isPremium: false,
          price: 0,
        ),
      ],
      translatedWorks: manyTranslated,
      editedWorks: [
        manyTranslated.first, // Same slug as translated -> merges roles!
      ],
      designedWorks: const [],
    );

    const pureWriter = CreatorModel(
      name: 'فردریک براون',
      slug: 'fredric-brown',
      image: '',
      roles: ['نویسنده'],
      socials: {},
      bioHtml: '<p>نویسنده‌ی آمریکایی داستان‌های کوتاه علمی‌تخیلی.</p>',
      authoredWorks: [
        CreatorWorkRef(
          slug: 'work-1',
          title: 'اثر شماره‌ی ۱',
          url: '/short-story/fredric-brown/work-1',
          cover: '',
          category: 'short-story',
          isPremium: true,
          price: 60000,
        ),
      ],
      translatedWorks: [],
      editedWorks: [],
      designedWorks: [],
    );

    return CatalogState(
      creators: [teamCreator, pureWriter],
      books: [
        const WorkSummary(
          bookId: '1',
          slug: 'work-1',
          title: 'اثر شماره‌ی ۱',
          author: 'فردریک براون',
          translator: 'امیرمحمد شیرازیان',
          url: '/short-story/fredric-brown/work-1',
          key: '/short-story/fredric-brown/work-1',
          cover: '',
          category: 'short-story',
          isPremium: true,
          price: 60000,
          isReaderEnabled: true,
        ),
        const WorkSummary(
          bookId: '99',
          slug: 'antilibrary',
          title: 'پادکتابخانه',
          author: 'امیرمحمد شیرازیان',
          translator: '',
          url: '/magazine/amirmohammad-shiraziyan/antilibrary',
          key: '/magazine/amirmohammad-shiraziyan/antilibrary',
          cover: '',
          category: 'magazine',
          isPremium: false,
          price: 0,
          isReaderEnabled: false,
        ),
      ],
    );
  }

  @override
  Future<void> refresh() async {}
}

void main() {
  test('buildCreatorPortfolio merges roles cleanly, drops self-byline, and ranks busiest craft first', () {
    final state = _TestCreatorsCatalogNotifier().build();
    final creator = state.creators.first;
    final data = buildCreatorPortfolio(creator, state.books);

    // 9 translated + 1 authored (work-1 also edited -> merged) = 10 unique works
    expect(data.entries.length, 10);

    final work1 = data.entries.firstWhere((e) => e.ref.slug == 'work-1');
    expect(work1.roles, ['مترجم', 'ویراستار']);
    expect(work1.roleLabel, 'مترجم · ویراستار');
    expect(work1.byline, 'فردریک براون');

    // Solo authored work drops own name from byline
    final antilibrary =
        data.entries.firstWhere((e) => e.ref.slug == 'antilibrary');
    expect(antilibrary.byline, isEmpty);

    // Role counts sorted busiest first: مترجم (9), نویسنده (1), ویراستار (1)
    expect(data.roleCounts.map((c) => '${c.role}:${c.count}').toList(), [
      'مترجم:9',
      'نویسنده:1',
      'ویراستار:1',
    ]);
  });

  testWidgets('CreatorsDirectoryScreen splits team vs writers and filters by craft chips', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_TestCreatorsCatalogNotifier.new),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CreatorsDirectoryScreen(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('پدیدآورندگان نشر اسب'), findsOneWidget);
    expect(find.text('همکاران نشر'), findsOneWidget);
    expect(find.text('نویسندگان'), findsOneWidget);
    expect(find.text('امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('فردریک براون'), findsOneWidget);
    // Fallback initials rendered when no portrait image exists
    expect(find.text('ا'), findsOneWidget);
    expect(find.text('ف'), findsOneWidget);

    // Tap filter chip «مترجم» (disambiguated as top filter chip)
    await tester.tap(find.text('مترجم').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('همکاران نشر'), findsNothing);
    expect(find.text('نویسندگان'), findsNothing);
    expect(find.text('امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('فردریک براون'), findsNothing);
  });

  testWidgets('CreatorProfileScreen folds long bio, switches role tabs, and caps portfolio at 8 works', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(_TestCreatorsCatalogNotifier.new),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CreatorProfileScreen(creatorSlug: 'amirmohammad-shiraziyan'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('همه‌ی آثار'), findsOneWidget);
    expect(find.text('ادامه'), findsOneWidget);

    await tester.tap(find.text('ادامه'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('بستن'), findsOneWidget);

    await Scrollable.ensureVisible(
      tester.element(find.text('بستن')),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(find.text('بستن'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(
      find.text('ادامه'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('ادامه'), findsOneWidget);

    // Merged dual-role chip visible under «همه‌ی آثار»
    await tester.scrollUntilVisible(
      find.text('مترجم · ویراستار'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('مترجم · ویراستار'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('نمایش همه‌ی آثار (۲ اثر دیگر)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('نمایش همه‌ی آثار (۲ اثر دیگر)'), findsOneWidget);

    await tester.tap(find.text('نمایش همه‌ی آثار (۲ اثر دیگر)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.scrollUntilVisible(
      find.text('نمایش کم‌تر'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('نمایش کم‌تر'), findsOneWidget);

    // Switch to a specific role tab («نویسنده») -> single-role view hides `.cp-role` badge
    final writerTab = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.text('نویسنده'),
    );
    await tester.scrollUntilVisible(
      writerTab,
      -250,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(writerTab),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(writerTab);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.scrollUntilVisible(
      find.text('پادکتابخانه'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('پادکتابخانه'), findsOneWidget);
    expect(find.text('مترجم · ویراستار'), findsNothing);
  });
}
