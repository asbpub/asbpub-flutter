import 'dart:io';

import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_paginator.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_selectable_paragraph.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadRealFont(String family, String assetPath) async {
  final loader = FontLoader(family);
  final bytes = File(assetPath).readAsBytesSync();
  loader.addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const exitWestKebab =
      'کمی آن‌طرف‌تر، در پس ردیف بعدی آلونک‌ها، کسی داشت روی آتش چیزی می‌پخت. می‌توانستند رد باریک دود را در هوا ببینند و بوی غذا به دماغشان می‌خورد. بوی کباب نبود. شاید سیب‌زمینی شیرین بود؛ یا شاید هم موز پختنی.';
  const exitWestJealousy =
      'البته که حسادت هم گه‌گدار در آلونکشان سرک می‌کشید؛ و این زوج که تاروپود پیوندشان داشت از هم گسسته می‌شد با هم بگومگو هم می‌کردند، اما در بیش‌تر مواقع فضای بیش‌تری به یک‌دیگر می‌دادند؛ فرایندی که از مدت‌ها پیش کلید خورده بود. و اگرچه در این جدایی رنگی از اندوه و هراس به چشم می‌خورد، اما رهایی سبکی هم در آن نهفته بود؛ و زور رهایی می‌چربید.';

  setUpAll(() async {
    await _loadRealFont('Vazirmatn', 'assets/fonts/Vazirmatn-Regular.ttf');
    await _loadRealFont('Arad', 'assets/fonts/Arad-Regular.ttf');
    await _loadRealFont('Lotus', 'assets/fonts/IRLotus.ttf');
    await _loadRealFont('Nazanin', 'assets/fonts/IRNazanin.ttf');
  });

  testWidgets(
    'All 4 real fonts (Vazirmatn, Arad, Lotus, Nazanin) flush-justify mid-paragraph cuts on mobile & desktop with zero extra lines or lost text',
    (tester) async {
      final doc = ParsedReaderDocument(
        blocks: [
          for (var i = 0; i < 6; i++)
            ReaderBlock(
              id: 'p-fill-$i',
              type: ReaderBlockType.paragraph,
              plainText: exitWestJealousy,
              indentFirstLine: true,
            ),
          const ReaderBlock(
            id: 'p-kebab',
            type: ReaderBlockType.paragraph,
            plainText: exitWestKebab,
            indentFirstLine: true,
          ),
        ],
        footnotes: const [],
        toc: const [],
      );

      var checkedCuts = 0;
      for (final font in ReaderFontKind.values) {
        for (final width in [350.0, 620.0]) {
          final isMobile = width < 500.0;
          final settings = ReaderSettings(
            font: font,
            fontSize: 18.0,
            lineHeight: 1.0,
          );
          final pages = ReaderPaginator.paginate(
            doc: doc,
            pageWidth: width,
            pageHeight: isMobile ? 540.0 : 520.0,
            settings: settings,
            isMobile: isMobile,
            theme: ReaderThemeKind.dark,
          );

          // Verify zero text loss across concatenated slices for every block
          for (var bi = 0; bi < doc.blocks.length; bi++) {
            final joined = StringBuffer();
            for (final pg in pages) {
              for (final e in pg.entries) {
                if (e.blockIndex == bi && e.block != null) {
                  joined.write(e.block!.plainText);
                }
              }
            }
            expect(
              joined.toString(),
              doc.blocks[bi].plainText,
              reason: 'Text lost for ${font.name} w=$width block=$bi',
            );
          }

          // Render every non-tail cut slice with ReaderSelectableParagraph
          for (final pg in pages) {
            for (final entry in pg.entries) {
              if (entry.kind != ReaderPageEntryKind.blockSlice ||
                  entry.block == null ||
                  entry.isTail) {
                continue;
              }
              expect(entry.lineCount, greaterThan(0),
                  reason: '${font.name} w=$width p${pg.pageIndex} missing lineCount');

              final key = GlobalKey();
              final effSize = font.effectiveFontSize(18.0, isMobile: isMobile);
              final effHeight = font.effectiveLineHeight(1.0, isMobile: isMobile);

              await tester.pumpWidget(
                MaterialApp(
                  home: Scaffold(
                    body: Directionality(
                      textDirection: TextDirection.rtl,
                      child: SizedBox(
                        width: width,
                        child: ReaderSelectableParagraph(
                          block: entry.block!,
                          richTextKey: key,
                          selectionSlice: null,
                          hasActiveSelection: false,
                          gutterWidth: 0,
                          indentWidth: isMobile ? 24.0 : 40.0,
                          baseStyle: TextStyle(
                            fontFamily: font.fontFamily,
                            fontSize: effSize,
                            height: effHeight,
                            color: Colors.white,
                          ),
                          theme: ReaderThemeKind.dark,
                          highlights: const [],
                          notes: const [],
                          hasBookmark: false,
                          justifyLastLine: true,
                          justifyMaxLines: entry.lineCount,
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
              );
              await tester.pump();

              final ro = key.currentContext!.findRenderObject()! as RenderParagraph;
              final boxes = ro.getBoxesForSelection(
                TextSelection(
                  baseOffset: plainOffsetToSpanOffset(entry.block!, 0),
                  extentOffset: plainOffsetToSpanOffset(
                    entry.block!,
                    entry.block!.plainText.length,
                  ),
                ),
              );
              expect(boxes, isNotEmpty);

              // Group real glyph boxes (skip 1px indent WidgetSpan) into visual lines by top Y
              final lineLefts = <double>[];
              final lineRights = <double>[];
              final lineTops = <double>[];
              for (final b in boxes) {
                if ((b.right - b.left).abs() < 0.2) continue;
                if ((b.bottom - b.top).abs() < 4.0) continue;
                var idx = -1;
                for (var li = 0; li < lineTops.length; li++) {
                  if ((lineTops[li] - b.top).abs() < 6.0) {
                    idx = li;
                    break;
                  }
                }
                if (idx == -1) {
                  lineTops.add(b.top);
                  lineLefts.add(b.left);
                  lineRights.add(b.right);
                } else {
                  if (b.left < lineLefts[idx]) lineLefts[idx] = b.left;
                  if (b.right > lineRights[idx]) lineRights[idx] = b.right;
                }
              }

              // Check rendered height stays bounded to entry.lineCount and last visible line is flush justified
              expect(
                ro.size.height,
                lessThanOrEqualTo(entry.lineCount * effSize * effHeight * 1.15),
                reason:
                    '${font.name} w=$width p${pg.pageIndex} height overflowed lineCount=${entry.lineCount} (h=${ro.size.height})',
              );
              final lastIdx = lineTops.length - 1;
              final lastLineSpanW = lineRights[lastIdx] - lineLefts[lastIdx];
              final indentOnLastLine = (lastIdx == 0 &&
                      entry.block!.indentFirstLine &&
                      entry.block!.type == ReaderBlockType.paragraph)
                  ? (isMobile ? 24.0 : 40.0)
                  : 0.0;
              final expectedMinW = width - indentOnLastLine - 4.0;
              expect(
                lineTops.length,
                lessThanOrEqualTo(entry.lineCount),
                reason:
                    '${font.name} w=$width p${pg.pageIndex} overflowed lineCount=${entry.lineCount} (got ${lineTops.length})',
              );
              expect(
                lastLineSpanW,
                greaterThanOrEqualTo(expectedMinW),
                reason:
                    '${font.name} w=$width p${pg.pageIndex} last line NOT flush justified: ${lastLineSpanW.toStringAsFixed(1)}/$expectedMinW (indent=$indentOnLastLine)',
              );
              checkedCuts++;
            }
          }
          // ignore: avoid_print
          print('OK ${font.name} w=$width (cuts checked so far: $checkedCuts)');
        }
      }
      expect(checkedCuts, greaterThanOrEqualTo(6),
          reason: 'Expected mid-paragraph cuts across all 4 fonts & widths');
    },
  );

  testWidgets(
    'Horizontal mobile selection drag never jumps to off-screen neighbor page paragraphs',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'asb_reader_nav_mode': 'horizontal',
        'asb_reader_font': 'vazirmatn',
        'asb_reader_size': 18.0,
      });
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final htmlBuf = StringBuffer('<div id="book">');
      for (var i = 0; i < 12; i++) {
        htmlBuf.write('<p id="p-$i">$exitWestJealousy</p>');
      }
      htmlBuf.write('</div>');

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: ReaderScreen(
                slug: 'exit-west-sel-test',
                initialHtmlOverride: htmlBuf.toString(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Swipe RTL left-to-right-content (drag right) to move from Cover (page 0) to Prose (page 1)
      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await tester.pumpAndSettle();

      final firstProse = find.byType(ReaderSelectableParagraph).first;
      expect(firstProse, findsOneWidget);
      final pBox = tester.getRect(firstProse);
      // Long-press right side of the first visible line
      await tester.longPressAt(Offset(pBox.right - 60, pBox.top + 18));
      await tester.pumpAndSettle();

      final endHandle = find.byType(AsbSelectionHandle).last;
      expect(find.byType(AsbSelectionHandle), findsNWidgets(2));
      final handleStartRect = tester.getRect(endHandle);

      // Drag end handle horizontally leftward along the same line (where off-screen page 2 sits at identical Y!)
      final gesture = await tester.startGesture(handleStartRect.center);
      await gesture.moveBy(const Offset(-140, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-40, 0));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      // Handles must remain within the visible horizontal viewport and not jump across the full screen bottom
      final afterHandles = tester.widgetList<AsbSelectionHandle>(find.byType(AsbSelectionHandle));
      expect(afterHandles.length, 2);
      final rects = [
        tester.getRect(find.byType(AsbSelectionHandle).first),
        tester.getRect(find.byType(AsbSelectionHandle).last),
      ];
      for (final r in rects) {
        expect(r.center.dx, greaterThanOrEqualTo(0.0));
        expect(r.center.dx, lessThanOrEqualTo(412.0));
        // Must stay near the top half where we dragged, NOT jump to bottom of page!
        expect(r.center.dy, lessThan(420.0));
      }
    },
  );
}
