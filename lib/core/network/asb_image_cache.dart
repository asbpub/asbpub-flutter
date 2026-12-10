import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Wraps [FileServiceResponse] so Cloudflare/static short `Cache-Control`
/// headers never expire cached covers prematurely when offline.
class _LongLivedFileResponse implements FileServiceResponse {
  _LongLivedFileResponse(this._inner, {required Duration minValidity})
      : _floor = DateTime.now().add(minValidity);

  final FileServiceResponse _inner;
  final DateTime _floor;

  @override
  Stream<List<int>> get content => _inner.content;

  @override
  int? get contentLength => _inner.contentLength;

  @override
  int get statusCode => _inner.statusCode;

  @override
  DateTime get validTill {
    final inner = _inner.validTill;
    return inner.isAfter(_floor) ? inner : _floor;
  }

  @override
  String? get eTag => _inner.eTag;

  @override
  String get fileExtension => _inner.fileExtension;
}

class _LongLivedHttpFileService extends HttpFileService {
  _LongLivedHttpFileService();

  static const Duration _minValidity = Duration(days: 180);

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final res = await super.get(url, headers: headers);
    return _LongLivedFileResponse(res, minValidity: _minValidity);
  }
}

/// Long-lived disk cache manager for Asb book covers, creator portraits, and
/// offline reading assets (`stalePeriod: 180 days`, up to `800` objects).
abstract final class AsbImageCacheManager {
  static const String cacheKey = 'asb_cover_cache_v1';
  static CacheManager? _overrideForTest;
  static bool _prefetchRunning = false;

  static final CacheManager _defaultInstance = CacheManager(
    Config(
      cacheKey,
      stalePeriod: const Duration(days: 180),
      maxNrOfCacheObjects: 800,
      repo: JsonCacheInfoRepository(databaseName: cacheKey),
      fileService: _LongLivedHttpFileService(),
    ),
  );

  static CacheManager get instance => _overrideForTest ?? _defaultInstance;

  @visibleForTesting
  static void setTestInstance(CacheManager? manager) {
    _overrideForTest = manager;
  }

  /// Proactively caches a single image URL onto disk if not already present.
  static Future<void> cacheSingleUrl(String rawUrl) async {
    final url = rawUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) return;
    try {
      final existing = await instance.getFileFromCache(url);
      if (existing != null && existing.file.existsSync()) return;
      await instance.downloadFile(url);
    } catch (_) {
      // Best-effort offline warm-up; ignore transient errors.
    }
  }

  /// Pre-caches unique cover and avatar URLs in small concurrent batches so
  /// Airplane Mode / offline browsing renders all covers immediately.
  static Future<void> prefetchUrls(
    Iterable<String> rawUrls, {
    int concurrency = 4,
    int maxUrls = 300,
  }) async {
    if (_prefetchRunning) return;
    _prefetchRunning = true;
    try {
      final unique = <String>[];
      final seen = <String>{};
      for (final raw in rawUrls) {
        final u = raw.trim();
        if (u.isEmpty) continue;
        if (!u.startsWith('http://') && !u.startsWith('https://')) continue;
        if (seen.add(u)) {
          unique.add(u);
          if (unique.length >= maxUrls) break;
        }
      }
      if (unique.isEmpty) return;

      for (var i = 0; i < unique.length; i += concurrency) {
        final end =
            (i + concurrency < unique.length) ? i + concurrency : unique.length;
        final batch = unique.sublist(i, end);
        await Future.wait(batch.map(cacheSingleUrl));
      }
    } catch (_) {
      // Never block UI startup on background image warm-up.
    } finally {
      _prefetchRunning = false;
    }
  }
}
