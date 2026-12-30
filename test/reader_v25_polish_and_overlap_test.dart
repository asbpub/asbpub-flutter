import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/features/reader/reader_horizontal_view.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:asbpub_app/features/reader/reader_touch_selection.dart';
import 'package:asbpub_app/features/reader/reader_vertical_view.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_footnote_popover.dart';
import 'package:flutter/rendering.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _multiPageStoryHtml = '''
<h2 id="p-ch1">فصل اول</h2>
<p id="p-00001">این یک بند کوتاه است برای بررسی هم‌ترازی دقیق صفحه‌ها در حالت عمودی و افقی نشر اسب.</p>
<p id="p-00002">بند دوم هم با یک جمله‌ی ساده تمام می‌شود تا فصل اول در یک صفحه جا بگیرد.</p>
<h2 id="p-ch2">فصل دوم</h2>
<p id="p-00003">در فصل دوم، راوی به ابتدای کتاب بازمی‌گردد و روی همان سطر قبلی توقف می‌کند تا تغییر حالت پیمایش بدون پرش آزمایش شود.</p>
<p id="p-00004">پایان فصل دوم با یک جمله‌ی آرام و کوتاه که فقط برای آزمایش است.</p>
''';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('ReaderSelectionPill matches reader bar shade across Light, Sepia, and Dark',
      (tester) async {
    for (final theme in ReaderThemeKind.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderSelectionPill(
              theme: theme,
              isBookmarked: false,
              onHighlight: (_) {},
              onAddNote: () {},
              onToggleBookmark: () {},
              onShareQuote: () {},
            ),
          ),
        ),
      );

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(ReaderSelectionPill),
              matching: find.byType(Container),
            )
            .first,
      );
      final dec = container.decoration as BoxDecoration;
      expect(dec.color, theme.barBackground, reason: 'fill for ${theme.name}');
      final border = dec.border as Border;
      expect(
        border.top.color,
        theme.barBorder,
        reason: 'border for ${theme.name}',
      );
    }
  });

  testWidgets('Vertical mode paginates with page numbers and steps back smoothly on tap',
      (tester) async {
    tester.view.physicalSize = const Size(412, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-paginated-vert',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ReaderPaginatedVerticalView), findsOneWidget);
    expect(find.byType(ReaderBackStepStage), findsOneWidget);
    expect(kVerticalPageSeparatorHeight, 8.0);

    // Scroll to chapter 1 (page 1 = 708px stride) and verify bare Persian page number
    await tester.drag(find.byType(ListView), const Offset(0, -708));
    await tester.pumpAndSettle();
    expect(find.text('فصل اول'), findsOneWidget);
    final pageTwoText = tester.widget<Text>(find.text('۲').first);
    expect(pageTwoText.style?.fontSize, 12.5);
    expect(pageTwoText.style?.fontWeight, FontWeight.w500);
    expect(pageTwoText.style?.fontFeatures, contains(const FontFeature.tabularFigures()));

    // Verify no flanking 36x1 dash containers exist inside the vertical view
    final dashContainers = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(ReaderPaginatedVerticalView),
        matching: find.byType(Container),
      ),
    ).where((c) => c.constraints?.maxWidth == 36 && c.constraints?.maxHeight == 1);
    expect(dashContainers, isEmpty);

    // Tap prose -> chrome becomes visible and stage genuinely scales down (< 1.0)
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();

    final transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(ReaderBackStepStage),
        matching: find.byType(Transform),
      ),
    );
    final hasScaledBack = transforms.any((t) {
      final sx = t.transform.storage[0];
      return sx < 0.95;
    });
    expect(hasScaledBack, isTrue, reason: 'Page must step back when bars open on mobile');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Mobile vertical mode snaps to nearest complete page boundary on chrome open',
      (tester) async {
    tester.view.physicalSize = const Size(412, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-vertical-snap',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listView = tester.widget<ListView>(find.byType(ListView));
    final controller = listView.controller!;
    final extent = verticalPageExtent(700);
    expect(extent, 708.0);

    // Scroll halfway between page 1 (708) and page 2 (1416) -> 900 (< midpoint 1062)
    controller.jumpTo(900);
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(900.0, 1.0));

    // Open chrome by tapping viewport center -> snaps cleanly to page 1 (708.0) with zero spillover
    await tester.tapAt(const Offset(206, 350));
    await tester.pumpAndSettle();
    expect(controller.offset, closeTo(extent, 1.0));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Desktop reader never steps back in vertical or horizontal mode',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-desktop-no-backstep',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Vertical mode: open chrome and confirm no scale < 1.0
    final vertExtent = verticalPageExtent(800);
    await tester.drag(find.byType(ListView), Offset(0, -vertExtent));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();

    final vertTransforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(ReaderBackStepStage),
        matching: find.byType(Transform),
      ),
    );
    expect(
      vertTransforms.any((t) => t.transform.storage[0] < 0.99),
      isFalse,
      reason: 'Desktop vertical mode must NOT scale back',
    );

    // Switch to Horizontal mode: confirm no scale < 1.0 and Clip.hardEdge
    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.horizontal);
    await tester.pumpAndSettle();

    final pv = tester.widget<PageView>(find.byType(PageView));
    expect(pv.clipBehavior, Clip.hardEdge);
    expect(pv.allowImplicitScrolling, isFalse);

    final horizTransforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(ReaderHorizontalView),
        matching: find.byType(Transform),
      ),
    );
    expect(
      horizTransforms.any((t) => t.transform.storage[0] < 0.99),
      isFalse,
      reason: 'Desktop horizontal mode must NOT scale back',
    );
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Mobile horizontal mode peeks neighbor pages without remounting PageView',
      (tester) async {
    tester.view.physicalSize = const Size(412, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-mobile-horiz-peek',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.horizontal);
    await tester.pumpAndSettle();

    final pvFinder = find.byType(PageView);
    final pvElementBefore = tester.element(pvFinder);
    final pvBefore = tester.widget<PageView>(pvFinder);
    expect(pvBefore.clipBehavior, Clip.none);
    expect(pvBefore.allowImplicitScrolling, isTrue);

    // Move to page 1 (chapter 1) and open chrome
    pvBefore.controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();

    // Same PageView element instance (zero remount!)
    expect(tester.element(pvFinder), same(pvElementBefore));

    // Confirm scaled back (< 0.95)
    final transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(ReaderHorizontalView),
        matching: find.byType(Transform),
      ),
    );
    expect(
      transforms.any((t) => t.transform.storage[0] < 0.95),
      isTrue,
      reason: 'Mobile horizontal mode must step back to peek neighbors',
    );

    // Close chrome -> still same PageView element instance
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();
    expect(tester.element(pvFinder), same(pvElementBefore));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Footnote 28 backref arrow never orphans onto its own line across widths 240..330',
      (tester) async {
    const fn28Text =
        'Rachael Ray: مجری آمریکایی برنامه‌های آشپزی و گفت‌وگوی تلویزیونی که به آموزش غذاهای سریع و کم‌هزینه شهرت دارد.';
    const baseStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 14.4,
      height: 1.8,
    );

    for (var width = 240.0; width <= 330.0; width += 10.0) {
      final arrowKey = ValueKey('fn28-arrow-$width');
      final spans = appendNonOrphaningFootnoteBackref(
        spans: const [TextSpan(text: fn28Text, style: baseStyle)],
        baseStyle: baseStyle,
        textDirection: TextDirection.rtl,
        backrefWidget: SizedBox(
          key: arrowKey,
          width: 22,
          height: 19,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: Align(
                alignment: Alignment.topRight,
                child: SizedBox(
                  width: width,
                  child: Text.rich(
                    TextSpan(children: spans),
                    textAlign: TextAlign.start,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final wordRect = tester.getRect(find.text('دارد.'));
      final arrowRect = tester.getRect(find.byKey(arrowKey));
      final overlapsVertically =
          arrowRect.bottom > wordRect.top && arrowRect.top < wordRect.bottom;
      expect(
        overlapsVertically,
        isTrue,
        reason: 'width=$width: arrow $arrowRect must share line with دارد. $wordRect',
      );
    }
  });

  testWidgets('Switching Vertical -> Horizontal -> Vertical preserves active chapter page',
      (tester) async {
    tester.view.physicalSize = const Size(412, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-mode-switch-parity',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Scroll down to page 2 (chapter 2 = فصل دوم) in vertical mode
    await tester.drag(find.byType(ListView), const Offset(0, -1480));
    await tester.pumpAndSettle();
    expect(find.text('فصل دوم'), findsOneWidget);

    // Switch to Horizontal mode
    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.horizontal);
    await tester.pumpAndSettle();
    expect(find.text('فصل دوم'), findsOneWidget);

    // Switch back to Vertical mode
    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.vertical);
    await tester.pumpAndSettle();
    expect(find.text('فصل دوم'), findsOneWidget);
  });

  testWidgets('Inline flash-fiction blocks duplicate bookmark and note-on-note overlap',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final detail = WorkDetail.fromJson(const {
      'slug': 'test-inline-overlap',
      'title': 'آزمایش هم‌پوشانی',
      'author': 'نویسنده',
      'category': 'flash-fiction/single',
      'url': '/main/flash-fiction/single/test/test-inline-overlap/',
      'is_reader_enabled': false,
      'content_html': '''
