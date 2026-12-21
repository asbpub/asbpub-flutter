import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'platform_utils.dart';

/// Controls screen orientation dynamically so phone screens stay locked to
/// portrait across catalog/profile/library views while tablets and the native
/// Reader (`ReaderScreen`) can rotate freely.
class AsbOrientation {
  AsbOrientation._();

  static const MethodChannel _barsChannel =
      MethodChannel('ir.asbpub.app/system_bars');

  static bool isPhoneDisplay() {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return true;
    final view = views.first;
    if (view.physicalSize.isEmpty || view.devicePixelRatio <= 0) return true;
    final shortestSide = view.physicalSize.shortestSide / view.devicePixelRatio;
    return shortestSide < 600;
  }

  static Future<void> applyAppDefault() async {
    if (!isAndroidNative) return;
    final isPhone = isPhoneDisplay();
    try {
      await SystemChrome.setPreferredOrientations(
        isPhone
            ? const [DeviceOrientation.portraitUp]
            : const [
                DeviceOrientation.portraitUp,
                DeviceOrientation.portraitDown,
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ],
      );
    } catch (_) {}
    try {
      await _barsChannel.invokeMethod<void>('setOrientation', {
        'allowLandscape': !isPhone,
      });
    } catch (_) {}
  }

  static Future<void> allowAll() async {
    if (!isAndroidNative) return;
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } catch (_) {}
    try {
      await _barsChannel.invokeMethod<void>('setOrientation', {
        'allowLandscape': true,
      });
    } catch (_) {}
  }
}
