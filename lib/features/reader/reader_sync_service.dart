import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/database/app_database.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/api_client.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/network/asb_paid_content_cache.dart';
import '../../core/network/asb_work_detail_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import 'reader_html_parser.dart';
import 'reader_models.dart';

class OfflineWorkNotDownloadedException implements Exception {
  const OfflineWorkNotDownloadedException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LoadedReaderContent {
  const LoadedReaderContent({
    required this.html,
    required this.isOfflineSaved,
    this.detail,
    this.lockedHeadings = const [],
    this.isPaywallLocked = false,
    this.isIncomplete = false,
  });

  final String html;
  final bool isOfflineSaved;
  final WorkDetail? detail;
  final List<LockedHeading> lockedHeadings;
  final bool isPaywallLocked;
  final bool isIncomplete;
}

enum CrossDeviceRestoreAction { none, silentCloud, promptUser, pushLocal }

class RemoteReadingProgress {
  const RemoteReadingProgress({
    required this.paragraphId,
    required this.percentage,
    this.chunkKey = 'full',
    this.isCompleted = false,
    this.updatedAt,
  });

  final String paragraphId;
  final double percentage;
  final String chunkKey;
  final bool isCompleted;
  final DateTime? updatedAt;
}

class CrossDeviceRestorePlan {
  const CrossDeviceRestorePlan({
    required this.action,
    this.remote,
    this.targetParagraphId,
    this.targetPercentage,
  });

  final CrossDeviceRestoreAction action;
  final RemoteReadingProgress? remote;
  final String? targetParagraphId;
  final double? targetPercentage;
}

class ReaderAnnotationsBundle {
  const ReaderAnnotationsBundle({
    this.highlights = const [],
    this.notes = const [],
    this.bookmarks = const [],
    this.lastParagraphId = '',
    this.scrollPercent = 0.0,
    this.lastProgressUpdatedAt,
    this.remoteProgress,
  });

  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final List<ReaderBookmarkItem> bookmarks;
  final String lastParagraphId;
  final double scrollPercent;
  final DateTime? lastProgressUpdatedAt;
  final RemoteReadingProgress? remoteProgress;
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

  final Map<String, Future<LoadedReaderContent>> _inFlightLoads =
      <String, Future<LoadedReaderContent>>{};
  static final Set<String> _prewarmedSlugs = <String>{};

  static void clearPrewarmCache() => _prewarmedSlugs.clear();

