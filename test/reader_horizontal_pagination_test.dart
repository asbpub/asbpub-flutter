import 'package:asbpub_app/features/reader/reader_horizontal_view.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_paginator.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ParsedReaderDocument _sampleDoc({
  int paragraphs = 8,
  int repeatSentence = 8,
  bool withHeading = true,
  bool withFootnotes = false,
}) {
  final sentence =
      'در آن شبِ آرام که باران ریز بر شیشه‌های قدیمی می‌بارید، راوی داستان به آرامی دفترچه‌ی خود را باز کرد و سطرهای ناتمام را دوباره خواند. ';
  final blocks = <ReaderBlock>[];
  if (withHeading) {
    blocks.add(
      const ReaderBlock(
        id: 'h-1',
        type: ReaderBlockType.heading2,
        plainText: 'فصل اول: آغاز سفر',
      ),
    );
  }
  for (var i = 0; i < paragraphs; i++) {
    final text = List.filled(repeatSentence, sentence).join();
    blocks.add(
      ReaderBlock(
        id: 'p-$i',
        type: ReaderBlockType.paragraph,
        plainText: text,
        indentFirstLine: true,
        isFirstProseParagraph: i == 0,
        inlineSpans: [
          const ReaderInlineSpan(start: 5, end: 18, bold: true),
        ],
        footnoteRefs: withFootnotes && i == 0
            ? [
                ReaderFootnoteRef(
                  number: 1,
                  id: 'fn-1',
                  offset: (text.length * 0.7).round(),
                ),
              ]
            : const [],
      ),
    );
  }
  return ParsedReaderDocument(
    blocks: blocks,
    footnotes: withFootnotes
        ? const [
            ReaderFootnote(
              number: 1,
              id: 'fn-1',
              text: 'یادداشت توضیحی شماره‌ی یک.',
            ),
          ]
        : const [],
    toc: withHeading
        ? const [
            ReaderTocEntry(
              id: 'h-1',
              level: 2,
              title: 'فصل اول: آغاز سفر',
              blockIndex: 0,
            ),
          ]
        : const [],
  );
}

