import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../shared/widgets/asb_icons.dart';

/// Matches `confirmVpnOffBeforeGateway` in `16-premium-content-payments.js:389-413`:
/// reminds the reader to turn off their VPN before entering the Iranian bank
/// gateway (BitPay). Returns `true` if the user taps continue, `false` on cancel.
Future<bool> showVpnOffBeforeGatewayDialog(BuildContext context) async {
  final res = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    builder: (ctx) {
      final palette = ctx.asb;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: palette.surface,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: IconButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      tooltip: 'بستن',
                      icon: AsbSvgIcon(
                        AsbIcons.close,
                        size: 20,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'لطفاً قبل از پرداخت فیلترشکن خود را خاموش کنید. 💛',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.85,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: const Color(0xFF100F0D),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'ادامه و ورود به درگاه پرداخت',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
  return res == true;
}
