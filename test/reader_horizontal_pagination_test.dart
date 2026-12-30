import 'package:asbpub_app/core/providers/notifications_inbox_provider.dart';
import 'package:asbpub_app/core/utils/reader_brightness.dart';
import 'package:asbpub_app/features/reader/reader_horizontal_view.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_paginator.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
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
    const settings = ReaderSettings(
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

    for (final p in pages.skip(1)) {
      expect(p.isCover, isFalse);
      expect(p.lineHeightPx, greaterThan(0));
      expect(p.verticalSlack, greaterThanOrEqualTo(0));
    }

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

      for (var s = 1; s < slices.length; s++) {
        expect(slices[s].isContinuation, isTrue);
        expect(slices[s].block!.indentFirstLine, isFalse);
        expect(slices[s].block!.isFirstProseParagraph, isFalse);
        expect(slices[s].block!.isSceneStartParagraph, isFalse);
      }
    }

    var totalFnRefs = 0;
    for (final p in pages) {
      for (final e in p.entries) {
        totalFnRefs += e.block?.footnoteRefs.length ?? 0;
      }
    }
    expect(totalFnRefs, 1);

    for (var i = 1; i < pages.length; i++) {
      expect(pages[i].percent, greaterThanOrEqualTo(pages[i - 1].percent));
    }
  });

  testWidgets('Each heading2 chapter begins on a fresh page', (tester) async {
    const doc = ParsedReaderDocument(
      blocks: [
        ReaderBlock(
          id: 'h-1',
          type: ReaderBlockType.heading2,
          plainText: 'فصل اول',
        ),
        ReaderBlock(
          id: 'p-1',
          type: ReaderBlockType.paragraph,
          plainText: 'متن کوتاه فصل اول.',
        ),
        ReaderBlock(
          id: 'h-2',
          type: ReaderBlockType.heading2,
          plainText: 'فصل دوم',
        ),
        ReaderBlock(
          id: 'p-2',
          type: ReaderBlockType.paragraph,
          plainText: 'متن کوتاه فصل دوم.',
        ),
      ],
      footnotes: [],
      toc: [],
    );

    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 340,
      pageHeight: 520,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
      ),
      isMobile: true,
      theme: ReaderThemeKind.light,
    );

    final ch1Page = findPageForAnchor(pages, blockIndex: 0);
    final ch2Page = findPageForAnchor(pages, blockIndex: 2);
    expect(ch1Page, 1);
    expect(ch2Page, 2);
    expect(pages[ch2Page].entries.first.blockIndex, 2);
  });

  testWidgets('Divider is omitted at page top, uses 1*L mid-page, and figures get standalone page', (
    tester,
  ) async {
    const doc = ParsedReaderDocument(
      blocks: [
        ReaderBlock(
          id: 'p-1',
          type: ReaderBlockType.paragraph,
          plainText: 'بند اول قبل از تغییر صحنه.',
        ),
        ReaderBlock(
          id: 'd-1',
          type: ReaderBlockType.divider,
          plainText: '',
        ),
        ReaderBlock(
          id: 'p-2',
          type: ReaderBlockType.paragraph,
          plainText: 'بند دوم بعد از تغییر صحنه.',
        ),
        ReaderBlock(
          id: 'fig-1',
          type: ReaderBlockType.figure,
          plainText: 'زیرنویس تصویر',
          imageUrl: '/images/test.jpg',
        ),
        ReaderBlock(
          id: 'p-3',
          type: ReaderBlockType.paragraph,
          plainText: 'بند بعد از تصویر.',
        ),
      ],
      footnotes: [],
      toc: [],
    );

    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 340,
      pageHeight: 520,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
      ),
      isMobile: true,
      theme: ReaderThemeKind.light,
    );

    final divPage = pages[findPageForAnchor(pages, blockIndex: 1)];
    final divEntry = divPage.entries.firstWhere((e) => e.blockIndex == 1);
    expect(divEntry.estimatedHeight, closeTo(divPage.lineHeightPx, 0.01));

    final figPage = pages[findPageForAnchor(pages, blockIndex: 3)];
    expect(figPage.isFigurePage, isTrue);
    expect(figPage.entries.length, 1);
    expect(findPageForAnchor(pages, blockIndex: 4), greaterThan(figPage.pageIndex));
  });

  testWidgets('Long footnotes paginate horizontally across multiple pages with heading only on first', (
    tester,
  ) async {
    final footnotes = List.generate(
      24,
      (i) => ReaderFootnote(
        number: i + 1,
        id: 'fn-${i + 1}',
        text: 'توضیح شماره‌ی ${i + 1} برای بررسی صفحه‌بندی مستقل و بدون اسکرول پانویس‌ها در پیمایش افقی.',
      ),
    );
    final doc = ParsedReaderDocument(
      blocks: const [
        ReaderBlock(
          id: 'p-1',
          type: ReaderBlockType.paragraph,
          plainText: 'متن کوتاه داستان.',
        ),
      ],
      footnotes: footnotes,
      toc: const [],
    );

    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 380,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
      ),
      isMobile: true,
      theme: ReaderThemeKind.dark,
      hasFootnotes: true,
    );

    final fnPages = pages.where((p) => p.hasFootnotesEntry).toList();
    expect(fnPages.length, greaterThan(1));
    expect(fnPages.first.entries.first.showFootnotesHeading, isTrue);
    for (final p in fnPages.skip(1)) {
      expect(p.entries.first.showFootnotesHeading, isFalse);
    }

    var covered = 0;
    for (final p in fnPages) {
      final e = p.entries.first;
      expect(e.footnoteStart, covered);
      expect(e.footnoteEnd, greaterThan(e.footnoteStart!));
      covered = e.footnoteEnd!;
    }
    expect(covered, footnotes.length);
  });

  testWidgets('Char-level anchor lock stays on the same prose slice after font size bump', (
    tester,
  ) async {
    final doc = _sampleDoc(paragraphs: 3, repeatSentence: 10);
    final basePages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 420,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
        fontSize: 18.4,
      ),
      isMobile: true,
      theme: ReaderThemeKind.light,
    );
    final midPage = basePages[3];
    final anchor = midPage.firstProseAnchor;
    expect(anchor, isNotNull);

    final biggerPages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 420,
      settings: const ReaderSettings(
        navigationMode: ReaderNavigationMode.horizontal,
        fontSize: 24.0,
      ),
      isMobile: true,
      theme: ReaderThemeKind.light,
    );
    final restoredIdx = findPageForAnchor(
      biggerPages,
      blockIndex: anchor!.blockIndex,
      charOffset: anchor.charOffset,
    );
    final restoredPage = biggerPages[restoredIdx];
    final containsChar = restoredPage.entries.any(
      (e) =>
          e.blockIndex == anchor.blockIndex &&
          anchor.charOffset >= e.startChar &&
          (anchor.charOffset < e.endChar || e.isTail),
    );
    expect(containsChar, isTrue);
  });

  test('Perceptual brightness curve maps low night brightness below 0.05', () {
    final lowLinear = ReaderBrightness.sliderToLinear(0.15);
    expect(lowLinear, lessThan(0.02));
    expect(lowLinear, greaterThanOrEqualTo(0.005));
    expect(
      ReaderBrightness.linearToSlider(lowLinear),
      closeTo(0.15, 0.02),
    );
    expect(ReaderBrightness.sliderToLinear(0.0), 0.005);
    expect(ReaderBrightness.sliderToLinear(1.0), 1.0);
  });

  test('ReaderOverlaySvgs.notebook matches AsbIcons.notebook verbatim', () {
    expect(ReaderOverlaySvgs.notebook, contains('M2 6h4'));
    expect(ReaderOverlaySvgs.notebook, contains('M2 18h4'));
    expect(ReaderOverlaySvgs.notebook, contains('rect width="16" height="20"'));
    expect(ReaderOverlaySvgs.notebook, contains('M9.5 8h5'));
    expect(ReaderOverlaySvgs.notebook, contains('M9.5 12H16'));
    expect(ReaderOverlaySvgs.notebook, contains('M9.5 16H14'));
    expect(ReaderOverlaySvgs.notebook, equals(AsbIcons.notebook));
  });

  testWidgets('ReaderTopBarPill hides download button and centers tools', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTopBarPill(
            theme: ReaderThemeKind.sepia,
            onClose: () {},
            onSettings: () {},
            onToc: () {},
            onSearch: () {},
            onNotebook: () {},
            workTitle: 'نامه‌های بارانی',
            workAuthor: 'فرهاد بهرامی',
          ),
        ),
      ),
    );

    expect(find.byTooltip('خروج از حالت مطالعه'), findsOneWidget);
    expect(find.byTooltip('تنظیمات مطالعه'), findsOneWidget);
    expect(find.byTooltip('فهرست مطالب'), findsOneWidget);
    expect(find.byTooltip('جست‌وجو در متن'), findsOneWidget);
    expect(find.byTooltip('دفترچه‌ی من'), findsOneWidget);
    expect(find.byTooltip('ذخیره برای مطالعه‌ی آفلاین'), findsNothing);
    expect(find.byTooltip('حذف نسخه‌ی آفلاین'), findsNothing);
  });

  testWidgets('ReaderBottomProgressPill horizontal mode renders صفحه‌ی X از Y and percentage separately', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderBottomProgressPill(
            theme: ReaderThemeKind.light,
            progressPercent: 57,
            currentPage: 83,
            totalPages: 146,
            onSeekPercent: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('صفحه‌ی ۸۳ از ۱۴۶'), findsOneWidget);
    expect(find.text('۵۷٪'), findsOneWidget);
    expect(find.textContaining('ــ'), findsNothing);
  });

  testWidgets('ReaderSettingsSheet renders 2 compact tabs and AsbReaderSwitch in RTL', (
    tester,
  ) async {
    var mode = ReaderNavigationMode.horizontal;
    var anim = true;
    var follow = true;
    var bright = 0.5;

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

    expect(find.text('ظاهر متن'), findsOneWidget);
    expect(find.text('صفحه‌آرایی'), findsOneWidget);
    await tester.tap(find.text('صفحه‌آرایی'));
    await tester.pumpAndSettle();

    expect(find.text('پیمایش عمودی'), findsOneWidget);
    expect(find.text('پیمایش افقی'), findsOneWidget);
    expect(find.text('انیمیشن ورق زدن'), findsOneWidget);
    expect(find.text('پیروی از نور دستگاه'), findsOneWidget);
    expect(find.byType(AsbReaderSwitch), findsNWidgets(2));
    expect(find.textContaining('ــ'), findsNothing);
  });

  testWidgets('ReaderHorizontalView never snaps back to page 0 when toggling chrome and has no bookmark ribbon', (
    tester,
  ) async {
    final doc = _sampleDoc(paragraphs: 4, repeatSentence: 5);
    const settings = ReaderSettings(
      navigationMode: ReaderNavigationMode.horizontal,
    );
    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: 320,
      pageHeight: 480,
      settings: settings,
      isMobile: true,
      theme: ReaderThemeKind.sepia,
    );
    final controller = PageController(initialPage: 2);
    var chrome = false;
    var spread = 2;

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
                currentSpread: spread,
                settings: settings,
                isDoubleSpread: false,
                isMobile: true,
                chromeVisible: chrome,
                isSampleLocked: false,
                topInset: 24,
                bottomInset: 16,
                topChromeHeight: 76,
                bottomChromeHeight: 80,
                gutter: 20,
                contentPaddingTop: 48,
                contentPaddingBottom: 54,
                hasActiveSelection: false,
                onToggleChrome: () => setState(() => chrome = !chrome),
                onSpreadChanged: (s) => setState(() => spread = s),
                buildCover: (_, _) => const Text('جلد'),
                buildBlockSlice: (_, entry, _, _) => Text(entry.block!.plainText),
                buildFigurePage: (_, entry) => Text(entry.block!.plainText),
                buildFootnotes: (_, _) => const Text('پانویس‌ها'),
                buildPaywall: (_) => const Text('دیوار پرداخت'),
                buildEndSection: (_) => const Text('پایان'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('۳'), findsOneWidget);
    expect(find.byTooltip('نشان کردن صفحه'), findsNothing);

    // Toggle chrome open -> must stay on spread 2 (page 3), NEVER snap to cover!
    await tester.tapAt(const Offset(195, 380));
    await tester.pumpAndSettle();
    expect(spread, 2);
    expect(controller.page?.round(), 2);
    expect(find.text('جلد'), findsNothing);
    expect(find.byTooltip('نشان کردن صفحه'), findsNothing);

    // Toggle chrome closed again -> still on spread 2 (page 3)!
    await tester.tapAt(const Offset(195, 380));
    await tester.pumpAndSettle();
    expect(spread, 2);
    expect(controller.page?.round(), 2);
    expect(find.text('۳'), findsOneWidget);

    controller.dispose();
  });

  test('Standalone End page math works for both even and odd middle page counts', () {
    // 4 pages: [cover(0), p1(1), p2(2), end(3)] -> 3 spreads (0, 1={1,2}, 2={3})
    expect(
      spreadCountForPages(4, isDoubleSpread: true, hasStandaloneEnd: true),
      3,
    );
    expect(
      primaryPageForSpread(0, isDoubleSpread: true, totalPages: 4, hasStandaloneEnd: true),
      0,
    );
    expect(
      primaryPageForSpread(1, isDoubleSpread: true, totalPages: 4, hasStandaloneEnd: true),
      1,
    );
    expect(
      primaryPageForSpread(2, isDoubleSpread: true, totalPages: 4, hasStandaloneEnd: true),
      3,
    );
    expect(
      spreadIndexForPage(3, isDoubleSpread: true, hasStandaloneEnd: true, totalPages: 4),
      2,
    );

    // 5 pages: [cover(0), p1(1), p2(2), p3(3), end(4)] -> 4 spreads (0, 1={1,2}, 2={3}, 3={4})
    expect(
      spreadCountForPages(5, isDoubleSpread: true, hasStandaloneEnd: true),
      4,
    );
    expect(
      primaryPageForSpread(2, isDoubleSpread: true, totalPages: 5, hasStandaloneEnd: true),
      3,
    );
    expect(
      primaryPageForSpread(3, isDoubleSpread: true, totalPages: 5, hasStandaloneEnd: true),
      4,
    );
    expect(
      spreadIndexForPage(4, isDoubleSpread: true, hasStandaloneEnd: true, totalPages: 5),
      3,
    );
  });

  test('Notifications quick popover keeps 7-day unread + unredeemed gifts, archive keeps 60 days', () {
    final now = DateTime.utc(2026, 12, 28, 12);
    const freshUnread = AsbInboxNotification(
      id: '1',
      kind: 'new_works',
      title: 'تازه',
      body: '',
      link: '/',
      code: '',
      createdAt: '2026-12-25T12:00:00Z',
      read: false,
    );
    const freshRead = AsbInboxNotification(
      id: '2',
      kind: 'new_works',
      title: 'خوانده‌شده',
      body: '',
      link: '/',
      code: '',
      createdAt: '2026-12-27T12:00:00Z',
      read: true,
    );
    const staleUnread = AsbInboxNotification(
      id: '3',
      kind: 'reading_pick',
      title: 'قدیمی‌تر از ۷ روز',
      body: '',
      link: '/',
      code: '',
      createdAt: '2026-12-10T12:00:00Z',
      read: false,
    );
    const staleUnredeemedGift = AsbInboxNotification(
      id: '4',
      kind: 'gift',
      title: 'هدیه‌ی دریافت‌نشده',
      body: '',
      link: '/library?gift=G1',
      code: '',
      giftCode: 'G1',
      giftStatus: 'pending',
      createdAt: '2026-09-01T12:00:00Z',
      read: false,
    );
    const veryOldRead = AsbInboxNotification(
      id: '5',
      kind: 'news',
      title: 'قدیمی‌تر از ۶۰ روز',
      body: '',
      link: '/',
      code: '',
      createdAt: '2026-09-01T12:00:00Z',
      read: true,
    );

    expect(isQuickPopoverNotification(freshUnread, now: now), isTrue);
    expect(isQuickPopoverNotification(freshRead, now: now), isFalse);
    expect(isQuickPopoverNotification(staleUnread, now: now), isFalse);
    expect(isQuickPopoverNotification(staleUnredeemedGift, now: now), isTrue);
    expect(isArchiveNotification(staleUnread, now: now), isTrue);
    expect(isArchiveNotification(veryOldRead, now: now), isFalse);
    expect(isArchiveNotification(staleUnredeemedGift, now: now), isTrue);
  });

  testWidgets(
      'Flush pagination fills full line budget across short dialogue paragraphs without phantom +0.5px drift or text loss',
      (tester) async {
    const settings = ReaderSettings(
      navigationMode: ReaderNavigationMode.horizontal,
    );
    const pageWidth = 420.0;
    final effSize =
        settings.font.effectiveFontSize(settings.fontSize, isMobile: true);
    final effLead =
        settings.font.effectiveLineHeight(settings.lineHeight, isMobile: true);
    final tp = TextPainter(
      text: TextSpan(
        text: 'آ',
        style: TextStyle(
          fontFamily: settings.font.fontFamily,
          fontSize: effSize,
          height: effLead,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    final lineH = tp.computeLineMetrics().first.height;
    tp.dispose();

    final blocks = List.generate(
      16,
      (i) => ReaderBlock(
        id: 'd-$i',
        type: ReaderBlockType.paragraph,
        plainText: '«سطر دیالوگ شماره‌ی ${i + 1}.»',
        indentFirstLine: true,
      ),
    );
    final doc = ParsedReaderDocument(
      blocks: blocks,
      footnotes: const [],
      toc: const [],
    );

    final pageH = lineH * 12.0 + 1.0;
    final pages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: pageWidth,
      pageHeight: pageH,
      settings: settings,
      isMobile: true,
      theme: ReaderThemeKind.light,
    );

    // Page 0 is cover; Page 1 holds all 12 short lines (no phantom +0.5px drop!);
    // Page 2 holds the remaining 4 lines; Page 3 is the standalone end page.
    expect(pages.length, 4);
    expect(pages[1].entries.length, 12);
    expect(pages[2].entries.length, 4);
    expect(pages[3].entries.single.kind, ReaderPageEntryKind.endSection);

    // Zero characters lost/duplicated across all 16 paragraphs
    for (var i = 0; i < blocks.length; i++) {
      final rebuilt = pages
          .expand((p) => p.entries)
          .where((e) => e.blockIndex == i)
          .map((e) => e.block!.plainText)
          .join();
      expect(rebuilt, blocks[i].plainText);
    }

    // No page exceeds pageH
    for (final p in pages.skip(1)) {
      final used = p.entries.fold<double>(0.0, (a, e) => a + e.estimatedHeight);
      expect(used, lessThanOrEqualTo(pageH));
    }
  });
}
