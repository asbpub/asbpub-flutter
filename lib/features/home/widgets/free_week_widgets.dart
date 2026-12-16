import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/asb_image_cache.dart';
import '../../../core/services/spotlight_service.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../shared/widgets/asb_icons.dart';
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

/// Reusable emerald SVG countdown pill (never renders emojis).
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
          AsbSvgIcon(AsbIcons.clock, size: 13.5, color: fg),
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

/// Top Promo Discount Code Ribbon above Hero (when no preorder bar is active).
class AsbPromoDiscountRibbon extends StatefulWidget {
  const AsbPromoDiscountRibbon({
    super.key,
    required this.offer,
    required this.onDismiss,
  });

  final PromoBannerOffer offer;
  final VoidCallback onDismiss;

  @override
  State<AsbPromoDiscountRibbon> createState() => _AsbPromoDiscountRibbonState();
}

class _AsbPromoDiscountRibbonState extends State<AsbPromoDiscountRibbon> {
  bool _copied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.offer.code));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'کد ${widget.offer.code} کپی شد.',
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final remain = formatFreeWeekRemaining(widget.offer.expiresAt);
    final green = _fwAccentColor(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0x28D49A00), Color(0xFF171612)]
              : const [Color(0x22D49A00), Color(0x0CD49A00)],
        ),
        border: Border(
          bottom: BorderSide(
            color: AsbColors.ochre.withValues(alpha: 0.30),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const AsbSvgIcon(
            AsbIcons.promoTag,
            size: 16,
            color: AsbColors.ochre,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.offer.text.isNotEmpty)
                  Text(
                    widget.offer.text,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                    ),
                  ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _copyCode,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _copied ? green : AsbColors.ochre,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _copied ? 'کپی شد' : widget.offer.code,
                            textDirection: _copied ? null : TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _copied ? green : palette.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          AsbSvgIcon(
                            _copied ? AsbIcons.check : AsbIcons.copy,
                            size: 13,
                            color: _copied ? green : AsbColors.ochre,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (remain.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AsbSvgIcon(
                        AsbIcons.clock,
                        size: 12.5,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        remain,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.onDismiss,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            tooltip: 'بستن',
            icon: AsbSvgIcon(
              AsbIcons.close,
              size: 15,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Personalized targeted discount code ribbon shown to signed-in recipients.
class AsbPersonalOfferRibbon extends StatefulWidget {
  const AsbPersonalOfferRibbon({
    super.key,
    required this.offer,
    required this.onDismiss,
  });

  final PersonalOffer offer;
  final VoidCallback onDismiss;

  @override
  State<AsbPersonalOfferRibbon> createState() => _AsbPersonalOfferRibbonState();
}

class _AsbPersonalOfferRibbonState extends State<AsbPersonalOfferRibbon> {
  bool _copied = false;

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.offer.code));
    if (!mounted) return;
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'کد ${widget.offer.code} کپی شد.',
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final remain = formatFreeWeekRemaining(widget.offer.expiresAt);
    final green = _fwAccentColor(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? const [Color(0x36D49A00), Color(0xFF171612)]
              : const [Color(0x2CD49A00), Color(0x10D49A00)],
        ),
        border: Border(
          bottom: BorderSide(
            color: AsbColors.ochre.withValues(alpha: 0.42),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AsbColors.ochre,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'تخفیف اختصاصی شما',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF14120E),
                    ),
                  ),
                ),
                if (widget.offer.note.isNotEmpty)
                  Text(
                    widget.offer.note,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: palette.textPrimary,
                    ),
                  ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _copyCode,
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: _copied ? green : AsbColors.ochre,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _copied ? 'کپی شد' : widget.offer.code,
                            textDirection: _copied ? null : TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _copied ? green : palette.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 5),
                          AsbSvgIcon(
                            _copied ? AsbIcons.check : AsbIcons.copy,
                            size: 13,
                            color: _copied ? green : AsbColors.ochre,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (remain.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AsbSvgIcon(
                        AsbIcons.clock,
                        size: 12.5,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        remain,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          IconButton(
            onPressed: widget.onDismiss,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            tooltip: 'بستن',
            icon: AsbSvgIcon(
              AsbIcons.close,
              size: 15,
              color: palette.textSecondary,
            ),
          ),
        ],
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

/// State B: Quiet strip above «تازه‌ها» while unclaimed.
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
    final green = _fwAccentColor(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
        border: Border.all(color: _fwBorderColor(context)),
      ),
      child: Row(
        children: [
          if (widget.offer.fullCoverUrl.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 52,
                height: 69,
                child: CachedNetworkImage(
                  cacheManager: AsbImageCacheManager.instance,
                  imageUrl: widget.offer.fullCoverUrl,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AsbSvgIcon(AsbIcons.gift, size: 13.5, color: green),
                    const SizedBox(width: 5),
                    Text(
                      'هدیه‌ی این هفته‌ی اسب',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: green,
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
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                AsbFreeWeekCountdownPill(expiresAt: widget.offer.expiresAt),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _claiming ? null : _onClaim,
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.badgeFreeLight,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'دریافت هدیه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ],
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
    final green = _fwAccentColor(context);

    return Dialog(
      backgroundColor: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: palette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: IconButton(
                onPressed: _dismiss,
                visualDensity: VisualDensity.compact,
                icon: AsbSvgIcon(
                  AsbIcons.close,
                  size: 18,
                  color: palette.textSecondary,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: _fwSoftBg(context),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: _fwBorderColor(context)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AsbSvgIcon(AsbIcons.gift, size: 15, color: green),
                  const SizedBox(width: 6),
                  Text(
                    'هدیه‌ی این هفته',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: green,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
                    width: 132,
                    height: 176,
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
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            if (widget.offer.author.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'اثر ${widget.offer.author}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            AsbFreeWeekCountdownPill(expiresAt: widget.offer.expiresAt),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: _claiming ? null : _claim,
                icon: _claiming
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const AsbSvgIcon(
                        AsbIcons.gift,
                        size: 17,
                        color: Colors.white,
                      ),
                label: const Text(
                  'دریافت هدیه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.badgeFreeLight,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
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
