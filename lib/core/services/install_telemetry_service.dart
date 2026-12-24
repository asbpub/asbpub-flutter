import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../network/api_client.dart';
import 'update_service.dart';

/// Reports a fresh app install once per device to `/api/app-installed`.
abstract final class InstallTelemetryService {
  static const String _noticedKey = 'asb_install_noticed_v1';
  static const String _deviceIdKey = 'asb_device_id';
  static final Set<String> _syncedPlatformKeys = <String>{};
  static String get appVersion => kCurrentAppVersionName;

  /// Returns the backend telemetry platform key for the current/supplied target.
  static String platformKind([TargetPlatform? platform]) {
    final p = platform ?? defaultTargetPlatform;
    return switch (p) {
      TargetPlatform.windows => 'windows',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.linux => 'linux',
      TargetPlatform.iOS => 'ios',
      _ => 'android',
    };
  }

  /// Returns the updated `asb_installed_platforms` list when [platform] needs
  /// to be appended, or `null` when it is already recorded.
  static List<String>? nextInstalledPlatforms(
    Map<String, dynamic>? metadata,
    String platform,
  ) {
    final target = platform.trim().toLowerCase();
    if (target.isEmpty) return null;
    final existing = <String>[];
    final seen = <String>{};
    final raw = metadata?['asb_installed_platforms'];
    if (raw is List) {
      for (final item in raw) {
        final key = item.toString().trim().toLowerCase();
        if (key.isNotEmpty && seen.add(key)) {
          existing.add(key);
        }
      }
    }
    if (seen.contains(target)) return null;
    return <String>[...existing, target];
  }

  /// Best-effort sync of the current native OS into Supabase Auth user metadata
  /// so the website knows which platforms this signed-in reader has installed.
  static Future<void> syncInstalledPlatformToAccount(
    SupabaseClient? client,
    User? user,
  ) async {
    if (client == null || user == null) return;
    final platform = platformKind();
    final next = nextInstalledPlatforms(user.userMetadata, platform);
    if (next == null) return;
    final guardKey = '${user.id}:$platform';
    if (!_syncedPlatformKeys.add(guardKey)) return;
    try {
      await client.auth.updateUser(
        UserAttributes(data: {'asb_installed_platforms': next}),
      );
    } catch (_) {
      _syncedPlatformKeys.remove(guardKey);
    }
  }

  static Future<void> reportIfNeeded(
    AsbApiClient api, {
    Duration initialDelay = const Duration(seconds: 4),
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_noticedKey) == true) return;

      if (initialDelay > Duration.zero) {
        await Future<void>.delayed(initialDelay);
      }

      var deviceId = prefs.getString(_deviceIdKey) ?? '';
      if (!RegExp(r'^[A-Za-z0-9-]{8,64}$').hasMatch(deviceId)) {
        deviceId = _generateDeviceId();
        await prefs.setString(_deviceIdKey, deviceId);
      }

      final res = await api.postApi(
        '/app-installed',
        data: {
          'kind': platformKind(),
          'version': appVersion,
          'device': deviceId,
        },
      );
      if (res['ok'] == true) {
        await prefs.setBool(_noticedKey, true);
      }
    } catch (_) {
      // Offline or transient failure: retried on next launch.
    }
  }

  static String _generateDeviceId() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    String chunk(int len) => List.generate(
          len,
          (_) => chars[rng.nextInt(chars.length)],
        ).join();
    return '${chunk(8)}-${chunk(4)}-${chunk(4)}-${chunk(12)}';
  }
}
