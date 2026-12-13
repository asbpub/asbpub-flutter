import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../security/offline_vault_cipher.dart';

/// Owner-scoped encrypted cache for unlocked premium work HTML.
///
/// Avoids re-fetching and re-decrypting multi-chunk books on every open while
/// keeping every record strictly isolated per `userId` and wiped on logout or
/// server `403` revocation.
abstract final class AsbPaidContentCache {
  static const int _maxMemoryEntries = 20;
  static final Map<String, String> _mem = <String, String>{};

  @visibleForTesting
  static Directory? overrideDirForTest;

  @visibleForTesting
  static void clearMemoryCacheForTest() => _mem.clear();

  static String _safeSegment(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return cleaned.isEmpty ? 'item' : cleaned;
  }

  static String _memKey(String userId, String slug) {
    final uid = userId.trim();
    final s = slug.trim();
    if (uid.isEmpty || s.isEmpty) return '';
    return '${_safeSegment(uid)}/${_safeSegment(s)}';
  }

  static void _remember(String key, String html) {
    if (key.isEmpty || html.isEmpty) return;
    _mem.remove(key);
    _mem[key] = html;
    while (_mem.length > _maxMemoryEntries) {
      _mem.remove(_mem.keys.first);
    }
  }

  static Future<Directory?> _resolveRootDir() async {
    try {
      final base = overrideDirForTest ?? await getApplicationSupportDirectory();
      return Directory(p.join(base.path, 'asb_paid_content_cache'));
    } catch (_) {
      return null;
    }
  }

  static Future<File?> _resolveFile(
    String userId,
    String slug, {
    bool createDir = false,
  }) async {
    final uid = userId.trim();
    final s = slug.trim();
    if (uid.isEmpty || s.isEmpty) return null;
    final root = await _resolveRootDir();
    if (root == null) return null;
    final userDir = Directory(p.join(root.path, _safeSegment(uid)));
    if (createDir && !userDir.existsSync()) {
      userDir.createSync(recursive: true);
    }
    return File(p.join(userDir.path, '${_safeSegment(s)}.enc'));
  }

  /// Synchronous LRU hit so reopened paid works render without a loading frame.
  static String? getSync(String userId, String slug) {
    final key = _memKey(userId, slug);
    if (key.isEmpty) return null;
    final hit = _mem.remove(key);
    if (hit != null) {
      _mem[key] = hit;
    }
    return hit;
  }

  static Future<String?> get(String userId, String slug) async {
    final key = _memKey(userId, slug);
    if (key.isEmpty) return null;
    final inMem = getSync(userId, slug);
    if (inMem != null) return inMem;
    try {
      final file = await _resolveFile(userId, slug);
      if (file == null || !file.existsSync()) return null;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decrypted = await OfflineVaultCipher.decryptString(raw);
      if (decrypted == null || decrypted.trim().isEmpty) return null;
      _remember(key, decrypted);
      return decrypted;
    } catch (_) {
      return null;
    }
  }

  static Future<void> put(String userId, String slug, String html) async {
    final key = _memKey(userId, slug);
    if (key.isEmpty || html.trim().isEmpty) return;
    _remember(key, html);
    try {
      final file = await _resolveFile(userId, slug, createDir: true);
      if (file == null) return;
      final payload = await OfflineVaultCipher.encryptString(html);
      await file.writeAsString(payload, flush: true);
    } catch (_) {
      // Best-effort cache; never fail reader open on disk error.
    }
  }

  static Future<void> remove(String userId, String slug) async {
    final key = _memKey(userId, slug);
    if (key.isNotEmpty) {
      _mem.remove(key);
    }
    try {
      final file = await _resolveFile(userId, slug);
      if (file != null && file.existsSync()) {
        await file.delete();
      }
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    _mem.clear();
    try {
      final root = await _resolveRootDir();
      if (root != null && root.existsSync()) {
        await root.delete(recursive: true);
      }
    } catch (_) {}
  }
}
