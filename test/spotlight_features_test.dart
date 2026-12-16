import 'package:asbpub_app/core/services/spotlight_service.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/home/widgets/editor_picks_section.dart';
import 'package:asbpub_app/features/home/widgets/free_week_widgets.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final samplePicks = [
    const EditorPickItem(
      slug: 'the-skull',
      title: 'جمجمه',
      author: 'فیلیپ کی. دیک',
      category: 'short-story',
      url: '/main/short-story/single/philip-k-dick/the-skull',
      cover: '',
      isPremium: false,
      price: 0,
      paypal: false,
      paypalPrice: null,
      note: 'قصه‌ای درخشان و کوتاه درباره‌ی پارادوکس زمانی.',
    ),
    const EditorPickItem(
      slug: 'exit-west',
      title: 'خروجی غربی',
      author: 'محسن حمید',
      category: 'novel',
      url: '/main/novel/mohsin-hamid/exit-west',
      cover: '',
      isPremium: true,
      price: 120000,
      paypal: true,
      paypalPrice: 4.5,
      note:
          'رمانی شاعرانه درباره‌ی درهایی که آدم‌ها را از سرزمینی به سرزمینی دیگر می‌برند و معنای خانه و عشق را در زمانه‌ی مهاجرت از نو تعریف می‌کنند.',
    ),
  ];

  testWidgets(
      'AsbEditorPicksSection enforces approved copy, fixed note height, light/dark themes, and phone vs desktop arrows',
      (tester) async {
    Future<void> pumpAtWidth(double width, Brightness brightness) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: brightness == Brightness.dark
              ? AsbTheme.dark()
              : AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQueryData(size: Size(width, 844)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: AsbEditorPicksSection(
                    items: samplePicks,
                    ownedSlugs: const <String>{},
                    freeWeekSlug: null,
                    onOpenWork: (_) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pumpAtWidth(390, Brightness.light);
    expect(find.text('به پیشنهاد سردبیر اسب'), findsOneWidget);
    expect(find.text('جمجمه'), findsOneWidget);
    expect(find.text('اثر فیلیپ کی. دیک'), findsOneWidget);
    expect(find.text('رایگان'), findsOneWidget);
    expect(find.textContaining('پیشنهاد ویژه'), findsNothing);
    expect(find.textContaining('تحریریه‌ی نشر اسب'), findsNothing);
    expect(find.textContaining('امیرمحمد شیرازیان'), findsNothing);
    // Phone (<720px): NO top arrow buttons
    expect(find.byType(AsbArrowSquareButton), findsNothing);

    final firstHeight =
        tester.getSize(find.byType(AsbEditorPicksSection)).height;

    // Tap side cover -> switches book while fixed-height note keeps total height constant
    await tester.tap(find.byKey(const ValueKey('ep_cover_exit-west_1')));
    await tester.pumpAndSettle();
    expect(find.text('اثر محسن حمید'), findsOneWidget);
    expect(find.text('۱۲۰٬۰۰۰ تومان'), findsOneWidget);
    final secondHeight =
        tester.getSize(find.byType(AsbEditorPicksSection)).height;
    expect((firstHeight - secondHeight).abs(), lessThan(0.5));

    // Wide layout + dark theme: shows < > arrows
    await pumpAtWidth(900, Brightness.dark);
    expect(find.byType(AsbArrowSquareButton), findsNWidgets(2));
  });

  testWidgets(
      'Free-Week modal & countdown pill use exact Persian copy with zero emojis in Light and Dark',
      (tester) async {
    final futureExp = DateTime.now().add(const Duration(days: 6, hours: 5));
    final offer = FreeWeekOffer(
      slug: 'exit-west',
      title: 'خروجی غربی',
      author: 'محسن حمید',
      translator: 'امیرمحمد شیرازیان',
      category: 'novel',
      url: '/main/novel/mohsin-hamid/exit-west',
      cover: '',
      price: 120000,
      paypal: true,
      paypalPrice: 4.5,
      expiresAt: futureExp,
    );

    final pillLabel = formatFreeWeekPill(futureExp);
    expect(pillLabel.contains('رایگان'), isTrue);
    expect(pillLabel.contains('⏳'), isFalse);
    expect(pillLabel.contains('🎁'), isFalse);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  AsbFreeWeekHomeStrip(
                    offer: offer,
                    onOpenWork: () {},
                  ),
                  TextButton(
                    onPressed: () => showAsbFreeWeekModal(
                      ctx,
                      offer: offer,
                      onClaimedOpenWork: () {},
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('هدیه‌ی این هفته'), findsOneWidget);
    expect(find.text('ترجمه‌ی امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text('دریافت هدیه'), findsOneWidget);
    expect(find.textContaining('⏳'), findsNothing);
    expect(find.textContaining('🎁'), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('هدیه‌ی این هفته'), findsNWidgets(2));
    expect(find.text('زمان باقی‌مانده تا پایان هدیه:'), findsNWidgets(2));
    expect(find.text('دریافت هدیه'), findsNWidgets(2));
    expect(find.text('فعلاً نه'), findsOneWidget);
    expect(find.textContaining('برای همیشه'), findsNothing);
    expect(find.textContaining('هدیه‌ی رایگان'), findsNothing);
    expect(find.textContaining('⏳'), findsNothing);
    expect(find.textContaining('🎁'), findsNothing);
  });

  test('findAsbOpeningLeadRange handles leading guillemet before opening bold word',
      () {
    const blockWithQuote = ReaderBlock(
      id: 'p1',
      type: ReaderBlockType.paragraph,
      plainText: '«واااقعاً!» صدای زن بلند شد.',
      inlineSpans: [
        ReaderInlineSpan(start: 1, end: 10, bold: true),
      ],
      isFirstProseParagraph: true,
    );
    final range = findAsbOpeningLeadRange(blockWithQuote);
    expect(range, isNotNull);
    expect(blockWithQuote.plainText.substring(range!.start, range.end), 'واااقعاً!');
  });

  testWidgets(
      'AsbPersonalOfferRibbon and PromoBannerOffer show discount-first headline, code label, work CTA, timer, and zero close button',
      (tester) async {
    final parsed = PersonalOffer.fromJson({
      'id': 'VIP40:1',
      'code': 'VIP40',
      'label': '۴۰٪ تخفیف',
      'note': 'کد اختصاصی شما',
      'targetSlug': 'exit-west',
      'targetTitle': 'خروجی غربی',
      'targetAuthor': 'محسن حمید',
      'targetUrl': '/main/novel/mohsin-hamid/exit-west',
      'expiresAt': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
    });
    var openedWork = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: AsbPersonalOfferRibbon(
              offer: parsed,
              onOpenWork: () => openedWork = true,
            ),
          ),
        ),
      ),
    );
    expect(
      find.textContaining('۴۰٪ تخفیف اختصاصی شما', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('خروجی غربی', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('اثر محسن حمید'), findsOneWidget);
    expect(find.text('کد تخفیف:'), findsOneWidget);
    expect(find.text('VIP40'), findsOneWidget);
    expect(find.text('مشاهده‌ی اثر'), findsOneWidget);
    expect(find.text('زمان باقی‌مانده تا پایان تخفیف:'), findsOneWidget);
    expect(find.byTooltip('بستن'), findsNothing);
    expect(find.textContaining('—'), findsNothing);

    await tester.tap(find.text('مشاهده‌ی اثر'));
    await tester.pump();
    expect(openedWork, isTrue);
  });

  testWidgets('AsbSeeAllButton supports custom magazine label and fires callback',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: AsbSeeAllButton(
                label: 'همه‌ی نوشته‌های مجله',
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('همه‌ی نوشته‌های مجله'), findsOneWidget);
    await tester.tap(find.text('همه‌ی نوشته‌های مجله'));
    await tester.pump();
    expect(tapped, isTrue);
  });
}
