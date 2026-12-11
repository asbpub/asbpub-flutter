import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/work_detail.dart';
import '../security/offline_vault_cipher.dart';

/// Persistent per-work JSON cache stored under the application support directory
/// so visited stories and free texts remain readable offline even without
/// tapping the explicit "Save for offline" button.
abstract final class AsbWorkDetailCache {
  static const int _maxMemoryEntries = 60;
  static final Map<String, WorkDetail> _mem = <String, WorkDetail>{};

  @visibleForTesting
  static Directory? overrideDirForTest;

  @visibleForTesting
  static void clearMemoryCacheForTest() => _mem.clear();

  static String _memKey(String slug) => slug.trim();

  static void _remember(String slug, WorkDetail detail) {
    final key = _memKey(slug);
    if (key.isEmpty) return;
    _mem.remove(key);
    _mem[key] = detail;
    while (_mem.length > _maxMemoryEntries) {
      _mem.remove(_mem.keys.first);
    }
  }

  /// Synchronous in-memory lookup so screens can hydrate without a spinner
  /// frame for previously opened works.
  static WorkDetail? getSync(String slug) {
    final key = _memKey(slug);
    final hit = _mem.remove(key);
    if (hit != null) {
      _mem[key] = hit;
    }
    return hit;
  }

  static Future<Directory?> _resolveCacheDir() async {
    try {
      final base = overrideDirForTest ?? await getApplicationSupportDirectory();
      final dir = Directory(p.join(base.path, 'asb_work_detail_cache'));
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      return dir;
    } catch (_) {
      return null;
    }
  }

  static String _safeKey(String slug) {
    final cleaned = slug.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return cleaned.isEmpty ? 'work' : cleaned;
  }

  static Future<void> put(String slug, WorkDetail detail) async {
    if (slug.trim().isEmpty) return;
    _remember(slug, detail);
    try {
      final dir = await _resolveCacheDir();
      if (dir == null) return;
      final file = File(p.join(dir.path, '${_safeKey(slug)}.json'));
      final payload =
          await OfflineVaultCipher.encryptString(jsonEncode(detail.toJson()));
      await file.writeAsString(payload, flush: true);
    } catch (_) {
      // Best-effort offline cache; never fail caller on disk error.
    }
  }

  static Future<WorkDetail?> get(String slug) async {
    if (slug.trim().isEmpty) return null;
    final inMem = getSync(slug);
    if (inMem != null) return inMem;
    try {
      final dir = await _resolveCacheDir();
      if (dir == null) return null;
      final file = File(p.join(dir.path, '${_safeKey(slug)}.json'));
      if (!file.existsSync()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decrypted = await OfflineVaultCipher.decryptString(raw);
      if (decrypted == null || decrypted.trim().isEmpty) return null;
      final decoded = jsonDecode(decrypted);
      if (decoded is Map<String, dynamic> && decoded.isNotEmpty) {
        final detail = WorkDetail.fromJson(decoded);
        _remember(slug, detail);
        return detail;
      }
    } catch (_) {
      // Ignore corrupt or inaccessible cache file.
    }
    return null;
  }
}
