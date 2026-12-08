import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/database/app_database.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/core_providers.dart';

const _localShelvesKey = 'asb_custom_shelves_v1';

class ReadingShelf {
  const ReadingShelf({
    required this.id,
    required this.name,
    this.bookSlugs = const [],
  });

  final String id;
  final String name;
  final List<String> bookSlugs;

  ReadingShelf copyWith({String? name, List<String>? bookSlugs}) =>
      ReadingShelf(
        id: id,
        name: name ?? this.name,
        bookSlugs: bookSlugs ?? this.bookSlugs,
      );

  factory ReadingShelf.fromJson(Map<String, dynamic> json) => ReadingShelf(
        id: (json['id'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        bookSlugs: (json['bookSlugs'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(growable: false),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'bookSlugs': bookSlugs,
      };
}

class LibrarySnapshot {
  const LibrarySnapshot({
    this.ownedSlugs = const [],
    this.offlineWorks = const [],
    this.progressRows = const [],
    this.highlightsCount = 0,
    this.notesCount = 0,
    this.bookmarksCount = 0,
    this.readingDaysCount = 0,
    this.totalReadingMinutes = 0,
    this.myComments = const [],
    this.myGifts = const [],
    this.shelves = const [],
  });

  final List<String> ownedSlugs;
  final List<OfflineWork> offlineWorks;
  final List<LocalProgressData> progressRows;
  final int highlightsCount;
  final int notesCount;
  final int bookmarksCount;
  final int readingDaysCount;
  final int totalReadingMinutes;
  final List<Map<String, dynamic>> myComments;
  final List<Map<String, dynamic>> myGifts;
  final List<ReadingShelf> shelves;
}

class LibraryService {
  LibraryService({
    required this.api,
    required this.db,
    required this.supabase,
  });

  final AsbApiClient api;
  final AsbDatabase db;
  final SupabaseClient? supabase;

  Future<LibrarySnapshot> loadSnapshot() async {
    final offline = await db.getAllOfflineWorks();
    final progress = await db.select(db.localProgress).get();
    final highlights = await (db.select(db.localHighlights)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final notes = await (db.select(db.localNotes)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final bookmarks = await (db.select(db.localBookmarks)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final shelves = await loadShelves();

    var ownedSlugs = <String>[];
    var readingDaysCount = 0;
    var myComments = <Map<String, dynamic>>[];
    var myGifts = <Map<String, dynamic>>[];

    final user = supabase?.auth.currentUser;
    if (supabase != null && user != null) {
      try {
        final rows = await supabase!
            .from('entitlements')
            .select('content_slug')
            .eq('user_id', user.id);
        ownedSlugs = (rows as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .map((r) => (r['content_slug'] ?? '').toString())
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList(growable: false);
      } catch (_) {}

      try {
        final days = await supabase!
            .from('reading_days')
            .select('day')
            .eq('user_id', user.id);
        readingDaysCount = (days as List<dynamic>).length;
      } catch (_) {}

      try {
        final cRes = await api.getApi('/my/comments');
        if (cRes['data'] is List) {
          myComments = (cRes['data'] as List)
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
        }
      } catch (_) {}

      try {
        final gRes = await api.getApi('/my/gifts');
        if (gRes['data'] is List) {
          myGifts = (gRes['data'] as List)
              .whereType<Map<String, dynamic>>()
              .toList(growable: false);
        }
      } catch (_) {}
    }

    final totalSeconds = progress.fold<int>(
      0,
      (sum, row) => sum + row.readingSeconds,
    );

    return LibrarySnapshot(
      ownedSlugs: ownedSlugs,
      offlineWorks: offline,
      progressRows: progress,
      highlightsCount: highlights.length,
      notesCount: notes.length,
      bookmarksCount: bookmarks.length,
      readingDaysCount: readingDaysCount,
      totalReadingMinutes: (totalSeconds / 60).round(),
      myComments: myComments,
      myGifts: myGifts,
      shelves: shelves,
    );
  }

  Future<List<ReadingShelf>> loadShelves() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localShelvesKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ReadingShelf.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveShelves(List<ReadingShelf> shelves) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _localShelvesKey,
        jsonEncode([for (final s in shelves) s.toJson()]),
      );
    } catch (_) {}
  }

  Future<List<ReadingShelf>> createShelf(String name) async {
    final current = await loadShelves();
    final next = [
      ...current,
      ReadingShelf(
        id: 'shelf_${DateTime.now().millisecondsSinceEpoch}',
        name: name.trim(),
      ),
    ];
    await saveShelves(next);
    return next;
  }

  Future<List<ReadingShelf>> deleteShelf(String id) async {
    final current = await loadShelves();
    final next = current.where((s) => s.id != id).toList(growable: false);
    await saveShelves(next);
    return next;
  }
}

final libraryServiceProvider = Provider<LibraryService>((ref) {
  return LibraryService(
    api: ref.watch(apiClientProvider),
    db: ref.watch(appDatabaseProvider),
    supabase: ref.watch(supabaseClientProvider),
  );
});
