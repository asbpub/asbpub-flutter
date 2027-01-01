import 'package:flutter/material.dart';

import '../../core/theme/asb_theme.dart';
import 'asb_icons.dart';

/// Unified rounded-square close button used across modals, dialogs, popovers,
/// and inline clear controls so hover highlights never turn circular or clip.
class AsbCloseButton extends StatelessWidget {
  const AsbCloseButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'بستن',
    this.size = 36.0,
    this.iconSize = 20.0,
    this.borderRadius = 9.0,
    this.color,
    this.backgroundColor,
    this.hoverColor,
    this.splashColor,
    this.buttonKey,
  });

  /// Compact non-clipped clear (`×`) widget designed for `TextField.suffixIcon`.
  static Widget fieldClear({
    required VoidCallback? onPressed,
    String tooltip = 'پاک کردن',
    Color? color,
    Key? buttonKey,
    double size = 28.0,
    double iconSize = 16.0,
    double borderRadius = 7.0,
    double endPadding = 6.0,
  }) {
    return Padding(
      padding: EdgeInsetsDirectional.only(end: endPadding),
      child: Center(
        widthFactor: 1.0,
        child: AsbCloseButton(
          onPressed: onPressed,
          tooltip: tooltip,
          size: size,
          iconSize: iconSize,
          borderRadius: borderRadius,
          color: color,
          buttonKey: buttonKey,
        ),
      ),
    );
  }

  final VoidCallback? onPressed;
  final String tooltip;
  final double size;
  final double iconSize;
  final double borderRadius;
  final Color? color;
  final Color? backgroundColor;
  final Color? hoverColor;
  final Color? splashColor;
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final resolvedColor = color ?? palette.textSecondary;
    final radius = BorderRadius.circular(borderRadius);

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: backgroundColor ?? Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            mouseCursor: onPressed != null
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onTap: onPressed,
            borderRadius: radius,
            hoverColor: hoverColor,
            splashColor: splashColor,
            child: SizedBox(
              width: size,
              height: size,
              child: Center(
                child: AsbSvgIcon(
                  AsbIcons.close,
                  size: iconSize,
                  color: onPressed != null
                      ? resolvedColor
                      : resolvedColor.withValues(alpha: 0.45),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
