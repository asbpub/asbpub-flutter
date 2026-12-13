import 'package:flutter/services.dart';

/// Saves rendered share cards (`PNG`) directly into `Pictures/AsbPub` on Android
/// without requesting legacy storage permissions on Android 10+.
abstract final class AsbGallerySaver {
  static const MethodChannel _channel = MethodChannel('ir.asbpub.app/system_bars');

  /// Writes [bytes] as a PNG image named [filename] into the device gallery.
  /// Returns `false` when running on an unsupported platform or on write failure.
  static Future<bool> savePng(
    Uint8List bytes, {
    required String filename,
  }) async {
    if (bytes.isEmpty) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('saveImageToGallery', {
        'bytes': bytes,
        'filename': filename,
      });
      return ok == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
