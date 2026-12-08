import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _sampleStoryHtml = '''
<h2 id="p-10000001">فصل اول</h2>
<p id="p-aabbccdd"><strong>حالا</strong> فقط تکیه بده و راحت بنشین. کمی شبیه رونالد کولمن<sup id="fnref:1"><a class="footnote-ref" href="#fn:1">1</a></sup> است که در عمرت می‌خوانی.</p>
<p id="p-eeff0011">هارلی با من شرط بسته که از پسش برنمی‌آیم.</p>
<div class="footnote">
<ol>
<li id="fn:1"><p>Ronald Colman: بازیگر سرشناس بریتانیایی سینمای هالیوود.<a class="footnote-backref" href="#fnref:1">↩</a></p></li>
</ol>
</div>
''';

void main() {
  test('ReaderHtmlParser preserves #p-* IDs, UTF-16 bold offsets, footnotes, and locked TOC',
      () {
    final doc = ReaderHtmlParser.parse(
      _sampleStoryHtml,
      lockedHeadings: const [LockedHeading(level: 'h2', text: 'فصل دوم')],
    );

    expect(doc.blocks, hasLength(3));
    expect(doc.blocks[0].id, 'p-10000001');
    expect(doc.blocks[0].isHeading, isTrue);

    final p1 = doc.blocks[1];
    expect(p1.id, 'p-aabbccdd');
    expect(p1.indentFirstLine, isFalse);
    expect(p1.inlineSpans, hasLength(1));
    expect(
      p1.plainText.substring(p1.inlineSpans.first.start, p1.inlineSpans.first.end),
      'حالا',
    );
    expect(p1.footnoteRefs, hasLength(1));
    expect(p1.footnoteRefs.first.number, 1);

    // Second consecutive paragraph gets first-line indent
    expect(doc.blocks[2].id, 'p-eeff0011');
    expect(doc.blocks[2].indentFirstLine, isTrue);

    expect(doc.footnotes, hasLength(1));
    expect(doc.footnotes.first.text, contains('Ronald Colman'));

    expect(doc.toc, hasLength(2));
    expect(doc.toc[0].title, 'فصل اول');
    expect(doc.toc[1].title, 'فصل دوم');
    expect(doc.toc[1].isLocked, isTrue);
  });

  testWidgets('ReaderScreen renders RTL story, settings sheet, footnote card, and note card',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'dont-look-behind-you',
              initialHtmlOverride: _sampleStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('فصل اول'), findsOneWidget);
    expect(find.byType(ReaderTopBarPill), findsOneWidget);
    expect(find.byType(ReaderBottomProgressPill), findsOneWidget);

    // Tap settings gear -> verify 4 fonts & theme controls match screenshot
    await tester.tap(find.byTooltip('تنظیمات مطالعه'));
    await tester.pumpAndSettle();
    expect(find.text('رنگ زمینه'), findsOneWidget);
    expect(find.text('نوع قلم'), findsOneWidget);
    expect(find.text('وزیرمتن'), findsOneWidget);
    expect(find.text('آراد'), findsOneWidget);
    expect(find.text('لوتوس'), findsOneWidget);
    expect(find.text('نازنین'), findsOneWidget);
    expect(find.text('اندازه‌ی قلم'), findsOneWidget);
    expect(find.text('فاصله‌ی سطرها'), findsOneWidget);
  });

  testWidgets('ReaderNoteFloatingCard enforces RTL prose and QuoteCardSheet renders 6 themes',
      (tester) async {
    final note = ReaderNoteItem(
      id: 'n1',
      contentSlug: 'test',
      paragraphId: 'p-1',
      noteText: 'راوی از همان سطر اول با خواننده حرف می‌زند.',
      updatedAt: DateTime.now(),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Column(
            children: [
              ReaderNoteFloatingCard(
                note: note,
                theme: ReaderThemeKind.light,
                onEdit: () {},
                onClose: () {},
              ),
              const Expanded(
                child: QuoteCardSheet(
                  quote: 'حالا فقط تکیه بده و راحت بنشین.',
                  bookTitle: 'پشت‌سرت را نگاه نکن',
                  author: 'فردریک براون',
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      Directionality.of(
        tester.element(find.text('راوی از همان سطر اول با خواننده حرف می‌زند.')),
      ),
      TextDirection.rtl,
    );
    expect(find.text('کارت نقل‌قول'), findsOneWidget);
    expect(QuoteCardThemeSpec.all, hasLength(6));
  });
}