void main() {
  testWidgets('Paginator isolates cover on page 0 and loses zero prose text', (
    tester,
  ) async {
    final doc = _sampleDoc(paragraphs: 4, repeatSentence: 6, withFootnotes: true);
    final settings = const ReaderSettings(
      navigationMode: ReaderNavigationMode.horizontal,
    );

    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 420,
      settings: settings,
      isMobile: true,
      theme: ReaderThemeKind.light,
      hasFootnotes: true,
    );

    expect(pages.length, greaterThan(3));
    expect(pages.first.isCover, isTrue);
    expect(pages.first.entries.length, 1);
    expect(pages.first.percent, 0.0);
    expect(pages.last.percent, 100.0);

    // Non-cover pages must never contain cover.
    for (final p in pages.skip(1)) {
      expect(p.isCover, isFalse);
    }

    // Reconstruct every paragraph across slices and confirm zero lost/duplicated chars.
    for (var bIdx = 0; bIdx < doc.blocks.length; bIdx++) {
      final block = doc.blocks[bIdx];
      if (block.type != ReaderBlockType.paragraph) continue;
      final slices = <ReaderPageEntry>[];
      for (final p in pages) {
        for (final e in p.entries) {
          if (e.blockIndex == bIdx) slices.add(e);
        }
      }
      expect(slices, isNotEmpty, reason: 'Block $bIdx missing from pages');
      final rebuilt = slices.map((e) => e.block!.plainText).join();
      expect(rebuilt, block.plainText, reason: 'Lost or duplicated text in block $bIdx');

      // Continuation slices must suppress indent and opening lead emphasis.
      for (var s = 1; s < slices.length; s++) {
        expect(slices[s].isContinuation, isTrue);
        expect(slices[s].block!.indentFirstLine, isFalse);
        expect(slices[s].block!.isFirstProseParagraph, isFalse);
        expect(slices[s].block!.isSceneStartParagraph, isFalse);
      }
    }

    // Footnote reference stays on exactly one slice after remapping.
    var totalFnRefs = 0;
    for (final p in pages) {
      for (final e in p.entries) {
        totalFnRefs += e.block?.footnoteRefs.length ?? 0;
      }
    }
    expect(totalFnRefs, 1);

    // Monotonic percentages.
    for (var i = 1; i < pages.length; i++) {
      expect(pages[i].percent, greaterThanOrEqualTo(pages[i - 1].percent));
    }
  });

  testWidgets('Paginator keeps heading with following prose (no orphan heading)', (
    tester,
  ) async {
    final doc = ParsedReaderDocument(
      blocks: [
        ReaderBlock(
          id: 'p-fill',
          type: ReaderBlockType.paragraph,
          plainText: 'متن کوتاه برای پر کردن بالای صفحه تا عنوان نزدیک پایین بیفتد. ' * 9,
        ),
        const ReaderBlock(
          id: 'h-next',
          type: ReaderBlockType.heading2,
          plainText: 'فصل دوم',
        ),
        ReaderBlock(
          id: 'p-body',
          type: ReaderBlockType.paragraph,
          plainText: 'این متن بدنه‌ی فصل دوم است که باید همراه عنوان شروع شود. ' * 4,
        ),
      ],
      footnotes: const [],
      toc: const [],
    );

    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 340,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
      ),
      isMobile: true,
      theme: ReaderThemeKind.light,
    );

    final headingPage = findPageForAnchor(pages, blockIndex: 1);
    final bodyStartPage = findPageForAnchor(pages, blockIndex: 2);
    expect(headingPage, bodyStartPage);
  });

  test('Annotation offset slicing and anchor resolution work accurately', () {
    final hl = ReaderHighlightItem(
      id: 'h1',
      contentSlug: 'test',
      paragraphId: 'p-0',
      startOffset: 12,
      endOffset: 30,
      selectedText: 'نمونه',
      color: 'ochre',
      updatedAt: DateTime(2026),
    );
    final slicedHl = sliceHighlightsForRange([hl], 10, 25);
    expect(slicedHl.length, 1);
    expect(slicedHl.first.startOffset, 2);
    expect(slicedHl.first.endOffset, 15);
    expect(sliceHighlightsForRange([hl], 30, 50), isEmpty);

    final noteFull = ReaderNoteItem(
      id: 'n1',
      contentSlug: 'test',
      paragraphId: 'p-0',
      noteText: 'یادداشت کل بند',
      updatedAt: DateTime(2026),
    );
    expect(sliceNotesForRange([noteFull], 0, 20, isContinuation: false).length, 1);
    expect(sliceNotesForRange([noteFull], 20, 40, isContinuation: true), isEmpty);

    final noteInline = ReaderNoteItem(
      id: 'n2',
      contentSlug: 'test',
      paragraphId: 'p-0',
      startOffset: 15,
      endOffset: 22,
      noteText: 'یادداشت',
      updatedAt: DateTime(2026),
    );
    final slicedNote = sliceNotesForRange([noteInline], 10, 30, isContinuation: true);
    expect(slicedNote.length, 1);
    expect(slicedNote.first.startOffset, 5);
    expect(slicedNote.first.endOffset, 12);

    // Double spread indexing math.
    expect(spreadCountForPages(1, isDoubleSpread: true), 1);
    expect(spreadCountForPages(2, isDoubleSpread: true), 2);
    expect(spreadCountForPages(3, isDoubleSpread: true), 2);
    expect(spreadCountForPages(4, isDoubleSpread: true), 3);
    expect(spreadIndexForPage(0, isDoubleSpread: true), 0);
    expect(spreadIndexForPage(1, isDoubleSpread: true), 1);
    expect(spreadIndexForPage(2, isDoubleSpread: true), 1);
    expect(spreadIndexForPage(3, isDoubleSpread: true), 2);
    expect(primaryPageForSpread(2, isDoubleSpread: true, totalPages: 6), 3);
  });

  test('ReaderOverlaySvgs.notebook uses the spiral notebook icon', () {
    expect(ReaderOverlaySvgs.notebook, contains('M2 6h4'));
    expect(ReaderOverlaySvgs.notebook, contains('M2 18h4'));
    expect(ReaderOverlaySvgs.notebook, contains('rect width="16" height="20"'));
    expect(ReaderOverlaySvgs.notebook, contains('M9.5 8h5'));
  });

  testWidgets('ReaderSettingsSheet renders exact Persian labels without double tatweel', (
    tester,
  ) async {
    ReaderNavigationMode mode = ReaderNavigationMode.horizontal;
    bool anim = true;
    bool follow = true;
    double bright = 0.6;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (ctx, setState) => ReaderSettingsSheet(
              settings: ReaderSettings(
                navigationMode: mode,
                pageTurnAnimation: anim,
                followDeviceBrightness: follow,
                readerBrightness: bright,
              ),
              onTheme: (_) {},
              onFont: (_) {},
              onDecreaseFont: () {},
              onIncreaseFont: () {},
              onLineHeight: (_) {},
              onNavigationMode: (m) => setState(() => mode = m),
              onPageTurnAnimation: (v) => setState(() => anim = v),
              onFollowDeviceBrightness: (v) => setState(() => follow = v),
              onReaderBrightness: (v) => setState(() => bright = v),
            ),
          ),
        ),
      ),
    );

    expect(find.text('پیمایش عمودی'), findsOneWidget);
    expect(find.text('پیمایش افقی'), findsOneWidget);
    expect(find.text('انیمیشن ورق زدن'), findsOneWidget);
    expect(find.text('پیروی از نور دستگاه'), findsOneWidget);
    expect(find.textContaining('ــ'), findsNothing);
  });

  testWidgets('ReaderBottomProgressPill horizontal mode uses middle dot, no double tatweel', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReaderBottomProgressPill(
              theme: ReaderThemeKind.light,
              progressPercent: 57,
              currentPage: 83,
              totalPages: 146,
              onSeekPercent: (_) {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('۸۳ از ۱۴۶ صفحه · ۵۷٪'), findsOneWidget);
    expect(find.textContaining('ــ'), findsNothing);
  });

  testWidgets('ReaderHorizontalView shows quiet single page number when clean and bookmark ribbon on overview', (
    tester,
  ) async {
    final doc = _sampleDoc(paragraphs: 3, repeatSentence: 4);
    final settings = const ReaderSettings(
      navigationMode: ReaderNavigationMode.horizontal,
    );
    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 480,
      settings: settings,
      isMobile: true,
      theme: ReaderThemeKind.light,
    );
    final controller = PageController(initialPage: 1);
    var chrome = false;
    var bookmarked = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (ctx, setState) => SizedBox(
              width: 390,
              height: 760,
              child: ReaderHorizontalView(
                pages: pages,
                controller: controller,
                settings: settings,
                isDoubleSpread: false,
                isMobile: true,
                chromeVisible: chrome,
                isSampleLocked: false,
                workTitle: 'داستان نمونه',
                workAuthor: 'نویسنده‌ی نمونه',
                topInset: 24,
                bottomInset: 16,
                gutter: 20,
                contentPaddingTop: 46,
                contentPaddingBottom: 60,
                hasActiveSelection: false,
                isPageBookmarked: (_) => bookmarked,
                onTogglePageBookmark: (_) =>
                    setState(() => bookmarked = !bookmarked),
                onToggleChrome: () => setState(() => chrome = !chrome),
                onSpreadChanged: (_) {},
                buildCover: (_, _) => const Text('جلد'),
                buildBlockSlice: (_, entry, _) => Text(entry.block!.plainText),
                buildFootnotes: (_) => const Text('پانویس‌ها'),
                buildPaywall: (_) => const Text('دیوار پرداخت'),
                buildEndSection: (_) => const Text('پایان'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Clean reading state on mobile shows single Persian page number '۲' ONLY.
    expect(find.text('۲'), findsOneWidget);
    expect(find.textContaining('٪'), findsNothing);
    expect(find.text('داستان نمونه'), findsNothing);

    // Reveal chrome via center tap.
    await tester.tapAt(const Offset(195, 380));
    await tester.pumpAndSettle();

    // Overview card shows bookmark ribbon tooltip and hides single page number.
    expect(find.byTooltip('نشان کردن صفحه'), findsOneWidget);
    expect(find.text('۲'), findsNothing);

    // Tapping bookmark ribbon toggles it.
    await tester.tap(find.byTooltip('نشان کردن صفحه'));
    await tester.pumpAndSettle();
    expect(bookmarked, isTrue);
    expect(find.byTooltip('برداشتن نشان صفحه'), findsOneWidget);

    controller.dispose();
  });
}
