import 'dart:async';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';

/// Reports a fresh Android install once per device to `/api/app-installed`.
abstract final class InstallTelemetryService {
  static const String _noticedKey = 'asb_install_noticed_v1';
  static const String _deviceIdKey = 'asb_device_id';
  static const String appVersion = '2.0';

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
          'kind': 'android',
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
