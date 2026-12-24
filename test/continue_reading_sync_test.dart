import 'package:asbpub_app/core/database/app_database.dart';
import 'package:asbpub_app/core/models/work_detail.dart';
import 'package:asbpub_app/core/models/work_summary.dart';
import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/providers/catalog_providers.dart';
import 'package:asbpub_app/core/providers/core_providers.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/auth/auth_provider.dart';
import 'package:asbpub_app/features/library/library_service.dart';
import 'package:asbpub_app/features/reader/reader_screen.dart';
import 'package:asbpub_app/features/reader/reader_sync_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAuthNotifier extends AuthNotifier {
  @override
  AsbAuthState build() => const AsbAuthState();
}

class _CountingLibraryNotifier extends LibrarySnapshotNotifier {
  int buildCount = 0;

  @override
  Future<LibrarySnapshot> build() async {
    buildCount += 1;
    return const LibrarySnapshot();
  }
}

class _FakeSyncService extends ReaderSyncService {
  _FakeSyncService({required super.api, required super.db})
      : super(supabase: null);

  @override
  Future<LoadedReaderContent> loadWorkHtml(String slug) async {
    final paras = List<String>.generate(
      40,
      (i) =>
          '<p id="p-test-$i">بند شماره‌ی $i از یک داستان آزمایشی طولانی برای بررسی اسکرول و ثبت خودکار پیشرفت مطالعه در برنامه‌ی اسب.</p>',
    ).join('\n');
    final html = '<h2 id="p-head">فصل نخست</h2>\n$paras';
    return LoadedReaderContent(
      html: html,
      isOfflineSaved: false,
      detail: WorkDetail.fromSummaryFallback(_work(slug), contentHtml: html),
    );
  }

  @override
  Future<ReaderAnnotationsBundle> loadLocalAnnotations(String slug) async =>
      const ReaderAnnotationsBundle();

  @override
  Future<ReaderAnnotationsBundle?> pullRemoteAnnotations(String slug) async =>
      null;
}

WorkSummary _work(
  String slug, {
  bool isPremium = false,
  bool isReaderEnabled = true,
}) =>
    WorkSummary(
      bookId: slug,
      slug: slug,
      title: slug,
      author: 'نویسنده',
      translator: '',
      url: '/$slug',
      key: '/$slug',
      cover: '',
      category: 'short-story',
      isPremium: isPremium,
      price: isPremium ? 10000 : 0,
      isReaderEnabled: isReaderEnabled,
    );

