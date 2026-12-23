import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'asb_theme.dart';

const _themePrefsKey = 'asb_theme_mode';

/// Resolved once before `runApp` so the very first Flutter frame matches the
/// native Android splash (system theme unless the user toggled manually).
final initialThemeModeProvider = Provider<ThemeMode>((_) => ThemeMode.system);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final initial = ref.watch(initialThemeModeProvider);
    AsbTheme.syncNativeNightMode(initial);
    if (initial == ThemeMode.system) {
      _restore();
    }
    return initial;
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themePrefsKey);
      if (saved == 'dark') {
        state = ThemeMode.dark;
        await AsbTheme.syncNativeNightMode(ThemeMode.dark);
      } else if (saved == 'light') {
        state = ThemeMode.light;
        await AsbTheme.syncNativeNightMode(ThemeMode.light);
      }
    } catch (_) {
      // Keep default system theme in headless test environments.
    }
  }

  Future<void> toggle() async {
    final platformDark =
        PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    final currentlyDark =
        state == ThemeMode.dark || (state == ThemeMode.system && platformDark);
    final next = currentlyDark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    await AsbTheme.syncNativeNightMode(next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _themePrefsKey,
        next == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {
      // Ignore storage failure in tests.
    }
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await AsbTheme.syncNativeNightMode(mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mode == ThemeMode.system) {
        await prefs.remove(_themePrefsKey);
      } else {
        await prefs.setString(
          _themePrefsKey,
          mode == ThemeMode.dark ? 'dark' : 'light',
        );
      }
    } catch (_) {}
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

final readerBarColorOverrideProvider = StateProvider<Color?>((_) => null);

class ReaderImmersiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setImmersive(bool on) {
    if (state != on) state = on;
  }
}

final readerImmersiveProvider =
    NotifierProvider<ReaderImmersiveNotifier, bool>(
  ReaderImmersiveNotifier.new,
);

const _desktopZoomPrefsKey = 'asb_desktop_zoom';

class DesktopZoomNotifier extends Notifier<double> {
  static const double minZoom = 0.90;
  static const double maxZoom = 1.15;
  static const double step = 0.05;

  @override
  double build() {
    _restore();
    return 1.0;
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_desktopZoomPrefsKey);
      if (saved != null) {
        final clamped = saved.clamp(minZoom, maxZoom).toDouble();
        state = clamped;
        if ((clamped - saved).abs() > 0.001) {
          await prefs.setDouble(_desktopZoomPrefsKey, clamped);
        }
      }
    } catch (_) {}
  }

  Future<double> setZoom(double next) async {
    final clamped =
        ((next * 100).round() / 100.0).clamp(minZoom, maxZoom).toDouble();
    state = clamped;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_desktopZoomPrefsKey, clamped);
    } catch (_) {}
    return clamped;
  }

  Future<double> zoomIn() => setZoom(state + step);
  Future<double> zoomOut() => setZoom(state - step);
  Future<double> reset() => setZoom(1.0);
}

final desktopZoomProvider = NotifierProvider<DesktopZoomNotifier, double>(
  DesktopZoomNotifier.new,
);
