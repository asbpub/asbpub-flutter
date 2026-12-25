import 'dart:io';

import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/utils/topic_taxonomy.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/catalog/magazine_archive_screen.dart';
import 'package:asbpub_app/features/catalog/tag_archive_screen.dart';
import 'package:asbpub_app/features/catalog/tags_directory_screen.dart';
import 'package:asbpub_app/features/shell/main_shell.dart';
import 'package:asbpub_app/shared/widgets/asb_feedback_sheet.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

WorkSummary _makeWork({
  required String slug,
  String title = 'اثر آزمایشی',
  String author = 'نویسنده‌ی آزمایشی',
  String authorsPlain = '',
  String translator = '',
  String category = 'short-story/single',
  bool isPremium = false,
  int price = 0,
}) {
  final url = '/$category/$slug';
  return WorkSummary(
    bookId: slug,
    slug: slug,
    title: title,
    author: author,
    authorsPlain: authorsPlain.isEmpty ? author : authorsPlain,
    translator: translator,
    category: category,
    url: url,
    key: url,
    cover: '/images/covers/$slug.webp',
    isPremium: isPremium,
    price: price,
    isReaderEnabled: true,
  );
}

void main() {
  group('topic_taxonomy', () {
    test('separates literary geography from thematic topics and excludes creators', () {
      final books = [
        _makeWork(slug: 'w1', author: 'فیلیپ کی. دیک', category: 'short-story/single'),
        _makeWork(slug: 'w2', author: 'محسن حامد', category: 'novel'),
        _makeWork(slug: 'm1', author: 'گرگ ریکمن', category: 'magazine'),
        _makeWork(slug: 'm2', author: 'کن گلدر', category: 'magazine'),
      ];
      final tagsBySlug = {
        'w1': ['علمی‌تخیلی', 'ادبیات آمریکا', 'فیلیپ کی. دیک', 'ادبیات داستانی', 'تک‌برچسب'],
        'w2': ['علمی‌تخیلی', 'ادبیات پاکستان', 'ادبیات اقلیمی', 'ادبیات عامه‌پسند'],
        'm1': ['نویسندگی', 'ادبیات آمریکا', 'فیلیپ کی. دیک', 'ارنست همینگوی'],
        'm2': ['علمی‌تخیلی', 'نویسندگی', 'کتاب‌خوانی'],
      };

      expect(isLiteraryGeographyTag('ادبیات آمریکا'), isTrue);
      expect(isLiteraryGeographyTag('ادبیات فارسی'), isTrue);
      expect(isLiteraryGeographyTag('ادبیات داستانی'), isFalse);
      expect(isLiteraryGeographyTag('ادبیات اقلیمی'), isFalse);
      expect(isLiteraryGeographyTag('ادبیات عامه‌پسند'), isFalse);

      final home = buildHomeTopicBuckets(books, tagsBySlug);
      expect(home.geography.map((e) => e.name), ['ادبیات آمریکا', 'ادبیات پاکستان']);
      expect(home.topics.map((e) => e.name), isNot(contains('فیلیپ کی. دیک')));
      expect(home.topics.map((e) => e.name), isNot(contains('ارنست همینگوی')));
      expect(home.topics.first.name, 'علمی‌تخیلی');
      expect(home.topics.first.count, 3);

      final creators = collectCreatorTagNames(books);
      final magTopics = buildMagazineTopics(
        books.where((b) => b.category == 'magazine').toList(),
        tagsBySlug,
        creators,
      );
      expect(magTopics.map((e) => e.name), ['نویسندگی', 'علمی‌تخیلی', 'کتاب‌خوانی']);

      final magSections = buildMagazineSections(
        books.where((b) => b.category == 'magazine').toList(),
        {'m1': 'گفت‌وگو', 'm2': 'مقاله'},
      );
      expect(magSections.length, 2);
      expect(magSections.map((e) => e.name).toSet(), {'گفت‌وگو', 'مقاله'});

      final dir = buildAllTagDirectory(books, tagsBySlug);
      expect(dir.topics.map((e) => e.name), ['علمی‌تخیلی', 'نویسندگی']);
      expect(dir.geography.map((e) => e.name), ['ادبیات آمریکا', 'ادبیات پاکستان']);
      expect(dir.other.map((e) => e.name), isNot(contains('فیلیپ کی. دیک')));
      expect(dir.other.map((e) => e.name), isNot(contains('ارنست همینگوی')));
      expect(dir.other.map((e) => e.name), contains('تک‌برچسب'));
    });
  });

  group('checkout & scrollbar contracts', () {
    test('CheckoutSheet removes درگاه بانکی شتاب and باز کردن دوباره درگاه', () {
      final src = File('lib/features/commerce/checkout_sheet.dart').readAsStringSync();
      expect(src.contains('درگاه بانکی شتاب'), isFalse);
      expect(src.contains('باز کردن دوباره درگاه'), isFalse);
      expect(src.contains('پرداخت آنلاین'), isTrue);
      expect(src.contains('پرداخت تازه'), isTrue);
      expect(src.contains('asbUnlockedOrderSlugNotifier'), isTrue);
      expect(src.contains('checkOwnership'), isTrue);
    });

    test('AsbScrollBehavior keeps desktop scrollbars right-anchored and hides mobile scrollbars', () {
      final src = File('lib/core/theme/asb_scroll_behavior.dart').readAsStringSync();
      expect(src.contains('ScrollbarOrientation.right'), isTrue);
      expect(src.contains('if (!_isDesktopPlatform(context)) {\n      return child;'), isTrue);
    });
  });

  group('AsbFeedbackSheet', () {
    testWidgets('renders approved title, subtitle, chip order, and guest contact field', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(_FakeLoggedOutAuthNotifier.new),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AsbFeedbackSheet(currentRoute: '/profile')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('پیشنهاد شما و گزارش مشکل'), findsOneWidget);
      expect(
        find.text(
          'اگر در برنامه یا وبگاه خطایی دیده‌اید یا پیشنهادی برای بهتر شدن آن دارید، با ما در میان بگذارید.',
        ),
        findsOneWidget,
      );
      expect(find.text('پیشنهاد و بهبود'), findsOneWidget);
      expect(find.text('گزارش مشکل'), findsOneWidget);
      expect(find.text('غلط املایی یا تایپی'), findsOneWidget);
      expect(find.text('ایمیل یا شناسه‌ی تلگرام (اختیاری، برای پاسخ)'), findsOneWidget);
      expect(find.textContaining('ارسال خودکار مشخصات فنی'), findsNothing);
    });
  });

  group('TagArchiveScreen & TagsDirectoryScreen', () {
    for (final viewport in const [Size(390, 844), Size(1440, 900)]) {
      final label = '${viewport.width.toInt()}x${viewport.height.toInt()}';

      testWidgets('TagArchiveScreen renders controls, filters, and sorts without crash on $label', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final books = List.generate(
          5,
          (i) => _makeWork(
            slug: 'sf-$i',
            title: 'داستان علمی‌تخیلی $i',
            author: 'فیلیپ کی. دیک',
            category: i.isEven ? 'short-story/single' : 'novel',
            isPremium: i.isOdd,
            price: i.isOdd ? 50000 : 0,
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              catalogProvider.overrideWith(() => _TestTagCatalogNotifier(books)),
              searchIndexBySlugTagsProvider.overrideWith(
                (_) async => {for (final b in books) b.slug: ['علمی‌تخیلی']},
              ),
              ownedSlugsProvider.overrideWith((_) async => const <String>{}),
              ownedAccessTypesProvider.overrideWith((_) async => const <String, String>{}),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: MediaQuery(
                  data: MediaQueryData(size: viewport),
                  child: const TagArchiveScreen(tag: 'علمی‌تخیلی'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('علمی‌تخیلی'), findsOneWidget);
        expect(find.text('دسته‌بندی'), findsOneWidget);
        await tester.tap(find.text('دسته‌بندی'));
        await tester.pumpAndSettle();
        expect(find.text('دسته‌بندی و دسترسی'), findsOneWidget);
        expect(find.text('رایگان'), findsOneWidget);
        expect(find.text('فروشی'), findsOneWidget);
        await tester.tap(find.text('رایگان'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تازه‌ترین'));
        await tester.pumpAndSettle();
        expect(find.text('مرتب‌سازی بر اساس'), findsOneWidget);
        expect(find.text('پُرخواننده‌ترین'), findsOneWidget);
        expect(find.text('الفبایی (عنوان)'), findsOneWidget);
        await tester.tap(find.text('الفبایی (عنوان)'));
        await tester.pumpAndSettle();
        expect(find.text('الفبایی (عنوان)'), findsOneWidget);
      });

      testWidgets('TagsDirectoryScreen renders compass masthead and centered live search on $label', (tester) async {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final books = [
          _makeWork(slug: 'w1', author: 'فیلیپ کی. دیک', category: 'short-story/single'),
          _makeWork(slug: 'w2', author: 'محسن حامد', category: 'novel'),
        ];
        final tags = {
          'w1': ['علمی‌تخیلی', 'ادبیات آمریکا'],
          'w2': ['علمی‌تخیلی', 'درام'],
        };
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              catalogProvider.overrideWith(() => _TestTagCatalogNotifier(books)),
              searchIndexBySlugTagsProvider.overrideWith((_) async => tags),
            ],
            child: MaterialApp(
              theme: AsbTheme.dark(),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: MediaQuery(
                  data: MediaQueryData(size: viewport),
                  child: const TagsDirectoryScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('موضوع‌ها و جغرافیای ادبی'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is AsbSvgIcon && w.svg == AsbIcons.topicsCompass,
          ),
          findsOneWidget,
        );
        expect(find.text('جغرافیای ادبی'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'آمریکا');
        await tester.pumpAndSettle();
        expect(find.text('ادبیات آمریکا: ۱ اثر'), findsOneWidget);
        expect(find.textContaining('علمی‌تخیلی:'), findsNothing);

        await tester.tap(find.byTooltip('پاک کردن'));
        await tester.pumpAndSettle();
        expect(find.text('علمی‌تخیلی: ۲ اثر'), findsOneWidget);
      });
    }
  });

  group('AsbRaisedHorseCircle & AsbSiteFooter & MagazineArchiveScreen', () {
    testWidgets('AsbRaisedHorseCircle animates cleanly from inactive to active full ring', (tester) async {
      final active = ValueNotifier<bool>(false);
      addTearDown(active.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.dark(),
          home: Scaffold(
            body: Center(
              child: ValueListenableBuilder<bool>(
                valueListenable: active,
                builder: (_, isActive, _) => AsbRaisedHorseCircle(
                  active: isActive,
                  surfaceColor: const Color(0xFF1F1F1F),
                  arcColor: const Color(0xFFEBAC23),
                  horseColor: isActive ? const Color(0xFFEBAC23) : Colors.grey,
                  horseKey: const Key('horse-probe'),
                  hideHorse: false,
                  onTap: () => active.value = !active.value,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(AsbRaisedHorseCircle));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('AsbSiteFooter omits پیشنهاد شما و گزارش مشکل', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AsbTheme.dark(),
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

      expect(find.text('پیشنهاد شما و گزارش مشکل'), findsNothing);
    });

    testWidgets('MagazineArchiveScreen caps topics at 8 and expands via همه toggle', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final magPosts = List.generate(
        10,
        (i) => _makeWork(
          slug: 'mag-$i',
          title: 'یادداشت شماره‌ی $i',
          category: 'magazine',
        ),
      );
      final snippets = {
        for (var i = 0; i < 10; i++)
          'mag-$i': WorkSnippet(
            summary: 'چکیده‌ی یادداشت $i',
            section: i.isEven ? 'گفت‌وگو' : 'مقاله',
            image: '',
            tags: ['موضوع‌تست-$i'],
          ),
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogProvider.overrideWith(() => _TestTagCatalogNotifier(magPosts)),
            ownedSlugsProvider.overrideWith((_) async => const <String>{}),
            ownedAccessTypesProvider.overrideWith((_) async => const <String, String>{}),
            for (final e in snippets.entries)
              workSnippetProvider(e.key).overrideWith((_) async => e.value),
          ],
          child: MaterialApp(
            theme: AsbTheme.dark(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: MediaQuery(
                data: MediaQueryData(size: Size(1440, 900)),
                child: MagazineArchiveScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('موضوع‌تست-0: ۱ اثر'), findsOneWidget);
      expect(find.text('موضوع‌تست-7: ۱ اثر'), findsOneWidget);
      expect(find.text('موضوع‌تست-8: ۱ اثر'), findsNothing);
      expect(find.text('موضوع‌تست-9: ۱ اثر'), findsNothing);
      expect(find.text('همه'), findsOneWidget);

      await tester.tap(find.text('همه'));
      await tester.pumpAndSettle();
      expect(find.text('موضوع‌تست-8: ۱ اثر'), findsOneWidget);
      expect(find.text('موضوع‌تست-9: ۱ اثر'), findsOneWidget);
      expect(find.text('نمایش کم‌تر'), findsOneWidget);

      await tester.tap(find.text('نمایش کم‌تر'));
      await tester.pumpAndSettle();
      expect(find.text('موضوع‌تست-9: ۱ اثر'), findsNothing);
    });
  });
}

class _TestTagCatalogNotifier extends CatalogNotifier {
  _TestTagCatalogNotifier(this._books);
  final List<WorkSummary> _books;

  @override
  CatalogState build() => CatalogState(books: _books);
}

class _FakeLoggedOutAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}