void main() {
  test(
      'LibraryProgressItem.isInProgress allows 95..99% uncompleted and excludes completed/100%',
      () {
    expect(
      const LibraryProgressItem(slug: 'a', percentage: 95.0, isCompleted: false)
          .isInProgress,
      isTrue,
    );
    expect(
      const LibraryProgressItem(slug: 'b', percentage: 98.5, isCompleted: false)
          .isInProgress,
      isTrue,
    );
    expect(
      const LibraryProgressItem(slug: 'c', percentage: 20.0, isCompleted: true)
          .isInProgress,
      isFalse,
    );
    expect(
      const LibraryProgressItem(slug: 'd', percentage: 100.0, isCompleted: false)
          .isInProgress,
      isFalse,
    );
  });

  test(
      'LibraryService.mergeProgressRows preserves cloud completion even when a newer local row has 2%',
      () {
    final cloud = [
      const LibraryProgressItem(
        slug: 'epicac',
        paragraphId: 'p-1',
        percentage: 100.0,
        isCompleted: true,
        updatedAt: '2026-12-10T10:00:00Z',
      ),
      const LibraryProgressItem(
        slug: 'near-end',
        paragraphId: 'p-90',
        percentage: 97.0,
        isCompleted: false,
        updatedAt: '2026-12-12T10:00:00Z',
      ),
    ];
    final local = [
      LocalProgressData(
        contentSlug: 'epicac',
        paragraphId: 'p-2',
        scrollPercent: 2.0,
        readingSeconds: 15,
        updatedAt: DateTime.utc(2026, 12, 12, 20, 0),
        synced: true,
      ),
    ];

    final merged = LibraryService.mergeProgressRows(
      cloudItems: cloud,
      localRows: local,
    );
    final bySlug = {for (final m in merged) m.slug: m};

    expect(bySlug['epicac']?.isFinished, isTrue);
    expect(bySlug['epicac']?.percentage, 100.0);
    expect(bySlug['epicac']?.isInProgress, isFalse);
    expect(bySlug['near-end']?.isInProgress, isTrue);

    final snap = LibrarySnapshot(progressItems: merged);
    expect(snap.inProgressItems.map((e) => e.slug), ['near-end']);
  });

  test(
      'LibrarySnapshot.inProgressItemsForCatalog excludes non-reader and unowned premium works',
      () {
    final snap = LibrarySnapshot(
      ownedSlugs: const ['owned-novel'],
      progressItems: const [
        LibraryProgressItem(slug: 'free-story', percentage: 96.0),
        LibraryProgressItem(slug: 'flash-no-reader', percentage: 40.0),
        LibraryProgressItem(slug: 'unowned-novel', percentage: 25.0),
        LibraryProgressItem(slug: 'owned-novel', percentage: 6.0),
      ],
    );
    final bookBySlug = {
      'free-story': _work('free-story'),
      'flash-no-reader': _work('flash-no-reader', isReaderEnabled: false),
      'unowned-novel': _work('unowned-novel', isPremium: true),
      'owned-novel': _work('owned-novel', isPremium: true),
    };

    final filtered = snap.inProgressItemsForCatalog(bookBySlug);
    expect(
      filtered.map((e) => e.slug).toSet(),
      {'free-story', 'owned-novel'},
    );
  });

  testWidgets(
      'Popping ReaderScreen after scrolling invalidates both continueReadingProvider and librarySnapshotProvider safely',
      (tester) async {
    SharedPreferences.setMockInitialValues(const {});
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final countingLibrary = _CountingLibraryNotifier();
    var continueBuilds = 0;
    final syncService = _FakeSyncService(
      api: AsbApiClient(),
      db: db,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authProvider.overrideWith(_TestAuthNotifier.new),
          readerSyncServiceProvider.overrideWithValue(syncService),
          librarySnapshotProvider.overrideWith(() => countingLibrary),
          continueReadingProvider.overrideWith((ref) async {
            continueBuilds += 1;
            return db.select(db.localProgress).get();
          }),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Consumer(
            builder: (context, ref, _) {
              ref.watch(continueReadingProvider);
              ref.watch(librarySnapshotProvider);
              return Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ReaderScreen(slug: 'sync-test'),
                        ),
                      );
                    },
                    child: const Text('باز کردن'),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final initialContinueBuilds = continueBuilds;
    final initialLibBuilds = countingLibrary.buildCount;

    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -450));
    await tester.pump(const Duration(milliseconds: 200));

    // Pop reader before the 900ms debounce expires -> dispose must save & invalidate both providers
    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(continueBuilds, greaterThan(initialContinueBuilds));
    expect(countingLibrary.buildCount, greaterThan(initialLibBuilds));
  });

  test(
      'ReaderSyncService.saveProgress does not overwrite existing progress with non-forced 0%',
      () async {
    SharedPreferences.setMockInitialValues(const {});
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final syncService = ReaderSyncService(
      api: AsbApiClient(),
      db: db,
      supabase: null,
    );

    await syncService.saveProgress(
      contentSlug: 'short-story/author/sample-work',
      paragraphId: 'p-40',
      scrollPercent: 40.0,
    );
    await syncService.saveProgress(
      contentSlug: 'sample-work',
      paragraphId: 'p-1',
      scrollPercent: 0.0,
      forceCompleted: false,
    );

    final row = await db.getProgress('sample-work');
    expect(row, isNotNull);
    expect(row!.paragraphId, 'p-40');
    expect(row.scrollPercent, 40.0);
  });

  testWidgets(
      'Popping ReaderScreen without scrolling does not persist 0% progress',
      (tester) async {
    SharedPreferences.setMockInitialValues(const {});
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final countingLibrary = _CountingLibraryNotifier();
    final syncService = _FakeSyncService(
      api: AsbApiClient(),
      db: db,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authProvider.overrideWith(_TestAuthNotifier.new),
          readerSyncServiceProvider.overrideWithValue(syncService),
          librarySnapshotProvider.overrideWith(() => countingLibrary),
          continueReadingProvider.overrideWith(
            (ref) => db.select(db.localProgress).get(),
          ),
        ],
        child: MaterialApp(
          theme: AsbTheme.dark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            const ReaderScreen(slug: 'no-scroll-test'),
                      ),
                    );
                  },
                  child: const Text('باز کردن'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();

    Navigator.of(tester.element(find.byType(ReaderScreen))).pop();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(await db.getProgress('no-scroll-test'), isNull);
  });

  test(
      'LibraryService.toggleWorkFinished(finished: false, startReadingAgain: true) returns finished work to 1% inProgress',
      () async {
    SharedPreferences.setMockInitialValues(const {});
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final lib = LibraryService(api: AsbApiClient(), db: db, supabase: null);

    await lib.toggleWorkFinished(slug: 'adams-task', finished: true);
    var row = await db.getProgress('adams-task');
    expect(row?.scrollPercent, 100.0);

    await lib.toggleWorkFinished(
      slug: 'adams-task',
      finished: false,
      startReadingAgain: true,
    );
    row = await db.getProgress('adams-task');
    expect(row?.scrollPercent, 1.0);

    final merged = LibraryService.mergeProgressRows(
      cloudItems: const [],
      localRows: [row!],
    );
    final snap = LibrarySnapshot(progressItems: merged);
    expect(snap.inProgressItems.map((e) => e.slug), ['adams-task']);
  });

  test(
      'continueReadingProvider returns empty list when logged out even if localProgress has rows',
      () async {
    SharedPreferences.setMockInitialValues(const {});
    final db = AsbDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.upsertProgress(
      LocalProgressCompanion.insert(
        contentSlug: 'the-fight',
        paragraphId: const Value('p-12'),
        scrollPercent: const Value(38.0),
        readingSeconds: const Value(120),
        updatedAt: Value(DateTime.utc(2026, 12, 24, 18, 0)),
        synced: const Value(false),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        authProvider.overrideWith(_TestAuthNotifier.new),
      ],
    );
    addTearDown(container.dispose);

    final rows = await container.read(continueReadingProvider.future);
    expect(rows, isEmpty);
  });
}