<p id="p-ov001">واژه‌ی اول و دوم برای آزمایش هم‌پوشانی یادداشت و نشان در بیرون کتاب‌خوان.</p>
''',
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: detail.slug,
              initialDetailOverride: detail,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final proseFinder = find.textContaining('واژه‌ی اول و دوم', findRichText: true);
    await tester.ensureVisible(proseFinder);
    await tester.pumpAndSettle();

    // 1. Add bookmark once, then try bookmarking same paragraph again
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('نشان‌دار شد.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('این بخش از قبل نشان دارد.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    // 2. Add note, then try adding another note on the same word
    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderNoteEditorDialog),
        matching: find.byType(TextField),
      ),
      'یادداشت نخست',
    );
    await tester.tap(find.text('ثبت یادداشت'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    await tester.longPress(proseFinder);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(ReaderNoteEditorDialog), findsNothing);
    expect(
      find.text('این بخش دارای یادداشت است؛ برای تغییر، روی آن بزنید.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  test('ReaderSyncService.loadLocalAnnotations deduplicates partially overlapping notes and highlights',
      () async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final sync = ReaderSyncService(
      api: AsbApiClient(),
      db: db,
      supabase: null,
    );

    final older = DateTime(2026, 1, 1, 10, 0);
    final newer = DateTime(2026, 1, 1, 12, 0);

    await db.upsertNote(
      LocalNotesCompanion.insert(
        id: 'n-old',
        contentSlug: 'slug-ov',
        paragraphId: 'p-1',
        startOffset: const Value(0),
        endOffset: const Value(10),
        noteText: 'old',
        updatedAt: Value(older),
      ),
    );
    await db.upsertNote(
      LocalNotesCompanion.insert(
        id: 'n-new',
        contentSlug: 'slug-ov',
        paragraphId: 'p-1',
        startOffset: const Value(5),
        endOffset: const Value(15),
        noteText: 'new',
        updatedAt: Value(newer),
      ),
    );
    await db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: 'h-overlap-note',
        contentSlug: 'slug-ov',
        paragraphId: 'p-1',
        startOffset: 12,
        endOffset: 20,
        selectedText: 'overlap',
        color: const Value('ochre'),
        updatedAt: Value(newer),
      ),
    );
    await db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: 'h-a',
        contentSlug: 'slug-ov',
        paragraphId: 'p-1',
        startOffset: 30,
        endOffset: 40,
        selectedText: 'first',
        color: const Value('blue'),
        updatedAt: Value(older),
      ),
    );
    await db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: 'h-b',
        contentSlug: 'slug-ov',
        paragraphId: 'p-1',
        startOffset: 35,
        endOffset: 45,
        selectedText: 'second',
        color: const Value('red'),
        updatedAt: Value(newer),
      ),
    );

    final bundle = await sync.loadLocalAnnotations('slug-ov');
    expect(bundle.notes, hasLength(1));
    expect(bundle.notes.first.id, 'n-new');
    expect(bundle.highlights, hasLength(1));
    expect(bundle.highlights.first.id, 'h-b');
  });

  test('ReaderSettingsNotifier steps font size in clean even integers 14..34',
      () async {
    expect(normalizeReaderFontSize(14.4), 14.0);
    expect(normalizeReaderFontSize(18.4), 18.0);
    expect(normalizeReaderFontSize(19.2), 20.0);
    expect(normalizeReaderFontSize(20.8), 20.0);
    expect(normalizeReaderFontSize(34.0), 34.0);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(readerSettingsProvider.notifier);
    await Future<void>.delayed(Duration.zero);

    expect(container.read(readerSettingsProvider).fontSize, 18.0);

    final up = <double>[container.read(readerSettingsProvider).fontSize];
    for (var i = 0; i < 10; i++) {
      await notifier.increaseFontSize();
      up.add(container.read(readerSettingsProvider).fontSize);
    }
    expect(
      up.toSet().toList()..sort(),
      [18.0, 20.0, 22.0, 24.0, 26.0, 28.0, 30.0, 32.0, 34.0],
    );

    for (var i = 0; i < 12; i++) {
      await notifier.decreaseFontSize();
    }
    expect(container.read(readerSettingsProvider).fontSize, 14.0);

    await notifier.resetFontSize();
    expect(container.read(readerSettingsProvider).fontSize, 18.0);
  });

  testWidgets('Desktop macOS double spread keeps prose inside arrow and bar safe zones',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-macos-safe-zone',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.horizontal);
    await container
        .read(readerSettingsProvider.notifier)
        .setDesktopSpread(ReaderPageSpread.double);
    await tester.pumpAndSettle();

    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(1);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(540, 360));
    await tester.pumpAndSettle();

    final ch1Rect = tester.getRect(find.text('فصل اول'));
    final ch2Rect = tester.getRect(find.text('فصل دوم'));
    for (final rect in [ch1Rect, ch2Rect]) {
      expect(rect.left, greaterThanOrEqualTo(kDesktopHorizontalArrowSafeInset));
      expect(
        rect.right,
        lessThanOrEqualTo(1080.0 - kDesktopHorizontalArrowSafeInset),
      );
      expect(rect.top, greaterThanOrEqualTo(60.0));
      expect(rect.bottom, lessThanOrEqualTo(720.0 - 70.0));
    }

    final topBar = tester.getSize(find.byType(ReaderTopBarPill));
    expect(topBar.height, 52.0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Desktop ReaderSettingsSheet dims and disables عرض متن only in double spread',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final tc in [
      (
        mode: ReaderNavigationMode.horizontal,
        spread: ReaderPageSpread.double,
        expectDisabled: true,
      ),
      (
        mode: ReaderNavigationMode.horizontal,
        spread: ReaderPageSpread.single,
        expectDisabled: false,
      ),
      (
        mode: ReaderNavigationMode.vertical,
        spread: ReaderPageSpread.double,
        expectDisabled: false,
      ),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: ReaderSettingsSheet(
              settings: ReaderSettings(
                navigationMode: tc.mode,
                desktopSpread: tc.spread,
              ),
              onTheme: (_) {},
              onFont: (_) {},
              onDecreaseFont: () {},
              onIncreaseFont: () {},
              onLineHeight: (_) {},
              onWidthKind: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final labelFinder = find.text('عرض متن');
      expect(labelFinder, findsOneWidget);
      final opacity = tester.widget<AnimatedOpacity>(
        find
            .ancestor(of: labelFinder, matching: find.byType(AnimatedOpacity))
            .first,
      );
      final ignore = tester.widget<IgnorePointer>(
        find
            .ancestor(of: labelFinder, matching: find.byType(IgnorePointer))
            .first,
      );
      expect(opacity.opacity, tc.expectDisabled ? 0.38 : 1.0);
      expect(ignore.ignoring, tc.expectDisabled);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Dismissing footnote popover never toggles chrome or steps page back',
      (tester) async {
    tester.view.physicalSize = const Size(412, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const fnHtml = '''
