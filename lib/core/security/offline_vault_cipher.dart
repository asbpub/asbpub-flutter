import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';

const String _cipherPrefix = 'ASBENC1:';
const int _cipherNonceBytes = 12;
const int _cipherTagBits = 128;

String _encryptAesGcmPayload((Uint8List key, Uint8List nonce, String plain) args) {
  final (key, nonce, plain) = args;
  final cipher = GCMBlockCipher(AESEngine())
    ..init(
      true,
      AEADParameters(KeyParameter(key), _cipherTagBits, nonce, Uint8List(0)),
    );
  final input = Uint8List.fromList(utf8.encode(plain));
  final encrypted = cipher.process(input);

  final packed = Uint8List(_cipherNonceBytes + encrypted.length)
    ..setRange(0, _cipherNonceBytes, nonce)
    ..setRange(_cipherNonceBytes, _cipherNonceBytes + encrypted.length, encrypted);
  return '$_cipherPrefix${base64Encode(packed)}';
}

String? _decryptAesGcmPayload((Uint8List key, String bodyBase64) args) {
  final (key, bodyBase64) = args;
  try {
    final raw = base64Decode(bodyBase64);
    if (raw.length <= _cipherNonceBytes + (_cipherTagBits ~/ 8)) return null;

    final nonce = Uint8List.sublistView(raw, 0, _cipherNonceBytes);
    final body = Uint8List.sublistView(raw, _cipherNonceBytes);

    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(KeyParameter(key), _cipherTagBits, nonce, Uint8List(0)),
      );
    final decrypted = cipher.process(body);
    return utf8.decode(decrypted);
  } catch (_) {
    return null;
  }
}

/// Encrypts and authenticates offline books stored on disk using AES-256-GCM
/// backed by a 256-bit key persisted inside Android Keystore / Keychain.
abstract final class OfflineVaultCipher {
  static const String prefix = _cipherPrefix;
  static const String _storageKey = 'asb_offline_vault_key_v1';
  static const int _keyBytes = 32;
  static const int _nonceBytes = _cipherNonceBytes;
  static const int _isolateThresholdChars = 16384;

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

    if (plain.length > _isolateThresholdChars) {
      final keyCopy = Uint8List.fromList(key);
      return Isolate.run(() => _encryptAesGcmPayload((keyCopy, nonce, plain)));
    }
    return _encryptAesGcmPayload((key, nonce, plain));
  }

  /// Decrypts [stored] if prefixed with `ASBENC1:`; passes through legacy
  /// plaintext unchanged, and returns `null` if tampered or corrupt.
  static Future<String?> decryptString(String stored) async {
    if (!stored.startsWith(prefix)) return stored;

    final bodyBase64 = stored.substring(prefix.length);
    if (bodyBase64.isEmpty) return null;

    final key = await _resolveKey();
    if (stored.length > _isolateThresholdChars) {
      final keyCopy = Uint8List.fromList(key);
      return Isolate.run(() => _decryptAesGcmPayload((keyCopy, bodyBase64)));
    }
    return _decryptAesGcmPayload((key, bodyBase64));
  }
}
