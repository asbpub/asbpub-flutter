import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/database/app_database.dart';
import '../../core/models/work_detail.dart';
import '../../core/network/api_client.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/core_providers.dart';
import 'reader_models.dart';

class LoadedReaderContent {
  const LoadedReaderContent({
    required this.html,
    required this.isOfflineSaved,
    this.detail,
    this.lockedHeadings = const [],
  });

  final String html;
  final bool isOfflineSaved;
  final WorkDetail? detail;
  final List<LockedHeading> lockedHeadings;
}

class ReaderAnnotationsBundle {
  const ReaderAnnotationsBundle({
    this.highlights = const [],
    this.notes = const [],
    this.bookmarks = const [],
    this.lastParagraphId = '',
    this.scrollPercent = 0.0,
  });

  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final List<ReaderBookmarkItem> bookmarks;
  final String lastParagraphId;
  final double scrollPercent;
}

class ReaderSyncService {
  ReaderSyncService({
    required this.api,
    required this.db,
    required this.supabase,
  });

  final AsbApiClient api;
  final AsbDatabase db;
  final SupabaseClient? supabase;

  AsbApiClient get _api => api;
  AsbDatabase get _db => db;
  SupabaseClient? get _supabase => supabase;

  /// Loads work HTML offline-first: checks SQLite `OfflineWorks`, then fetches
  /// `data/works/<slug>.json` + `/api/content/chunk` for owned premium works.
  Future<LoadedReaderContent> loadWorkHtml(String slug) async {
    final offline = await _db.getOfflineWork(slug);
    if (offline != null && offline.contentHtml.isNotEmpty) {
      WorkDetail? detail;
      try {
        final decoded = jsonDecode(offline.metadataJson);
        if (decoded is Map<String, dynamic> && decoded.isNotEmpty) {
          detail = WorkDetail.fromJson(decoded);
        }
      } catch (_) {}
      return LoadedReaderContent(
        html: offline.contentHtml,
        isOfflineSaved: true,
        detail: detail,
      );
    }

    final detail = await _api.fetchWorkDetail(slug);
    if (!detail.isPremium) {
      return LoadedReaderContent(
        html: detail.contentHtml,
        isOfflineSaved: false,
        detail: detail,
      );
    }

    // Premium work: start with teaser and append owned chunks via /api/content/chunk
    final buffer = StringBuffer(detail.teaserHtml);
    var unlocked = false;
    try {
      var index = 0;
      while (true) {
        final res = await _api.getApi(
          '/content/chunk',
          queryParameters: {'slug': slug, 'index': index},
        );
        if (res['end'] == true) break;
        final chunk = res['chunk']?.toString() ?? '';
        if (chunk.isNotEmpty) {
          buffer.write('\n');
          buffer.write(chunk);
          unlocked = true;
        }
        if (res['isLast'] == true || chunk.isEmpty) break;
        index += 1;
        if (index > 200) break; // safety guard
      }
    } catch (_) {
      // Not owned or offline: teaser-only with locked headings.
    }

    return LoadedReaderContent(
      html: buffer.toString(),
      isOfflineSaved: false,
      detail: detail,
      lockedHeadings: unlocked ? const [] : detail.lockedHeadings,
    );
  }

  Future<void> saveForOffline({
    required String slug,
    required String title,
    required String html,
    String author = '',
    String translator = '',
    String cover = '',
    String category = '',
    bool isPremium = false,
    WorkDetail? detail,
  }) {
    final fullCover = AppConfig.resolveSiteUrl(cover);
    if (fullCover.isNotEmpty) {
      unawaited(AsbImageCacheManager.cacheSingleUrl(fullCover));
    }
    final metadataJson = detail != null ? jsonEncode(detail.toJson()) : '{}';
    return _db.saveOfflineWork(
      OfflineWorksCompanion.insert(
        slug: slug,
        bookId: Value(detail?.bookId ?? ''),
        title: title,
        author: Value(author),
        translator: Value(translator),
        cover: Value(cover),
        category: Value(category),
        isPremium: Value(isPremium),
        contentHtml: html,
        metadataJson: Value(metadataJson),
      ),
    );
  }

  Future<void> removeOffline(String slug) => _db.deleteOfflineWork(slug);

