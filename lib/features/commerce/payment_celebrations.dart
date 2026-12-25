import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';

/// Matches `.tip-thanks` in `asbpub/js/src/13-donation-system.js:232-285` and
/// `css/src/14-support-box.css:388-460`: a full-screen body-tinted blur veil with
/// a beating ochre heart and `سپاسگزاریم`, holding for ~4.2s or until tapped.
Future<void> showAsbTipThanksOverlay(
  BuildContext context, {
  Duration holdDuration = const Duration(milliseconds: 4200),
}) {
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'بستن',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 450),
    pageBuilder: (ctx, _, _) => _TipThanksVeil(holdDuration: holdDuration),
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
      child: child,
    ),
  );
}

/// Shared double-beat gold heart matching `@keyframes tip-heart-beat` in
/// `css/src/14-support-box.css:449-454`.
class _AsbBeatingHeart extends StatefulWidget {
  const _AsbBeatingHeart({required this.size});

  final double size;

  @override
  State<_AsbBeatingHeart> createState() => _AsbBeatingHeartState();
}

class _AsbBeatingHeartState extends State<_AsbBeatingHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beatCtrl;

  @override
  void initState() {
    super.initState();
    _beatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _beatCtrl.stop();
      _beatCtrl.value = 0;
    } else if (!_beatCtrl.isAnimating) {
      _beatCtrl.repeat();
    }
  }

  @override
  void dispose() {
    _beatCtrl.dispose();
    super.dispose();
  }

  double _scaleAt(double t) {
    if (t < 0.15) return 1.0 + 0.22 * (t / 0.15);
    if (t < 0.30) return 1.22 - 0.26 * ((t - 0.15) / 0.15);
    if (t < 0.45) return 0.96 + 0.18 * ((t - 0.30) / 0.15);
    if (t < 0.60) return 1.14 - 0.14 * ((t - 0.45) / 0.15);
    return 1.0;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _beatCtrl,
      builder: (_, child) => Transform.scale(
        scale: _scaleAt(_beatCtrl.value),
        child: child,
      ),
      child: AsbSvgIcon(
        AsbIcons.heartFilled,
        size: widget.size,
        color: AsbColors.ochre,
      ),
    );
  }
}

class _TipThanksVeil extends StatefulWidget {
  const _TipThanksVeil({required this.holdDuration});

  final Duration holdDuration;

  @override
  State<_TipThanksVeil> createState() => _TipThanksVeilState();
}

class _TipThanksVeilState extends State<_TipThanksVeil> {
  Timer? _autoCloseTimer;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _autoCloseTimer = Timer(widget.holdDuration, _dismiss);
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    super.dispose();
  }

  void _dismiss() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final veilContent = Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const _AsbBeatingHeart(size: 26),
          const SizedBox(width: 10),
          Text(
            'سپاسگزاریم',
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 19.2,
              fontWeight: FontWeight.w500,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: GestureDetector(
        onTap: _dismiss,
        child: Material(
          color: palette.body.withValues(alpha: isDesktopNative ? 0.92 : 0.78),
          child: isDesktopNative
              ? veilContent
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                  child: veilContent,
                ),
        ),
      ),
    );
  }
}

bool _purchaseThanksOpen = false;

/// Matches `#pay-thanks-message` in `asbpub/js/src/16-premium-content-payments.js:990-1040`
/// shown right after a paid work unlocks via BitPay or manual verification.
Future<void> showAsbPurchaseThanksDialog(
  BuildContext context, {
  Duration autoCloseDelay = const Duration(milliseconds: 5200),
}) async {
  if (_purchaseThanksOpen) return;
  _purchaseThanksOpen = true;
  try {
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'بستن',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) => _PurchaseThanksModal(delay: autoCloseDelay),
      transitionBuilder: (ctx, anim, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
        child: child,
      ),
    );
  } finally {
    _purchaseThanksOpen = false;
  }
}

class _PurchaseThanksModal extends StatefulWidget {
  const _PurchaseThanksModal({required this.delay});

  final Duration delay;

  @override
  State<_PurchaseThanksModal> createState() => _PurchaseThanksModalState();
}

class _PurchaseThanksModalState extends State<_PurchaseThanksModal> {
  Timer? _timer;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _close);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _purchaseThanksOpen = false;
    super.dispose();
  }

  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final innerModal = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Material(
          color: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: IconButton(
                      onPressed: _close,
                      tooltip: 'بستن',
                      icon: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text:
                                  'امیدواریم از خواندن این اثر لذت ببرید. حمایت شما بسیار ارزشمند است. سپاسگزاریم. ',
                            ),
                            const WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: _AsbBeatingHeart(size: 20),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.9,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: isDesktopNative
          ? innerModal
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
              child: innerModal,
            ),
    );
  }
}
