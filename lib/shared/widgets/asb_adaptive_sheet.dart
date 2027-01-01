import 'package:flutter/material.dart';

import '../../core/theme/asb_theme.dart';
import '../../core/utils/platform_utils.dart';

/// Shows a bottom sheet on phones/tablets and a centered rounded dialog on
/// native desktop platforms (Windows/macOS/Linux).
Future<T?> showAsbAdaptiveSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double desktopMaxWidth = 520.0,
  double desktopMaxHeightFactor = 0.86,
  bool useRootNavigator = true,
  bool isScrollControlled = true,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? barrierColor,
  Color? backgroundColor,
  ShapeBorder? shape,
}) {
  if (!isDesktopNative) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: useRootNavigator,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      backgroundColor: backgroundColor ?? Colors.transparent,
      barrierColor: barrierColor,
      shape: shape,
      builder: builder,
    );
  }

  final effectiveBarrier = barrierColor ?? Colors.black.withValues(alpha: 0.56);
  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    barrierDismissible: isDismissible,
    barrierLabel: 'بستن',
    barrierColor: effectiveBarrier,
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (dlgCtx, _, _) {
      final maxH = MediaQuery.sizeOf(dlgCtx).height * desktopMaxHeightFactor;
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: desktopMaxWidth,
                maxHeight: maxH,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.32),
                      blurRadius: 36,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Material(
                    type: MaterialType.transparency,
                    child: AsbRoundedScrollbarScope(
                      radius: 20,
                      child: builder(dlgCtx),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.965, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}
