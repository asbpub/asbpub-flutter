import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_settings_provider.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:asbpub_app/features/reader/reader_vertical_view.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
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

    // Scroll to chapter 1 (page 1) and verify inter-page Persian separator exists
    await tester.drag(find.byType(ListView), const Offset(0, -740));
    await tester.pumpAndSettle();
    expect(find.text('فصل اول'), findsOneWidget);
    expect(find.text('۲'), findsWidgets);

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
    expect(hasScaledBack, isTrue, reason: 'Page must step back when bars open');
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
}
