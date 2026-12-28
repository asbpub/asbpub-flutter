import 'dart:math' as math;

import 'package:flutter/services.dart';

import 'platform_utils.dart';

/// Per-window screen brightness override for the Android reader.
///
/// Leaving the reader always calls [reset] so device brightness returns to
/// the system level untouched.
abstract final class ReaderBrightness {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/system_bars');

  /// Maps a perceptual slider value (`0.0..1.0`) onto Android's linear
  /// `WindowManager.LayoutParams.screenBrightness` (`0.005..1.0`).
  static double sliderToLinear(double slider) {
    final s = slider.clamp(0.0, 1.0);
    return math.pow(s, 2.2).toDouble().clamp(0.005, 1.0);
  }

  /// Maps a linear Android brightness (`0.005..1.0`) back to perceptual slider
  /// space (`0.0..1.0`).
  static double linearToSlider(double linear) {
    final l = linear.clamp(0.005, 1.0);
    return math.pow(l, 1.0 / 2.2).toDouble().clamp(0.0, 1.0);
  }

  static Future<void> set(double linearValue) async {
    if (!isAndroidNative) return;
    final clamped = linearValue.clamp(0.005, 1.0);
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
      return res.clamp(0.005, 1.0);
    } catch (_) {
      return null;
    }
  }
}
