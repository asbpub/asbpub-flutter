import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../security/offline_vault_cipher.dart';

part 'app_database.g.dart';

/// Cached catalog entries from `data/books.json` for instant startup & offline browse.
class CachedBooks extends Table {
  TextColumn get slug => text()();
  TextColumn get bookId => text().withDefault(const Constant(''))();
  TextColumn get title => text()();
  TextColumn get author => text().withDefault(const Constant(''))();
  TextColumn get translator => text().withDefault(const Constant(''))();
  TextColumn get url => text()();
  TextColumn get storageKey => text()();
  TextColumn get cover => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant(''))();
  BoolColumn get isPremium => boolean().withDefault(const Constant(false))();
  IntColumn get price => integer().withDefault(const Constant(0))();
  BoolColumn get isReaderEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  DateTimeColumn get cachedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {slug};
}

/// Downloaded works for true offline reading (free full HTML or owned paid chunks).
class OfflineWorks extends Table {
  TextColumn get slug => text()();
  TextColumn get bookId => text().withDefault(const Constant(''))();
  TextColumn get title => text()();
  TextColumn get author => text().withDefault(const Constant(''))();
  TextColumn get translator => text().withDefault(const Constant(''))();
  TextColumn get cover => text().withDefault(const Constant(''))();
  TextColumn get category => text().withDefault(const Constant(''))();
  BoolColumn get isPremium => boolean().withDefault(const Constant(false))();
  TextColumn get contentHtml => text()();
  TextColumn get metadataJson => text().withDefault(const Constant('{}'))();
  DateTimeColumn get downloadedAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {slug};
}

/// Local mirror of Supabase `highlights`, keyed by `content_slug` + `#p-*` + UTF-16 offsets.
class LocalHighlights extends Table {
  TextColumn get id => text()();
  TextColumn get remoteId => text().nullable()();
  TextColumn get contentSlug => text()();
  TextColumn get paragraphId => text()();
  IntColumn get startOffset => integer()();
  IntColumn get endOffset => integer()();
  TextColumn get selectedText => text()();
  TextColumn get color => text().withDefault(const Constant('yellow'))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local mirror of Supabase `notes`.
class LocalNotes extends Table {
  TextColumn get id => text()();
  TextColumn get remoteId => text().nullable()();
  TextColumn get contentSlug => text()();
  TextColumn get paragraphId => text()();
  IntColumn get startOffset => integer().nullable()();
  IntColumn get endOffset => integer().nullable()();
  TextColumn get selectedText => text().withDefault(const Constant(''))();
  TextColumn get noteText => text()();
  TextColumn get color => text().withDefault(const Constant('yellow'))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local mirror of Supabase `bookmarks`.
class LocalBookmarks extends Table {
  TextColumn get id => text()();
  TextColumn get remoteId => text().nullable()();
  TextColumn get contentSlug => text()();
  TextColumn get paragraphId => text()();
  TextColumn get snippet => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local mirror of Supabase `reading_progress`.
class LocalProgress extends Table {
  TextColumn get contentSlug => text()();
  TextColumn get paragraphId => text().withDefault(const Constant(''))();
  RealColumn get scrollPercent => real().withDefault(const Constant(0.0))();
  IntColumn get readingSeconds => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {contentSlug};
}

/// Outbox queue for mutations made while offline, flushed on reconnect.
class SyncQueue extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
}

@DriftDatabase(
  tables: [
    CachedBooks,
    OfflineWorks,
    LocalHighlights,
    LocalNotes,
    LocalBookmarks,
    LocalProgress,
    SyncQueue,
  ],
)
class AsbDatabase extends _$AsbDatabase {
  AsbDatabase([QueryExecutor? executor])
      : super(executor ?? driftDatabase(name: 'asbpub_app'));

  @override
  int get schemaVersion => 1;

  Future<void> replaceCachedBooks(List<CachedBooksCompanion> entries) async {
    await transaction(() async {
      await delete(cachedBooks).go();
      await batch((b) {
        b.insertAllOnConflictUpdate(cachedBooks, entries);
      });
    });
  }

  Future<List<CachedBook>> getAllCachedBooks() {
    return (select(cachedBooks)
          ..orderBy([(t) => OrderingTerm.asc(t.sortIndex)]))
        .get();
  }

