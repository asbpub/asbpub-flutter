import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/asb_image_cache.dart';
import '../../../core/services/spotlight_service.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_support_animations.dart';
import '../../auth/auth_modal.dart';
import '../../auth/auth_provider.dart';

const String asbFreeWeekDismissPrefsKey = 'asb_fw_dismissed_v1';
const String asbPersonalOfferDismissPrefsKey = 'asb_personal_offer_dismissed_v1';

Color _fwAccentColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? AsbColors.badgeFreeDark
        : AsbColors.badgeFreeLight;

Color _fwSoftBg(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0x2266BB6A)
        : const Color(0x142E7D32);

Color _fwBorderColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0x4766BB6A)
        : const Color(0x422E7D32);

/// Shared intermittent pulse controller so ambient icons and CTA accents animate
/// smoothly during short windows and sleep between cycles (saves battery and lets
/// widget tests settle without infinite animation frames).
mixin _AsbAmbientPulseMixin<T extends StatefulWidget>
    on SingleTickerProviderStateMixin<T> {
  late final AnimationController _pulseCtrl;
  Timer? _pulseTimer;
  bool _pulseStarted = false;
  bool _pulseDisposed = false;

  Duration get pulseActiveDuration;
  Duration get pulseIdleDuration;
  Duration get pulseInitialDelay => const Duration(milliseconds: 900);

  void initAmbientPulse() {
    _pulseCtrl = AnimationController(vsync: this, duration: pulseActiveDuration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            !_pulseDisposed &&
            mounted) {
          _schedulePulse(pulseIdleDuration);
        }
      });
  }

  void syncAmbientPulse() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulseTimer?.cancel();
      _pulseTimer = null;
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
      _pulseStarted = false;
      return;
    }
    if (!_pulseStarted) {
      _pulseStarted = true;
      _schedulePulse(pulseInitialDelay);
    }
  }

  void _schedulePulse(Duration delay) {
    _pulseTimer?.cancel();
    _pulseTimer = Timer(delay, () {
      if (!_pulseDisposed && mounted) {
        _pulseCtrl.forward(from: 0);
      }
    });
  }

  void disposeAmbientPulse() {
    _pulseDisposed = true;
    _pulseTimer?.cancel();
    _pulseTimer = null;
    _pulseCtrl.dispose();
  }
}

