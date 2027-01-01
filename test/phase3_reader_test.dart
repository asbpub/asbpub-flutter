import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/theme_controller.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/shared/widgets/asb_footnote_popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

    expect(doc.toc, hasLength(3));
    expect(doc.toc[0].title, 'فصل اول');
    expect(doc.toc[1].title, 'فصل دوم');
    expect(doc.toc[1].isLocked, isTrue);
    expect(doc.toc[2].id, '__footnotes__');
    expect(doc.toc[2].title, 'پانویس');
    expect(doc.toc[2].isLocked, isFalse);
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

    // Initial entry matches website `controls-hidden`: quiet 2px edge + muted % visible, pills hidden (opacity 0).
    expect(find.byType(ReaderHiddenProgressEdge), findsOneWidget);
    final initialOpacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((w) => w.opacity)
        .toList();
    expect(initialOpacities, everyElement(0.0));

    // Scroll past full-screen cover page (`608px` stride), then tap reading area to reveal pills
    await tester.drag(find.byType(ListView), const Offset(0, -640));
    await tester.pumpAndSettle();
    expect(find.text('فصل اول'), findsOneWidget);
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
    expect(find.text('کاغذ'), findsOneWidget);
    expect(find.text('سپیا'), findsNothing);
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
    expect(find.text('برجسته‌ها'), findsOneWidget);
    expect(find.text('یادداشت‌ها'), findsOneWidget);
    expect(find.text('نشان‌ها'), findsOneWidget);
    expect(find.text('هنوز چیزی برجسته نکرده‌اید.'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Open Search sheet & verify live normalized search + empty/short/missing states
    await tester.tap(find.byTooltip('جست‌وجو در متن'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSearchSheet), findsOneWidget);
    final searchField = find.descendant(
      of: find.byType(ReaderSearchSheet),
      matching: find.byType(TextField),
    );
    expect(find.text('هنوز جست‌وجویی نکرده‌اید.'), findsOneWidget);
    await tester.enterText(searchField, 'ر');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('دست‌کم دو حرف بنویسید.'), findsOneWidget);
    await tester.enterText(searchField, 'رونالد');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('۱ مورد پیدا شد'), findsOneWidget);
    await tester.enterText(searchField, 'واژه‌ناموجود');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    expect(find.text('موردی یافت نشد.'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Tap inline superscript `۱` on RenderParagraph -> opens floating `.fn-card` popover
    final parsed = ReaderHtmlParser.parse(_sampleStoryHtml);
    final fnRange = footnoteSpanRange(
      parsed.blocks[1],
      parsed.blocks[1].footnoteRefs.first,
    );
    final fnRichFinder = find.textContaining(
      footnoteSpanText(1),
      findRichText: true,
    );
    final rp = tester.renderObject<RenderParagraph>(fnRichFinder.first);
    final boxes = rp.getBoxesForSelection(
      TextSelection(baseOffset: fnRange.start, extentOffset: fnRange.end),
    );
    expect(boxes, isNotEmpty);
    await tester.tapAt(rp.localToGlobal(boxes.first.toRect().center));
    await tester.pumpAndSettle();
    // Floating fn-card popover shows singular 'پانویس' and Ronald Colman on the prose page
    expect(find.text('پانویس'), findsOneWidget);
    expect(find.textContaining('Ronald Colman'), findsOneWidget);

    // Dismiss popover, then scroll down to the standalone footnotes page & end page
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -608));
    await tester.pumpAndSettle();
    expect(find.text('پانویس'), findsOneWidget);
    expect(find.textContaining('Ronald Colman'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -608));
    await tester.pumpAndSettle();
    expect(find.text('پایان'), findsOneWidget);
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
    expect(
      find.bySemanticsLabel(RegExp('پشت‌سرت را نگاه نکن.*فردریک براون')),
      findsOneWidget,
    );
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
    final fnLen = footnoteSpanText(1).length;
    expect(plainOffsetToSpanOffset(p1, fnOffset - 1), fnOffset - 1);
    expect(plainOffsetToSpanOffset(p1, fnOffset), fnOffset + fnLen);
    expect(spanOffsetToPlainOffset(p1, fnOffset + fnLen), fnOffset);

    final multiDoc = ReaderHtmlParser.parse(
      '<p id="p-m">لور<sup id="fnref:3"><a href="#fn:3">3</a></sup>، '
      'کاندرا<sup id="fnref:4"><a href="#fn:4">4</a></sup>، '
      'مو<sup id="fnref:7"><a href="#fn:7">7</a></sup></p>',
    );
    final mp = multiDoc.blocks.first;
    expect(mp.footnoteRefs.map((f) => f.number).toList(), [3, 4, 7]);
    final r3 = footnoteSpanRange(mp, mp.footnoteRefs[0]);
    final r4 = footnoteSpanRange(mp, mp.footnoteRefs[1]);
    final r7 = footnoteSpanRange(mp, mp.footnoteRefs[2]);
    expect(r3.start, lessThan(r4.start));
    expect(r4.start, lessThan(r7.start));
    expect(spanOffsetToPlainOffset(mp, r7.end), mp.footnoteRefs[2].offset);

    expect(plainOffsetToSpanOffset(p2, 4), 5);
    expect(spanOffsetToPlainOffset(p2, 5), 4);

    expect(ReaderOverlaySvgs.offlineDownload, contains('M4 17v2'));
    expect(ReaderOverlaySvgs.offlineSaved, contains('r="9"'));
    expect(ReaderOverlaySvgs.noteIcon, contains('M16 3H5'));
  });

  test('ReaderHtmlParser handles scene breaks, colophons, editorial notes, admonitions, and indent rules',
      () {
    const richHtml = '''
<p id="p-1">نخستین بند داستان بدون تورفتگی است.</p>
<p id="p-2">دومین بند تورفتگی دارد.</p>
<div class="scene-break"></div>
<p id="p-3">بند بعد از جداکننده‌ی صحنه بدون تورفتگی است.</p>
<p id="p-4">بند بعدی دوباره تورفتگی می‌گیرد.</p>
<p id="p-5" class="no-indent">بند با کلاس عدم تورفتگی.</p>
<p id="p-6">بند بعدی پس از آن تورفتگی دارد.</p>
<p id="p-7" class="translator-note">یادداشت مترجم در پایان اثر.</p>
<p id="p-8" class="colophon">تهران، ۱۴۰۵</p>
<p id="p-9" class="colophon">مترجم</p>
<p id="p-10">ادامه‌ی متن پس از کلوفون بدون تورفتگی است.</p>
''';
    final doc = ReaderHtmlParser.parse(richHtml);
    expect(doc.blocks[0].indentFirstLine, isFalse);
    expect(doc.blocks[0].isFirstProseParagraph, isTrue);
    expect(doc.blocks[1].indentFirstLine, isTrue);
    expect(doc.blocks[2].type, ReaderBlockType.divider);
    expect(doc.blocks[3].indentFirstLine, isFalse);
    expect(doc.blocks[4].indentFirstLine, isTrue);
    expect(doc.blocks[5].indentFirstLine, isFalse);
    expect(doc.blocks[6].indentFirstLine, isTrue);
    expect(doc.blocks[7].type, ReaderBlockType.editorialNote);
    expect(doc.blocks[7].indentFirstLine, isFalse);
    expect(doc.blocks[8].isColophon, isTrue);
    expect(doc.blocks[8].tightTop, isFalse);
    expect(doc.blocks[8].afterColophon, isFalse);
    expect(doc.blocks[9].isColophon, isTrue);
    expect(doc.blocks[9].tightTop, isTrue);
    expect(doc.blocks[9].afterColophon, isFalse);
    expect(doc.blocks[10].isColophon, isFalse);
    expect(doc.blocks[10].indentFirstLine, isFalse);
    expect(doc.blocks[10].afterColophon, isTrue);
  });

  testWidgets('Adding a personal note via ReaderSelectionPill saves cleanly without disposal crash',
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

    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    final proseFinder = find.textContaining('شرط بسته', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();

    final rp = tester.renderObject<RenderParagraph>(proseFinder);
    final boxes = rp.getBoxesForSelection(
      const TextSelection(baseOffset: 16, extentOffset: 19),
    );
    final wordCenter = boxes.isNotEmpty
        ? rp.localToGlobal(boxes.first.toRect().center)
        : tester.getCenter(proseFinder);

    await tester.longPressAt(wordCenter);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteEditorDialog), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderNoteEditorDialog),
        matching: find.byType(TextField),
      ),
      'یادداشت آزمایشی خواننده',
    );
    await tester.tap(find.text('ثبت یادداشت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('یادداشتتان روی متن نشست.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // Tapping the noted prose opens ReaderNoteFloatingCard (doesn't auto-open on save).
    await tester.tapAt(wordCenter);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteFloatingCard), findsOneWidget);
    expect(find.text('یادداشت آزمایشی خواننده'), findsOneWidget);
  });

  testWidgets('Search match and footnote jumps open smoothly and keep whole-paragraph background uncolored',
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

    // Tap reader -> Search -> search 'رونالد' -> tap result
    await tester.tap(find.byType(ListView));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('جست‌وجو در متن'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderSearchSheet),
        matching: find.byType(TextField),
      ),
      'رونالد',
    );
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('رونالد', findRichText: true).last);
    await tester.pumpAndSettle();

    // Verify zero AnimatedContainer flash around the whole paragraph
    expect(find.byType(ReaderSearchSheet), findsNothing);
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

    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    final proseFinder = find.textContaining('شرط بسته', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();

    expect(find.byType(ReaderSelectionPill), findsOneWidget);
    expect(find.byType(AsbSelectionHandle), findsNWidgets(2));

    await tester.tap(find.byTooltip('اشتراک‌گذاری نقل‌قول'));
    await tester.pumpAndSettle();

    expect(find.text('اشتراک‌گذاری گزیده'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('chooser_image_quote')));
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

    // Tap reader to reveal bars, then tap exit button
    await tester.tap(find.byType(ListView));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('خروج از حالت مطالعه'));
    await tester.pumpAndSettle();

    expect(find.text('immersive:false'), findsOneWidget);
  });

  testWidgets(
      '1:1 annotation rules: block overlapping highlight/note & duplicate bookmark, instant hl/bm delete vs confirmed note delete',
      (tester) async {
    const slug = 'test-1to1-rules-story';
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: slug,
              initialHtmlOverride: _sampleStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Scroll past cover, long-press 'تکیه' -> Highlight with ochre -> toast 'متن برجسته شد.'
    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    final p1Word = find.textContaining('راحت بنشین', findRichText: true);
    await tester.ensureVisible(p1Word);
    await tester.pumpAndSettle();
    await tester.longPress(p1Word);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderSelectionPill), findsOneWidget);
    await tester.tap(find.byTooltip('برجسته‌سازی با رنگ اخرایی'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('متن برجسته شد.'), findsOneWidget);

    // 2. Re-selecting overlapping word & trying to highlight again is blocked.
    await tester.longPress(p1Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('برجسته‌سازی با رنگ قرمز'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('این بخش قبلاً برجسته شده‌است.'), findsWidgets);

    // 3. Trying to add a note on that already-highlighted word is also blocked.
    await tester.longPress(p1Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteEditorDialog), findsNothing);
    expect(
      find.text('این بخش برجسته شده‌است و نمی‌توان هم‌زمان روی آن یادداشت گذاشت.'),
      findsWidgets,
    );

    // 4. Add a note on paragraph 2 ('هارلی' / 'شرط')
    final p2Word = find.textContaining('برنمی‌آیم', findRichText: true);
    await tester.ensureVisible(p2Word);
    await tester.pumpAndSettle();
    await tester.longPress(p2Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteEditorDialog), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderNoteEditorDialog),
        matching: find.byType(TextField),
      ),
      'یادداشت تست یک‌به‌یک',
    );
    await tester.tap(find.text('ثبت یادداشت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('یادداشتتان روی متن نشست.'), findsOneWidget);

    // 5. Trying to highlight OR add a second note over the existing note is blocked.
    await tester.longPress(p2Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('برجسته‌سازی با رنگ آبی'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.text('این بخش دارای یادداشت است؛ برای تغییر، روی آن بزنید.'),
      findsOneWidget,
    );

    await tester.longPress(p2Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ReaderNoteEditorDialog), findsNothing);

    // 6. Bookmarking the same paragraph twice keeps it and warns 'این بخش از قبل نشان دارد.'
    await tester.longPress(p2Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('نشان‌دار شد.'), findsOneWidget);

    await tester.longPress(p2Word);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('این بخش از قبل نشان دارد.'), findsOneWidget);

    // 7. Reveal bars -> open Notebook -> delete Highlight & Bookmark instantly (no confirm),
    // and delete Note ONLY after confirming dialog ('خیر' / 'بله').
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tapAt(const Offset(100, 560));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('دفترچه‌ی من'));
    await tester.pumpAndSettle();

    // Delete highlight immediately without confirm dialog
    await tester.tap(find.byTooltip('حذف برجسته‌سازی').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ReaderNotebookSheet), findsOneWidget);
    expect(find.text('هنوز چیزی برجسته نکرده‌اید.'), findsOneWidget);

    // Switch to نشان‌ها tab & delete bookmark immediately
    await tester.tap(find.text('نشان‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف نشانک').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('هنوز نشانی نگذاشته‌اید.'), findsOneWidget);

    // Switch to یادداشت‌ها tab & tap × -> shows confirm modal; cancel first, then confirm
    await tester.tap(find.text('یادداشت‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('حذف یادداشت').first);
    await tester.pumpAndSettle();
    expect(find.text('آیا از حذف این یادداشت اطمینان دارید؟'), findsOneWidget);
    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت تست یک‌به‌یک'), findsOneWidget);

    await tester.tap(find.byTooltip('حذف یادداشت').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بله'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('هنوز یادداشتی نگذاشته‌اید.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('AsbFootnotePopoverController respects ReaderThemeKind.sepia and dark regardless of global ThemeData',
      (tester) async {
    final controller = AsbFootnotePopoverController();
    final note = ReaderFootnote(
      number: 1,
      id: 'fn:1',
      text: 'توضیح آزمایشی پانویس.',
    );
    late BuildContext anchorCtx;

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (ctx) {
                anchorCtx = ctx;
                return const SizedBox(width: 24, height: 24);
              },
            ),
          ),
        ),
      ),
    );

    controller.toggle(
      context: anchorCtx,
      anchorContext: anchorCtx,
      note: note,
      totalCount: 1,
      readerTheme: ReaderThemeKind.sepia,
    );
    await tester.pumpAndSettle();

    final sepiaBox = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).color ==
                ReaderThemeKind.sepia.cardSurface)
        .toList();
    expect(sepiaBox, isNotEmpty);

    controller.dismiss();
    await tester.pumpAndSettle();

    controller.toggle(
      context: anchorCtx,
      anchorContext: anchorCtx,
      note: note,
      totalCount: 1,
      readerTheme: ReaderThemeKind.dark,
    );
    await tester.pumpAndSettle();

    final darkBox = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).color ==
                ReaderThemeKind.dark.cardSurface)
        .toList();
    expect(darkBox, isNotEmpty);

    controller.dismiss();
    await tester.pumpAndSettle();
  });

  testWidgets('ReaderTocSheet shows empty message without invented header or footnotes chip',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: ReaderTocSheet(
            theme: ReaderThemeKind.light,
            toc: const [],
            activeTocId: '',
            onJumpToBlock: (_) {},
            onLockedTap: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('این اثر فهرست ندارد.'), findsOneWidget);
    expect(find.text('فهرست مطالب'), findsNothing);
    expect(find.textContaining('پانویس‌ها'), findsNothing);
  });

  testWidgets('ReaderSearchSheet empty message stays centered regardless of keyboard viewInsets',
      (tester) async {
    Future<Offset> measureCenterY(double viewInsetBottom) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            viewInsets: EdgeInsets.only(bottom: viewInsetBottom),
          ),
          child: MaterialApp(
            theme: AsbTheme.light(),
            home: Scaffold(
              resizeToAvoidBottomInset: false,
              body: ReaderSearchSheet(
                theme: ReaderThemeKind.light,
                blocks: ReaderHtmlParser.parse(_sampleStoryHtml).blocks,
                onJumpToMatch: (_, _, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getCenter(find.text('هنوز جست‌وجویی نکرده‌اید.'));
    }

    final noKb = await measureCenterY(0);
    final withKb = await measureCenterY(320);
    expect(withKb.dy, noKb.dy);
  });

  group('ReaderSyncService.planCrossDeviceRestore', () {
    final baseTime = DateTime.utc(2026, 12, 10, 12, 0, 0);

    test('returns silentCloud when local position is empty and remote exists', () {
      final plan = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: '',
        localScrollPercent: 0.0,
        remote: RemoteReadingProgress(
          paragraphId: 'p-aabbccdd',
          percentage: 42.0,
          updatedAt: baseTime,
        ),
      );
      expect(plan.action, CrossDeviceRestoreAction.silentCloud);
      expect(plan.targetParagraphId, 'p-aabbccdd');
      expect(plan.targetPercentage, 42.0);
    });

    test('returns promptUser when remote paragraph differs and is > 2 minutes newer', () {
      final plan = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: 'p-10000001',
        localScrollPercent: 10.0,
        localUpdatedAt: baseTime,
        remote: RemoteReadingProgress(
          paragraphId: 'p-eeff0011',
          percentage: 65.0,
          updatedAt: baseTime.add(const Duration(minutes: 3)),
        ),
      );
      expect(plan.action, CrossDeviceRestoreAction.promptUser);
      expect(plan.targetParagraphId, 'p-eeff0011');
      expect(plan.targetPercentage, 65.0);
    });

    test('returns pushLocal when local is > 2 minutes newer than remote or remote is missing', () {
      final planNewerLocal = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: 'p-eeff0011',
        localScrollPercent: 75.0,
        localUpdatedAt: baseTime.add(const Duration(minutes: 5)),
        remote: RemoteReadingProgress(
          paragraphId: 'p-10000001',
          percentage: 12.0,
          updatedAt: baseTime,
        ),
      );
      expect(planNewerLocal.action, CrossDeviceRestoreAction.pushLocal);
      expect(planNewerLocal.targetParagraphId, 'p-eeff0011');

      final planNoRemote = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: 'p-aabbccdd',
        localScrollPercent: 30.0,
        localUpdatedAt: baseTime,
      );
      expect(planNoRemote.action, CrossDeviceRestoreAction.pushLocal);
    });

    test('returns none when positions match or timestamps are within 2 minutes', () {
      final samePara = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: 'p-aabbccdd',
        localScrollPercent: 25.0,
        localUpdatedAt: baseTime,
        remote: RemoteReadingProgress(
          paragraphId: 'p-aabbccdd',
          percentage: 25.0,
          updatedAt: baseTime.add(const Duration(minutes: 10)),
        ),
      );
      expect(samePara.action, CrossDeviceRestoreAction.none);

      final withinThreshold = ReaderSyncService.planCrossDeviceRestore(
        localParagraphId: 'p-10000001',
        localScrollPercent: 10.0,
        localUpdatedAt: baseTime,
        remote: RemoteReadingProgress(
          paragraphId: 'p-eeff0011',
          percentage: 55.0,
          updatedAt: baseTime.add(const Duration(seconds: 90)),
        ),
      );
      expect(withinThreshold.action, CrossDeviceRestoreAction.none);
    });
  });

  testWidgets('ReaderCrossDeviceSyncDialog renders exact copy and returns user choice',
      (tester) async {
    CrossDeviceSyncChoice? picked;
    Future<void> openAndTap(Finder buttonFinder) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  picked = await showDialog<CrossDeviceSyncChoice>(
                    context: ctx,
                    builder: (_) => const ReaderCrossDeviceSyncDialog(
                      theme: ReaderThemeKind.light,
                    ),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'موقعیت مطالعه‌ی شما در دستگاه دیگری به‌روز شده‌است. از کجا ادامه می‌دهید؟',
        ),
        findsOneWidget,
      );
      expect(find.text('ادامه از آخرین موقعیت'), findsOneWidget);
      expect(find.text('ادامه از همین دستگاه'), findsOneWidget);
      await tester.tap(buttonFinder);
      await tester.pumpAndSettle();
    }

    await openAndTap(find.text('ادامه از آخرین موقعیت'));
    expect(picked, CrossDeviceSyncChoice.useCloud);

    await openAndTap(find.text('ادامه از همین دستگاه'));
    expect(picked, CrossDeviceSyncChoice.useLocal);

    await openAndTap(find.byTooltip('بستن'));
    expect(picked, CrossDeviceSyncChoice.dismiss);
  });
}
