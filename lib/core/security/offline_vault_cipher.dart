import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';

/// Encrypts and authenticates offline books stored on disk using AES-256-GCM
/// backed by a 256-bit key persisted inside Android Keystore / Keychain.
abstract final class OfflineVaultCipher {
  static const String prefix = 'ASBENC1:';
  static const String _storageKey = 'asb_offline_vault_key_v1';
  static const int _keyBytes = 32;
  static const int _nonceBytes = 12;
  static const int _tagBits = 128;

  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static final Random _secureRandom = Random.secure();
  static Uint8List? _cachedKey;
  static Future<Uint8List>? _pendingKeyLoad;

  @visibleForTesting
  static Uint8List? overrideKeyForTest;

  @visibleForTesting
  static void resetCacheForTest() {
    _cachedKey = null;
    _pendingKeyLoad = null;
  }

  static Future<Uint8List> _resolveKey() async {
    final testKey = overrideKeyForTest;
    if (testKey != null) return testKey;

    final inMem = _cachedKey;
    if (inMem != null && inMem.length == _keyBytes) return inMem;

    final inflight = _pendingKeyLoad;
    if (inflight != null) return inflight;

    final future = _loadOrCreateKey();
    _pendingKeyLoad = future;
    try {
      final loaded = await future;
      _cachedKey = loaded;
      return loaded;
    } finally {
      _pendingKeyLoad = null;
    }
  }

  static Future<Uint8List> _loadOrCreateKey() async {
    try {
      final existing = await _secureStorage.read(key: _storageKey);
      if (existing != null && existing.trim().isNotEmpty) {
        final decoded = base64Decode(existing.trim());
        if (decoded.length == _keyBytes) {
          return Uint8List.fromList(decoded);
        }
      }
    } catch (_) {
      // Fall through to minting a fresh master key.
    }

    final fresh = Uint8List(_keyBytes);
    for (var i = 0; i < _keyBytes; i++) {
      fresh[i] = _secureRandom.nextInt(256);
    }
    try {
      await _secureStorage.write(
        key: _storageKey,
        value: base64Encode(fresh),
      );
    } catch (_) {
      // If secure storage is unavailable (e.g., unit test VM without mock),
      // keep the key cached in RAM for the current session cleanly.
    }
    return fresh;
  }

  /// Encrypts [plain] into `ASBENC1:<base64(nonce + ciphertextWithTag)>`.
  static Future<String> encryptString(String plain) async {
    if (plain.isEmpty || plain.startsWith(prefix)) return plain;

    final key = await _resolveKey();
    final nonce = Uint8List(_nonceBytes);
    for (var i = 0; i < _nonceBytes; i++) {
      nonce[i] = _secureRandom.nextInt(256);
    }

    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(key), _tagBits, nonce, Uint8List(0)),
      );
    final input = Uint8List.fromList(utf8.encode(plain));
    final encrypted = cipher.process(input);

    final packed = Uint8List(_nonceBytes + encrypted.length)
      ..setRange(0, _nonceBytes, nonce)
      ..setRange(_nonceBytes, _nonceBytes + encrypted.length, encrypted);
    return '$prefix${base64Encode(packed)}';
  }

  /// Decrypts [stored] if prefixed with `ASBENC1:`; passes through legacy
  /// plaintext unchanged, and returns `null` if tampered or corrupt.
  static Future<String?> decryptString(String stored) async {
    if (!stored.startsWith(prefix)) return stored;

    try {
      final raw = base64Decode(stored.substring(prefix.length));
      if (raw.length <= _nonceBytes + (_tagBits ~/ 8)) return null;

      final key = await _resolveKey();
      final nonce = Uint8List.sublistView(raw, 0, _nonceBytes);
      final body = Uint8List.sublistView(raw, _nonceBytes);

      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(key), _tagBits, nonce, Uint8List(0)),
        );
      final decrypted = cipher.process(body);
      return utf8.decode(decrypted);
    } catch (_) {
      return null;
    }
  }
}