/// Official library gift icon (`AsbIcons.libTileGifts`) with a gentle lid-lift motion.
class AsbAnimatedGiftIcon extends StatefulWidget {
  const AsbAnimatedGiftIcon({
    super.key,
    this.size = 15,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  State<AsbAnimatedGiftIcon> createState() => _AsbAnimatedGiftIconState();
}

class _AsbAnimatedGiftIconState extends State<AsbAnimatedGiftIcon>
    with SingleTickerProviderStateMixin, _AsbAmbientPulseMixin {
  @override
  Duration get pulseActiveDuration => const Duration(milliseconds: 1100);

  @override
  Duration get pulseIdleDuration => const Duration(milliseconds: 2400);

  @override
  void initState() {
    super.initState();
    initAmbientPulse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAmbientPulse();
  }

  @override
  void dispose() {
    disposeAmbientPulse();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AsbSvgIcon(
              AsbIcons.libGiftBody,
              size: widget.size,
              color: widget.color,
            ),
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, child) {
                final v = _pulseCtrl.value;
                final lift = v <= 0 ? 0.0 : math.sin(v * math.pi);
                return Transform.translate(
                  offset: Offset(0, -1.9 * lift),
                  child: Transform.rotate(
                    angle: -0.08 * lift,
                    alignment: Alignment.bottomCenter,
                    child: child,
                  ),
                );
              },
              child: AsbSvgIcon(
                AsbIcons.libGiftLid,
                size: widget.size,
                color: widget.color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Site-consistent hourglass icon that gently tilts on its periodic cycle.
class AsbAnimatedHourglassIcon extends StatefulWidget {
  const AsbAnimatedHourglassIcon({
    super.key,
    this.size = 13.5,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  State<AsbAnimatedHourglassIcon> createState() =>
      _AsbAnimatedHourglassIconState();
}

class _AsbAnimatedHourglassIconState extends State<AsbAnimatedHourglassIcon>
    with SingleTickerProviderStateMixin, _AsbAmbientPulseMixin {
  @override
  Duration get pulseActiveDuration => const Duration(milliseconds: 1200);

  @override
  Duration get pulseIdleDuration => const Duration(milliseconds: 3000);

  @override
  void initState() {
    super.initState();
    initAmbientPulse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAmbientPulse();
  }

  @override
  void dispose() {
    disposeAmbientPulse();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (context, child) {
        final v = _pulseCtrl.value;
        final angle = v <= 0 ? 0.0 : math.sin(v * math.pi * 2) * 0.16;
        return Transform.rotate(angle: angle, child: child);
      },
      child: AsbSvgIcon(
        AsbIcons.hourglass,
        size: widget.size,
        color: widget.color,
      ),
    );
  }
}

/// Unified «مشاهده‌ی همه» / «همه‌ی نوشته‌های مجله» link with an animated RTL left-pointing arrow.
class AsbSeeAllButton extends StatefulWidget {
  const AsbSeeAllButton({
    super.key,
    required this.onTap,
    this.label = 'مشاهده‌ی همه',
    this.fontSize = 13.5,
    this.padding = const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
  });

  final VoidCallback onTap;
  final String label;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  State<AsbSeeAllButton> createState() => _AsbSeeAllButtonState();
}

class _AsbSeeAllButtonState extends State<AsbSeeAllButton>
    with SingleTickerProviderStateMixin, _AsbAmbientPulseMixin {
  @override
  Duration get pulseActiveDuration => const Duration(milliseconds: 1000);

  @override
  Duration get pulseIdleDuration => const Duration(milliseconds: 2200);

  @override
  void initState() {
    super.initState();
    initAmbientPulse();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncAmbientPulse();
  }

  @override
  void dispose() {
    disposeAmbientPulse();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: widget.padding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: widget.fontSize,
                fontWeight: FontWeight.w600,
                color: AsbColors.ochre,
              ),
            ),
            const SizedBox(width: 5),
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, child) {
                final nudge = math.sin(_pulseCtrl.value * math.pi) * -3.5;
                return Transform.translate(
                  offset: Offset(nudge, 0),
                  child: child,
                );
              },
              child: const AsbSvgIcon(
                AsbIcons.viewAllArrow,
                size: 14,
                color: AsbColors.ochre,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Unified clean RTL typographic live countdown with golden animated hourglass.
/// Reads right-to-left (`روز` -> `ساعت` -> `دقیقه` -> `ثانیه`) with subtle hairlines.
class AsbLiveTypoCountdown extends StatefulWidget {
  const AsbLiveTypoCountdown({
    super.key,
    required this.expiresAt,
    required this.label,
  });

  final DateTime? expiresAt;
  final String label;

  @override
  State<AsbLiveTypoCountdown> createState() => _AsbLiveTypoCountdownState();
}

class _AsbLiveTypoCountdownState extends State<AsbLiveTypoCountdown> {
  Timer? _timer;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant AsbLiveTypoCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _now = DateTime.now();
      _syncTicker();
    }
  }

  void _syncTicker() {
    _timer?.cancel();
    _timer = null;
    final exp = widget.expiresAt;
    if (exp == null || !exp.isAfter(_now)) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (!exp.isAfter(now)) {
        _timer?.cancel();
        _timer = null;
      }
      setState(() => _now = now);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _faPad(int value) {
    final s = value.clamp(0, 999).toString().padLeft(2, '0');
    return PersianUtils.toPersianDigits(s);
  }

  @override
  Widget build(BuildContext context) {
    final exp = widget.expiresAt;
    if (exp == null) return const SizedBox.shrink();
    final diff = exp.difference(_now);
    if (diff.isNegative || diff == Duration.zero) {
      return const SizedBox.shrink();
    }

    final palette = context.asb;
    final totalSec = diff.inSeconds;
    final days = totalSec ~/ 86400;
    final hours = (totalSec % 86400) ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    final secs = totalSec % 60;

    final units = <(String, String)>[
      (_faPad(days), 'روز'),
      (_faPad(hours), 'ساعت'),
      (_faPad(mins), 'دقیقه'),
      (_faPad(secs), 'ثانیه'),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AsbAnimatedHourglassIcon(
              size: 13,
              color: AsbColors.ochre,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < units.length; i++) ...[
                if (i > 0)
                  Container(
                    width: 1,
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    color: palette.border.withValues(alpha: 0.65),
                  ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      units[i].$1,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        height: 1.2,
                      ),
                    ),
                    Text(
                      units[i].$2,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Reusable emerald SVG countdown pill with animated hourglass icon.
class AsbFreeWeekCountdownPill extends StatelessWidget {
  const AsbFreeWeekCountdownPill({
    super.key,
    required this.expiresAt,
  });

  final DateTime? expiresAt;

  @override
  Widget build(BuildContext context) {
    final text = formatFreeWeekRemaining(expiresAt);
    if (text.isEmpty) return const SizedBox.shrink();
    final fg = _fwAccentColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: _fwSoftBg(context),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _fwBorderColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AsbAnimatedHourglassIcon(size: 13.5, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Theme-native framed card inspired by Preorder announcement bar craft
/// (`33-prelaunch-otp.css` `.announce-bar` / `.ab-inner`).
class _AsbPreorderSurfaceCard extends StatelessWidget {
  const _AsbPreorderSurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    this.borderRadius = 20,
    this.accentColor = const Color(0xFFE2AE1C),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AsbColors.charcoalDark : palette.surface;
    final borderColor =
        accentColor.withValues(alpha: isDark ? 0.52 : 0.44);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              accentColor.withValues(alpha: isDark ? 0.11 : 0.08),
              bgColor,
            ],
          ),
          border: Border.all(color: borderColor, width: 1.3),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.07),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: padding,
        child: child,
      ),
    );
  }
}

/// Top Promo Discount Code Card above Hero (when no preorder bar is active).
class AsbPromoDiscountRibbon extends StatelessWidget {
  const AsbPromoDiscountRibbon({
    super.key,
    required this.offer,
    this.onOpenWork,
    this.onDismiss,
  });

  final PromoBannerOffer offer;
  final VoidCallback? onOpenWork;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return _AsbPromoOfferCard(
      isPersonal: false,
      discountLabel: offer.discountLabel,
      messageText: offer.text,
      code: offer.code,
      expiresAt: offer.expiresAt,
      targetTitle: offer.targetTitle,
      targetAuthor: offer.targetAuthor,
      onOpenWork: offer.hasTargetWork ? onOpenWork : null,
    );
  }
}

/// Personalized targeted discount code card shown to signed-in recipients.
class AsbPersonalOfferRibbon extends StatelessWidget {
  const AsbPersonalOfferRibbon({
    super.key,
    required this.offer,
    this.onOpenWork,
    this.onDismiss,
  });

  final PersonalOffer offer;
  final VoidCallback? onOpenWork;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    return _AsbPromoOfferCard(
      isPersonal: true,
      discountLabel: offer.label,
      messageText: offer.note,
      code: offer.code,
      expiresAt: offer.expiresAt,
      targetTitle: offer.targetTitle,
      targetAuthor: offer.targetAuthor,
      onOpenWork: offer.hasTargetWork ? onOpenWork : null,
    );
  }
}

class _AsbPromoOfferCard extends StatefulWidget {
  const _AsbPromoOfferCard({
    required this.isPersonal,
    required this.discountLabel,
    required this.messageText,
    required this.code,
    required this.expiresAt,
    required this.targetTitle,
    required this.targetAuthor,
    required this.onOpenWork,
  });

  final bool isPersonal;
  final String discountLabel;
  final String messageText;
  final String code;
  final DateTime? expiresAt;
  final String targetTitle;
  final String targetAuthor;
  final VoidCallback? onOpenWork;

  @override
  State<_AsbPromoOfferCard> createState() => _AsbPromoOfferCardState();
}

class _AsbPromoOfferCardState extends State<_AsbPromoOfferCard> {
  bool _copied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'کد ${widget.code} کپی شد.',
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Widget _buildHeadline(BuildContext context) {
    final palette = context.asb;
    final pct = widget.discountLabel.isNotEmpty
        ? widget.discountLabel
        : 'تخفیف ویژه';
    final hasTitle = widget.targetTitle.isNotEmpty;

    final baseStyle = TextStyle(
      fontFamily: AsbFonts.display,
      fontSize: 16,
      fontWeight: FontWeight.w700,
      height: 1.48,
      color: palette.textPrimary,
    );
    final pctStyle = baseStyle.copyWith(color: AsbColors.ochre);

    if (hasTitle) {
      final pctText = widget.isPersonal ? '$pct اختصاصی شما' : pct;
      return Text.rich(
        TextSpan(
          style: baseStyle,
          children: [
            TextSpan(text: pctText, style: pctStyle),
            TextSpan(text: ' برای «${widget.targetTitle}»'),
          ],
        ),
        textAlign: TextAlign.center,
      );
    }

    if (widget.isPersonal) {
      return Text(
        '$pct اختصاصی شما',
        textAlign: TextAlign.center,
        style: pctStyle,
      );
    }

    final restText =
        widget.messageText.isNotEmpty ? widget.messageText : 'آثار منتخب نشر اسب';
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: [
          TextSpan(text: pct, style: pctStyle),
          TextSpan(text: ' $restText'),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }

  String _resolveSubline() {
    if (widget.targetTitle.isNotEmpty) {
      return widget.targetAuthor.isNotEmpty ? 'اثر ${widget.targetAuthor}' : '';
    }
    if (widget.isPersonal) {
      final raw = widget.messageText.trim();
      if (raw.isEmpty || raw.contains('هدیه‌ی ویژه برای حساب شما')) return '';
      return raw;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final green = _fwAccentColor(context);
    const gold = Color(0xFFE2AE1C);
    final hasTarget = widget.onOpenWork != null;
    final hasTimer = widget.expiresAt != null &&
        widget.expiresAt!.isAfter(DateTime.now());
    final subline = _resolveSubline();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: _AsbPreorderSurfaceCard(
        accentColor: gold,
        borderRadius: 18,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildHeadline(context),
            if (subline.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subline,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 11),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _copyCode,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AsbColors.darkBody
                        : AsbColors.lightBody,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _copied ? green : gold.withValues(alpha: 0.72),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'کد تخفیف:',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _copied ? 'کپی شد' : widget.code,
                        textDirection: _copied ? null : TextDirection.ltr,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _copied ? green : palette.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 7),
                      AsbSvgIcon(
                        _copied ? AsbIcons.check : AsbIcons.copy,
                        size: 13.5,
                        color: _copied ? green : gold,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (hasTarget) ...[
              const SizedBox(height: 7),
              InkWell(
                onTap: widget.onOpenWork,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'مشاهده‌ی اثر',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? gold
                              : AsbColors.foldLight,
                        ),
                      ),
                      const SizedBox(width: 5),
                      AsbSvgIcon(
                        AsbIcons.viewAllArrow,
                        size: 13,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? gold
                            : AsbColors.foldLight,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (hasTimer) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Divider(
                  height: 1,
                  color: palette.border.withValues(alpha: 0.55),
                ),
              ),
              AsbLiveTypoCountdown(
                expiresAt: widget.expiresAt,
                label: 'زمان باقی‌مانده تا پایان تخفیف:',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shared flow: logs in first if guest, claims via API, shows Persian toast.
Future<bool> claimFreeWeekWithAuth(
  BuildContext context,
  WidgetRef ref,
  String slug,
) async {
  var isLoggedIn = ref.read(authProvider).isLoggedIn;
  if (!isLoggedIn) {
    final authed = await showAsbAuthModal(context);
    if (!authed || !context.mounted) return false;
    isLoggedIn = ref.read(authProvider).isLoggedIn;
    if (!isLoggedIn) return false;
  }

  final res = await claimFreeWeek(ref, slug);
  if (!context.mounted) return res.ok;

  if (res.ok) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'هدیه به کتابخانه‌ی شما اضافه شد.',
          style: TextStyle(fontFamily: AsbFonts.ui),
        ),
        duration: Duration(seconds: 3),
      ),
    );
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.message ?? 'ثبت هدیه انجام نشد.',
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
      ),
    );
  }
  return res.ok;
}

/// State B: Preorder-crafted Home Strip above «تازه‌ها» while unclaimed.
class AsbFreeWeekHomeStrip extends ConsumerStatefulWidget {
  const AsbFreeWeekHomeStrip({
    super.key,
    required this.offer,
    required this.onOpenWork,
  });

  final FreeWeekOffer offer;
  final VoidCallback onOpenWork;

  @override
  ConsumerState<AsbFreeWeekHomeStrip> createState() =>
      _AsbFreeWeekHomeStripState();
}

class _AsbFreeWeekHomeStripState extends ConsumerState<AsbFreeWeekHomeStrip> {
  bool _claiming = false;

  Future<void> _onClaim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    final ok = await claimFreeWeekWithAuth(context, ref, widget.offer.slug);
    if (!mounted) return;
    setState(() => _claiming = false);
    if (ok) {
      widget.onOpenWork();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const gold = Color(0xFFE2AE1C);
    const ink = Color(0xFF100F0D);
    final kickerFg = isDark ? AsbColors.foldDark : AsbColors.foldLight;
    final hasTimer = widget.offer.expiresAt != null &&
        widget.offer.expiresAt!.isAfter(DateTime.now());

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: _AsbPreorderSurfaceCard(
        accentColor: gold,
        borderRadius: 18,
        padding: const EdgeInsets.all(15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (widget.offer.fullCoverUrl.isNotEmpty) ...[
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: palette.border),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x28000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 74,
                        height: 99,
                        child: CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: widget.offer.fullCoverUrl,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AsbAnimatedGiftIcon(size: 14, color: gold),
                          const SizedBox(width: 6),
                          Text(
                            'هدیه‌ی این هفته',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kickerFg,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.offer.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      if (widget.offer.author.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.offer.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: palette.textPrimary,
                          ),
                        ),
                      ],
                      if (widget.offer.translator.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          'ترجمه‌ی ${widget.offer.translator}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (hasTimer) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Divider(
                  height: 1,
                  color: palette.border.withValues(alpha: 0.55),
                ),
              ),
              Center(
                child: AsbLiveTypoCountdown(
                  expiresAt: widget.offer.expiresAt,
                  label: 'زمان باقی‌مانده تا پایان هدیه:',
                ),
              ),
            ],
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _claiming ? null : _onClaim,
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: ink,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _claiming
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ink,
                              ),
                            )
                          : const Text(
                              'دریافت هدیه',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  if (!_claiming)
                    const Positioned.fill(
                      child: IgnorePointer(child: AsbPillSheenOverlay()),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// State A: Soft Entry Dialog for «هدیه‌ی این هفته» (NEVER inside reader).
Future<void> showAsbFreeWeekModal(
  BuildContext context, {
  required FreeWeekOffer offer,
  required VoidCallback onClaimedOpenWork,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _FreeWeekDialog(
      offer: offer,
      onClaimedOpenWork: onClaimedOpenWork,
    ),
  );
}

class _FreeWeekDialog extends ConsumerStatefulWidget {
  const _FreeWeekDialog({
    required this.offer,
    required this.onClaimedOpenWork,
  });

  final FreeWeekOffer offer;
  final VoidCallback onClaimedOpenWork;

  @override
  ConsumerState<_FreeWeekDialog> createState() => _FreeWeekDialogState();
}

class _FreeWeekDialogState extends ConsumerState<_FreeWeekDialog> {
  bool _claiming = false;

  Future<void> _dismiss() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(asbFreeWeekDismissPrefsKey, widget.offer.dismissKey);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _claim() async {
    if (_claiming) return;
    setState(() => _claiming = true);
    final ok = await claimFreeWeekWithAuth(context, ref, widget.offer.slug);
    if (!mounted) return;
    setState(() => _claiming = false);
    if (ok) {
      Navigator.of(context).pop();
      widget.onClaimedOpenWork();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const gold = Color(0xFFE2AE1C);
    const ink = Color(0xFF100F0D);
    final kickerFg = isDark ? AsbColors.foldDark : AsbColors.foldLight;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: _AsbPreorderSurfaceCard(
        accentColor: gold,
        borderRadius: 20,
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: IconButton(
                onPressed: _dismiss,
                visualDensity: VisualDensity.compact,
                tooltip: 'بستن',
                icon: AsbSvgIcon(
                  AsbIcons.close,
                  size: 18,
                  color: palette.textSecondary,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AsbAnimatedGiftIcon(size: 15, color: gold),
                const SizedBox(width: 6),
                Text(
                  'هدیه‌ی این هفته',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kickerFg,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (widget.offer.fullCoverUrl.isNotEmpty) ...[
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.border),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: SizedBox(
                    width: 118,
                    height: 157,
                    child: CachedNetworkImage(
                      cacheManager: AsbImageCacheManager.instance,
                      imageUrl: widget.offer.fullCoverUrl,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Text(
              widget.offer.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            if (widget.offer.author.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                widget.offer.author,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: palette.textPrimary,
                ),
              ),
            ],
            if (widget.offer.translator.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'ترجمه‌ی ${widget.offer.translator}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 14),
            AsbLiveTypoCountdown(
              expiresAt: widget.offer.expiresAt,
              label: 'زمان باقی‌مانده تا پایان هدیه:',
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FilledButton(
                      onPressed: _claiming ? null : _claim,
                      style: FilledButton.styleFrom(
                        backgroundColor: gold,
                        foregroundColor: ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: _claiming
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ink,
                              ),
                            )
                          : const Text(
                              'دریافت هدیه',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    if (!_claiming)
                      const Positioned.fill(
                        child: IgnorePointer(child: AsbPillSheenOverlay()),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: _dismiss,
              child: Text(
                'فعلاً نه',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