  Future<Map<String, dynamic>> _fetchChunkWithRetry(
    String slug,
    int index,
  ) async {
    try {
      return await _api.getApi(
        '/content/chunk',
        queryParameters: {'slug': slug, 'index': index},
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 401 || code == 403) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 450));
      return _api.getApi(
        '/content/chunk',
        queryParameters: {'slug': slug, 'index': index},
      );
    }
  }

  /// Silently pre-warms owned paid work content and parsed blocks in the
  /// background so opening the reader takes ~0ms on long titles.
  Future<void> prewarmPaidWork(String slug) async {
    final key = normalizeWorkSlug(slug);
    if (key.isEmpty || _prewarmedSlugs.contains(key)) return;
    final userId = _supabase?.auth.currentUser?.id ?? '';
    if (userId.isEmpty) return;
    _prewarmedSlugs.add(key);
    try {
      final cached = AsbPaidContentCache.getSync(userId, key) ??
          await AsbPaidContentCache.get(userId, key);
      if (cached != null && cached.trim().isNotEmpty) {
        final cacheKey = ReaderHtmlParser.buildCacheKey(
          slug: key,
          html: cached,
          isSampleLocked: false,
          stopAtSoftPaywall: false,
        );
        if (ReaderHtmlParser.getCached(cacheKey) == null) {
          await ReaderHtmlParser.parseAsync(
            cached,
            cacheKey: cacheKey,
            isSampleLocked: false,
          );
        }
        return;
      }
      final loaded = await loadWorkHtml(key);
      if (!loaded.isPaywallLocked &&
          !loaded.isIncomplete &&
          loaded.html.trim().isNotEmpty) {
        final cacheKey = ReaderHtmlParser.buildCacheKey(
          slug: key,
          html: loaded.html,
          isSampleLocked: false,
          stopAtSoftPaywall: false,
        );
        if (ReaderHtmlParser.getCached(cacheKey) == null) {
          await ReaderHtmlParser.parseAsync(
            loaded.html,
            cacheKey: cacheKey,
            isSampleLocked: false,
          );
        }
      }
    } catch (_) {
      _prewarmedSlugs.remove(key);
    }
  }

  /// Loads work HTML offline-first: checks SQLite `OfflineWorks`, then fetches
  /// `data/works/<slug>.json` + `/api/content/chunk` for owned premium works,
  /// falling back to `AsbWorkDetailCache` for previously viewed free works.
  Future<LoadedReaderContent> loadWorkHtml(String slug) {
    final key = normalizeWorkSlug(slug);
    final inflightKey = key.isNotEmpty ? key : slug.trim();
    final existing = _inFlightLoads[inflightKey];
    if (existing != null) return existing;
    final future = _loadWorkHtmlImpl(slug).whenComplete(() {
      _inFlightLoads.remove(inflightKey);
    });
    _inFlightLoads[inflightKey] = future;
    return future;
  }

  Future<LoadedReaderContent> _loadWorkHtmlImpl(String slug) async {
    final normKey = normalizeWorkSlug(slug);
    final offline = await _db.getOfflineWork(slug);
    if (offline != null) {
      if (offline.contentHtml.trim().isEmpty) {
        await _db.deleteOfflineWork(slug);
      } else {
        var offlineStillValid = true;
        if (offline.isPremium && _supabase?.auth.currentUser != null) {
          try {
            await _api.getApi(
              '/content/chunk',
              queryParameters: {'slug': normKey, 'index': 0},
            );
          } on DioException catch (e) {
            final code = e.response?.statusCode;
            if (code == 401 || code == 403) {
              offlineStillValid = false;
              await _db.deleteOfflineWork(slug);
            }
          } catch (_) {}
        }
        if (offlineStillValid) {
          WorkDetail? detail;
          try {
            final decoded = jsonDecode(offline.metadataJson);
            if (decoded is Map<String, dynamic> && decoded.isNotEmpty) {
              detail = WorkDetail.fromJson(decoded);
            }
          } catch (_) {}
          detail ??= await AsbWorkDetailCache.get(slug);
          detail ??= WorkDetail.fromSummaryFallback(
            WorkSummary(
              bookId: offline.bookId,
              slug: offline.slug,
              title: offline.title,
              author: offline.author,
              translator: offline.translator,
              url: '/${offline.slug}',
              key: '/${offline.slug}',
              cover: offline.cover,
              category: offline.category,
              isPremium: offline.isPremium,
              price: 0,
              isReaderEnabled: true,
            ),
            contentHtml: offline.contentHtml,
          );
          return LoadedReaderContent(
            html: offline.contentHtml,
            isOfflineSaved: true,
            detail: detail,
          );
        }
      }
    }

    late final WorkDetail detail;
    final cachedDetail =
        AsbWorkDetailCache.getSync(slug) ?? await AsbWorkDetailCache.get(slug);
    if (cachedDetail != null) {
      detail = cachedDetail;
      // Silent stale-while-revalidate refresh in background.
      unawaited(
        _api.fetchWorkDetail(slug).then((fresh) async {
          await AsbWorkDetailCache.put(slug, fresh);
          final coverUrl = AppConfig.resolveSiteUrl(fresh.cover);
          if (coverUrl.isNotEmpty) {
            unawaited(AsbImageCacheManager.cacheSingleUrl(coverUrl));
          }
        }).catchError((_) {}),
      );
    } else {
      try {
        detail = await _api.fetchWorkDetail(slug);
        unawaited(AsbWorkDetailCache.put(slug, detail));
        final coverUrl = AppConfig.resolveSiteUrl(detail.cover);
        if (coverUrl.isNotEmpty) {
          unawaited(AsbImageCacheManager.cacheSingleUrl(coverUrl));
        }
      } catch (_) {
        throw const OfflineWorkNotDownloadedException(
          'این اثر برای مطالعه‌ی آفلاین ذخیره نشده‌است. با اتصال به اینترنت این اثر خودکار در دستگاه شما ذخیره می‌شود و می‌توانید آفلاین هم مطالعه‌اش کنید.',
        );
      }
    }

    if (!detail.isPremium) {
      return LoadedReaderContent(
        html: detail.contentHtml,
        isOfflineSaved: false,
        detail: detail,
      );
    }

    // Premium work: serve owner-scoped encrypted cache immediately on repeat
    // opens (and verify entitlement silently in background), otherwise start
    // with teaser and append owned chunks via /api/content/chunk.
    final userId = _supabase?.auth.currentUser?.id ?? '';
    if (userId.isNotEmpty) {
      final cachedPaid = AsbPaidContentCache.getSync(userId, slug) ??
          await AsbPaidContentCache.get(userId, slug);
      if (cachedPaid != null && cachedPaid.trim().isNotEmpty) {
        unawaited(_revalidatePaidCache(userId, slug));
        return LoadedReaderContent(
          html: cachedPaid,
          isOfflineSaved: false,
          detail: detail,
          lockedHeadings: const [],
          isPaywallLocked: false,
          isIncomplete: false,
        );
      }
    }

    final buffer = StringBuffer(detail.teaserHtml);
    var unlocked = false;
    var reachedEnd = false;
    var isIncomplete = false;

    late final Map<String, dynamic> res0;
    try {
      res0 = await _fetchChunkWithRetry(slug, 0);
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code != 401 && code != 403 && _api.hasAuthToken) {
        throw const OfflineWorkNotDownloadedException(
          'اتصال برای بارگیری متن کامل این اثر برقرار نشد. اینترنت را بررسی کنید و دوباره تلاش کنید.',
        );
      }
      return LoadedReaderContent(
        html: buffer.toString(),
        isOfflineSaved: false,
        detail: detail,
        lockedHeadings: detail.lockedHeadings,
        isPaywallLocked: detail.isPremium,
        isIncomplete: false,
      );
    } catch (_) {
      if (_api.hasAuthToken) {
        throw const OfflineWorkNotDownloadedException(
          'اتصال برای بارگیری متن کامل این اثر برقرار نشد. اینترنت را بررسی کنید و دوباره تلاش کنید.',
        );
      }
      return LoadedReaderContent(
        html: buffer.toString(),
        isOfflineSaved: false,
        detail: detail,
        lockedHeadings: detail.lockedHeadings,
        isPaywallLocked: detail.isPremium,
        isIncomplete: false,
      );
    }

    if (res0['end'] == true) {
      reachedEnd = true;
    } else {
      final chunk0 = res0['chunk']?.toString() ?? '';
      if (chunk0.isNotEmpty) {
        buffer.write('\n');
        buffer.write(chunk0);
        unlocked = true;
      }
      final totalRaw = res0['total'];
      final total = totalRaw is num ? totalRaw.toInt() : null;
      if (res0['isLast'] == true || chunk0.isEmpty) {
        reachedEnd = true;
      } else if (total != null && total > 1) {
        final lastIdx = min(total - 1, 200);
        const batchSize = 8;
        try {
          for (var start = 1; start <= lastIdx; start += batchSize) {
            final end = min(start + batchSize - 1, lastIdx);
            final indices = [for (var i = start; i <= end; i++) i];
            final batch = await Future.wait(
              indices.map((i) async {
                try {
                  return await _fetchChunkWithRetry(slug, i);
                } catch (_) {
                  return null;
                }
              }),
            );
            var batchBroken = false;
            for (final res in batch) {
              if (res == null) {
                batchBroken = true;
                break;
              }
              if (res['end'] == true) {
                reachedEnd = true;
                break;
              }
              final chunk = res['chunk']?.toString() ?? '';
              if (chunk.isNotEmpty) {
                buffer.write('\n');
                buffer.write(chunk);
              }
              if (res['isLast'] == true || chunk.isEmpty) {
                reachedEnd = true;
                break;
              }
            }
            if (batchBroken) {
              if (!reachedEnd) isIncomplete = true;
              break;
            }
            if (reachedEnd) break;
          }
          if (!isIncomplete) reachedEnd = true;
        } catch (_) {
          if (unlocked && !reachedEnd) isIncomplete = true;
        }
      } else {
        try {
          var index = 1;
          while (true) {
            final res = await _fetchChunkWithRetry(slug, index);
            if (res['end'] == true) {
              reachedEnd = true;
              break;
            }
            final chunk = res['chunk']?.toString() ?? '';
            if (chunk.isNotEmpty) {
              buffer.write('\n');
              buffer.write(chunk);
            }
            if (res['isLast'] == true || chunk.isEmpty) {
              reachedEnd = true;
              break;
            }
            index += 1;
            if (index > 200) {
              reachedEnd = true;
              break; // safety guard
            }
          }
        } catch (_) {
          if (unlocked && !reachedEnd) isIncomplete = true;
        }
      }
    }

    final fullHtml = buffer.toString();
    if (unlocked && reachedEnd && !isIncomplete && userId.isNotEmpty) {
      unawaited(AsbPaidContentCache.put(userId, slug, fullHtml));
    }

    return LoadedReaderContent(
      html: fullHtml,
      isOfflineSaved: false,
      detail: detail,
      lockedHeadings: unlocked ? const [] : detail.lockedHeadings,
      isPaywallLocked: detail.isPremium && !unlocked,
      isIncomplete: isIncomplete,
    );
  }

  Future<void> _revalidatePaidCache(String userId, String slug) async {
    try {
      await _api.getApi(
        '/content/chunk',
        queryParameters: {'slug': slug, 'index': 0},
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        await AsbPaidContentCache.remove(userId, slug);
      }
    } catch (_) {
      // Preserve encrypted cache when offline or hit by transient errors.
    }
  }

  static final RegExp _imgSrcRe = RegExp(
    r'''<img[^>]+src\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );

  static const String _offlineOptOutPrefsKey = 'asb_offline_opted_out_slugs';

  /// Returns whether the user explicitly removed this work from offline storage,
  /// opting it out of automatic re-download until they tap Download manually.
  Future<bool> isOfflineAutoOptedOut(String slug) async {
    final norm = normalizeWorkSlug(slug);
    if (norm.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_offlineOptOutPrefsKey) ?? const [];
      return list.contains(norm);
    } catch (_) {
      return false;
    }
  }

  Future<void> markOfflineAutoOptedOut(String slug) async {
    final norm = normalizeWorkSlug(slug);
    if (norm.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final set = (prefs.getStringList(_offlineOptOutPrefsKey) ?? const []).toSet();
      if (set.add(norm)) {
        await prefs.setStringList(_offlineOptOutPrefsKey, set.toList());
      }
    } catch (_) {}
  }

  Future<void> clearOfflineAutoOptedOut(String slug) async {
    final norm = normalizeWorkSlug(slug);
    if (norm.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final set = (prefs.getStringList(_offlineOptOutPrefsKey) ?? const []).toSet();
      if (set.remove(norm)) {
        await prefs.setStringList(_offlineOptOutPrefsKey, set.toList());
      }
    } catch (_) {}
  }

  /// Strict interior overlap check matching Web `rangeOverlapsNode`.
  static bool annotationsOverlapSpan(
    int aStart,
    int aEnd,
    int bStart,
    int bEnd,
  ) =>
      aStart < bEnd && aEnd > bStart;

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
    bool explicitUserAction = false,
  }) async {
    if (html.trim().isEmpty) return;
    if (explicitUserAction) {
      await clearOfflineAutoOptedOut(slug);
    }

    final imageUrls = <String>{};
    final fullCover = AppConfig.resolveSiteUrl(cover);
    if (fullCover.isNotEmpty) imageUrls.add(fullCover);
    if (detail != null && detail.cover.isNotEmpty) {
      final resolvedDetailCover = AppConfig.resolveSiteUrl(detail.cover);
      if (resolvedDetailCover.isNotEmpty) imageUrls.add(resolvedDetailCover);
    }
    for (final m in _imgSrcRe.allMatches(html)) {
      final src = m.group(1)?.trim() ?? '';
      if (src.isEmpty || src.startsWith('data:')) continue;
      final resolved = AppConfig.resolveSiteUrl(src);
      if (resolved.isNotEmpty) imageUrls.add(resolved);
    }

    if (imageUrls.isNotEmpty) {
      try {
        await Future.wait(
          imageUrls.map(AsbImageCacheManager.cacheSingleUrl),
        ).timeout(const Duration(seconds: 8));
      } catch (_) {}
    }

    if (detail != null) {
      unawaited(AsbWorkDetailCache.put(slug, detail));
    }

    final metadataJson = detail != null ? jsonEncode(detail.toJson()) : '{}';
    await _db.saveOfflineWork(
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

  Future<void> removeOffline(String slug) async {
    await markOfflineAutoOptedOut(slug);
    await _db.deleteOfflineWork(slug);
  }

  bool _preferHighlightRow(LocalHighlight candidate, LocalHighlight current) {
    final candUuid = isValidUuid(candidate.id);
    final currUuid = isValidUuid(current.id);
    if (candUuid != currUuid) return candUuid;
    final candRemote = candidate.remoteId != null;
    final currRemote = current.remoteId != null;
    if (candRemote != currRemote) return candRemote;
    return candidate.updatedAt.isAfter(current.updatedAt);
  }

  bool _preferNoteRow(LocalNote candidate, LocalNote current) {
    final candUuid = isValidUuid(candidate.id);
    final currUuid = isValidUuid(current.id);
    if (candUuid != currUuid) return candUuid;
    final candRemote = candidate.remoteId != null;
    final currRemote = current.remoteId != null;
    if (candRemote != currRemote) return candRemote;
    return candidate.updatedAt.isAfter(current.updatedAt);
  }

  Future<void> _softDeleteHighlightRow(LocalHighlight row) {
    return _db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: row.id,
        remoteId: Value(row.remoteId),
        contentSlug: row.contentSlug,
        paragraphId: row.paragraphId,
        startOffset: row.startOffset,
        endOffset: row.endOffset,
        selectedText: row.selectedText,
        color: Value(row.color),
        updatedAt: Value(row.updatedAt),
        deletedAt: Value(DateTime.now()),
        synced: const Value(true),
      ),
    );
  }

  Future<void> _softDeleteNoteRow(LocalNote row) {
    return _db.upsertNote(
      LocalNotesCompanion.insert(
        id: row.id,
        remoteId: Value(row.remoteId),
        contentSlug: row.contentSlug,
        paragraphId: row.paragraphId,
        startOffset: Value(row.startOffset),
        endOffset: Value(row.endOffset),
        selectedText: Value(row.selectedText),
        noteText: row.noteText,
        updatedAt: Value(row.updatedAt),
        deletedAt: Value(DateTime.now()),
        synced: const Value(true),
      ),
    );
  }

  Future<void> _softDeleteBookmarkRow(LocalBookmark row) {
    return _db.upsertBookmark(
      LocalBookmarksCompanion.insert(
        id: row.id,
        remoteId: Value(row.remoteId),
        contentSlug: row.contentSlug,
        paragraphId: row.paragraphId,
        snippet: Value(row.snippet),
        deletedAt: Value(DateTime.now()),
        synced: const Value(true),
      ),
    );
  }

  static bool _rangesOverlap(
    int? aStart,
    int? aEnd,
    int? bStart,
    int? bEnd,
  ) {
    if (aStart == null || aEnd == null || bStart == null || bEnd == null) {
      return true;
    }
    return aStart < bEnd && aEnd > bStart;
  }

  /// Loads annotations instantly from Drift SQLite, deduplicating any legacy
  /// overlapping/note-backing rows so the reader always reflects 1:1 state.
  Future<ReaderAnnotationsBundle> loadLocalAnnotations(String slug) async {
    final rawHighlights = await _db.getActiveHighlights(slug);
    final rawNotes = await _db.getActiveNotes(slug);
    final rawBookmarks = await _db.getActiveBookmarks(slug);
    final progress = await _db.getProgress(slug);

    final dedupedNotes = <LocalNote>[];
    for (final n in rawNotes) {
      final overlapIdx = dedupedNotes.indexWhere(
        (existing) =>
            existing.paragraphId == n.paragraphId &&
            _rangesOverlap(
              existing.startOffset,
              existing.endOffset,
              n.startOffset,
              n.endOffset,
            ),
      );
      if (overlapIdx < 0) {
        dedupedNotes.add(n);
      } else {
        final existing = dedupedNotes[overlapIdx];
        if (_preferNoteRow(n, existing)) {
          await _softDeleteNoteRow(existing);
          dedupedNotes[overlapIdx] = n;
        } else {
          await _softDeleteNoteRow(n);
        }
      }
    }

    final noteRefIds = <String>{
      for (final n in dedupedNotes) ...[
        n.id,
        if (n.remoteId != null) n.remoteId!,
      ],
    };

    final dedupedHighlights = <LocalHighlight>[];
    for (final h in rawHighlights) {
      final overlapsNote = dedupedNotes.any(
        (n) =>
            n.paragraphId == h.paragraphId &&
            _rangesOverlap(
              n.startOffset,
              n.endOffset,
              h.startOffset,
              h.endOffset,
            ),
      );
      final isNoteBacking = h.color == 'pink' ||
          noteRefIds.contains(h.id) ||
          (h.remoteId != null && noteRefIds.contains(h.remoteId)) ||
          overlapsNote;
      if (isNoteBacking) {
        await _softDeleteHighlightRow(h);
        continue;
      }
      final overlapIdx = dedupedHighlights.indexWhere(
        (existing) =>
            existing.paragraphId == h.paragraphId &&
            _rangesOverlap(
              existing.startOffset,
              existing.endOffset,
              h.startOffset,
              h.endOffset,
            ),
      );
      if (overlapIdx < 0) {
        dedupedHighlights.add(h);
      } else {
        final existing = dedupedHighlights[overlapIdx];
        if (_preferHighlightRow(h, existing)) {
          await _softDeleteHighlightRow(existing);
          dedupedHighlights[overlapIdx] = h;
        } else {
          await _softDeleteHighlightRow(h);
        }
      }
    }

    final bmByPara = <String, LocalBookmark>{};
    for (final b in rawBookmarks) {
      final existing = bmByPara[b.paragraphId];
      if (existing == null) {
        bmByPara[b.paragraphId] = b;
      } else if (b.remoteId != null && existing.remoteId == null) {
        await _softDeleteBookmarkRow(existing);
        bmByPara[b.paragraphId] = b;
      } else {
        await _softDeleteBookmarkRow(b);
      }
    }
    final dedupedBookmarks = bmByPara.values.toList();

    return ReaderAnnotationsBundle(
      highlights: [
        for (final h in dedupedHighlights)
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
        for (final n in dedupedNotes)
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
        for (final b in dedupedBookmarks)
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
      lastProgressUpdatedAt: progress?.updatedAt,
    );
  }

  static final RegExp _uuidRe = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static final Random _rng = Random.secure();

  /// Generates an RFC-4122 UUID v4 string compatible with Postgres `UUID` columns.
  static String generateUuid() {
    final b = List<int>.generate(16, (_) => _rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int v) => v.toRadixString(16).padLeft(2, '0');
    return '${hex(b[0])}${hex(b[1])}${hex(b[2])}${hex(b[3])}-'
        '${hex(b[4])}${hex(b[5])}-'
        '${hex(b[6])}${hex(b[7])}-'
        '${hex(b[8])}${hex(b[9])}-'
        '${hex(b[10])}${hex(b[11])}${hex(b[12])}${hex(b[13])}${hex(b[14])}${hex(b[15])}';
  }

  static bool isValidUuid(String? value) =>
      value != null && _uuidRe.hasMatch(value.trim());

  Future<void> flushPendingSyncQueue() async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    final pending = await _db.getPendingSyncQueue();
    if (pending.isEmpty) return;

    for (final row in pending) {
      try {
        if (row.entityType == 'highlight' && row.operation == 'upsert') {
          final payload = jsonDecode(row.payloadJson);
          if (payload is Map<String, dynamic>) {
            await client.from('highlights').upsert(
              {
                'id': row.entityId,
                'user_id': user.id,
                'content_slug': payload['content_slug'],
                'chunk_key': 'full',
                'paragraph_id': payload['paragraph_id'],
                'start_offset': payload['start_offset'],
                'end_offset': payload['end_offset'],
                'color': payload['color'] ?? 'yellow',
                'selected_text': payload['selected_text'] ?? '',
              },
              onConflict: 'id',
            );
            await _db.removeSyncQueueItem(row.id);
          }
        } else {
          await _db.removeSyncQueueItem(row.id);
        }
      } catch (_) {
        // Stop flushing further items on network failure; retry next sync.
        break;
      }
    }
  }

  /// Applies remote `annotation_tombstones` onto active local notes so note
  /// deletions from Web/other devices propagate reliably to Drift.
  Future<void> applyRemoteTombstonesToLocalNotes(
    List<LocalNote> localNotes,
    Set<String> remoteTombstones,
  ) async {
    for (final n in localNotes) {
      final rid = n.remoteId ?? n.id;
      final isTombstoned = n.deletedAt == null &&
          (remoteTombstones.contains(rid) || remoteTombstones.contains(n.id));
      if (!isTombstoned) continue;
      await _db.upsertNote(
        LocalNotesCompanion.insert(
          id: n.id,
          remoteId: Value(n.remoteId),
          contentSlug: n.contentSlug,
          paragraphId: n.paragraphId,
          startOffset: Value(n.startOffset),
          endOffset: Value(n.endOffset),
          selectedText: Value(n.selectedText),
          noteText: n.noteText,
          color: Value(n.color),
          updatedAt: Value(DateTime.now()),
          deletedAt: Value(DateTime.now()),
          synced: const Value(true),
        ),
      );
    }
  }

  Future<void> _flushUnsyncedLocalAnnotations(String slug) async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;

    final allHl = await (_db.select(_db.localHighlights)
          ..where((t) => t.contentSlug.equals(slug)))
        .get();
    for (final h in allHl) {
      if (h.synced) continue;
      final cloudId = isValidUuid(h.remoteId)
          ? h.remoteId!
          : (isValidUuid(h.id) ? h.id : null);
      if (cloudId == null) continue;
      try {
        if (h.deletedAt != null) {
          await client.from('annotation_tombstones').upsert(
            {
              'user_id': user.id,
              'content_slug': h.contentSlug,
              'highlight_id': cloudId,
            },
            onConflict: 'user_id,highlight_id',
          );
          await client
              .from('highlights')
              .delete()
              .eq('id', cloudId)
              .eq('user_id', user.id);
        } else {
          await client.from('highlights').upsert(
            {
              'id': cloudId,
              'user_id': user.id,
              'content_slug': h.contentSlug,
              'chunk_key': 'full',
              'paragraph_id': h.paragraphId,
              'start_offset': h.startOffset,
              'end_offset': h.endOffset,
              'color': h.color,
              'selected_text': h.selectedText,
            },
            onConflict: 'id',
          );
        }
        await _db.upsertHighlight(
          LocalHighlightsCompanion.insert(
            id: h.id,
            remoteId: Value(cloudId),
            contentSlug: h.contentSlug,
            paragraphId: h.paragraphId,
            startOffset: h.startOffset,
            endOffset: h.endOffset,
            selectedText: h.selectedText,
            color: Value(h.color),
            updatedAt: Value(h.updatedAt),
            deletedAt: Value(h.deletedAt),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }

    final allNotes = await (_db.select(_db.localNotes)
          ..where((t) => t.contentSlug.equals(slug)))
        .get();
    for (final n in allNotes) {
      if (n.synced) continue;
      final hlCloudId = isValidUuid(n.remoteId)
          ? n.remoteId!
          : (isValidUuid(n.id) ? n.id : null);
      final noteCloudId = isValidUuid(n.id) ? n.id : hlCloudId;
      if (hlCloudId == null && noteCloudId == null) continue;
      try {
        if (n.deletedAt != null) {
          if (hlCloudId != null) {
            await client.from('annotation_tombstones').upsert(
              {
                'user_id': user.id,
                'content_slug': n.contentSlug,
                'highlight_id': hlCloudId,
              },
              onConflict: 'user_id,highlight_id',
            );
          }
          if (noteCloudId != null) {
            await client
                .from('notes')
                .delete()
                .eq('id', noteCloudId)
                .eq('user_id', user.id);
          }
          if (hlCloudId != null) {
            await client
                .from('notes')
                .delete()
                .eq('highlight_id', hlCloudId)
                .eq('user_id', user.id);
            await client
                .from('highlights')
                .delete()
                .eq('id', hlCloudId)
                .eq('user_id', user.id);
          }
        } else {
          if (hlCloudId != null && n.startOffset != null && n.endOffset != null) {
            await client.from('highlights').upsert(
              {
                'id': hlCloudId,
                'user_id': user.id,
                'content_slug': n.contentSlug,
                'chunk_key': 'full',
                'paragraph_id': n.paragraphId,
                'start_offset': n.startOffset!,
                'end_offset': n.endOffset!,
                'color': 'pink',
                'selected_text': n.selectedText,
              },
              onConflict: 'id',
            );
          }
          if (noteCloudId != null) {
            await client.from('notes').upsert(
              {
                'id': noteCloudId,
                'user_id': user.id,
                'content_slug': n.contentSlug,
                'chunk_key': 'full',
                'paragraph_id': n.paragraphId,
                if (hlCloudId != null &&
                    n.startOffset != null &&
                    n.endOffset != null)
                  'highlight_id': hlCloudId,
                'note_text': n.noteText,
                'is_private': true,
              },
              onConflict: 'id',
            );
          }
        }
        await _db.upsertNote(
          LocalNotesCompanion.insert(
            id: n.id,
            remoteId: Value(hlCloudId ?? n.remoteId),
            contentSlug: n.contentSlug,
            paragraphId: n.paragraphId,
            startOffset: Value(n.startOffset),
            endOffset: Value(n.endOffset),
            selectedText: Value(n.selectedText),
            noteText: n.noteText,
            color: Value(n.color),
            updatedAt: Value(n.updatedAt),
            deletedAt: Value(n.deletedAt),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }

    final allBm = await (_db.select(_db.localBookmarks)
          ..where((t) => t.contentSlug.equals(slug)))
        .get();
    for (final b in allBm) {
      if (b.synced) continue;
      try {
        if (b.deletedAt != null) {
          await client.from('bookmark_tombstones').upsert(
            {
              'id': generateUuid(),
              'user_id': user.id,
              'content_slug': b.contentSlug,
              'chunk_key': 'full',
              'paragraph_id': b.paragraphId,
              'deleted_at': b.deletedAt!.toUtc().toIso8601String(),
            },
            onConflict: 'id',
          );
          await client
              .from('bookmarks')
              .delete()
              .eq('user_id', user.id)
              .eq('content_slug', b.contentSlug)
              .eq('paragraph_id', b.paragraphId);
        } else {
          await client
              .from('bookmark_tombstones')
              .delete()
              .eq('user_id', user.id)
              .eq('content_slug', b.contentSlug)
              .eq('paragraph_id', b.paragraphId);
          await client.from('bookmarks').upsert(
            {
              'user_id': user.id,
              'content_slug': b.contentSlug,
              'chunk_key': 'full',
              'paragraph_id': b.paragraphId,
            },
            onConflict: 'user_id,content_slug,chunk_key,paragraph_id',
          );
        }
        await _db.upsertBookmark(
          LocalBookmarksCompanion.insert(
            id: b.id,
            remoteId: Value(b.remoteId),
            contentSlug: b.contentSlug,
            paragraphId: b.paragraphId,
            snippet: Value(b.snippet),
            deletedAt: Value(b.deletedAt),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }
  }

  /// Pulls remote highlights, notes, bookmarks, and reading progress from
  /// Supabase for [slug], merges them safely against local Drift tombstones
  /// and remote tombstones (matching `19-cloud-sync-engine.js`), and returns the
  /// unified bundle, or `null` when signed out / offline.
  Future<ReaderAnnotationsBundle?> pullRemoteAnnotations(String slug) async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return null;

    await flushPendingSyncQueue();
    await _flushUnsyncedLocalAnnotations(slug);

    try {
      final results = await Future.wait<dynamic>([
        client
            .from('highlights')
            .select('*')
            .eq('user_id', user.id)
            .eq('content_slug', slug),
        client
            .from('notes')
            .select('*')
            .eq('user_id', user.id)
            .eq('content_slug', slug),
        client
            .from('bookmarks')
            .select('*')
            .eq('user_id', user.id)
            .eq('content_slug', slug),
        client
            .from('annotation_tombstones')
            .select('highlight_id')
            .eq('user_id', user.id)
            .eq('content_slug', slug),
        client
            .from('bookmark_tombstones')
            .select('paragraph_id, deleted_at')
            .eq('user_id', user.id)
            .eq('content_slug', slug),
        client
            .from('reading_progress')
            .select('paragraph_id, percentage, chunk_key, is_completed, updated_at')
            .eq('user_id', user.id)
            .eq('content_slug', slug)
            .maybeSingle(),
      ]);

      final remoteHighlights =
          (results[0] as List).whereType<Map<String, dynamic>>().toList();
      final remoteNotes =
          (results[1] as List).whereType<Map<String, dynamic>>().toList();
      final remoteBookmarks =
          (results[2] as List).whereType<Map<String, dynamic>>().toList();
      final remoteHlTombstones = (results[3] as List)
          .whereType<Map<String, dynamic>>()
          .map((r) => r['highlight_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();
      final latestRemoteBmTombstoneAt = <String, DateTime?>{};
      final remoteBmTombstones = <String>{};
      for (final r in (results[4] as List).whereType<Map<String, dynamic>>()) {
        final pId = r['paragraph_id']?.toString() ?? '';
        if (pId.isEmpty) continue;
        remoteBmTombstones.add(pId);
        final delAt = DateTime.tryParse(r['deleted_at']?.toString() ?? '')?.toUtc();
        final prev = latestRemoteBmTombstoneAt[pId];
        if (delAt != null && (prev == null || delAt.isAfter(prev))) {
          latestRemoteBmTombstoneAt[pId] = delAt;
        }
      }
      final remoteProgress = results[5] as Map<String, dynamic>?;

      // Read all local rows (including soft-deleted tombstones) so local
      // deletes are never resurrected.
      final allLocalHl = await (_db.select(_db.localHighlights)
            ..where((t) => t.contentSlug.equals(slug)))
          .get();
      final allLocalNotes = await (_db.select(_db.localNotes)
            ..where((t) => t.contentSlug.equals(slug)))
          .get();
      final allLocalBm = await (_db.select(_db.localBookmarks)
            ..where((t) => t.contentSlug.equals(slug)))
          .get();

      final deletedLocalHlIds = <String>{
        for (final h in allLocalHl)
          if (h.deletedAt != null) ...[h.id, if (h.remoteId != null) h.remoteId!],
      };
      final deletedLocalNoteIds = <String>{
        for (final n in allLocalNotes)
          if (n.deletedAt != null) ...[n.id, if (n.remoteId != null) n.remoteId!],
      };
      final deletedLocalBmParaIds = <String>{
        for (final b in allLocalBm)
          if (b.deletedAt != null) b.paragraphId,
      };

      // Map notes by highlight_id matching `annotationRemoteFormat` on web.
      final noteByHighlightId = <String, Map<String, dynamic>>{};
      for (final n in remoteNotes) {
        final hid = n['highlight_id']?.toString() ?? '';
        if (hid.isNotEmpty && !noteByHighlightId.containsKey(hid)) {
          noteByHighlightId[hid] = n;
        }
      }
      final highlightById = <String, Map<String, dynamic>>{
        for (final h in remoteHighlights)
          if (h['id'] != null) h['id'].toString(): h,
      };

      // Apply remote highlight & note tombstones onto active local items.
      for (final h in allLocalHl) {
        final rid = h.remoteId ?? h.id;
        if (h.deletedAt == null && remoteHlTombstones.contains(rid)) {
          await _db.upsertHighlight(
            LocalHighlightsCompanion.insert(
              id: h.id,
              remoteId: Value(h.remoteId),
              contentSlug: h.contentSlug,
              paragraphId: h.paragraphId,
              startOffset: h.startOffset,
              endOffset: h.endOffset,
              selectedText: h.selectedText,
              color: Value(h.color),
              updatedAt: Value(DateTime.now()),
              deletedAt: Value(DateTime.now()),
              synced: const Value(true),
            ),
          );
        }
      }
      await applyRemoteTombstonesToLocalNotes(allLocalNotes, remoteHlTombstones);

      final refreshedLocalHl = await (_db.select(_db.localHighlights)
            ..where((t) => t.contentSlug.equals(slug)))
          .get();
      final refreshedLocalNotes = await (_db.select(_db.localNotes)
            ..where((t) => t.contentSlug.equals(slug)))
          .get();

      final activeLocalHlIds = {
        for (final h in refreshedLocalHl)
          if (h.deletedAt == null) ...[h.id, if (h.remoteId != null) h.remoteId!],
      };
      final activeLocalHlBySpan = <String, LocalHighlight>{};
      for (final h in refreshedLocalHl) {
        if (h.deletedAt == null) {
          activeLocalHlBySpan['${h.paragraphId}:${h.startOffset}:${h.endOffset}'] = h;
        }
      }
      final activeLocalNoteById = <String, LocalNote>{};
      final activeLocalNoteBySpan = <String, LocalNote>{};
      final activeNoteSpansByPara = <String, List<({int start, int end})>>{};
      void trackNoteSpan(String pId, int? start, int? end) {
        if (pId.isEmpty || start == null || end == null || end <= start) return;
        activeNoteSpansByPara.putIfAbsent(pId, () => []).add((start: start, end: end));
      }

      for (final n in refreshedLocalNotes) {
        if (n.deletedAt == null) {
          activeLocalNoteById[n.id] = n;
          if (n.remoteId != null) activeLocalNoteById[n.remoteId!] = n;
          if (n.startOffset != null && n.endOffset != null) {
            activeLocalNoteBySpan['${n.paragraphId}:${n.startOffset}:${n.endOffset}'] = n;
            trackNoteSpan(n.paragraphId, n.startOffset, n.endOffset);
          }
        }
      }

      final seenRemoteNoteSpans = <String>{};
      // Merge notes first (joined with parent highlight geometry) so mutual
      // exclusion against pure highlights is always honored.
      for (final rn in remoteNotes) {
        final noteRid = rn['id']?.toString() ?? '';
        final hlRid = rn['highlight_id']?.toString() ?? '';
        if (noteRid.isEmpty) continue;
        if (remoteHlTombstones.contains(hlRid) ||
            remoteHlTombstones.contains(noteRid) ||
            deletedLocalNoteIds.contains(noteRid) ||
            deletedLocalNoteIds.contains(hlRid)) {
          continue;
        }
        final parentHl = highlightById[hlRid];
        final pId = rn['paragraph_id']?.toString() ??
            parentHl?['paragraph_id']?.toString() ??
            '';
        final noteText = rn['note_text']?.toString() ?? '';
        if (pId.isEmpty || noteText.isEmpty) continue;
        final nStart = (parentHl?['start_offset'] as num?)?.toInt();
        final nEnd = (parentHl?['end_offset'] as num?)?.toInt();
        final rUpdated =
            DateTime.tryParse(rn['updated_at']?.toString() ?? '') ?? DateTime.now();

        final existingLocal = activeLocalNoteById[noteRid] ??
            (hlRid.isNotEmpty ? activeLocalNoteById[hlRid] : null);
        if (existingLocal != null) {
          if (existingLocal.synced &&
              (existingLocal.noteText != noteText ||
                  (nStart != null && existingLocal.startOffset == null))) {
            await _db.upsertNote(
              LocalNotesCompanion.insert(
                id: existingLocal.id,
                remoteId: Value(
                  hlRid.isNotEmpty ? hlRid : existingLocal.remoteId,
                ),
                contentSlug: slug,
                paragraphId: pId,
                startOffset: Value(nStart ?? existingLocal.startOffset),
                endOffset: Value(nEnd ?? existingLocal.endOffset),
                selectedText: Value(
                  (parentHl?['selected_text']?.toString() ?? '').isNotEmpty
                      ? parentHl!['selected_text'].toString()
                      : existingLocal.selectedText,
                ),
                noteText: noteText,
                color: Value(existingLocal.color),
                updatedAt: Value(rUpdated),
                synced: const Value(true),
              ),
            );
          }
          trackNoteSpan(
            pId,
            nStart ?? existingLocal.startOffset,
            nEnd ?? existingLocal.endOffset,
          );
          continue;
        }

        if (nStart != null && nEnd != null) {
          final spanKey = '$pId:$nStart:$nEnd';
          if (!seenRemoteNoteSpans.add(spanKey)) continue;
          final dupLocal = activeLocalNoteBySpan[spanKey];
          if (dupLocal != null) {
            if (dupLocal.id != noteRid) {
              await _softDeleteNoteRow(dupLocal);
            } else {
              trackNoteSpan(pId, nStart, nEnd);
              continue;
            }
          }
          trackNoteSpan(pId, nStart, nEnd);
        }

        await _db.upsertNote(
          LocalNotesCompanion.insert(
            id: noteRid,
            remoteId: Value(hlRid.isNotEmpty ? hlRid : noteRid),
            contentSlug: slug,
            paragraphId: pId,
            startOffset: Value(nStart),
            endOffset: Value(nEnd),
            selectedText: Value(parentHl?['selected_text']?.toString() ?? ''),
            noteText: noteText,
            updatedAt: Value(rUpdated),
            synced: const Value(true),
          ),
        );
      }

      final seenRemoteHlSpans = <String>{};
      // Merge pure highlights only, enforcing mutual exclusion with active note spans.
      for (final rh in remoteHighlights) {
        final rid = rh['id']?.toString() ?? '';
        if (rid.isEmpty) continue;
        if (remoteHlTombstones.contains(rid) || deletedLocalHlIds.contains(rid)) {
          continue;
        }
        final rhColor = rh['color']?.toString() ?? 'yellow';
        if (noteByHighlightId.containsKey(rid) || rhColor == 'pink') continue;
        if (activeLocalHlIds.contains(rid)) continue;

        final pId = rh['paragraph_id']?.toString() ?? '';
        final start = (rh['start_offset'] as num?)?.toInt() ?? 0;
        final end = (rh['end_offset'] as num?)?.toInt() ?? 0;
        if (pId.isEmpty || end <= start) continue;

        final noteSpans = activeNoteSpansByPara[pId];
        if (noteSpans != null &&
            noteSpans.any((ns) => annotationsOverlapSpan(start, end, ns.start, ns.end))) {
          continue;
        }

        final spanKey = '$pId:$start:$end';
        if (!seenRemoteHlSpans.add(spanKey)) continue;
        final dupLocal = activeLocalHlBySpan[spanKey];
        if (dupLocal != null) {
          if (dupLocal.id != rid) {
            await _softDeleteHighlightRow(dupLocal);
          } else {
            continue;
          }
        }

        await _db.upsertHighlight(
          LocalHighlightsCompanion.insert(
            id: rid,
            remoteId: Value(rid),
            contentSlug: slug,
            paragraphId: pId,
            startOffset: start,
            endOffset: end,
            selectedText: rh['selected_text']?.toString() ?? '',
            color: Value(rhColor),
            updatedAt: Value(
              DateTime.tryParse(rh['updated_at']?.toString() ?? '') ??
                  DateTime.now(),
            ),
            synced: const Value(true),
          ),
        );
      }

      // Apply bookmark tombstones (respecting re-adds newer than tombstones)
      // and remote additions.
      final survivingRemoteBmParas = <String>{};
      for (final rb in remoteBookmarks) {
        final pId = rb['paragraph_id']?.toString() ?? '';
        if (pId.isEmpty) continue;
        final tombAt = latestRemoteBmTombstoneAt[pId];
        final createdAt =
            DateTime.tryParse(rb['created_at']?.toString() ?? '')?.toUtc();
        final beatenByTombstone = remoteBmTombstones.contains(pId) &&
            (tombAt == null || createdAt == null || !createdAt.isAfter(tombAt));
        if (!beatenByTombstone) {
          survivingRemoteBmParas.add(pId);
        }
      }

      final activeLocalBmParas = {
        for (final b in allLocalBm)
          if (b.deletedAt == null) b.paragraphId,
      };
      for (final b in allLocalBm) {
        if (b.deletedAt == null &&
            remoteBmTombstones.contains(b.paragraphId) &&
            !survivingRemoteBmParas.contains(b.paragraphId)) {
          await _db.upsertBookmark(
            LocalBookmarksCompanion.insert(
              id: b.id,
              remoteId: Value(b.remoteId),
              contentSlug: b.contentSlug,
              paragraphId: b.paragraphId,
              snippet: Value(b.snippet),
              deletedAt: Value(DateTime.now()),
              synced: const Value(true),
            ),
          );
          activeLocalBmParas.remove(b.paragraphId);
        }
      }
      for (final rb in remoteBookmarks) {
        final pId = rb['paragraph_id']?.toString() ?? '';
        if (pId.isEmpty ||
            !survivingRemoteBmParas.contains(pId) ||
            deletedLocalBmParaIds.contains(pId) ||
            activeLocalBmParas.contains(pId)) {
          continue;
        }
        await _db.upsertBookmark(
          LocalBookmarksCompanion.insert(
            id: 'bm_${slug}_$pId',
            remoteId: Value(rb['id']?.toString()),
            contentSlug: slug,
            paragraphId: pId,
            snippet: const Value(''),
            synced: const Value(true),
          ),
        );
      }

      final merged = await loadLocalAnnotations(slug);
      RemoteReadingProgress? parsedRemote;
      if (remoteProgress != null) {
        final rParaId = remoteProgress['paragraph_id']?.toString() ?? '';
        final rPct = (remoteProgress['percentage'] as num?)?.toDouble() ?? 0.0;
        final rChunk = remoteProgress['chunk_key']?.toString() ?? 'full';
        final rDone = remoteProgress['is_completed'] == true;
        final rUpdated = DateTime.tryParse(
          remoteProgress['updated_at']?.toString() ?? '',
        )?.toUtc();
        if (rParaId.isNotEmpty) {
          parsedRemote = RemoteReadingProgress(
            paragraphId: rParaId,
            percentage: rPct,
            chunkKey: rChunk,
            isCompleted: rDone,
            updatedAt: rUpdated,
          );
        }
      }
      return ReaderAnnotationsBundle(
        highlights: merged.highlights,
        notes: merged.notes,
        bookmarks: merged.bookmarks,
        lastParagraphId: merged.lastParagraphId.isNotEmpty
            ? merged.lastParagraphId
            : (parsedRemote?.paragraphId ?? ''),
        scrollPercent: merged.scrollPercent > 0
            ? merged.scrollPercent
            : (parsedRemote?.percentage ?? 0.0),
        lastProgressUpdatedAt: merged.lastProgressUpdatedAt,
        remoteProgress: parsedRemote,
      );
    } catch (_) {
      return null;
    }
  }

  /// Pure cross-device sync planner mirroring `13a-progress-store.js:156-175`.
  static CrossDeviceRestorePlan planCrossDeviceRestore({
    required String localParagraphId,
    required double localScrollPercent,
    DateTime? localUpdatedAt,
    RemoteReadingProgress? remote,
  }) {
    const syncThreshold = Duration(minutes: 2);
    final hasLocal = localParagraphId.isNotEmpty || localScrollPercent > 0.0;
    final hasRemote = remote != null && remote.paragraphId.isNotEmpty;

    if (!hasRemote) {
      if (hasLocal && localParagraphId.isNotEmpty) {
        return CrossDeviceRestorePlan(
          action: CrossDeviceRestoreAction.pushLocal,
          targetParagraphId: localParagraphId,
          targetPercentage: localScrollPercent,
        );
      }
      return const CrossDeviceRestorePlan(action: CrossDeviceRestoreAction.none);
    }

    if (!hasLocal) {
      return CrossDeviceRestorePlan(
        action: CrossDeviceRestoreAction.silentCloud,
        remote: remote,
        targetParagraphId: remote.paragraphId,
        targetPercentage: remote.percentage,
      );
    }

    if (remote.paragraphId == localParagraphId) {
      return CrossDeviceRestorePlan(
        action: CrossDeviceRestoreAction.none,
        remote: remote,
      );
    }

    final rUtc = remote.updatedAt?.toUtc();
    final lUtc = localUpdatedAt?.toUtc();
    if (rUtc != null && lUtc != null) {
      if (rUtc.difference(lUtc) > syncThreshold) {
        return CrossDeviceRestorePlan(
          action: CrossDeviceRestoreAction.promptUser,
          remote: remote,
          targetParagraphId: remote.paragraphId,
          targetPercentage: remote.percentage,
        );
      }
      if (lUtc.difference(rUtc) > syncThreshold && localParagraphId.isNotEmpty) {
        return CrossDeviceRestorePlan(
          action: CrossDeviceRestoreAction.pushLocal,
          remote: remote,
          targetParagraphId: localParagraphId,
          targetPercentage: localScrollPercent,
        );
      }
      return CrossDeviceRestorePlan(
        action: CrossDeviceRestoreAction.none,
        remote: remote,
      );
    }

    if (rUtc != null && lUtc == null) {
      return CrossDeviceRestorePlan(
        action: CrossDeviceRestoreAction.promptUser,
        remote: remote,
        targetParagraphId: remote.paragraphId,
        targetPercentage: remote.percentage,
      );
    }

    return CrossDeviceRestorePlan(
      action: CrossDeviceRestoreAction.none,
      remote: remote,
    );
  }

  Future<void> saveHighlight(ReaderHighlightItem item) async {
    final cloudId = isValidUuid(item.remoteId)
        ? item.remoteId!
        : (isValidUuid(item.id) ? item.id : generateUuid());
    await _db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: item.id,
        remoteId: Value(cloudId),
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
    await _pushHighlight(item, cloudId);
  }

  Future<void> deleteHighlight(ReaderHighlightItem item) async {
    final cloudId = isValidUuid(item.remoteId)
        ? item.remoteId
        : (isValidUuid(item.id) ? item.id : null);
    await _db.upsertHighlight(
      LocalHighlightsCompanion.insert(
        id: item.id,
        remoteId: Value(cloudId),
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
    final user = client?.auth.currentUser;
    if (client != null && user != null && cloudId != null) {
      try {
        await client.from('annotation_tombstones').upsert(
          {
            'user_id': user.id,
            'content_slug': item.contentSlug,
            'highlight_id': cloudId,
          },
          onConflict: 'user_id,highlight_id',
        );
        await client
            .from('highlights')
            .delete()
            .eq('id', cloudId)
            .eq('user_id', user.id);
        await _db.upsertHighlight(
          LocalHighlightsCompanion.insert(
            id: item.id,
            remoteId: Value(cloudId),
            contentSlug: item.contentSlug,
            paragraphId: item.paragraphId,
            startOffset: item.startOffset,
            endOffset: item.endOffset,
            selectedText: item.selectedText,
            color: Value(item.color),
            updatedAt: Value(DateTime.now()),
            deletedAt: Value(DateTime.now()),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> saveNote(ReaderNoteItem item) async {
    final hlCloudId = isValidUuid(item.remoteId)
        ? item.remoteId!
        : (isValidUuid(item.id) ? item.id : generateUuid());
    final noteCloudId = isValidUuid(item.id) ? item.id : hlCloudId;
    await _db.upsertNote(
      LocalNotesCompanion.insert(
        id: item.id,
        remoteId: Value(hlCloudId),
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
        // Web links notes to a backing highlight row (`highlight_id`).
        if (item.startOffset != null && item.endOffset != null) {
          await client.from('highlights').upsert(
            {
              'id': hlCloudId,
              'user_id': user.id,
              'content_slug': item.contentSlug,
              'chunk_key': 'full',
              'paragraph_id': item.paragraphId,
              'start_offset': item.startOffset!,
              'end_offset': item.endOffset!,
              'color': 'pink',
              'selected_text': item.selectedText,
            },
            onConflict: 'id',
          );
        }
        await client.from('notes').upsert(
          {
            'id': noteCloudId,
            'user_id': user.id,
            'content_slug': item.contentSlug,
            'chunk_key': 'full',
            'paragraph_id': item.paragraphId,
            if (item.startOffset != null && item.endOffset != null)
              'highlight_id': hlCloudId,
            'note_text': item.noteText,
            'is_private': true,
          },
          onConflict: 'id',
        );
        await _db.upsertNote(
          LocalNotesCompanion.insert(
            id: item.id,
            remoteId: Value(hlCloudId),
            contentSlug: item.contentSlug,
            paragraphId: item.paragraphId,
            startOffset: Value(item.startOffset),
            endOffset: Value(item.endOffset),
            selectedText: Value(item.selectedText),
            noteText: item.noteText,
            updatedAt: Value(item.updatedAt),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }
  }

  Future<void> deleteNote(ReaderNoteItem item) async {
    final hlCloudId = isValidUuid(item.remoteId)
        ? item.remoteId
        : (isValidUuid(item.id) ? item.id : null);
    final noteCloudId = isValidUuid(item.id) ? item.id : hlCloudId;
    await _db.upsertNote(
      LocalNotesCompanion.insert(
        id: item.id,
        remoteId: Value(hlCloudId),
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
    final user = client?.auth.currentUser;
    if (client != null && user != null && (hlCloudId != null || noteCloudId != null)) {
      try {
        if (hlCloudId != null) {
          await client.from('annotation_tombstones').upsert(
            {
              'user_id': user.id,
              'content_slug': item.contentSlug,
              'highlight_id': hlCloudId,
            },
            onConflict: 'user_id,highlight_id',
          );
        }
        if (noteCloudId != null) {
          await client
              .from('notes')
              .delete()
              .eq('id', noteCloudId)
              .eq('user_id', user.id);
        }
        if (hlCloudId != null) {
          await client
              .from('notes')
              .delete()
              .eq('highlight_id', hlCloudId)
              .eq('user_id', user.id);
          await client
              .from('highlights')
              .delete()
              .eq('id', hlCloudId)
              .eq('user_id', user.id);
        }
        await _db.upsertNote(
          LocalNotesCompanion.insert(
            id: item.id,
            remoteId: Value(hlCloudId),
            contentSlug: item.contentSlug,
            paragraphId: item.paragraphId,
            startOffset: Value(item.startOffset),
            endOffset: Value(item.endOffset),
            selectedText: Value(item.selectedText),
            noteText: item.noteText,
            updatedAt: Value(DateTime.now()),
            deletedAt: Value(DateTime.now()),
            synced: const Value(true),
          ),
        );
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
          await client.from('bookmark_tombstones').upsert(
            {
              'id': generateUuid(),
              'user_id': user.id,
              'content_slug': contentSlug,
              'chunk_key': 'full',
              'paragraph_id': paragraphId,
              'deleted_at': DateTime.now().toUtc().toIso8601String(),
            },
            onConflict: 'id',
          );
          await client
              .from('bookmarks')
              .delete()
              .eq('user_id', user.id)
              .eq('content_slug', contentSlug)
              .eq('paragraph_id', paragraphId);
          await _db.upsertBookmark(
            LocalBookmarksCompanion.insert(
              id: existing.id,
              remoteId: Value(existing.remoteId),
              contentSlug: contentSlug,
              paragraphId: paragraphId,
              snippet: Value(existing.snippet),
              deletedAt: Value(DateTime.now()),
              synced: const Value(true),
            ),
          );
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
        await client
            .from('bookmark_tombstones')
            .delete()
            .eq('user_id', user.id)
            .eq('content_slug', contentSlug)
            .eq('paragraph_id', paragraphId);
        await client.from('bookmarks').upsert(
          {
            'user_id': user.id,
            'content_slug': contentSlug,
            'chunk_key': 'full',
            'paragraph_id': paragraphId,
          },
          onConflict: 'user_id,content_slug,chunk_key,paragraph_id',
        );
        await _db.upsertBookmark(
          LocalBookmarksCompanion.insert(
            id: id,
            contentSlug: contentSlug,
            paragraphId: paragraphId,
            snippet: Value(snippet),
            synced: const Value(true),
          ),
        );
      } catch (_) {}
    }
  }

  Future<DateTime> saveLocalProgressOnly({
    required String contentSlug,
    required String paragraphId,
    required double scrollPercent,
    int additionalSeconds = 0,
    DateTime? updatedAtOverride,
    bool synced = false,
  }) async {
    final prev = await _db.getProgress(contentSlug);
    final stamp = updatedAtOverride ?? DateTime.now();
    await _db.upsertProgress(
      LocalProgressCompanion.insert(
        contentSlug: contentSlug,
        paragraphId: Value(paragraphId),
        scrollPercent: Value(scrollPercent.clamp(0.0, 100.0)),
        readingSeconds: Value((prev?.readingSeconds ?? 0) + additionalSeconds),
        updatedAt: Value(stamp),
        synced: Value(synced),
      ),
    );
    return stamp;
  }

  Future<DateTime> saveProgress({
    required String contentSlug,
    required String paragraphId,
    required double scrollPercent,
    int additionalSeconds = 0,
    bool isSampleLocked = false,
    bool forceCompleted = false,
    DateTime? updatedAtOverride,
    VoidCallback? onLocalSaved,
  }) async {
    final slug = normalizeWorkSlug(contentSlug);
    if (isSampleLocked || slug.isEmpty) {
      return updatedAtOverride ?? DateTime.now();
    }
    if (!forceCompleted && scrollPercent.round().clamp(0, 100) <= 0) {
      return updatedAtOverride ?? DateTime.now();
    }
    final prevLocal = await _db.getProgress(slug);
    final prevLocalDone = (prevLocal?.scrollPercent ?? 0.0) >= 99.5;
    final effectiveLocalPercent =
        (forceCompleted || prevLocalDone) ? 100.0 : scrollPercent;
    final localStamp = (prevLocalDone && !forceCompleted && prevLocal != null)
        ? prevLocal.updatedAt
        : updatedAtOverride;
    final stamp = await saveLocalProgressOnly(
      contentSlug: slug,
      paragraphId: paragraphId,
      scrollPercent: effectiveLocalPercent,
      additionalSeconds: additionalSeconds,
      updatedAtOverride: localStamp,
      synced: false,
    );
    onLocalSaved?.call();
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client != null && user != null && paragraphId.isNotEmpty) {
      try {
        final existing = await client
            .from('reading_progress')
            .select('chunk_key, percentage, is_completed, updated_at')
            .eq('user_id', user.id)
            .eq('content_slug', slug)
            .maybeSingle();

        final cloudDone = existing != null && existing['is_completed'] == true;
        final alreadyDone = existing != null ? cloudDone : prevLocalDone;

        // Postgres trigger `update_reading_progress_modtime` unconditionally sets
        // `updated_at = now()` on UPDATE. Keep the reader's local position on
        // this device without sending a cloud upsert that overwrites completion date.
        if (alreadyDone && !forceCompleted) {
          final preservedStamp = DateTime.tryParse(
                existing?['updated_at']?.toString() ?? '',
              ) ??
              prevLocal?.updatedAt ??
              stamp;
          await saveLocalProgressOnly(
            contentSlug: slug,
            paragraphId: paragraphId,
            scrollPercent: 100.0,
            additionalSeconds: 0,
            updatedAtOverride: preservedStamp,
            synced: true,
          );
          return preservedStamp;
        }

        final nowDone =
            forceCompleted || alreadyDone || scrollPercent.round().clamp(0, 100) >= 99;
        final upsertPct = nowDone
            ? 100
            : scrollPercent.round().clamp(0, 100);
        if (!nowDone && upsertPct <= 0) {
          return stamp;
        }
        final existingUpdatedAt = existing?['updated_at']?.toString();
        final cloudUpdatedAt =
            (alreadyDone && !forceCompleted && existingUpdatedAt != null && existingUpdatedAt.isNotEmpty)
                ? existingUpdatedAt
                : stamp.toUtc().toIso8601String();

        final upsertedRow = {
          'user_id': user.id,
          'content_slug': slug,
          'chunk_key': 'full',
          'paragraph_id': paragraphId,
          'percentage': upsertPct,
          'is_completed': nowDone,
          'updated_at': cloudUpdatedAt,
        };
        await client.from('reading_progress').upsert(
          upsertedRow,
          onConflict: 'user_id,content_slug',
        );
        await upsertCloudProgressCacheEntry(user.id, upsertedRow);

        if (nowDone || upsertPct >= 100) {
          try {
            await client.from('entitlements').insert({
              'user_id': user.id,
              'content_slug': slug,
              'access_type': 'saved',
            });
          } catch (_) {}
        }

        await saveLocalProgressOnly(
          contentSlug: slug,
          paragraphId: paragraphId,
          scrollPercent: nowDone ? 100.0 : scrollPercent,
          updatedAtOverride: stamp,
          synced: true,
        );
      } catch (_) {}
    }
    return stamp;
  }

  Future<void> _pushHighlight(ReaderHighlightItem item, String cloudId) async {
    final client = _supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      await client.from('highlights').upsert(
        {
          'id': cloudId,
          'user_id': user.id,
          'content_slug': item.contentSlug,
          'chunk_key': 'full',
          'paragraph_id': item.paragraphId,
          'start_offset': item.startOffset,
          'end_offset': item.endOffset,
          'color': item.color,
          'selected_text': item.selectedText,
        },
        onConflict: 'id',
      );
      await _db.upsertHighlight(
        LocalHighlightsCompanion.insert(
          id: item.id,
          remoteId: Value(cloudId),
          contentSlug: item.contentSlug,
          paragraphId: item.paragraphId,
          startOffset: item.startOffset,
          endOffset: item.endOffset,
          selectedText: item.selectedText,
          color: Value(item.color),
          updatedAt: Value(item.updatedAt),
          synced: const Value(true),
        ),
      );
    } catch (_) {
      await _db.enqueueSync(
        SyncQueueCompanion.insert(
          entityType: 'highlight',
          entityId: cloudId,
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