  /// Loads annotations instantly from Drift SQLite, then merges remote Supabase
  /// rows in the background without resurrecting locally tombstoned items.
  Future<ReaderAnnotationsBundle> loadLocalAnnotations(String slug) async {
    final highlights = await _db.getActiveHighlights(slug);
    final notes = await _db.getActiveNotes(slug);
    final bookmarks = await _db.getActiveBookmarks(slug);
    final progress = await _db.getProgress(slug);

    return ReaderAnnotationsBundle(
      highlights: [
        for (final h in highlights)
          ReaderHighlightItem(
            id: h.id,
            remoteId: h.remoteId,
            contentSlug: h.contentSlug,
            paragraphId: h.paragraphId,
            startOffset: h.startOffset,
            endOffset: h.endOffset,
            selectedText: h.selectedText,
            color: h.color,
            updatedAt: h.updatedAt,
          ),
      ],
      notes: [
        for (final n in notes)
          ReaderNoteItem(
            id: n.id,
            remoteId: n.remoteId,
            contentSlug: n.contentSlug,
            paragraphId: n.paragraphId,
            startOffset: n.startOffset,
            endOffset: n.endOffset,
            selectedText: n.selectedText,
            noteText: n.noteText,
            updatedAt: n.updatedAt,
          ),
      ],
      bookmarks: [
        for (final b in bookmarks)
          ReaderBookmarkItem(
            id: b.id,
            remoteId: b.remoteId,
            contentSlug: b.contentSlug,
            paragraphId: b.paragraphId,
            snippet: b.snippet,
            updatedAt: b.updatedAt,
          ),
      ],
      lastParagraphId: progress?.paragraphId ?? '',
      scrollPercent: progress?.scrollPercent ?? 0.0,
    );
  }

