import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/catalog/magazine_archive_screen.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestCatalogNotifier extends CatalogNotifier {
  _TestCatalogNotifier(this.initialBooks);
  final List<WorkSummary> initialBooks;

  @override
  CatalogState build() => CatalogState(books: initialBooks);

  @override
  Future<void> refresh() async {}
}

class _TestAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}

WorkDetail _sampleMagazineDetail() => const WorkDetail(
      bookId: 'mag-1',
      slug: 'wind-me-up',
      title: 'کوکم کن تا کلمه‌ها جاری شوند',
      homeTitle: '',
      titleNote: '',
      author: 'گِرِگ ریک‌من',
      authorList: ['گِرِگ ریک‌من'],
      authorsPlain: 'گِرِگ ریک‌من',
      authorSlug: 'gregg-rickman',
      translator: 'امیرمحمد شیرازیان',
      translatorSlug: 'amirmohammad-shiraziyan',
      editor: 'دلبر یزدان‌پناه',
      editorSlug: 'delbar-yazdanpanah',
      designer: 'امین آزادروش',
      designerSlug: 'amin-azadravesh',
      proofreader: '',
      category: 'magazine',
      categoryTitle: 'مجله‌ی اسب',
      section: 'گفت‌وگو',
      issue: '۲',
      language: 'fa',
      date: '1405-05-24',
      dateIso: '2026-08-15',
      formattedDate: '۲۴ مرداد ۱۴۰۵',
      readingTime: 14,
      cover: '',
      coverCaption: 'تصویر آرشیوی فیلیپ کی. دیک',
      image: '',
      url: '/magazine/gregg-rickman/wind-me-up',
      key: '/magazine/gregg-rickman/wind-me-up',
      canonicalUrl: 'https://www.asbpub.org/magazine/gregg-rickman/wind-me-up',
      summary: 'گپ‌وگفتی صمیمانه با فیلیپ کی. دیک درباره‌ی نویسندگی.',
      summaryEn: '',
      hook: '',
      teaser: '',
      tags: ['نویسندگی', 'گفت‌وگو'],
      tagsFa: ['نویسندگی', 'گفت‌وگو'],
      tagsEn: [],
      excerpts: [],
      quotes: [],
      creatorNote: '',
      series: '',
      seriesSlug: '',
      seriesOrder: null,
      seriesUrl: '',
      isPremium: false,
      isUpcoming: false,
      releaseIso: '',
      formattedRelease: '',
      price: 0,
      preorderPrice: 0,
      activePrice: 0,
      specialPrice: 0,
      salePrice: 0,
      isOnSale: false,
      salePercent: 0,
      formattedSaleUntil: '',
      paypal: false,
      paypalPrice: null,
      priceEur: null,
      specialPaypalPrice: null,
      creatorShare: null,
      isReaderEnabled: false,
      hasSoftPaywall: false,
      landing: false,
      theme: '',
      introHtml: '',
      excerptHtml: '',
      teaserHtml: '',
      contentHtml: '''
<p id="p-1"><strong>متن</strong> پیش رو گفت‌وگویی است با <a href="https://example.com">منبع</a><sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup>.</p>
<figure class="figure"><img src="/images/cover-placeholder.png" alt="عکس نمونه"><figcaption class="figure-caption"><em>نمایی از کتاب</em></figcaption></figure>
<p class="pullquote" id="p-2">نوشتن یعنی زیردستی‌م رو می‌زنم زیر بغل.</p>
<p class="poem" id="p-3">دانستنِ ما همان ندانستن بود
می‌فهمیدیم اگر نمی‌فهمیدیم</p>
<div class="footnote"><ol><li id="fn-1"><p>توضیح نخست</p></li></ol></div>
<div class="sources-container"><h2>سرچشمه‌ها</h2><ol><li dir="ltr">Butler, A. M. (2007).</li></ol></div>
''',
      lockedHeadings: [],
    );

