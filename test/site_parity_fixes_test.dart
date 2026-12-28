import 'dart:io';

import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/creator_model.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/network/asb_work_detail_cache.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/providers/core_providers.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/services/update_service.dart';
import 'package:asbpub_app/features/auth/onboarding_modals.dart';
import 'package:asbpub_app/features/catalog/creators_screen.dart';
import 'package:asbpub_app/features/gift/gift_checkout_sheet.dart';
import 'package:asbpub_app/features/home/home_screen.dart';
import 'package:asbpub_app/features/comments/comments_model.dart';
import 'package:asbpub_app/features/commerce/checkout_sheet.dart';
import 'package:asbpub_app/features/commerce/payment_celebrations.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:asbpub_app/features/commerce/paywall_tier_picker.dart';
import 'package:asbpub_app/features/profile/profile_service.dart';
import 'package:asbpub_app/shared/widgets/asb_support_box.dart';
import 'package:dio/dio.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/core/theme/asb_tokens.dart';
import 'package:asbpub_app/core/utils/persian_utils.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/library/widgets/library_notebook_view.dart';
import 'package:asbpub_app/features/reader/quote_card_sheet.dart';
import 'package:asbpub_app/features/reader/reader_html_parser.dart';
import 'package:asbpub_app/features/reader/reader_models.dart';
import 'package:asbpub_app/features/reader/reader_overlays.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:asbpub_app/features/work/work_detail_screen.dart';
import 'package:asbpub_app/shared/widgets/asb_editorial_widgets.dart';
import 'package:asbpub_app/shared/widgets/asb_icons.dart';
import 'package:asbpub_app/shared/widgets/asb_site_footer.dart';
import 'package:asbpub_app/shared/widgets/persian_input_formatters.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(this._user);
  final User? _user;

  @override
  AsbAuthState build() => AsbAuthState(user: _user);
}

class _TestLibrarySnapshotNotifier extends LibrarySnapshotNotifier {
  _TestLibrarySnapshotNotifier(this._snapshot);
  final LibrarySnapshot _snapshot;

  @override
  Future<LibrarySnapshot> build() async => _snapshot;

  @override
  Future<void> refresh() async {
    state = AsyncValue.data(_snapshot);
  }
}

User _fakeUser() => const User(
      id: 'user-parity-1',
      appMetadata: {},
      userMetadata: {'full_name': 'امیرمحمد شیرازیان'},
      aud: 'authenticated',
      email: 'amir@example.com',
      phone: '+989102549245',
      createdAt: '2026-07-11T10:00:00Z',
    );

