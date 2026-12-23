import 'package:asbpub_app/core/models/landing_model.dart';
import 'package:asbpub_app/core/models/preorder_model.dart';
import 'package:asbpub_app/core/models/series_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/work/custom_landing_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_landing_blocks_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AsbLandingUrlPolicy', () {
    test('accepts root-relative and trusted https asbpub hosts', () {
      final rel = AsbLandingUrlPolicy.resolveTrustedLandingUri(
        '/landing/exit-west',
        isDark: true,
      );
      expect(rel, isNotNull);
      expect(rel!.scheme, 'https');
      expect(rel.host, 'www.asbpub.org');
      expect(rel.path, '/landing/exit-west');
      expect(rel.queryParameters['embed'], 'app');
      expect(rel.queryParameters['theme'], 'dark');

      final org = AsbLandingUrlPolicy.resolveTrustedLandingUri(
        'https://www.asbpub.org/series/dune',
        isDark: false,
      );
      expect(org, isNotNull);
      expect(org!.queryParameters['embed'], 'app');
      expect(org.queryParameters['theme'], 'light');

      final ir = AsbLandingUrlPolicy.resolveTrustedLandingUri(
        'https://asbpub.ir/landing/sample',
      );
      expect(ir, isNotNull);
      expect(ir!.host, 'asbpub.ir');
      expect(ir.queryParameters['embed'], 'app');
      expect(AsbLandingUrlPolicy.isTrustedUrl('https://asbpub.org/a'), isTrue);
    });

    test('rejects insecure, protocol-relative, empty, and untrusted URLs', () {
      const invalid = <String>[
        '',
        '   ',
        'http://www.asbpub.org/landing/foo',
        '//evil.com/x',
        'https://evil.com/phish',
        'https://www.asbpub.org.evil.com/x',
        'javascript:alert(1)',
      ];
      for (final raw in invalid) {
        expect(
          AsbLandingUrlPolicy.resolveTrustedLandingUri(raw),
          isNull,
          reason: 'Expected null for $raw',
        );
        expect(AsbLandingUrlPolicy.isTrustedUrl(raw), isFalse);
      }
    });
  });

  group('AsbLandingAction', () {
    test('parses Map and JSON string payloads', () {
      final fromMap = AsbLandingAction.tryParse(<String, dynamic>{
        'action': 'PREORDER',
        'slug': 'exit-west',
        'url': '/novel/exit-west',
      });
      expect(fromMap, isNotNull);
      expect(fromMap!.action, 'preorder');
      expect(fromMap.slug, 'exit-west');
      expect(fromMap.url, '/novel/exit-west');

      final fromJson = AsbLandingAction.tryParse(
        '{"action":"read","slug":"sentry"}',
      );
      expect(fromJson, isNotNull);
      expect(fromJson!.action, 'read');
      expect(fromJson.slug, 'sentry');

      expect(AsbLandingAction.tryParse('not json'), isNull);
      expect(AsbLandingAction.tryParse(<String, dynamic>{'slug': 'x'}), isNull);
    });
  });

  group('AsbLandingBlock and model roundtrips', () {
    test('parses valid blocks, preserves unknown future types, skips invalid', () {
      final blocks = AsbLandingBlock.parseList(<dynamic>[
        <String, dynamic>{
          'type': 'HERO',
          'title': '  خروج به غرب  ',
          'action': 'BUY',
        },
        <String, dynamic>{
          'type': 'future_carousel',
          'title': 'بلوک آینده',
          'slugs': <String>['a', ' ', 'b'],
          'items': <dynamic>[
            'مورد متنی',
            <String, dynamic>{'title': 'عنوان', 'body': 'متن'},
          ],
        },
        <String, dynamic>{'title': 'بدون نوع'},
        'not a map',
      ]);

      expect(blocks, hasLength(2));
      expect(blocks[0].type, 'hero');
      expect(blocks[0].title, 'خروج به غرب');
      expect(blocks[0].action, 'buy');
      expect(blocks[1].type, 'future_carousel');
      expect(blocks[1].slugs, <String>['a', 'b']);
      expect(blocks[1].items, hasLength(2));
      expect(blocks[1].items[0]['text'], 'مورد متنی');
      expect(blocks[1].items[1]['title'], 'عنوان');
    });

    test('WorkSummary roundtrips custom landing fields', () {
      final work = WorkSummary.fromJson(<String, dynamic>{
        'book_id': 'b1',
        'slug': 'exit-west',
        'title': 'خروج به غرب',
        'author': 'محسن حامد',
        'translator': 'دومان بهرامی',
        'url': '/novel/exit-west',
        'key': '/novel/exit-west',
        'cover': '',
        'category': 'novel',
        'is_premium': true,
        'price': 90000,
        'is_reader_enabled': true,
        'custom_landing_url': '/landing/exit-west',
        'has_landing_blocks': true,
      });

      expect(work.customLandingUrl, '/landing/exit-west');
      expect(work.hasLandingBlocks, isTrue);

      final json = work.toJson();
      expect(json['custom_landing_url'], '/landing/exit-west');
      expect(json['has_landing_blocks'], isTrue);
    });

    test('WorkDetail roundtrips custom landing fields and theme_map', () {
      final detail = WorkDetail.fromJson(<String, dynamic>{
        'book_id': 'b1',
        'slug': 'exit-west',
        'title': 'خروج به غرب',
        'custom_landing_url': 'https://www.asbpub.org/landing/exit-west',
        'theme_map': <String, dynamic>{'gold': '#E2AE1C', 'ink': '#100F0D'},
        'landing_blocks': <dynamic>[
          <String, dynamic>{'type': 'quote', 'text': 'جمله‌ی نمونه'},
        ],
      });

      expect(detail.customLandingUrl, 'https://www.asbpub.org/landing/exit-west');
      expect(detail.themeMap['gold'], '#E2AE1C');
      expect(detail.landingBlocks, hasLength(1));

      final roundtrip = WorkDetail.fromJson(detail.toJson());
      expect(roundtrip.customLandingUrl, detail.customLandingUrl);
      expect(roundtrip.themeMap, detail.themeMap);
      expect(roundtrip.landingBlocks.first.text, 'جمله‌ی نمونه');
    });

    test('PreorderItem roundtrips custom landing fields', () {
      final item = PreorderItem.fromJson(<String, dynamic>{
        'book_id': 'p1',
        'slug': 'upcoming',
        'title': 'اثر تازه',
        'custom_landing_url': '/landing/upcoming',
        'landing_blocks': <dynamic>[
          <String, dynamic>{'type': 'cta', 'label': 'پیش‌خرید', 'action': 'preorder'},
        ],
      });

      expect(item.customLandingUrl, '/landing/upcoming');
      expect(item.landingBlocks.single.action, 'preorder');
      expect(item.toWorkSummary().customLandingUrl, '/landing/upcoming');
      expect(item.toWorkSummary().hasLandingBlocks, isTrue);

      final roundtrip = PreorderItem.fromJson(item.toJson());
      expect(roundtrip.customLandingUrl, '/landing/upcoming');
      expect(roundtrip.landingBlocks.single.label, 'پیش‌خرید');
    });

    test('SeriesModel roundtrips tagline, description, theme, and landing blocks', () {
      final series = SeriesModel.fromJson(<String, dynamic>{
        'slug': 'sci-fi',
        'name': 'علمی‌تخیلی',
        'tagline': 'سفر به مرزهای خیال',
        'description': 'مجموعه‌ای برگزیده از داستان‌های علمی‌تخیلی.',
        'cover': '/images/series/sci-fi.webp',
        'theme': <String, dynamic>{'gold': '#D49A00'},
        'custom_landing_url': 'https://www.asbpub.org/series/sci-fi',
        'landing_blocks': <dynamic>[
          <String, dynamic>{'type': 'accolades', 'items': <dynamic>['برگزیده‌ی مخاطبان']},
        ],
        'works': <dynamic>[],
      });

      expect(series.tagline, 'سفر به مرزهای خیال');
      expect(series.description, isNotEmpty);
      expect(series.cover, '/images/series/sci-fi.webp');
      expect(series.theme['gold'], '#D49A00');
      expect(series.customLandingUrl, 'https://www.asbpub.org/series/sci-fi');
      expect(series.landingBlocks.single.type, 'accolades');

      final roundtrip = SeriesModel.fromJson(series.toJson());
      expect(roundtrip.tagline, series.tagline);
      expect(roundtrip.description, series.description);
      expect(roundtrip.customLandingUrl, series.customLandingUrl);
      expect(roundtrip.landingBlocks, hasLength(1));
    });
  });

  group('AsbLandingBlocksView', () {
    final sampleBlocks = AsbLandingBlock.parseList(<dynamic>[
      <String, dynamic>{
        'type': 'hero',
        'eyebrow': 'پیشنهاد ویژه',
        'title': 'رمان آزمایشی',
        'subtitle': 'زیرعنوان کوتاه',
      },
      <String, dynamic>{
        'type': 'quote',
        'text': 'هر دری آغازِ سفری تازه است.',
        'source': 'فصل اول',
      },
      <String, dynamic>{
        'type': 'richtext',
        'title': 'درباره‌ی اثر',
        'body': '<p>توضیح کوتاه درباره این رمان.</p>',
      },
      <String, dynamic>{
        'type': 'highlights',
        'title': 'نکات کلیدی',
        'items': <dynamic>[
          <String, dynamic>{'title': 'ترجمه‌ی تازه', 'body': 'متن دقیق و روان'},
        ],
      },
      <String, dynamic>{
        'type': 'timeline',
        'title': 'زمان‌بندی',
        'items': <dynamic>[
          <String, dynamic>{'date': 'اسفند ۱۴۰۵', 'title': 'انتشار رسمی'},
        ],
      },
      <String, dynamic>{
        'type': 'accolades',
        'items': <dynamic>['نامزد جایزه‌ی بوکر'],
      },
      <String, dynamic>{
        'type': 'faq',
        'title': 'پرسش‌ها',
        'items': <dynamic>[
          <String, dynamic>{'q': 'نسخه‌ی کامل کجا باز می‌شود؟', 'a': 'در کتاب‌خوان برنامه.'},
        ],
      },
      <String, dynamic>{
        'type': 'future_carousel',
        'title': 'نباید نمایش داده شود',
      },
      <String, dynamic>{
        'type': 'cta',
        'label': 'خرید نسخه‌ی کامل',
        'action': 'buy',
        'slug': 'exit-west',
      },
    ]);

    for (final size in const <Size>[Size(360, 800), Size(1280, 800)]) {
      testWidgets('renders supported blocks and handles CTA at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        AsbLandingAction? tapped;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: size.width < 600 ? AsbTheme.light() : AsbTheme.dark(),
              home: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: AsbLandingBlocksView(
                      blocks: sampleBlocks,
                      workTitle: 'رمان آزمایشی',
                      darkCanvas: size.width >= 600,
                      onAction: (action) => tapped = action,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        expect(find.text('رمان آزمایشی'), findsOneWidget);
        expect(find.text('«هر دری آغازِ سفری تازه است.»'), findsOneWidget);
        expect(find.text('درباره‌ی اثر'), findsOneWidget);
        expect(find.text('نکات کلیدی'), findsOneWidget);
        expect(find.text('زمان‌بندی'), findsOneWidget);
        expect(find.text('نامزد جایزه‌ی بوکر'), findsOneWidget);
        expect(find.text('پرسش‌ها'), findsOneWidget);
        expect(find.text('نباید نمایش داده شود'), findsNothing);

        final ctaFinder = find.widgetWithText(ElevatedButton, 'خرید نسخه‌ی کامل');
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await tester.pump();

        expect(tapped, isNotNull);
        expect(tapped!.action, 'buy');
        expect(tapped!.slug, 'exit-west');
      });
    }
  });

  testWidgets('CustomLandingScreen renders safe fallback and triggers standard view callback', (tester) async {
    var standardOpened = false;

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CustomLandingScreen(
              args: const AsbCustomLandingArgs(
                url: 'https://www.asbpub.org/landing/exit-west',
                title: 'خروج به غرب',
                slug: 'exit-west',
                fallbackRoute: '/work/exit-west',
              ),
              onShowStandardView: () => standardOpened = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('خروج به غرب'), findsOneWidget);
    final standardBtn = find.widgetWithText(ElevatedButton, 'نمای استاندارد');
    expect(standardBtn, findsOneWidget);
    await tester.tap(standardBtn);
    await tester.pump();

    expect(standardOpened, isTrue);
  });
}