void main() {
  test('WorkDetail parses both string and numeric reading_time cleanly', () {
    final fromString = WorkDetail.fromJson({
      'slug': 'test-str',
      'title': 'عنوان',
      'reading_time': 'زمان مطالعه: ۱۴ دقیقه',
    });
    expect(fromString.formattedReadingTime, '۱۴ دقیقه');

    final fromInt = WorkDetail.fromJson({
      'slug': 'test-int',
      'title': 'عنوان',
      'reading_time': 17,
    });
    expect(fromInt.formattedReadingTime, '۱۷ دقیقه');
  });

  test('ReaderHtmlParser parses magazine figures, pullquotes, poems, links, and footnotes before sources-container', () {
    const html = '''
<p id="p-1"><strong>بی‌اغراق</strong> <a href="/main/short-story/single/roog">روگ</a> گفت<sup id="fnref:1"><a href="#fn:1">1</a></sup>.</p>
<figure class="figure"><img src="/main/magazine/pic.webp" alt="پال"><figcaption class="figure-caption"><em>پال ویلیامز</em></figcaption></figure>
<p class="pullquote" id="p-q">نوشتن واسه من عادیه.</p>
<p class="poem" id="p-poem">مصرع اول
مصرع دوم</p>
<div class="footnote"><ol><li id="fn:1"><p>یادداشت اول</p></li></ol></div>
<div class="sources-container"><h2>سرچشمه‌ها</h2><ol><li dir="ltr">Mackey, D. A. (1988).</li></ol></div>
''';

    final parsed = ReaderHtmlParser.parse(html);
    expect(parsed.footnotes.length, 1);
    expect(parsed.footnotes.first.text, 'یادداشت اول');

    expect(
      parsed.blocks.map((b) => b.type).toList(),
      [
        ReaderBlockType.paragraph,
        ReaderBlockType.figure,
        ReaderBlockType.pullquote,
        ReaderBlockType.poem,
        ReaderBlockType.heading2,
        ReaderBlockType.listItem,
      ],
    );

    final firstPara = parsed.blocks[0];
    expect(firstPara.isFirstProseParagraph, isTrue);
    expect(firstPara.inlineSpans.any((s) => s.bold && s.start == 0), isTrue);
    expect(
      firstPara.inlineSpans.any((s) => s.href == '/main/short-story/single/roog'),
      isTrue,
    );

    final fig = parsed.blocks[1];
    expect(fig.imageUrl, 'https://www.asbpub.org/main/magazine/pic.webp');
    expect(fig.plainText, 'پال ویلیامز');

    final poem = parsed.blocks[3];
    expect(poem.plainText, contains('\n'));

    final srcItem = parsed.blocks[5];
    expect(srcItem.isLtr, isTrue);
    expect(srcItem.listMarker, '1.');
    expect(srcItem.plainText, 'Mackey, D. A. (1988).');
  });

  test('ReaderHtmlParser handles build.py hyphen fnref- IDs and teaser data-tooltip fallback cleanly', () {
    const htmlWithSection = '''
<p id="p-1">والتر بنیامین<sup id="fnref-1"><a class="footnote-ref" data-tooltip="احمد اخوت، تا روشنایی بنویس، ص ۱۶۱" href="#fn-1">۱</a></sup> گفت<sup id="fnref-2"><a class="footnote-ref" data-tooltip="همان، ص ۱۳۷." href="#fn-2">۲</a></sup>.</p>
<div class="footnote"><h3>پانویس‌ها</h3><ol><li dir="rtl" id="fn-1"><p>احمد اخوت، <em>تا روشنایی بنویس</em>، ص ۱۶۱<a class="footnote-backref" href="#fnref-1">↩</a></p></li><li dir="rtl" id="fn-2"><p>همان، ص ۱۳۷.<a class="footnote-backref" href="#fnref-2">↩</a></p></li></ol></div>
''';
    final parsed = ReaderHtmlParser.parse(htmlWithSection);
    expect(parsed.footnotes.length, 2);
    expect(parsed.footnotes.first.id, 'fn-1');
    expect(parsed.footnotes.first.number, 1);
    expect(parsed.footnotes.first.text, 'احمد اخوت، تا روشنایی بنویس، ص ۱۶۱');
    expect(parsed.footnotes.first.inlineSpans.any((s) => s.italic), isTrue);
    expect(parsed.blocks.first.plainText, 'والتر بنیامین گفت.');
    expect(parsed.blocks.first.footnoteRefs.length, 2);
    expect(parsed.blocks.first.footnoteRefs.first.number, 1);
    expect(
      parsed.blocks.first.inlineSpans.any((s) => s.href == '#fn-1'),
      isFalse,
    );

    const teaserOnlyHtml = '''
<p id="p-1">داستان «روگ»<sup id="fnref-3"><a class="footnote-ref" data-tooltip="توضیح میان‌پایانی" href="#fn-3">۳</a></sup></p>
''';
    final parsedTeaser = ReaderHtmlParser.parse(teaserOnlyHtml);
    expect(parsedTeaser.footnotes.length, 1);
    expect(parsedTeaser.footnotes.first.id, 'fn-3');
    expect(parsedTeaser.footnotes.first.number, 3);
    expect(parsedTeaser.footnotes.first.text, 'توضیح میان‌پایانی');
    expect(parsedTeaser.blocks.first.footnoteRefs.first.number, 3);
  });

  testWidgets('MagazineArchiveScreen renders 1:1 masthead, featured items, article rows, and topic chips', (tester) async {
    const books = [
      WorkSummary(
        bookId: 'm1',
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
      WorkSummary(
        bookId: 'm2',
        slug: 'sf-politics',
        title: 'داستان علمی‌تخیلی، سرگرمی و سیاست',
        author: 'کِن گِلدِر',
        translator: 'نیما م. اشرفی',
        url: '/magazine/ken-gelder/sf-politics',
        key: '/magazine/ken-gelder/sf-politics',
        cover: '',
        category: 'magazine',
        isPremium: true,
        price: 50000,
        isReaderEnabled: false,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _TestCatalogNotifier(books)),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          workSnippetProvider('antilibrary').overrideWith(
            (_) async => const WorkSnippet(
              summary: 'کاوشی خواندنی در ستایش کتاب‌های ناخوانده.',
              section: 'مقاله',
              tags: ['کتاب‌خوانی', 'فرهنگ کتاب'],
            ),
          ),
          workSnippetProvider('sf-politics').overrideWith(
            (_) async => const WorkSnippet(
              summary: 'کالبدشکافی ژانر علمی‌تخیلی.',
              section: 'مقاله',
              tags: ['نقد ادبی'],
            ),
          ),
          searchIndexBySlugTagsProvider.overrideWith((_) async => const {}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: MagazineArchiveScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مجله‌ی اسب'), findsOneWidget);
    expect(find.text('تأملاتی در جهان ادبیات: گفت‌وگو، نقد و یادداشت'), findsOneWidget);
    expect(find.text('همه‌ی نوشته‌ها'), findsOneWidget);
    expect(find.text('پادکتابخانه'), findsWidgets);
    expect(find.text('کِن گِلدِر، ترجمه‌ی نیما م. اشرفی'), findsOneWidget);
    expect(find.text('۵۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.text('موضوع‌ها'), findsOneWidget);
    expect(find.text('کتاب‌خوانی: ۱ اثر'), findsOneWidget);
    expect(find.text('نقد ادبی: ۱ اثر'), findsOneWidget);
  });

  testWidgets('WorkDetailScreen magazine renders hero glass, inline prose, پایان, and support box without reader CTA', (tester) async {
    const books = [
      WorkSummary(
        bookId: 'mag-1',
        slug: 'wind-me-up',
        title: 'کوکم کن تا کلمه‌ها جاری شوند',
        author: 'گِرِگ ریک‌من',
        translator: 'امیرمحمد شیرازیان',
        url: '/magazine/gregg-rickman/wind-me-up',
        key: '/magazine/gregg-rickman/wind-me-up',
        cover: '',
        category: 'magazine',
        isPremium: false,
        price: 0,
        isReaderEnabled: false,
      ),
      WorkSummary(
        bookId: 'mag-prev',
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
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _TestCatalogNotifier(books)),
          authProvider.overrideWith(_TestAuthNotifier.new),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          searchIndexBySlugTagsProvider.overrideWith((_) async => const {}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'wind-me-up',
              initialWork: books[0],
              initialDetailOverride: _sampleMagazineDetail(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('گفت‌وگو'), findsOneWidget);
    expect(find.text('شماره‌ی ۲'), findsOneWidget);
    expect(find.text('کوکم کن تا کلمه‌ها جاری شوند'), findsOneWidget);
    expect(find.text('تصویر آرشیوی فیلیپ کی. دیک'), findsOneWidget);
    // Reader CTA must never appear on magazine pages
    expect(find.text('مطالعه‌ی رایگان'), findsNothing);
    // Inline prose & magazine components render cleanly
    expect(
      find.text('نوشتن یعنی زیردستی‌م رو می‌زنم زیر بغل.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('سرچشمه‌ها'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('نوشتن یعنی زیردستی‌م رو می‌زنم زیر بغل.', findRichText: true),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Tap superscript footnote marker and verify floating `.fn-card` popover opens
    // alongside the bottom footnote section without dimming/modal sheet.
    final bodyRichFinder = find.textContaining(
      'گفت‌وگویی است با',
      findRichText: true,
    );
    await tester.ensureVisible(bodyRichFinder);
    await tester.pumpAndSettle();
    expect(find.text('پانویس'), findsOneWidget); // bottom section heading
    final ro1 = tester.renderObject<RenderParagraph>(bodyRichFinder);
    final fnIdx1 = ro1.text.toPlainText().indexOf('۱');
    expect(fnIdx1, greaterThan(0));
    final fnBoxes1 = ro1.getBoxesForSelection(
      TextSelection(baseOffset: fnIdx1, extentOffset: fnIdx1 + 1),
    );
    await tester.tapAt(ro1.localToGlobal(fnBoxes1.first.toRect().center));
    await tester.pumpAndSettle();
    expect(find.text('پانویس'), findsNWidgets(2)); // popover header + bottom heading
    expect(find.text('توضیح نخست'), findsAtLeastNWidgets(1));
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('پانویس'), findsOneWidget); // popover dismissed

    await tester.scrollUntilVisible(
      find.text('حمایت از پدیدآورنده'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('پایان'), findsOneWidget);
    expect(find.text('از خواندن «کوکم کن تا کلمه‌ها جاری شوند» لذت بردید؟'), findsOneWidget);
    expect(find.text('۴۰ هزار تومان'), findsOneWidget);
    expect(find.text('۸۰ هزار تومان'), findsOneWidget);
    expect(find.text('۱۲۰ هزار تومان'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('مطلب قبلی'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('مطلب قبلی'), findsOneWidget);
  });

  testWidgets('Multi-footnote magazine article popover shows «پانویس ۱ از ۲» and «فهرست پانویس‌ها»', (tester) async {
    const books = [
      WorkSummary(
        bookId: 'mag-1',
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
    ];

    final multiNoteDetail = WorkDetail.fromJson({
      'book_id': 'mag-1',
      'slug': 'antilibrary',
      'title': 'پادکتابخانه',
      'author': 'امیرمحمد شیرازیان',
      'category': 'magazine',
      'section': 'مقاله',
      'url': '/magazine/amirmohammad-shiraziyan/antilibrary',
      'key': '/magazine/amirmohammad-shiraziyan/antilibrary',
      'content_html': '''
<p id="p-1">والتر بنیامین<sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup> گفت<sup id="fnref-2"><a class="footnote-ref" href="#fn-2">۲</a></sup>.</p>
<div class="footnote"><ol><li dir="rtl" id="fn-1"><p>احمد اخوت، <em>تا روشنایی بنویس</em>، ص ۱۶۱.</p></li><li dir="rtl" id="fn-2"><p>همان، ص ۱۳۷.</p></li></ol></div>
''',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(() => _TestCatalogNotifier(books)),
          authProvider.overrideWith(_TestAuthNotifier.new),
          ownedSlugsProvider.overrideWith((_) async => const <String>{}),
          searchIndexBySlugTagsProvider.overrideWith((_) async => const {}),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'antilibrary',
              initialWork: books[0],
              initialDetailOverride: multiNoteDetail,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final richFinder = find.textContaining('والتر بنیامین', findRichText: true);
    await tester.ensureVisible(richFinder);
    await tester.pumpAndSettle();
    final ro = tester.renderObject<RenderParagraph>(richFinder);
    final plain = ro.text.toPlainText();
    final fnIdx = plain.indexOf('۱');
    expect(fnIdx, greaterThan(0));
    final fnBoxes = ro.getBoxesForSelection(
      TextSelection(baseOffset: fnIdx, extentOffset: fnIdx + 1),
    );
    expect(fnBoxes, isNotEmpty);
    expect(find.byType(CustomPaint), findsWidgets);
    await tester.tapAt(ro.localToGlobal(fnBoxes.first.toRect().center));
    await tester.pumpAndSettle();

    expect(find.text('پانویس ۱ از ۲'), findsOneWidget);
    expect(find.text('فهرست پانویس‌ها'), findsOneWidget);
  });
}
