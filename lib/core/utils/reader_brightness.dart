import 'package:flutter/services.dart';

import 'platform_utils.dart';

/// Per-window screen brightness override for the Android reader.
///
/// Leaving the reader always calls [reset] so device brightness returns to
/// the system level untouched.
abstract final class ReaderBrightness {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/system_bars');

  static Future<void> set(double value) async {
    if (!isAndroidNative) return;
    final clamped = value.clamp(0.05, 1.0);
    try {
      await _channel.invokeMethod<void>('setBrightness', {'value': clamped});
    } catch (_) {}
  }

  static Future<void> reset() async {
    if (!isAndroidNative) return;
    try {
      await _channel.invokeMethod<void>('resetBrightness');
    } catch (_) {}
  }

  static Future<double?> getSystemBrightness() async {
    if (!isAndroidNative) return null;
    try {
      final res =
          await _channel.invokeMethod<double>('getSystemBrightness');
      if (res == null || res.isNaN) return null;
      return res.clamp(0.05, 1.0);
    } catch (_) {
      return null;
    }
  }
}
