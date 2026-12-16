import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/features/search/search_overlay.dart';
import 'package:asbpub_app/shared/widgets/asb_confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCatalogNotifier extends CatalogNotifier {
  _FakeCatalogNotifier(this._initialState);
  final CatalogState _initialState;

  @override
  CatalogState build() => _initialState;
}

void main() {
  test('buildReaderSearchSnippet preserves whole words and ZWNJ without ellipsis', () {
    const prose =
        'او هر شب پیش از خواب کتاب می‌خواند. صدای ساعت دیوار در اتاق کوچک و ساکت می‌پیچید و سایه‌ها بلندتر می‌شدند تا صبح بدمد.';
    final idx = prose.indexOf('اتاق');
    final res = buildReaderSearchSnippet(prose, idx, idx + 'اتاق'.length);

    expect(res.snippet.contains('…'), isFalse);
    expect(res.snippet.contains('...'), isFalse);
    expect(res.snippet.substring(res.matchStart, res.matchEnd), 'اتاق');
    expect(res.snippet.startsWith('صدای ساعت'), isTrue);
    expect(res.snippet.contains('می‌پیچید'), isTrue);
  });

  test('ReaderHtmlParser places unlocked footnotes before sources and strips locked footnotes', () {
    const html = '''
      <h2 id="c1">فصل اول</h2>
      <p id="p1">متن با پانویس<sup id="fnref:1"><a href="#fn:1" class="footnote-ref">۱</a></sup>.</p>
      <div class="footnote">
        <h3>پانویس‌ها</h3>
        <ol><li id="fn:1">توضیح اول<a href="#fnref:1" class="footnote-backref">↩</a></li></ol>
      </div>
      <div class="sources-container">
        <h3 id="src1">سرچشمه‌ها</h3>
        <p id="p2">منبع نخست</p>
      </div>
    ''';

    final doc = ReaderHtmlParser.parse(
      html,
      lockedHeadings: const [
        LockedHeading(level: 'h2', text: 'فصل دوم'),
        LockedHeading(level: 'h3', text: 'پانویس‌ها'),
        LockedHeading(level: 'h3', text: 'سرچشمه‌ها'),
      ],
    );

    final titles = doc.toc.map((e) => e.title).toList();
    expect(titles, ['فصل اول', 'فصل دوم', 'پانویس', 'سرچشمه‌ها', 'سرچشمه‌ها']);
    expect(doc.sourcesStartBlockIndex, isNotNull);

    final fnEntry = doc.toc.firstWhere((e) => e.id == '__footnotes__');
    expect(fnEntry.isLocked, isFalse);
    expect(fnEntry.blockIndex, -2);
    expect(
      doc.toc.indexOf(fnEntry) <
          doc.toc.indexWhere((e) => e.title == 'سرچشمه‌ها'),
      isTrue,
    );
  });

  testWidgets('showAsbConfirmDialog keeps affirmative بله on RTL right and خیر on left', (tester) async {
    Future<void> launchDialog(AsbConfirmTone tone) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAsbConfirmDialog(
                        context,
                        message: 'مطمئن هستید؟',
                        tone: tone,
                      );
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await launchDialog(AsbConfirmTone.destructive);
    final yesRect = tester.getRect(find.text('بله'));
    final noRect = tester.getRect(find.text('خیر'));
    expect(yesRect.center.dx, greaterThan(noRect.center.dx));

    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();

    await launchDialog(AsbConfirmTone.positive);
    final posYesRect = tester.getRect(find.text('بله'));
    final posNoRect = tester.getRect(find.text('خیر'));
    expect(posYesRect.center.dx, greaterThan(posNoRect.center.dx));
  });

  testWidgets('AsbSlideDownSearch matches website stacked rows and empty string', (tester) async {
    const sampleWork = WorkSummary(
      bookId: '1',
      slug: 'exit-west',
      title: 'خروجی غربی',
      author: 'محسن حمید',
      translator: 'امیرمحمد شیرازیان',
      url: '/novel/exit-west/',
      key: 'novel/exit-west',
      cover: 'https://www.asbpub.ir/images/covers/exit-west.jpg',
      category: 'رمان',
      isPremium: true,
      price: 50000,
      isReaderEnabled: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogProvider.overrideWith(
            () => _FakeCatalogNotifier(
              const CatalogState(
                books: [sampleWork],
                series: [],
                creators: [],
              ),
            ),
          ),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Stack(
                children: [
                  AsbSlideDownSearch(
                    visible: true,
                    onClose: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'خروجی');
    await tester.pump();
    expect(find.text('خروجی غربی'), findsOneWidget);
    expect(find.text('محسن حمید • رمان'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    // Matches website exact empty copy
    await tester.enterText(find.byType(TextField), 'عبارت‌ناموجود');
    await tester.pump();
    expect(find.text('متأسفانه نتیجه‌ای یافت نشد.'), findsOneWidget);
  });

  testWidgets('TOC footnotes item reaches footnotes on a 250-paragraph novel and backref jumps back', (tester) async {
    final buf = StringBuffer('<h2 id="c1">فصل نخست</h2>');
    for (var i = 1; i <= 250; i++) {
      if (i == 40) {
        buf.write(
          '<p id="p-40">این پاراگراف پانویس‌دار هدف<sup id="fnref:1"><a href="#fn:1" class="footnote-ref">۱</a></sup> است برای آزمایش پرش.</p>',
        );
      } else {
        buf.write(
          '<p id="p-$i">پاراگراف شماره‌ی $i از متن رمان طولانی برای اطمینان از رسیدن پیمایش به انتهای اثر.</p>',
        );
      }
    }
    buf.write(
      '<div class="footnote"><h3>پانویس</h3><ol><li id="fn:1">توضیح پاورقی پایانی برای بررسی بازگشت.<a href="#fnref:1" class="footnote-backref">↩</a></li></ol></div>',
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'long-novel-test',
              initialHtmlOverride: buf.toString(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Reveal chrome and open TOC
    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فصل نخست'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('فهرست مطالب'));
    await tester.pumpAndSettle();

    expect(find.text('پانویس'), findsOneWidget);
    await tester.tap(find.text('پانویس'));
    await tester.pumpAndSettle();

    // Verify we reached the footnotes block at the end of the 250-paragraph novel
    expect(find.textContaining('توضیح پاورقی پایانی'), findsOneWidget);

    // Tap the backref icon next to the footnote -> returns to paragraph 40
    await tester.tap(find.byTooltip('بازگشت به متن').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('پاراگراف پانویس‌دار هدف', findRichText: true), findsOneWidget);
  });

  test('extractQuoteStyledParagraphs preserves bold/italic except story-start and scene-change opening word', () {
    const html = '''
      <p id="p1"><strong>راستش</strong>، او <em>تاکید</em> کرد و <strong>مهم</strong> بود.</p>
      <div class="scene-break"></div>
      <p id="p2"><strong>قحطی</strong> را <em>تصور</em> کن و <strong>ببین</strong>.</p>
      <p id="p3"><strong>همه</strong> <em>این</em> را می‌دانند.</p>
    ''';

    final doc = ReaderHtmlParser.parse(html);
    expect(doc.blocks.length, 4);

    // 1) First prose paragraph (index 0): opening bold stripped, middle em & strong kept
    final p1Runs = extractQuoteStyledParagraphs(
      ReaderSelectionRange(
        startBlockIndex: 0,
        startOffset: 0,
        endBlockIndex: 0,
        endOffset: doc.blocks[0].plainText.length,
      ),
      doc,
    ).single;
    expect(p1Runs.any((r) => r.text.contains('راستش') && r.bold), isFalse);
    expect(p1Runs.any((r) => r.text == 'تاکید' && r.italic), isTrue);
    expect(p1Runs.any((r) => r.text == 'مهم' && r.bold), isTrue);

    // 2) Scene-change paragraph after divider (index 2): opening bold stripped, middle em & strong kept
    final p2Runs = extractQuoteStyledParagraphs(
      ReaderSelectionRange(
        startBlockIndex: 2,
        startOffset: 0,
        endBlockIndex: 2,
        endOffset: doc.blocks[2].plainText.length,
      ),
      doc,
    ).single;
    expect(p2Runs.any((r) => r.text.contains('قحطی') && r.bold), isFalse);
    expect(p2Runs.any((r) => r.text == 'تصور' && r.italic), isTrue);
    expect(p2Runs.any((r) => r.text == 'ببین' && r.bold), isTrue);

    // 3) Regular mid-story paragraph starting with bold (index 3): bold kept
    final p3Runs = extractQuoteStyledParagraphs(
      ReaderSelectionRange(
        startBlockIndex: 3,
        startOffset: 0,
        endBlockIndex: 3,
        endOffset: doc.blocks[3].plainText.length,
      ),
      doc,
    ).single;
    expect(p3Runs.any((r) => r.text == 'همه' && r.bold), isTrue);
    expect(p3Runs.any((r) => r.text == 'این' && r.italic), isTrue);
  });

  test('ReaderHtmlParser marks first prose and post-scene-break paragraphs for ochre opening word', () {
    const html = '''
      <p id="p1"><strong>جاش</strong> کارد و چنگالش را گذاشت.</p>
      <div class="scene-break"></div>
      <p id="p2"><strong>قحطی</strong> را تصور کن.</p>
      <p id="p3"><strong>همه</strong> می‌دانند.</p>
    ''';

    final doc = ReaderHtmlParser.parse(html);
    expect(doc.blocks[0].isFirstProseParagraph, isTrue);
    expect(doc.blocks[0].isSceneStartParagraph, isFalse);
    expect(doc.blocks[2].isFirstProseParagraph, isFalse);
    expect(doc.blocks[2].isSceneStartParagraph, isTrue);
    expect(doc.blocks[3].isFirstProseParagraph, isFalse);
    expect(doc.blocks[3].isSceneStartParagraph, isFalse);

    const offlineEx = OfflineWorkNotDownloadedException(
      'این اثر برای مطالعه‌ی آفلاین ذخیره نشده‌است. با اتصال به اینترنت یک‌بار آن را باز کنید تا خودکار در دستگاه ذخیره شود.',
    );
    expect(offlineEx.message, contains('با اتصال به اینترنت'));
    expect(offlineEx.message.contains('هنگام اتصال'), isFalse);
  });
}
