import 'package:asbpub_app/core/database/app_database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AsbDatabase db;

  setUp(() {
    db = AsbDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('AsbDatabase stores and queries catalog, offline works, and reader data',
      () async {
    await db.replaceCachedBooks([
      CachedBooksCompanion.insert(
        slug: 'exit-west',
        title: 'خروجی غربی',
        url: '/novel/mohsin-hamid/exit-west',
        storageKey: '/main/novel/mohsin-hamid/exit-west',
        isPremium: const Value(true),
        price: const Value(90000),
        sortIndex: const Value(0),
      ),
    ]);

    final cached = await db.getAllCachedBooks();
    expect(cached, hasLength(1));
    expect(cached.first.title, 'خروجی غربی');

    await db.saveOfflineWork(
      OfflineWorksCompanion.insert(
        slug: 'exit-west',
        title: 'خروجی غربی',
        contentHtml: '<p id="p-11223344">متن آفلاین</p>',
      ),
    );
    final offline = await db.getOfflineWork('exit-west');
    expect(offline, isNotNull);
    expect(offline!.contentHtml, contains('p-11223344'));

    await db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: 'hl-1',
        contentSlug: 'exit-west',
        paragraphId: 'p-11223344',
        startOffset: 0,
        endOffset: 10,
        selectedText: 'متن آفلاین',
      ),
    );
    expect(await db.getActiveHighlights('exit-west'), hasLength(1));

    await db.upsertNote(
      LocalNotesCompanion.insert(
        id: 'note-1',
        contentSlug: 'exit-west',
        paragraphId: 'p-11223344',
        noteText: 'یادداشت نمونه',
      ),
    );
    expect(await db.getActiveNotes('exit-west'), hasLength(1));

    await db.upsertBookmark(
      LocalBookmarksCompanion.insert(
        id: 'bm-1',
        contentSlug: 'exit-west',
        paragraphId: 'p-11223344',
      ),
    );
    expect(await db.getActiveBookmarks('exit-west'), hasLength(1));

    await db.upsertProgress(
      LocalProgressCompanion.insert(
        contentSlug: 'exit-west',
        paragraphId: const Value('p-11223344'),
        scrollPercent: const Value(42.5),
        readingSeconds: const Value(180),
      ),
    );
    final progress = await db.getProgress('exit-west');
    expect(progress?.scrollPercent, 42.5);

    final qId = await db.enqueueSync(
      SyncQueueCompanion.insert(
        entityType: 'highlight',
        entityId: 'hl-1',
        operation: 'upsert',
        payloadJson: '{}',
      ),
    );
    expect(await db.getPendingSyncQueue(), hasLength(1));
    await db.removeSyncQueueItem(qId);
    expect(await db.getPendingSyncQueue(), isEmpty);
  });
}
