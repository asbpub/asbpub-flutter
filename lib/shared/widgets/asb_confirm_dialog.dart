import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import 'asb_icons.dart';

/// Confirmation tone controlling safe default focus and button emphasis.
enum AsbConfirmTone {
  /// Standard destructive or irreversible action: red `بله` on right (start)
  /// + calm neutral `خیر` on left (end) with focus.
  destructive,

  /// Safe-cancel prompt such as exiting the app: calm outlined `بله` on right
  /// (start) + emphasized ochre `خیر` on left (end) with focus so an accidental
  /// tap or key press keeps the user inside the app.
  safeCancel,

  /// Positive prompt such as app update or enabling push alerts: ochre `بله`
  /// on right (start) + calm neutral `خیر` on left (end).
  positive,
}

/// Shared RTL confirmation dialog matching Website `#global-confirm-modal`.
Future<bool?> showAsbConfirmDialog(
  BuildContext context, {
  required String message,
  AsbConfirmTone tone = AsbConfirmTone.destructive,
  String? confirmLabel,
  String? cancelLabel,
  Color? surfaceColor,
  Color? borderColor,
  Color? textColor,
  Color? secondaryTextColor,
  Color? cancelBgColor,
}) {
  return showDialog<bool>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) {
      final palette = ctx.asb;
      final bg = surfaceColor ?? palette.surface;
      final border = borderColor ?? palette.border;
      final fg = textColor ?? palette.textPrimary;
      final secFg = secondaryTextColor ?? palette.textSecondary;
      final cancelBg = cancelBgColor ?? palette.surfaceAlt;

      // In RTL, first in Row = Right (start) = همیشه «بله»,
      // second in Row = Left (end) = همیشه «خیر» (with safe focus).
      final List<Widget> actionButtons;
      if (tone == AsbConfirmTone.safeCancel) {
        actionButtons = [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: OutlinedButton.styleFrom(
                foregroundColor: secFg,
                side: BorderSide(color: border),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                confirmLabel ?? 'بله',
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              autofocus: true,
              onPressed: () => Navigator.of(ctx).pop(false),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: const Color(0xFF100F0D),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                cancelLabel ?? 'خیر',
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ];
      } else {
        final isPositive = tone == AsbConfirmTone.positive;
        actionButtons = [
          Expanded(
            child: FilledButton(
              autofocus: isPositive,
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor:
                    isPositive ? AsbColors.ochre : AsbColors.danger,
                foregroundColor:
                    isPositive ? const Color(0xFF100F0D) : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                confirmLabel ?? 'بله',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontWeight: isPositive ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              autofocus: !isPositive,
              onPressed: () => Navigator.of(ctx).pop(false),
              style: FilledButton.styleFrom(
                backgroundColor: cancelBg,
                foregroundColor: fg,
                elevation: 0,
                side: BorderSide(color: border),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                cancelLabel ?? 'خیر',
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ];
      }

      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: border),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Semantics(
                      button: true,
                      label: 'بستن',
                      child: InkWell(
                        mouseCursor: SystemMouseCursors.click,
                        key: const ValueKey<String>('confirm_dialog_close_btn'),
                        onTap: () => Navigator.of(ctx).pop(false),
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: Center(
                            child: AsbSvgIcon(
                              AsbIcons.close,
                              size: 20,
                              color: secFg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 15.5,
                      height: 1.7,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(children: actionButtons),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