  Future<void> saveOfflineWork(OfflineWorksCompanion entry) async {
    var nextEntry = entry;
    if (entry.contentHtml.present && entry.contentHtml.value.isNotEmpty) {
      final encHtml =
          await OfflineVaultCipher.encryptString(entry.contentHtml.value);
      nextEntry = nextEntry.copyWith(contentHtml: Value(encHtml));
    }
    if (entry.metadataJson.present &&
        entry.metadataJson.value.isNotEmpty &&
        entry.metadataJson.value != '{}') {
      final encMeta =
          await OfflineVaultCipher.encryptString(entry.metadataJson.value);
      nextEntry = nextEntry.copyWith(metadataJson: Value(encMeta));
    }
    await into(offlineWorks).insertOnConflictUpdate(nextEntry);
  }

  Future<OfflineWork> _decryptOfflineWork(OfflineWork row) async {
    final decHtml = await OfflineVaultCipher.decryptString(row.contentHtml);
    final decMeta = await OfflineVaultCipher.decryptString(row.metadataJson);
    final html = decHtml ?? '';
    final meta = decMeta ?? '{}';
    if (html == row.contentHtml && meta == row.metadataJson) {
      return row;
    }
    return row.copyWith(
      contentHtml: html,
      metadataJson: meta,
    );
  }

  Future<OfflineWork?> getOfflineWork(String slug) async {
    final row = await (select(offlineWorks)..where((t) => t.slug.equals(slug)))
        .getSingleOrNull();
    if (row == null) return null;
    return _decryptOfflineWork(row);
  }

  Future<List<OfflineWork>> getAllOfflineWorks() async {
    final rows = await (select(offlineWorks)
          ..orderBy([(t) => OrderingTerm.desc(t.downloadedAt)]))
        .get();
    return Future.wait(rows.map(_decryptOfflineWork));
  }

  Future<int> deleteOfflineWork(String slug) {
    return (delete(offlineWorks)..where((t) => t.slug.equals(slug))).go();
  }

  Future<void> upsertHighlight(LocalHighlightsCompanion entry) {
    return into(localHighlights).insertOnConflictUpdate(entry);
  }

  Future<List<LocalHighlight>> getActiveHighlights(String contentSlug) {
    return (select(localHighlights)
          ..where((t) =>
              t.contentSlug.equals(contentSlug) & t.deletedAt.isNull()))
        .get();
  }

  Future<void> upsertNote(LocalNotesCompanion entry) {
    return into(localNotes).insertOnConflictUpdate(entry);
  }

  Future<List<LocalNote>> getActiveNotes(String contentSlug) {
    return (select(localNotes)
          ..where((t) =>
              t.contentSlug.equals(contentSlug) & t.deletedAt.isNull()))
        .get();
  }

  Future<void> upsertBookmark(LocalBookmarksCompanion entry) {
    return into(localBookmarks).insertOnConflictUpdate(entry);
  }

  Future<List<LocalBookmark>> getActiveBookmarks(String contentSlug) {
    return (select(localBookmarks)
          ..where((t) =>
              t.contentSlug.equals(contentSlug) & t.deletedAt.isNull()))
        .get();
  }

  Future<void> upsertProgress(LocalProgressCompanion entry) {
    return into(localProgress).insertOnConflictUpdate(entry);
  }

  Future<LocalProgressData?> getProgress(String contentSlug) {
    return (select(localProgress)
          ..where((t) => t.contentSlug.equals(contentSlug)))
        .getSingleOrNull();
  }

  Future<int> enqueueSync(SyncQueueCompanion entry) {
    return into(syncQueue).insert(entry);
  }

  Future<List<SyncQueueData>> getPendingSyncQueue() {
    return (select(syncQueue)..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
  }

  Future<int> removeSyncQueueItem(int id) {
    return (delete(syncQueue)..where((t) => t.id.equals(id))).go();
  }

  /// Wipes all user-specific local tables on logout or account switch while
  /// keeping the public catalog cache ([cachedBooks]).
  Future<void> clearUserData() async {
    await transaction(() async {
      await delete(offlineWorks).go();
      await delete(localHighlights).go();
      await delete(localNotes).go();
      await delete(localBookmarks).go();
      await delete(localProgress).go();
      await delete(syncQueue).go();
    });
  }
}