<h2 id="p-fn-h">فصل اول</h2>
<p id="p-fn-p">راوی درباره‌ی رونالد کولمن<sup id="fnref:1"><a class="footnote-ref" href="#fn:1">1</a></sup> حرف می‌زند.</p>
<div class="footnote"><ol><li id="fn:1"><p>Ronald Colman: بازیگر بریتانیایی.</p></li></ol></div>
''';

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-fn-dismiss-no-chrome',
              initialHtmlOverride: fnHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Move to page 1 (chapter 1) with chrome hidden
    await tester.drag(find.byType(ListView), const Offset(0, -708));
    await tester.pumpAndSettle();

    final parsed = ReaderHtmlParser.parse(fnHtml);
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

    // 1. Open popover -> tap outside -> closes cleanly, stage stays scale == 1.0
    await tester.tapAt(rp.localToGlobal(boxes.first.toRect().center));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ronald Colman'), findsOneWidget);

    await tester.tapAt(const Offset(20, 620));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ronald Colman'), findsNothing);

    bool isScaledBack() => tester
        .widgetList<Transform>(
          find.descendant(
            of: find.byType(ReaderBackStepStage),
            matching: find.byType(Transform),
          ),
        )
        .any((t) => t.transform.storage[0] < 0.99);
    expect(isScaledBack(), isFalse, reason: 'Outside dismiss must not step page back');

    // Wait past suppress window, re-open popover -> tap close X -> stays scale == 1.0
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(rp.localToGlobal(boxes.first.toRect().center));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ronald Colman'), findsOneWidget);

    final cardRect = tester.getRect(find.textContaining('Ronald Colman'));
    await tester.tapAt(Offset(cardRect.left + 4, cardRect.top - 24));
    await tester.pumpAndSettle();
    expect(isScaledBack(), isFalse, reason: 'Close button dismiss must not step page back');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('Mobile horizontal mode keeps neighbor page mounted at rest on cover when chrome opens',
      (tester) async {
    tester.view.physicalSize = const Size(412, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'test-mobile-neighbor-peek',
              initialHtmlOverride: _multiPageStoryHtml,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await container
        .read(readerSettingsProvider.notifier)
        .setNavigationMode(ReaderNavigationMode.horizontal);
    await tester.pumpAndSettle();

    final pv = tester.widget<PageView>(find.byType(PageView));
    expect(
      pv.controller!.viewportFraction,
      closeTo(kMobileHorizontalViewportFraction, 0.001),
    );

    // Open chrome on cover (page 0): chapter 1 (next page) stays mounted at rest!
    await tester.tapAt(const Offset(206, 380));
    await tester.pumpAndSettle();

    expect(find.text('فصل اول'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
