import 'package:flutter/services.dart';

import 'platform_utils.dart';

/// Safe wrapper over the desktop window control methods registered on the
/// `ir.asbpub.app/system_bars` channel in Windows and macOS runners.
abstract final class DesktopWindowControls {
  static const MethodChannel _channel =
      MethodChannel('ir.asbpub.app/system_bars');

  static Future<void> startDrag() async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>('windowStartDrag');
    } on MissingPluginException {
      // Ignored in widget tests or platforms without the native handler.
    } on PlatformException {
      // Ignored cleanly.
    }
  }

  static Future<void> minimize() async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>('windowMinimize');
    } on MissingPluginException {
      // Ignored in widget tests.
    } on PlatformException {
      // Ignored cleanly.
    }
  }

  static Future<bool> toggleMaximize() async {
    if (!isDesktopNative) return false;
    try {
      return await _channel.invokeMethod<bool>('windowToggleMaximize') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isMaximized() async {
    if (!isDesktopNative) return false;
    try {
      return await _channel.invokeMethod<bool>('windowIsMaximized') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> toggleFullscreen() async {
    if (!isDesktopNative) return false;
    try {
      return await _channel.invokeMethod<bool>('windowToggleFullscreen') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isFullscreen() async {
    if (!isDesktopNative) return false;
    try {
      return await _channel.invokeMethod<bool>('windowIsFullscreen') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> close() async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>('windowClose');
    } on MissingPluginException {
      // Ignored in widget tests.
    } on PlatformException {
      // Ignored cleanly.
    }
  }

  static Future<void> hideToTray() async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>('windowHideToTray');
    } on MissingPluginException {
      // Ignored in widget tests.
    } on PlatformException {
      // Ignored cleanly.
    }
  }

  static Future<void> quitApp() async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>('windowQuit');
    } on MissingPluginException {
      // Ignored in widget tests.
    } on PlatformException {
      // Ignored cleanly.
    }
  }

  static Future<bool> copyImageToClipboard({
    required Uint8List pngBytes,
    required Uint8List rgbaBytes,
    required int width,
    required int height,
  }) async {
    if (!isDesktopNative) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'copyImageToClipboard',
            <String, Object>{
              'png': pngBytes,
              'rgba': rgbaBytes,
              'width': width,
              'height': height,
            },
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