const _styledStoryHtml = '''
<h2 id="p-10000001">فصل اول</h2>
<p id="p-aabbccdd"><strong>حالا</strong> فقط <strong>تکیه</strong> بده و <em>راحت</em> بنشین.</p>
<p id="p-eeff0011">هارلی با من شرط بسته که از پسش برنمی‌آیم.</p>
''';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('AsbTheme floating SnackBarTheme clears the raised horse circle in light and dark modes',
      () {
    for (final theme in [AsbTheme.light(), AsbTheme.dark()]) {
      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(
        theme.snackBarTheme.insetPadding?.resolve(TextDirection.rtl).bottom,
        greaterThanOrEqualTo(36.0),
      );
    }
  });

  testWidgets('QuoteCardSheet renders CustomPaint canvas and preserves bold/italic runs',
      (tester) async {
    const styledRuns = [
      [
        QuoteStyledRun(text: 'فقط '),
        QuoteStyledRun(text: 'تکیه', bold: true),
        QuoteStyledRun(text: ' بده و '),
        QuoteStyledRun(text: 'راحت', italic: true),
        QuoteStyledRun(text: ' بنشین.'),
      ],
    ];
    final span = QuoteCardRenderer.buildStyledQuoteSpan(
      quote: 'فقط تکیه بده و راحت بنشین.',
      styledParagraphs: styledRuns,
      baseStyle: const TextStyle(
        fontFamily: AsbFonts.cardUi,
        fontWeight: FontWeight.w400,
        fontSize: 22,
      ),
    );
    final leafSpans = <TextSpan>[];
    void collectSpans(InlineSpan s) {
      if (s is TextSpan) {
        if (s.text != null && s.text!.isNotEmpty) {
          leafSpans.add(s);
        }
        s.children?.forEach(collectSpans);
      }
    }
    collectSpans(span);
    expect(leafSpans.firstWhere((s) => s.text == 'تکیه').style?.fontWeight, FontWeight.w700);
    expect(leafSpans.firstWhere((s) => s.text == 'راحت').style?.fontStyle, FontStyle.italic);
    expect(leafSpans.firstWhere((s) => s.text == 'فقط ').style?.fontWeight, FontWeight.w400);
    expect(leafSpans.firstWhere((s) => s.text == 'فقط ').style?.fontStyle, FontStyle.normal);

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: QuoteCardSheet(
            quote: 'فقط تکیه بده و راحت بنشین.',
            styledParagraphs: styledRuns,
            bookTitle: 'داستان نمونه',
            author: 'نویسنده‌ی اسب',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CustomPaint), findsWidgets);
    expect(
      find.bySemanticsLabel(RegExp('نویسنده‌ی اسب')),
      findsOneWidget,
    );
  });

  testWidgets(
      'ReaderScreen hides top/bottom chrome when tapping a note, removes highlight & bookmark ribbon in 1 tap',
      (tester) async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'parity-story',
              initialHtmlOverride: _styledStoryHtml,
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
    final wordBoxes = rp.getBoxesForSelection(
      const TextSelection(baseOffset: 16, extentOffset: 24),
    );
    final noteTarget = wordBoxes.isNotEmpty
        ? rp.localToGlobal(wordBoxes.first.toRect().center)
        : tester.getCenter(proseFinder);

    // 1. Add a note via long-press selection
    await tester.longPressAt(noteTarget);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('افزودن یادداشت'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(ReaderNoteEditorDialog),
        matching: find.byType(TextField),
      ),
      'یادداشت تست',
    );
    await tester.tap(find.text('ثبت یادداشت'));
    await tester.pumpAndSettle();

    // 2. Reveal top & bottom bars intentionally
    await tester.scrollUntilVisible(
      find.text('فصل اول'),
      -150.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderHiddenProgressEdge), findsNothing);
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byType(ReaderTopBarPill),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      1.0,
    );

    // 3. Scroll the noted word into clear mid-screen view (below the full-width top bar)
    // and tap it -> floating note card opens AND chrome bars hide!
    await Scrollable.ensureVisible(
      tester.element(proseFinder),
      alignment: 0.4,
    );
    await tester.pumpAndSettle();
    final rpAfter = tester.renderObject<RenderParagraph>(proseFinder);
    final boxesAfter = rpAfter.getBoxesForSelection(
      const TextSelection(baseOffset: 16, extentOffset: 24),
    );
    final updatedNoteTarget = boxesAfter.isNotEmpty
        ? rpAfter.localToGlobal(boxesAfter.first.toRect().center)
        : tester.getCenter(proseFinder);
    await tester.tapAt(updatedNoteTarget);
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteFloatingCard), findsOneWidget);
    expect(find.byType(ReaderHiddenProgressEdge), findsOneWidget);
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byType(ReaderTopBarPill),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      0.0,
    );

    // Close note card
    await tester.scrollUntilVisible(
      find.text('فصل اول'),
      -150.0,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('فصل اول'));
    await tester.pumpAndSettle();
    expect(find.byType(ReaderNoteFloatingCard), findsNothing);

    // 4. Add a highlight on first paragraph and tap it to remove immediately (no dialog)
    final p1Finder = find.textContaining('بنشین', findRichText: true);
    await tester.ensureVisible(p1Finder);
    await tester.pumpAndSettle();
    final rp1 = tester.renderObject<RenderParagraph>(p1Finder);
    final hlBoxes = rp1.getBoxesForSelection(
      const TextSelection(baseOffset: 5, extentOffset: 10),
    );
    final hlPoint = hlBoxes.isNotEmpty
        ? rp1.localToGlobal(hlBoxes.first.toRect().center)
        : tester.getCenter(p1Finder);
    await tester.longPressAt(hlPoint);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('برجسته‌سازی با رنگ اخرایی'));
    await tester.pumpAndSettle();

    // Tap the highlight directly -> removes without confirmation dialog
    await tester.tapAt(hlPoint);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('برجسته‌سازی برداشته شد.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    // 5. Add a bookmark and tap the ribbon -> removes immediately without dialog
    await tester.longPressAt(hlPoint);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نشان کردن این بخش'));
    await tester.pumpAndSettle();

    final bookmarkRibbons = find.byWidgetPredicate(
      (w) => w is SvgPicture && (w.width == 12.0 || w.width == 14.0),
    );
    expect(bookmarkRibbons, findsWidgets);
    await tester.tap(bookmarkRibbons.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('نشان برداشته شد.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'LibraryNotebookView deletes highlights immediately and confirms before deleting notes',
      (tester) async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final snapshot = LibrarySnapshot(
      annotations: const [
        LibraryAnnotationItem(
          id: 'hl-1',
          slug: 'sample-book',
          kind: 'highlight',
          paragraphId: 'p-1',
          selectedText: 'جمله‌ی برجسته‌شده',
        ),
        LibraryAnnotationItem(
          id: 'note-1',
          slug: 'sample-book',
          kind: 'note',
          paragraphId: 'p-1',
          selectedText: 'جمله‌ی یادداشت‌دار',
          noteText: 'متن یادداشت کاربر',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          librarySnapshotProvider
              .overrideWith(() => _TestLibrarySnapshotNotifier(snapshot)),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: LibraryNotebookView(
                snapshot: snapshot,
                bookBySlug: {
                  'sample-book': WorkSummary.fromJson(const {
                    'slug': 'sample-book',
                    'title': 'کتاب نمونه',
                    'url': '/short-story/author/sample-book',
                    'category': 'short-story',
                    'author': 'نویسنده',
                  }),
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Expand group
    await tester.tap(find.text('کتاب نمونه'));
    await tester.pumpAndSettle();

    final trashIcons = find.byWidgetPredicate(
      (w) => w is AsbSvgIcon && w.svg == AsbIcons.privacyTrash,
    );
    expect(trashIcons, findsNWidgets(2));

    // Tap trash icon for highlight (first item) -> deletes immediately, NO dialog!
    await tester.tap(trashIcons.first);
    await tester.pumpAndSettle();
    expect(find.text('آیا از حذف این یادداشت اطمینان دارید؟'), findsNothing);
    expect(find.text('برجسته‌سازی برداشته شد.'), findsOneWidget);

    // Tap trash icon for note (second item) -> asks confirmation dialog!
    await tester.tap(trashIcons.last);
    await tester.pumpAndSettle();
    expect(find.text('آیا از حذف این یادداشت اطمینان دارید؟'), findsOneWidget);
    await tester.tap(find.text('خیر'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'WorkDetailScreen status bar toggles Read/Want and Shelf picker supports inline + قفسه‌ی جدید with Persian counter',
      (tester) async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final user = _fakeUser();
    final detail = WorkDetail.fromJson(const {
      'slug': 'exit-west',
      'title': 'خروجی غربی',
      'url': '/novel/mohsin-hamid/exit-west',
      'category': 'novel',
      'author': 'محسن حمید',
      'is_premium': false,
      'is_reader_enabled': true,
      'content_html': '<p id="p-1">متن آزمایشی</p>',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authProvider.overrideWith(() => _TestAuthNotifier(user)),
          librarySnapshotProvider.overrideWith(
            () => _TestLibrarySnapshotNotifier(const LibrarySnapshot()),
          ),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: WorkDetailScreen(
              slug: 'exit-west',
              initialDetailOverride: detail,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Reader-enabled works must never render AsbSupportBox outside the native reader
    expect(find.byType(AsbSupportBox, skipOffstage: false), findsNothing);

    // Tap مطالعه کرده‌اید؟ -> transitions to مطالعه کرده‌ام
    expect(find.text('مطالعه کرده‌اید؟'), findsOneWidget);
    await tester.tap(find.text('مطالعه کرده‌اید؟'));
    await tester.pumpAndSettle();
    expect(find.text('مطالعه کرده‌ام'), findsOneWidget);

    // Tap می‌خواهم مطالعه کنم -> clears مطالعه کرده‌ام and activates want
    await tester.tap(find.text('می‌خواهم مطالعه کنم'));
    await tester.pumpAndSettle();
    expect(find.text('مطالعه کرده‌اید؟'), findsOneWidget);

    // Open افزودن به قفسه -> create a new shelf inline!
    await tester.tap(find.text('افزودن به قفسه'));
    await tester.pumpAndSettle();
    expect(
      find.text('چه نامی روی اولین قفسه‌تان می‌گذارید؟'),
      findsOneWidget,
    );

    await tester.tap(find.text('قفسه‌ی جدید'));
    await tester.pumpAndSettle();
    expect(find.text('۰ از ۶۰'), findsOneWidget);
    expect(find.text('نام قفسه'), findsOneWidget);

    const newShelfTitle = 'رمان‌های محبوب';
    await tester.enterText(
      find.byType(TextField).last,
      newShelfTitle,
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        '${PersianUtils.toPersianDigits(newShelfTitle.characters.length)} از ۶۰',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('ایجاد قفسه'));
    await tester.pumpAndSettle();

    expect(find.text('رمان‌های محبوب'), findsOneWidget);
    expect(find.text('در قفسه‌های من'), findsOneWidget);
  });

  test('ReaderSyncService.saveProgress marks completion when forceCompleted is true',
      () async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final libService = LibraryService(
      api: ProviderContainer().read(apiClientProvider),
      db: db,
      supabase: null,
    );
    final syncService = ReaderSyncService(
      api: ProviderContainer().read(apiClientProvider),
      db: db,
      supabase: null,
    );

    await syncService.saveProgress(
      contentSlug: 'short-story-one',
      paragraphId: 'p-end',
      scrollPercent: 100.0,
      forceCompleted: true,
    );

    final status = await libService.getWorkStatus('short-story-one');
    expect(status.isCompleted, isTrue);
    expect(status.percentage, 100.0);
  });

  testWidgets(
      'ReaderScreen shows visible top exit pill, cover fallback, retry and back buttons when offline work fails to load',
      (tester) async {
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final offlineDio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: 'No internet',
            ),
          ),
        ),
      );
    final offlineApi = AsbApiClient(dio: offlineDio);
    final syncService = ReaderSyncService(
      api: offlineApi,
      db: db,
      supabase: null,
    );

    final tempCacheDir = Directory.systemTemp.createTempSync('asb_empty_cache_');
    AsbWorkDetailCache.overrideDirForTest = tempCacheDir;
    addTearDown(() {
      AsbWorkDetailCache.overrideDirForTest = null;
      if (tempCacheDir.existsSync()) tempCacheDir.deleteSync(recursive: true);
    });

    final summary = WorkSummary.fromJson(const {
      'slug': 'missing-offline-work',
      'title': 'داستانِ دانلودنشده',
      'author': 'نویسنده‌ی آزمایشی',
      'url': '/short-story/author/missing-offline-work',
      'category': 'short-story',
      'is_reader_enabled': true,
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          apiClientProvider.overrideWithValue(offlineApi),
          readerSyncServiceProvider.overrideWithValue(syncService),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ReaderScreen(
              slug: 'missing-offline-work',
              initialWork: summary,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تلاش دوباره'), findsOneWidget);
    expect(find.text('بازگشت'), findsOneWidget);
    expect(find.text('داستانِ دانلودنشده'), findsWidgets);
    expect(find.textContaining('برای مطالعه‌ی آفلاین ذخیره نشده'), findsOneWidget);
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.ancestor(
              of: find.byType(ReaderTopBarPill),
              matching: find.byType(AnimatedOpacity),
            ),
          )
          .opacity,
      1.0,
    );
  });

  test(
      'ReaderSyncService guards empty offline HTML saves and falls back to OfflineWorks metadata and AsbWorkDetailCache offline',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tempCacheDir = Directory.systemTemp.createTempSync('asb_detail_cache_');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => tempCacheDir.path);
    AsbWorkDetailCache.overrideDirForTest = tempCacheDir;
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathChannel, null);
      AsbWorkDetailCache.overrideDirForTest = null;
      if (tempCacheDir.existsSync()) tempCacheDir.deleteSync(recursive: true);
    });

    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final offlineDio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: 'Offline',
            ),
          ),
        ),
      );
    final syncService = ReaderSyncService(
      api: AsbApiClient(dio: offlineDio),
      db: db,
      supabase: null,
    );

    await syncService.saveForOffline(
      slug: 'empty-work',
      title: 'اثر خالی',
      html: '   ',
    );
    expect(await db.getOfflineWork('empty-work'), isNull);

    await syncService.saveForOffline(
      slug: 'saved-work',
      title: 'داستان ذخیره‌شده',
      author: 'نویسنده',
      translator: 'مترجم',
      cover: '/images/covers/sample.jpg',
      category: 'short-story',
      html: '<p id="p-1">متن کامل داستان</p>',
    );
    final fromOffline = await syncService.loadWorkHtml('saved-work');
    expect(fromOffline.isOfflineSaved, isTrue);
    expect(fromOffline.detail?.cover, '/images/covers/sample.jpg');
    expect(fromOffline.detail?.title, 'داستان ذخیره‌شده');

    await AsbWorkDetailCache.put(
      'cached-free-work',
      WorkDetail.fromJson(const {
        'slug': 'cached-free-work',
        'title': 'داستانِ کش‌شده',
        'author': 'نویسنده',
        'cover': '/images/covers/cached.jpg',
        'category': 'short-story',
        'is_premium': false,
        'is_reader_enabled': true,
        'content_html': '<p id="p-1">متن کش‌شده برای مطالعه‌ی آفلاین</p>',
      }),
    );
    final fromDiskCache = await syncService.loadWorkHtml('cached-free-work');
    expect(fromDiskCache.isOfflineSaved, isFalse);
    expect(fromDiskCache.detail?.cover, '/images/covers/cached.jpg');
    expect(fromDiskCache.html, contains('متن کش‌شده'));
  });

  test('ProfileService filters free admin and creator gift orders out of Transactions',
      () {
    expect(
      UserOrderRecord.isFreeIssuerGiftRow({
        'order_code': 'ADMIN-1234',
        'provider': 'admin',
        'total_amount': 0,
        'is_gift': true,
      }),
      isTrue,
    );
    expect(
      UserOrderRecord.isFreeIssuerGiftRow({
        'order_code': 'CREATOR-9999',
        'provider': 'creator',
        'total_amount': 0,
        'is_gift': false,
      }),
      isTrue,
    );
    expect(
      UserOrderRecord.isFreeIssuerGiftRow({
        'order_code': 'ADMIN-LEGACY',
        'provider': '',
        'total_amount': 0,
        'is_gift': false,
      }),
      isTrue,
    );
    expect(
      UserOrderRecord.isFreeIssuerGiftRow({
        'order_code': 'ASB-5678',
        'provider': 'bitpay',
        'total_amount': 59000,
        'is_gift': true,
      }),
      isFalse,
    );
  });

  test('AsbAppLinkHandler recognizes ?tip=thanks and ?payment=success returns', () {
    final tip = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/short-story/foo/bar?tip=thanks'),
    );
    expect(tip, isNotNull);
    expect(tip!.showTipThanks, isTrue);
    expect(tip.showPurchaseThanks, isFalse);
    expect(tip.routePath, '/short-story/foo/bar');

    final purchase = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/short-story/foo/bar?payment=success'),
    );
    expect(purchase, isNotNull);
    expect(purchase!.showPurchaseThanks, isTrue);
    expect(purchase.refreshOwnership, isTrue);
    expect(purchase.showTipThanks, isFalse);
  });

  test('WorkComment maps staff and translator roles to Persian labels matching website',
      () {
    const translatorReply = WorkComment(
      id: 'c1',
      url: '/mag/article',
      name: 'فلانی',
      text: 'ممنون از نظر شما.',
      date: '۱ آذر ۱۴۰۵',
      timestamp: 1000,
      role: 'translator',
    );
    expect(translatorReply.isCreatorReply, isTrue);
    expect(translatorReply.displayAuthorLabel, 'پاسخ مترجم اثر');
    expect(translatorReply.displayTargetName, 'مترجم اثر');
    expect(translatorReply.roleCopy?.chipLabel, 'مترجم پاسخ داده');

    expect(
      AsbCommentRoleCopy.fromRawRole('author')?.headerLabel,
      'پاسخ نویسنده‌ی اثر',
    );
    expect(
      AsbCommentRoleCopy.fromRawRole('admin')?.headerLabel,
      'پاسخ نشر اسب',
    );
    expect(
      AsbCommentRoleCopy.fromRawRole('editor')?.headerLabel,
      'پاسخ ویراستار اثر',
    );

    const readerComment = WorkComment(
      id: 'c2',
      url: '/mag/article',
      name: 'خواننده',
      text: 'عالی بود.',
      date: '۱ آذر ۱۴۰۵',
      timestamp: 1001,
    );
    expect(readerComment.isCreatorReply, isFalse);
    expect(readerComment.displayAuthorLabel, 'خواننده');
    expect(readerComment.displayTargetName, 'خواننده');
  });

  test('AsbIcons.novel uses distinct hardcover ribbed-spine icon from AsbIcons.myBooks',
      () {
    expect(AsbIcons.novel, isNot(equals(AsbIcons.myBooks)));
  });

  testWidgets('AsbSupportBox opens TipSheet callback immediately on quick preset tap',
      (tester) async {
    int? pickedAmount;
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              child: AsbSupportBox(
                title: 'داستان نمونه',
                creatorName: 'نویسنده‌ی نمونه',
                onOpenTip: (amt) => pickedAmount = amt,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('۴۰ هزار تومان'));
    await tester.pump();
    expect(pickedAmount, 40000);
  });

  testWidgets('Tip thanks veil renders beating gold heart + سپاسگزاریم and dismisses cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showAsbTipThanksOverlay(ctx),
                child: const Text('play'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('play'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('سپاسگزاریم'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 4500));
    await tester.pumpAndSettle();
    expect(find.text('سپاسگزاریم'), findsNothing);
  });

  testWidgets('Welcome modal displays website Persian copy and closes on button tap',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showAsbWelcomeModal(ctx, forceShow: true),
                  child: const Text('welcome'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('welcome'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.textContaining('به نشر اسب خوش آمدید'), findsOneWidget);
    expect(
      find.textContaining('با حال‌وهوای آثار ما آشنا شوید'),
      findsOneWidget,
    );
    expect(find.text('مشاهده‌ی داستان‌های برق‌آسا'), findsOneWidget);
    expect(find.text('بستن'), findsNothing);
  });

  test('PaymentService.resolveBitpayLaunchUri routes direct BitPay gateway links via worker Referer bridge',
      () {
    final bridged = PaymentService.resolveBitpayLaunchUri(
      'https://bitpay.ir/payment/gateway-554433-get',
    );
    expect(
      bridged.toString(),
      'https://www.asbpub.ir/api/payment/bitpay/go?id=554433',
    );

    final passthrough = PaymentService.resolveBitpayLaunchUri(
      'https://daramet.com/asbpub?donate=80000',
    );
    expect(passthrough.toString(), 'https://daramet.com/asbpub?donate=80000');
  });

  testWidgets(
      'CheckoutSheet renders قیمت پایه and پرداخت, hides manual card-to-card until fallback, and hides tiers when preselected',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: CheckoutSheet(
                slug: 'sample-mag',
                title: 'جستار نمونه',
                price: 50000,
                specialPrice: 100000,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('قیمت پایه'), findsOneWidget);
    expect(find.text('حمایت ویژه'), findsOneWidget);
    expect(find.text('نسخه‌ی عادی'), findsNothing);
    expect(find.text('کارت‌به‌کارت'), findsNothing);
    expect(find.text('پرداخت'), findsOneWidget);
    expect(find.textContaining('ادامه‌ی پرداخت'), findsNothing);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: CheckoutSheet(
                slug: 'sample-mag',
                title: 'جستار نمونه',
                price: 50000,
                specialPrice: 100000,
                preselectedSpecialTier: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('قیمت پایه'), findsNothing);
    expect(find.text('حمایت ویژه'), findsNothing);
  });

  testWidgets('AsbSupportBox formats input live with Persian thousands separator ٬ and shows suffix تومان',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              child: AsbSupportBox(
                title: 'داستان نمونه',
                creatorName: 'نویسنده‌ی نمونه',
                onOpenTip: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('تومان'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '50000');
    await tester.pump();
    final tf = tester.widget<TextField>(find.byType(TextField));
    expect(tf.controller?.text, '۵۰٬۰۰۰');
  });

  test('ReaderHtmlParser gates sample sources & unreferenced footnotes and truncates soft-paywalled articles',
      () {
    const sampleHtml = '''
<p id="p-1">پاراگراف اول نمونه<sup id="fnref-1"><a class="footnote-ref" href="#fn-1">۱</a></sup>.</p>
<div class="footnote"><ol>
<li id="fn-1"><p>پانویس بخش نمونه</p></li>
<li id="fn-2"><p>پانویس بخش پولی که نباید بیاید</p></li>
</ol></div>
<div class="sources-container"><h3>سرچشمه‌ها</h3><p>منبع اول</p></div>
''';
    final sampleDoc = ReaderHtmlParser.parse(sampleHtml, isSampleLocked: true);
    expect(sampleDoc.blocks.length, 1);
    expect(sampleDoc.footnotes.length, 1);
    expect(sampleDoc.footnotes.first.id, 'fn-1');

    const softHtml = '''
<p id="p-1">بخش رایگان جستار.</p>
<div class="soft-paywall-fade"><p id="p-2">بخش پس از ورود.</p></div>
<div class="soft-paywall-cta"><a href="#login">ورود | ثبت‌نام</a></div>
''';
    final softDoc =
        ReaderHtmlParser.parse(softHtml, stopAtSoftPaywall: true);
    expect(softDoc.blocks.map((b) => b.plainText).toList(), ['بخش رایگان جستار.']);

    final fullDoc = ReaderHtmlParser.parse(softHtml, stopAtSoftPaywall: false);
    expect(fullDoc.blocks.length, 2);
  });

  testWidgets('Reader progress overlays render نمونه instead of numeric percentage when sample locked',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: Stack(
            children: [
              ReaderHiddenProgressEdge(
                theme: ReaderThemeKind.light,
                progressPercent: 99,
                bottomSafeInset: 0,
                isSampleLocked: true,
              ),
              Positioned(
                top: 40,
                left: 0,
                right: 0,
                child: ReaderBottomProgressPill(
                  theme: ReaderThemeKind.dark,
                  progressPercent: 99,
                  onSeekPercent: _noopSeek,
                  isSampleLocked: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('نمونه'), findsNWidgets(2));
    expect(find.text('۹۹٪'), findsNothing);
  });

  test('buildCreatorPortfolio uses نوشته‌ی مشترک با for co-authors and نوشته‌ی for translators',
      () {
    const sharedWork = CreatorWorkRef(
      slug: 'is-geography-destiny-for-a-novelist',
      title: 'آیا جغرافیا سرنوشت رمان‌نویس را رقم می‌زند؟',
      url: '/main/magazine/mohsin-hamid/is-geography-destiny-for-a-novelist',
      cover: '',
      category: 'magazine',
      authorsPlain: 'محسن حامد، تامِس مالِن',
      authorList: ['محسن حامد', 'تامِس مالِن'],
      isPremium: false,
      price: 0,
    );
    const mallon = CreatorModel(
      name: 'تامِس مالِن',
      slug: 'thomas-mallon',
      image: '',
      roles: ['نویسنده'],
      socials: {},
      bioHtml: '',
      authoredWorks: [sharedWork],
      translatedWorks: [],
      editedWorks: [],
      designedWorks: [],
    );
    final mallonPortfolio = buildCreatorPortfolio(mallon, const []);
    expect(
      mallonPortfolio.entries.single.bylineLabel,
      'نوشته‌ی مشترک با محسن حامد',
    );

    const soloTranslator = CreatorModel(
      name: 'دومان بهرامی',
      slug: 'duman-bahrami',
      image: '',
      roles: ['مترجم'],
      socials: {},
      bioHtml: '',
      authoredWorks: [],
      translatedWorks: [sharedWork],
      editedWorks: [],
      designedWorks: [],
    );
    final transPortfolio = buildCreatorPortfolio(soloTranslator, const []);
    expect(
      transPortfolio.entries.single.bylineLabel,
      'نوشته‌ی محسن حامد، تامِس مالِن',
    );
  });

  test('AppInstallStats.fromJson parses backend counts and fallback sums', () {
    final full = AppInstallStats.fromJson(const {
      'total': 42,
      'android': 18,
      'pwa': 24,
      'pwa_android': 14,
      'pwa_ios': 8,
      'pwa_desktop': 2,
    });
    expect(full.total, 42);
    expect(full.android, 18);
    expect(full.pwa, 24);
    expect(full.pwaAndroid, 14);
    expect(full.pwaIos, 8);
    expect(full.pwaDesktop, 2);

    final computed = AppInstallStats.fromJson(const {
      'android': 5,
      'pwa_android': 3,
      'pwa_ios': 2,
      'pwa_desktop': 1,
    });
    expect(computed.pwa, 6);
    expect(computed.total, 11);
  });

  testWidgets('GoldStatCounter renders single combined count and label without breakdown',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: GoldStatCounter(
              value: '۴۲',
              label: 'نصب برنامه‌ی اسب',
            ),
          ),
        ),
      ),
    );
    expect(find.text('۴۲'), findsOneWidget);
    expect(find.text('نصب برنامه‌ی اسب'), findsOneWidget);
  });

  testWidgets('CheckoutSheet wraps body in opaque Material surface and formats PayPal Euro in Persian digits',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: CheckoutSheet(
              slug: 'exit-west',
              title: 'خروجی غربی',
              price: 120000,
              hasPaypal: true,
              paypalPrice: 6.50,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final surfaceMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byType(CheckoutSheet),
        matching: find.byWidgetPredicate(
          (w) => w is Material && w.color == AsbPalette.light.surface,
        ),
      ),
    );
    expect(surfaceMaterial.color, AsbPalette.light.surface);
    expect(find.textContaining('۶٫۵۰ یورو'), findsWidgets);
  });

  testWidgets('AsbPaywallTierPicker displays خارج از ایران Euro and داخل ایران Toman tiers and selects Euro special',
      (tester) async {
    var specialPicked = false;
    var euroPicked = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: AsbPaywallTierPicker(
              price: 120000,
              specialPrice: 240000,
              hasPaypal: true,
              paypalPrice: 6.50,
              specialPaypalPrice: 13.00,
              selectedSpecial: false,
              selectedEuro: false,
              onChanged: ({required special, required euro}) {
                specialPicked = special;
                euroPicked = euro;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('خارج از ایران'), findsOneWidget);
    expect(find.text('داخل ایران'), findsOneWidget);
    expect(find.text('۶٫۵۰ یورو'), findsOneWidget);
    expect(find.text('۱۳٫۰۰ یورو'), findsOneWidget);
    expect(find.text('۱۲۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.text('۲۴۰٬۰۰۰ تومان'), findsOneWidget);

    await tester.tap(find.text('۱۳٫۰۰ یورو'));
    await tester.pump();
    expect(specialPicked, isTrue);
    expect(euroPicked, isTrue);
  });

  testWidgets('CheckoutSheet outside reader shows Euro + Toman tiers and preselects PayPal on Euro tap or preselection',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: CheckoutSheet(
              slug: 'exit-west',
              title: 'خروجی غربی',
              price: 120000,
              specialPrice: 240000,
              hasPaypal: true,
              paypalPrice: 6.50,
              specialPaypalPrice: 13.00,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('خارج از ایران'), findsOneWidget);
    expect(find.text('۶٫۵۰ یورو'), findsOneWidget);
    expect(find.text('۱۳٫۰۰ یورو'), findsOneWidget);

    await tester.tap(find.text('۱۳٫۰۰ یورو'));
    await tester.pump();
    expect(find.textContaining('پی‌پال (ارزی، ۱۳٫۰۰ یورو)'), findsOneWidget);

    // Preselected Euro special tier hides duplicate cards and preselects PayPal at ۱۳٫۰۰ یورو.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: CheckoutSheet(
              slug: 'exit-west',
              title: 'خروجی غربی',
              price: 120000,
              specialPrice: 240000,
              hasPaypal: true,
              paypalPrice: 6.50,
              specialPaypalPrice: 13.00,
              preselectedSpecialTier: true,
              preselectedEuroLane: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('خارج از ایران'), findsNothing);
    expect(find.textContaining('پی‌پال (ارزی، ۱۳٫۰۰ یورو)'), findsOneWidget);
  });

  test('PersianDigitsInputFormatter converts ASCII & Arabic digits live while preserving E.164 normalization',
      () {
    const fmt = PersianDigitsInputFormatter();
    final fromAscii = fmt.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(
        text: '09306477741',
        selection: TextSelection.collapsed(offset: 11),
      ),
    );
    expect(fromAscii.text, '۰۹۳۰۶۴۷۷۷۴۱');
    expect(fromAscii.selection.baseOffset, 11);
    expect(PersianUtils.normalizeIranPhone(fromAscii.text), '+989306477741');

    final fromArabic = fmt.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(text: '٠٩٣٠٦٤٧٧٧٤١'),
    );
    expect(fromArabic.text, '۰۹۳۰۶۴۷۷۷۴۱');
    expect(PersianUtils.normalizeIranPhone(fromArabic.text), '+989306477741');
  });

  test('AsbWorkDetailCache.getSync hits memory cache immediately and clears for test',
      () async {
    AsbWorkDetailCache.clearMemoryCacheForTest();
    expect(AsbWorkDetailCache.getSync('cached-story-mem'), isNull);

    final detail = WorkDetail.fromJson(const {
      'book_id': 'c1',
      'slug': 'cached-story-mem',
      'title': 'داستان کش‌شده',
      'author': 'نویسنده',
      'url': '/cached-story-mem',
      'key': '/cached-story-mem',
      'cover': '',
      'category': 'short-story',
      'is_premium': false,
      'price': 0,
      'content_html': '<p id="p-1">متن آزمایشی</p>',
    });
    await AsbWorkDetailCache.put('cached-story-mem', detail);
    final hit = AsbWorkDetailCache.getSync('cached-story-mem');
    expect(hit, isNotNull);
    expect(hit!.title, 'داستان کش‌شده');
    AsbWorkDetailCache.clearMemoryCacheForTest();
    expect(AsbWorkDetailCache.getSync('cached-story-mem'), isNull);
  });

  testWidgets('AsbSiteFooter omits پدیدآورندگان and shows نمادها و مجوزها; Telegram & brandCream unified',
      (tester) async {
    expect(AsbIcons.contactTelegramSend, AsbIcons.telegram);
    expect(AsbColors.brandCream, const Color(0xFFF3EFE3));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: const Scaffold(
            appBar: AsbWordmarkHeader(),
            body: SingleChildScrollView(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: AsbSiteFooter(topSpacing: 0),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('پدیدآورندگان'), findsNothing);
    expect(find.text('نمادها و مجوزها'), findsOneWidget);
    final creamPics = tester.widgetList<SvgPicture>(find.byType(SvgPicture)).where(
          (w) =>
              w.colorFilter ==
              const ColorFilter.mode(AsbColors.brandCream, BlendMode.srcIn),
        );
    expect(creamPics.length, greaterThanOrEqualTo(2));
  });

  testWidgets('Guest paywalls render exact site copy for soft-paywall and paid magazine articles',
      (tester) async {
    final softDetail = WorkDetail.fromJson(const {
      'book_id': 'm-soft',
      'slug': 'soft-essay',
      'title': 'جستار نرم',
      'author': 'نویسنده',
      'url': '/main/magazine/a/soft-essay',
      'key': '/soft-essay',
      'cover': '',
      'category': 'magazine',
      'is_premium': false,
      'is_reader_enabled': false,
      'has_soft_paywall': true,
      'price': 0,
      'content_html':
          '<p id="p-1">بخش نخست مقاله.</p><div class="soft-paywall-fade"><p id="p-2">ادامه.</p></div>',
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: WorkDetailScreen(
            slug: 'soft-essay',
            initialDetailOverride: softDetail,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('برای ادامه‌ی مطالعه لطفاً وارد شوید یا ثبت‌نام کنید.'),
      findsOneWidget,
    );

    final paidMagDetail = WorkDetail.fromJson(const {
      'book_id': 'm-paid',
      'slug': 'paid-essay',
      'title': 'جستار ویژه',
      'author': 'نویسنده',
      'url': '/main/magazine/a/paid-essay',
      'key': '/paid-essay',
      'cover': '',
      'category': 'magazine',
      'is_premium': true,
      'is_reader_enabled': false,
      'price': 50000,
      'active_price': 50000,
      'teaser_html': '<p id="p-1">بخش رایگان جستار.</p>',
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableUpdateProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: WorkDetailScreen(
            slug: 'paid-essay',
            initialDetailOverride: paidMagDetail,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('برای پرداخت و مطالعه‌ی متن کامل اثر وارد شوید یا ثبت‌نام کنید.'),
      findsOneWidget,
    );
  });

  test('PaymentInitResult & GiftLookupResult parse Worker keys accurately', () {
    final init = PaymentInitResult.fromJson({
      'url': 'https://t.me/asb_pub_billing_bot?start=BUY-123',
      'trackingCode': 'ASB-123',
      'amount': 50000,
      'finalAmount': 50321,
      'cardNumber': '6037991122334455',
      'provider': 'telegram',
      'needsDecision': true,
      'pendingOrderId': 'ord-99',
      'pendingCode': 'ASB-99',
      'pendingProvider': 'paypal',
      'pendingAmount': 5,
    });
    expect(init.finalAmount, 50321);
    expect(init.needsDecision, isTrue);
    expect(init.pendingOrderId, 'ord-99');
    expect(init.pendingCode, 'ASB-99');
    expect(init.pendingProvider, 'paypal');
    expect(init.pendingAmount, 5);

    final gift = GiftLookupResult.fromJson({
      'ok': true,
      'code': 'GIFT-1234-ABCD',
      'content_slug': 'exit-west',
      'workTitle': 'خروجی غربی',
      'workCreator': 'محسن حامد',
      'cover': '/images/exit-west.webp',
      'senderName': 'امیر',
      'recipientName': 'سارا',
      'cardTheme': 'night',
    });
    expect(gift.valid, isTrue);
    expect(gift.title, 'خروجی غربی');
    expect(gift.author, 'محسن حامد');
    expect(gift.cover, '/images/exit-west.webp');
  });

  testWidgets('AsbCardToCardDetailsBox shows Persian card, owner, Toman amount & copies Rial',
      (tester) async {
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copiedText = (call.arguments as Map)['text']?.toString();
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AsbTheme.light(),
        home: const Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: AsbCardToCardDetailsBox(
                order: PaymentInitResult(
                  trackingCode: 'ASB-777',
                  amount: 50000,
                  finalAmount: 50321,
                  cardNumber: '6037991122334455',
                  provider: 'telegram',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('۶۰۳۷'), findsOneWidget);
    expect(find.text('به نام امیرمحمد شیرازیان'), findsOneWidget);
    expect(find.text(PersianUtils.formatToman(50321)), findsOneWidget);

    await tester.tap(find.text('کپی مبلغ'));
    await tester.pump();
    expect(copiedText, '503210');

    await tester.tap(find.text('کپی شماره‌کارت'));
    await tester.pump();
    expect(copiedText, '6037991122334455');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('GiftCheckoutSheet switches to Card-to-Card panel on BitPay manual fallback',
      (tester) async {
    final fakePayment = _FakeFallbackGiftPaymentService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          paymentServiceProvider.overrideWithValue(fakePayment),
        ],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: GiftCheckoutSheet(
                slug: 'exit-west',
                title: 'خروجی غربی',
                price: 50000,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'سارا');
    final giftSubmitBtn = find.textContaining('پرداخت و ساخت کارت هدیه');
    await tester.ensureVisible(giftSubmitBtn);
    await tester.pumpAndSettle();
    await tester.tap(giftSubmitBtn);
    await tester.pumpAndSettle();

    // Confirm single VPN dialog
    await tester.tap(find.text('ادامه و ورود به درگاه پرداخت'));
    await tester.pumpAndSettle();

    expect(find.text('بررسی وضعیت پرداخت و ساخت کارت هدیه'), findsOneWidget);
    expect(find.text(PersianUtils.formatToman(50412)), findsOneWidget);
    expect(find.textContaining('۶۰۳۷'), findsOneWidget);
  });

  test('AsbEmailAllowlist, ReaderHtmlParser isDropCap, AppUpdateInfo & gift_success link behave accurately',
      () {
    expect(AsbEmailAllowlist.isAllowed('user@gmail.com'), isTrue);
    expect(AsbEmailAllowlist.isAllowed('reader@proton.me'), isTrue);
    expect(AsbEmailAllowlist.isAllowed('spam@tempmail.org'), isFalse);

    final parsed = ReaderHtmlParser.parse(
      '<p id="p-1">  <span class="drop-cap">ا</span>ولین جمله.</p>',
    );
    expect(parsed.blocks.single.inlineSpans.first.isDropCap, isTrue);

    final upd = AppUpdateInfo.fromJson({
      'versionCode': 13,
      'versionName': '0.8',
      'url': 'https://github.com/asbpub/releases/v0.8/app.apk',
      'urls': {
        'arm64-v8a':
            'https://github.com/asbpub/asbpub-flutter/releases/download/v0.8/asbpub-0.8-arm64.apk',
      },
    });
    expect(
      upd.downloadUrl,
      'https://github.com/asbpub/asbpub-flutter/releases/download/v0.8/asbpub-0.8-arm64.apk',
    );

    final giftReturn = AsbAppLinkHandler.resolveUri(
      Uri.parse('https://www.asbpub.ir/novel/mohsin-hamid/exit-west?payment=gift_success'),
    );
    expect(giftReturn?.showGiftSuccess, isTrue);
    expect(giftReturn?.showPurchaseThanks, isFalse);
  });
}

class _FakeFallbackGiftPaymentService extends PaymentService {
  _FakeFallbackGiftPaymentService() : super(AsbApiClient());

  @override
  Future<GiftEligibilityResult> checkGiftEligibility(String slug) async =>
      const GiftEligibilityResult();

  @override
  Future<PaymentInitResult> initPayment({
    required String slug,
    required String type,
    String? tier,
    String? buyerName,
    String? returnTo,
    String? adoptOrderId,
    String? discountCode,
    bool isGift = false,
    String? senderName,
    String? recipientName,
    String? recipientEmail,
    String? giftMessage,
    String? cardTheme,
  }) async {
    if (type == 'bitpay') {
      return const PaymentInitResult(fallback: 'manual', fallbackReason: 'off');
    }
    return const PaymentInitResult(
      trackingCode: 'GIFT-ORD-412',
      amount: 50000,
      finalAmount: 50412,
      cardNumber: '6037991122334455',
      provider: 'telegram',
    );
  }
}

void _noopSeek(double _) {}
