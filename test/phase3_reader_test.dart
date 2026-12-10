import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/theme_controller.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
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

  testWidgets(
      'ReaderScreen starts with hidden chrome, reveals bars on tap, opens Settings/TOC/Search/Notebook & floating fn-card',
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
    // Initial entry matches website `controls-hidden`: quiet 2px edge + muted % visible, pills hidden (opacity 0).
    expect(find.byType(ReaderHiddenProgressEdge), findsOneWidget);
    final initialOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(initialOpacities, everyElement(0.0));

    // Tap reading area to reveal floating top & bottom pills
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderHiddenProgressEdge), findsNothing);
    final revealedOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(revealedOpacities, everyElement(1.0));

    // Tap settings gear -> verify 4 groups (theme, 4 fonts defaulting to Vazirmatn, font size, 4 leading presets)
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
    expect(readerLineHeightPresets, [0.9, 1.0, 1.12, 1.26]);

    // Dismiss settings sheet -> bars reveal again
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Open TOC sheet
    await tester.tap(find.byTooltip('فهرست مطالب'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderTocSheet), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Open Notebook 3-tab sheet (`دفترچه‌ی من`)
    await tester.tap(find.byTooltip('دفترچه‌ی من'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNotebookSheet), findsOneWidget);
    expect(find.textContaining('برجسته‌ها'), findsOneWidget);
    expect(find.textContaining('یادداشت‌ها'), findsOneWidget);
    expect(find.textContaining('نشان‌ها'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Open Search sheet & verify live normalized search
    await tester.tap(find.byTooltip('جست‌وجو در متن'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSearchSheet), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'رونالد');
    await tester.pumpAndSettle();
    expect(find.text('۱ نتیجه'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Tap inline superscript `۱` -> opens floating `.fn-card` popover
    await tester.tap(find.text('۱'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ronald Colman'), findsOneWidget);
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
    expect(find.text('اشتراک‌گذاری'), findsOneWidget);
    expect(find.text('«پشت‌سرت را نگاه نکن»'), findsOneWidget);
    expect(find.text('فردریک براون'), findsOneWidget);
    expect(QuoteCardThemeSpec.all, hasLength(6));
    expect(
      QuoteCardThemeSpec.byId('gold').background,
      const Color(0xFFF8E09A),
    );
    expect(
      QuoteCardThemeSpec.byId('gold').band,
      const Color(0xFFF0CF6C),
    );
    expect(
      QuoteCardThemeSpec.byId('dark').background,
      const Color(0xFF0D0D0D),
    );
  });

  test('Touch selection helpers handle Persian words, ZWNJ, indent, and footnotes',
      () {
    const line = 'حرف‌های زیادی است';
    final word = findPersianWordRange(line, 2);
    expect(word, isNotNull);
    expect(line.substring(word!.start, word.end), 'حرف‌های');

    final doc = ReaderHtmlParser.parse(_sampleStoryHtml);
    final p1 = doc.blocks[1]; // has 1 footnote at end
    final p2 = doc.blocks[2]; // indentFirstLine == true

    final fnOffset = p1.footnoteRefs.first.offset;
    expect(plainOffsetToSpanOffset(p1, fnOffset - 1), fnOffset - 1);
    expect(plainOffsetToSpanOffset(p1, fnOffset), fnOffset + 1);
    expect(spanOffsetToPlainOffset(p1, fnOffset + 1), fnOffset);

    expect(plainOffsetToSpanOffset(p2, 4), 6);
    expect(spanOffsetToPlainOffset(p2, 6), 4);

    expect(ReaderOverlaySvgs.offlineDownload, contains('M4 17v2'));
    expect(ReaderOverlaySvgs.offlineSaved, contains('r="9"'));
    expect(ReaderOverlaySvgs.noteIcon, contains('M21 15a2'));
  });

  testWidgets(
      'Long-pressing prose reveals AsbSelectionHandle + ReaderSelectionPill and opens 1:1 QuoteCardSheet',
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

    final proseFinder = find.textContaining('راحت بنشین', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSelectionPill), findsOneWidget);
    expect(find.byType(AsbSelectionHandle), findsNWidgets(2));

    await tester.tap(find.byTooltip('اشتراک‌گذاری نقل‌قول'));
    await tester.pumpAndSettle();

    expect(find.byType(QuoteCardSheet), findsOneWidget);
    expect(find.text('اشتراک‌گذاری'), findsOneWidget);
  });

  testWidgets('Closing ReaderScreen resets readerImmersiveProvider safely without lifecycle assertions',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: Consumer(
          builder: (context, ref, _) {
            final isImmersive = ref.watch(readerImmersiveProvider);
            return MaterialApp(
              theme: AsbTheme.light(),
              home: Scaffold(
                body: Builder(
                  builder: (navCtx) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('immersive:$isImmersive'),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.of(navCtx).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const ReaderScreen(
                                  slug: 'dont-look-behind-you',
                                  initialHtmlOverride: _sampleStoryHtml,
                                ),
                              ),
                            );
                          },
                          child: const Text('باز کردن'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('immersive:false'), findsOneWidget);

    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();

    // Tap prose to reveal bars, then tap exit button
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خروج از حالت مطالعه'));
    await tester.pumpAndSettle();

    expect(find.text('immersive:false'), findsOneWidget);
  });
}