  Future<void> saveHighlight(ReaderHighlightItem item) async {
    await _db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: item.id,
        remoteId: Value(item.remoteId),
        contentSlug: item.contentSlug,
        paragraphId: item.paragraphId,
        startOffset: item.startOffset,
        endOffset: item.endOffset,
        selectedText: item.selectedText,
        color: Value(item.color),
        updatedAt: Value(item.updatedAt),
        synced: const Value(false),
      ),
    );
    await _pushHighlight(item);
  }

  Future<void> deleteHighlight(ReaderHighlightItem item) async {
    await _db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: item.id,
        remoteId: Value(item.remoteId),
        contentSlug: item.contentSlug,
        paragraphId: item.paragraphId,
        startOffset: item.startOffset,
        endOffset: item.endOffset,
        selectedText: item.selectedText,
        color: Value(item.color),
        updatedAt: Value(DateTime.now()),
        deletedAt: Value(DateTime.now()),
        synced: const Value(false),
      ),
    );
    final client = _supabase;
    if (client != null && client.auth.currentUser != null && item.remoteId != null) {
      try {
        await client.from('highlights').delete().eq('id', item.remoteId!);
      } catch (_) {}
    }
  }

  Future<void> saveNote(ReaderNoteItem item) async {
    await _db.upsertNote(
      LocalNotesCompanion.insert(
        id: item.id,
        remoteId: Value(item.remoteId),
        contentSlug: item.contentSlug,
        paragraphId: item.paragraphId,
        startOffset: Value(item.startOffset),
        endOffset: Value(item.endOffset),
        selectedText: Value(item.selectedText),
        noteText: item.noteText,
        updatedAt: Value(item.updatedAt),
        synced: const Value(false),
      ),
    );
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client != null && user != null) {
      try {
        await client.from('notes').upsert({
          if (item.remoteId != null) 'id': item.remoteId,
          'user_id': user.id,
          'content_slug': item.contentSlug,
          'chunk_key': 'main',
          'paragraph_id': item.paragraphId,
          'note_text': item.noteText,
          'is_private': true,
        });
      } catch (_) {}
    }
  }

  Future<void> deleteNote(ReaderNoteItem item) async {
    await _db.upsertNote(
      LocalNotesCompanion.insert(
        id: item.id,
        remoteId: Value(item.remoteId),
        contentSlug: item.contentSlug,
        paragraphId: item.paragraphId,
        startOffset: Value(item.startOffset),
        endOffset: Value(item.endOffset),
        selectedText: Value(item.selectedText),
        noteText: item.noteText,
        updatedAt: Value(DateTime.now()),
        deletedAt: Value(DateTime.now()),
        synced: const Value(false),
      ),
    );
    final client = _supabase;
    if (client != null && client.auth.currentUser != null && item.remoteId != null) {
      try {
        await client.from('notes').delete().eq('id', item.remoteId!);
      } catch (_) {}
    }
  }

  Future<void> toggleBookmark({
    required String contentSlug,
    required String paragraphId,
    required String snippet,
    ReaderBookmarkItem? existing,
  }) async {
    if (existing != null) {
      await _db.upsertBookmark(
        LocalBookmarksCompanion.insert(
          id: existing.id,
          remoteId: Value(existing.remoteId),
          contentSlug: contentSlug,
          paragraphId: paragraphId,
          snippet: Value(existing.snippet),
          deletedAt: Value(DateTime.now()),
          synced: const Value(false),
        ),
      );
      final client = _supabase;
      final user = client?.auth.currentUser;
      if (client != null && user != null) {
        try {
          await client
              .from('bookmarks')
              .delete()
              .eq('user_id', user.id)
              .eq('content_slug', contentSlug)
              .eq('paragraph_id', paragraphId);
        } catch (_) {}
      }
      return;
    }

    final id = 'bm_${contentSlug}_$paragraphId';
    await _db.upsertBookmark(
      LocalBookmarksCompanion.insert(
        id: id,
        contentSlug: contentSlug,
        paragraphId: paragraphId,
        snippet: Value(snippet),
        synced: const Value(false),
      ),
    );
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client != null && user != null) {
      try {
        await client.from('bookmarks').upsert(
          {
            'user_id': user.id,
            'content_slug': contentSlug,
            'chunk_key': 'main',
            'paragraph_id': paragraphId,
          },
          onConflict: 'user_id,content_slug,chunk_key,paragraph_id',
        );
      } catch (_) {}
    }
  }

  Future<void> saveProgress({
    required String contentSlug,
    required String paragraphId,
    required double scrollPercent,
    int additionalSeconds = 0,
  }) async {
    final prev = await _db.getProgress(contentSlug);
    await _db.upsertProgress(
      LocalProgressCompanion.insert(
        contentSlug: contentSlug,
        paragraphId: Value(paragraphId),
        scrollPercent: Value(scrollPercent.clamp(0.0, 100.0)),
        readingSeconds: Value((prev?.readingSeconds ?? 0) + additionalSeconds),
        updatedAt: Value(DateTime.now()),
        synced: const Value(false),
      ),
    );
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client != null && user != null && paragraphId.isNotEmpty) {
      try {
        await client.from('reading_progress').upsert(
          {
            'user_id': user.id,
            'content_slug': contentSlug,
            'chunk_key': 'main',
            'paragraph_id': paragraphId,
            'percentage': scrollPercent.round().clamp(0, 100),
            'is_completed': scrollPercent >= 99.5,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'user_id,content_slug',
        );
      } catch (_) {}
    }
  }

  Future<void> _pushHighlight(ReaderHighlightItem item) async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      await client.from('highlights').upsert({
        if (item.remoteId != null) 'id': item.remoteId,
        'user_id': user.id,
        'content_slug': item.contentSlug,
        'chunk_key': 'main',
        'paragraph_id': item.paragraphId,
        'start_offset': item.startOffset,
        'end_offset': item.endOffset,
        'color': item.color,
        'selected_text': item.selectedText,
      });
    } catch (_) {
      await _db.enqueueSync(
        SyncQueueCompanion.insert(
          entityType: 'highlight',
          entityId: item.id,
          operation: 'upsert',
          payloadJson: jsonEncode({
            'content_slug': item.contentSlug,
            'paragraph_id': item.paragraphId,
            'start_offset': item.startOffset,
            'end_offset': item.endOffset,
            'color': item.color,
            'selected_text': item.selectedText,
          }),
        ),
      );
    }
  }
}

final readerSyncServiceProvider = Provider<ReaderSyncService>((ref) {
  return ReaderSyncService(
    api: ref.watch(apiClientProvider),
    db: ref.watch(appDatabaseProvider),
    supabase: ref.watch(supabaseClientProvider),
  );
});
