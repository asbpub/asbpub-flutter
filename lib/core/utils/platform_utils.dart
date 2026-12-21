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

/// Compact side-rail threshold (tablets & landscape phones).
bool isWideShellWidth(double width) => width >= 840.0;

/// Full sidebar threshold (desktop monitors & wide tablets).
bool isExpandedRailWidth(double width) => width >= 1160.0;

/// Maximum readable stage width inside the desktop/tablet shell.
const double kAsbDesktopContentMaxWidth = 1180.0;

/// Widths for the adaptive navigation rail.
const double kAsbCompactRailWidth = 88.0;
const double kAsbExpandedRailWidth = 224.0;
