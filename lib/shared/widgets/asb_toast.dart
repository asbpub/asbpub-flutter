import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';

/// Displays an anchored, centered toast pill sized to its content rather than
/// stretching across the full viewport width.
void showAsbToast(
  BuildContext context,
  String message, {
  bool isError = false,
  Duration duration = const Duration(milliseconds: 2200),
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final dark = Theme.of(context).brightness == Brightness.dark;
  showAsbToastWithMessenger(
    messenger,
    message,
    isError: isError,
    isDark: dark,
    duration: duration,
  );
}

/// Variant of [showAsbToast] for callers holding a [ScaffoldMessengerState].
void showAsbToastWithMessenger(
  ScaffoldMessengerState? messenger,
  String message, {
  bool isError = false,
  bool? isDark,
  Duration duration = const Duration(milliseconds: 2200),
}) {
  final trimmed = message.trim();
  if (trimmed.isEmpty || messenger == null) return;

  final dark = isDark ??
      (messenger.context.mounted &&
          Theme.of(messenger.context).brightness == Brightness.dark);

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 36),
        duration: duration,
        dismissDirection: DismissDirection.down,
        content: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              key: const ValueKey('asb_toast_pill'),
              decoration: BoxDecoration(
                color: isError
                    ? AsbColors.highlightRed
                    : (dark
                        ? const Color(0xFF2B2823)
                        : const Color(0xFF1F1C18)),
                borderRadius: BorderRadius.circular(14),
                border: (!isError && dark)
                    ? Border.all(color: const Color(0x24FFFFFF))
                    : null,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Text(
                  trimmed,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    height: 1.65,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
}
