import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// True when running inside the Android native runner.
bool get isAndroidNative =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// True when running inside a desktop native runner (Windows, macOS, Linux).
bool get isDesktopNative =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux);

/// Desktop & landscape-tablet top-header threshold (matches website breakpoint).
bool isWideShellWidth(double width) => width >= 900.0;

/// Full expanded desktop header threshold (shows keyboard shortcut badge).
bool isExpandedRailWidth(double width) => width >= 1160.0;

/// Maximum readable stage width inside the desktop/tablet shell.
const double kAsbDesktopContentMaxWidth = 1240.0;

/// Height of the unified desktop top bar (matches website header).
const double kAsbDesktopTopBarHeight = 64.0;

/// Legacy widths kept only for reference if needed by tests/layout helpers.
const double kAsbCompactRailWidth = 88.0;
const double kAsbExpandedRailWidth = 224.0;
