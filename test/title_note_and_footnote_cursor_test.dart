import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_selectable_paragraph.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/shared/widgets/asb_footnote_popover.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleMarkdownTitleNote =
      'عنوان اصلی داستان، *On a Clear Day You Can See All the Way to Conspiracy*، بازی با نام نمایش‌نامه‌ی موزیکال (۱۹۶۵) و فیلم معروف *On a Clear Day You Can See Forever* (*در یک روز صاف می‌توان تا ابدیت را دید*، ۱۹۷۰) است.';

  test('ReaderHtmlParser keeps fn-title unnumbered at 0 and starts body notes at 1', () {
    const html = '''
<p id="p-1"><em>ابرفضا<sup id="fnref-1"><a class="footnote-ref" data-tooltip="Hyperspace" href="#fn-1">۱</a></sup> وجود دارد.</em></p>
<p id="p-2">متن دوم<sup id="fnref-2"><a class="footnote-ref" data-tooltip="یادداشت دوم" href="#fn-2">۲</a></sup>.</p>
<div class="footnote"><h3>پانویس‌ها</h3><hr/>
<ol>
<li class="title-note" dir="rtl" id="fn-title"><p>عنوان داستان، <em>On a Clear Day</em> است.</p></li>
<li dir="rtl" id="fn-1"><p>Hyperspace: فضای فرضی.<a class="footnote-backref" href="#fnref-1">↩</a></p></li>
<li dir="rtl" id="fn-2"><p>یادداشت دوم.<a class="footnote-backref" href="#fnref-2">↩</a></p></li>
</ol>
</div>
''';

    final parsed = ReaderHtmlParser.parse(html);
    expect(parsed.footnotes.length, 3);
    expect(parsed.footnotes[0].isTitleNote, isTrue);
    expect(parsed.footnotes[0].id, 'fn-title');
    expect(parsed.footnotes[0].number, 0);
    expect(parsed.footnotes[0].inlineSpans.any((s) => s.italic), isTrue);

    expect(parsed.footnotes[1].isTitleNote, isFalse);
    expect(parsed.footnotes[1].id, 'fn-1');
    expect(parsed.footnotes[1].number, 1);

    expect(parsed.footnotes[2].isTitleNote, isFalse);
    expect(parsed.footnotes[2].id, 'fn-2');
    expect(parsed.footnotes[2].number, 2);

    expect(parsed.blocks[0].footnoteRefs.first.number, 1);
    expect(parsed.blocks[1].footnoteRefs.first.number, 2);
  });

  test('ReaderHtmlParser.parseTitleNote handles markdown and HTML italics cleanly', () {
    final fromMd = ReaderHtmlParser.parseTitleNote(sampleMarkdownTitleNote);
    expect(fromMd.isTitleNote, isTrue);
    expect(fromMd.number, 0);
    expect(fromMd.id, 'fn-title');
    expect(fromMd.text.contains('*'), isFalse);
    expect(fromMd.inlineSpans.where((s) => s.italic).length, 3);

    final fromHtml = ReaderHtmlParser.parseTitleNote(
      'عنوان داستان، <em>On a Clear Day</em> و <strong>مهم</strong> است.',
    );
    expect(fromHtml.text.contains('<'), isFalse);
    expect(fromHtml.inlineSpans.any((s) => s.italic), isTrue);
    expect(fromHtml.inlineSpans.any((s) => s.bold), isTrue);
  });

  test('ReaderHtmlParser keeps title-note when sample is locked and drops unreferenced paid notes', () {
    const html = '''
<p id="p-1">بخش رایگان<sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup>.</p>
<div class="footnote"><h3>پانویس‌ها</h3>
<ol>
<li class="title-note" dir="rtl" id="fn-title"><p>یادداشت عنوان.</p></li>
<li dir="rtl" id="fn-1"><p>یادداشت اول.</p></li>
<li dir="rtl" id="fn-2"><p>یادداشت قفل‌شده.</p></li>
</ol>
</div>
''';

    final parsed = ReaderHtmlParser.parse(html, isSampleLocked: true);
    expect(parsed.footnotes.map((f) => f.id).toList(), ['fn-title', 'fn-1']);
  });

  testWidgets('AsbTitleWithNote shows clickable star and popover hides number for title note', (tester) async {
    final popover = AsbFootnotePopoverController();
    addTearDown(popover.dismiss);
    final titleNote = ReaderHtmlParser.parseTitleNote(sampleMarkdownTitleNote);
    const bodyNote = ReaderFootnote(
      number: 1,
      id: 'fn-1',
      text: 'Hyperspace: فضای فرضی.',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: Builder(
                builder: (ctx) => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AsbTitleWithNote(
                      title: 'اف‌تی‌اِی',
                      titleNote: sampleMarkdownTitleNote,
                      style: const TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                      onTapNote: (starCtx) => popover.toggle(
                        context: ctx,
                        anchorContext: starCtx,
                        note: titleNote,
                        totalCount: 17,
                        numberedCount: 16,
                        onOpenIndex: () {},
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => popover.toggle(
                        context: ctx,
                        anchorRect: const Rect.fromLTWH(100, 300, 20, 20),
                        note: bodyNote,
                        totalCount: 17,
                        numberedCount: 16,
                        onOpenIndex: () {},
                      ),
                      child: const Text('باز کردن پانویس ۱'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final starMouseRegion = tester.widget<MouseRegion>(
      find.ancestor(
        of: find.text('*'),
        matching: find.byType(MouseRegion),
      ).first,
    );
    expect(starMouseRegion.cursor, SystemMouseCursors.click);

    await tester.tap(find.text('*'));
    await tester.pumpAndSettle();

    expect(find.text('پانویس'), findsOneWidget);
    expect(find.text('فهرست پانویس‌ها'), findsOneWidget);
    expect(find.textContaining('از ۱۶'), findsNothing);
    expect(find.textContaining('از ۱۷'), findsNothing);

    // Dismiss the open title-note overlay first so the button underneath receives the tap.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(find.text('باز کردن پانویس ۱'));
    await tester.pumpAndSettle();

    expect(find.text('پانویس ۱ از ۱۶'), findsOneWidget);
  });

  testWidgets('ReaderSelectableParagraph switches cursor to click over footnote ref on desktop hover', (tester) async {
    final richTextKey = GlobalKey();
    const text = 'ابرفضا وجود دارد. در این مورد شکی نیست.';
    const fnRef = ReaderFootnoteRef(number: 1, id: 'fn-1', offset: 6);
    const block = ReaderBlock(
      id: 'p-1',
      type: ReaderBlockType.paragraph,
      plainText: text,
      footnoteRefs: [fnRef],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 420,
                child: ReaderSelectableParagraph(
                  block: block,
                  richTextKey: richTextKey,
                  selectionSlice: null,
                  hasActiveSelection: false,
                  gutterWidth: 0,
                  indentWidth: 0,
                  baseStyle: const TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 18,
                    height: 2.0,
                    color: Colors.white,
                  ),
                  theme: ReaderThemeKind.dark,
                  highlights: const [],
                  notes: const [],
                  hasBookmark: false,
                  onTapProse: () {},
                  onLongPressAt: (_) {},
                  onTapHighlight: (_) {},
                  onTapNote: (_) {},
                  onTapBookmarkRibbon: () {},
                  onTapFootnoteRef: (_, _) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final range = footnoteSpanRange(block, fnRef);
    final digitStart = (range.start + 2).clamp(0, range.end);
    final digitEnd = (range.end - 1).clamp(digitStart, range.end);
    final rp = richTextKey.currentContext!.findRenderObject() as RenderParagraph;
    final boxes = rp.getBoxesForSelection(
      TextSelection(baseOffset: digitStart, extentOffset: digitEnd),
    );
    expect(boxes, isNotEmpty);
    final fnGlobalCenter = rp.localToGlobal(boxes.first.toRect().center);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(fnGlobalCenter);
    await tester.pump();

    MouseRegion proseMouseRegion() => tester.widget<MouseRegion>(
          find.ancestor(
            of: find.byKey(richTextKey),
            matching: find.byType(MouseRegion),
          ).first,
        );

    expect(proseMouseRegion().cursor, SystemMouseCursors.click);

    final plainBoxes = rp.getBoxesForSelection(
      const TextSelection(baseOffset: 0, extentOffset: 4),
    );
    final plainGlobal = rp.localToGlobal(plainBoxes.first.toRect().center);
    await gesture.moveTo(plainGlobal);
    await tester.pump();

    expect(proseMouseRegion().cursor, SystemMouseCursors.text);
  });

  test('ReaderHtmlParser deduplicates multiple footnote blocks on unlocked paid works', () {
    const html = '''
<h2>یادداشت نویسنده</h2>
<p id="p-1">بخش اول<sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup>.</p>
<div class="footnote"><h3>پانویس‌ها</h3><ol>
<li class="title-note" dir="rtl" id="fn-title"><p>یادداشت عنوان.</p></li>
<li dir="rtl" id="fn-1"><p>Mike Colavito</p></li>
</ol></div>
<p id="p-2">بخش دوم<sup id="fnref-2"><a class="footnote-ref" href="#fn-2">۲</a></sup>.</p>
<div class="footnote"><h3>پانویس‌ها</h3><ol>
<li class="title-note" dir="rtl" id="fn-title"><p>یادداشت عنوان.</p></li>
<li dir="rtl" id="fn-1"><p>Mike Colavito</p></li>
<li dir="rtl" id="fn-2"><p>اصطلاح <em>Star Trek</em>.</p></li>
</ol></div>
''';

    final parsed = ReaderHtmlParser.parse(html);
    expect(parsed.footnotes.length, 3);
    expect(parsed.footnotes[0].id, 'fn-title');
    expect(parsed.footnotes[0].isTitleNote, isTrue);
    expect(parsed.footnotes[0].number, 0);
    expect(parsed.footnotes[1].id, 'fn-1');
    expect(parsed.footnotes[1].number, 1);
    expect(parsed.footnotes[2].id, 'fn-2');
    expect(parsed.footnotes[2].number, 2);
    expect(parsed.footnotes[2].inlineSpans.any((s) => s.italic), isTrue);

    expect(
      parsed.blocks.where((b) => b.type == ReaderBlockType.listItem),
      isEmpty,
    );
    expect(
      parsed.toc.where((e) => e.title.contains('پانویس')).length,
      1,
    );
  });
}
