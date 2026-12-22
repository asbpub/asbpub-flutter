import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_support_animations.dart';

/// Formats a Euro figure in Persian typography (`۶٫۵۰ یورو`).
String formatEuroFa(double eur) {
  final formatted = PersianUtils.toPersianDigits(eur.toStringAsFixed(2))
      .replaceAll('.', '٫');
  return '$formatted یورو';
}

/// Callback for selecting a tier/currency card in [AsbPaywallTierPicker].
typedef PaywallTierSelectionChanged = void Function({
  required bool special,
  required bool euro,
});

/// 1:1 mirror of `.paywall-tiers` in `templates/template.html:557-587`:
/// renders domestic (Toman) tiers and, when enabled, international (Euro)
/// tiers under «خارج از ایران» / «داخل ایران» headings with single selection.
class AsbPaywallTierPicker extends StatelessWidget {
  const AsbPaywallTierPicker({
    super.key,
    required this.price,
    required this.specialPrice,
    required this.hasPaypal,
    this.paypalPrice,
    this.specialPaypalPrice,
    required this.selectedSpecial,
    required this.selectedEuro,
    required this.onChanged,
    this.cardSurface,
    this.borderColor,
    this.textPrimary,
    this.textSecondary,
  });

  final int price;
  final int specialPrice;
  final bool hasPaypal;
  final double? paypalPrice;
  final double? specialPaypalPrice;
  final bool selectedSpecial;
  final bool selectedEuro;
  final PaywallTierSelectionChanged onChanged;
  final Color? cardSurface;
  final Color? borderColor;
  final Color? textPrimary;
  final Color? textSecondary;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final cardBg = cardSurface ?? palette.body;
    final cardBorder = borderColor ?? palette.border;
    final primaryColor = textPrimary ?? palette.textPrimary;
    final secondaryColor = textSecondary ?? palette.textSecondary;

    final hasSpecialToman = price > 0 && specialPrice > price;
    final eurBase = (hasPaypal && (paypalPrice ?? 0) > 0) ? paypalPrice! : null;
    final eurSpecial = (eurBase != null && (specialPaypalPrice ?? 0) > eurBase)
        ? specialPaypalPrice!
        : null;

    if (!hasSpecialToman && eurBase == null) {
      return const SizedBox.shrink();
    }

    Widget buildHeading(String title) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: secondaryColor,
          ),
        ),
      );
    }

    Widget buildCard({
      required String label,
      required String amount,
      required bool active,
      required VoidCallback onTap,
      bool animatedRing = false,
    }) {
      final inner = InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            color: active ? AsbColors.ochre.withValues(alpha: 0.12) : cardBg,
            borderRadius: BorderRadius.circular(12),
            border: animatedRing
                ? null
                : Border.all(
                    color: active ? AsbColors.ochre : cardBorder,
                    width: active ? 1.5 : 1,
                  ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? AsbColors.ochre : secondaryColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                amount,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.8,
                  fontWeight: FontWeight.w700,
                  color: primaryColor,
                ),
              ),
            ],
          ),
        ),
      );

      if (!animatedRing) return inner;
      return AsbTravelingRingBox(
        selected: active,
        borderRadius: 12,
        child: inner,
      );
    }

    Widget buildNote() {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(
          '«حمایت ویژه» یعنی سهم بیش‌تری از این مبلغ مستقیماً به دست پدیدآورنده‌ی اثر می‌رسد.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 12,
            color: secondaryColor,
            height: 1.7,
          ),
        ),
      );
    }

    if (!hasSpecialToman && eurBase != null) {
      return Row(
        children: [
          Expanded(
            child: buildCard(
              label: 'داخل ایران',
              amount: PersianUtils.formatToman(price),
              active: !selectedEuro,
              onTap: () => onChanged(special: false, euro: false),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: buildCard(
              label: 'خارج از ایران',
              amount: formatEuroFa(eurBase),
              active: selectedEuro,
              onTap: () => onChanged(special: false, euro: true),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (eurBase != null) ...[
          buildHeading('خارج از ایران'),
          if (eurSpecial != null)
            Row(
              children: [
                Expanded(
                  child: buildCard(
                    label: 'قیمت پایه',
                    amount: formatEuroFa(eurBase),
                    active: selectedEuro && !selectedSpecial,
                    onTap: () => onChanged(special: false, euro: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: buildCard(
                    label: 'حمایت ویژه',
                    amount: formatEuroFa(eurSpecial),
                    active: selectedEuro && selectedSpecial,
                    onTap: () => onChanged(special: true, euro: true),
                    animatedRing: true,
                  ),
                ),
              ],
            )
          else
            buildCard(
              label: 'قیمت پایه',
              amount: formatEuroFa(eurBase),
              active: selectedEuro,
              onTap: () => onChanged(special: false, euro: true),
            ),
          const SizedBox(height: 12),
          buildHeading('داخل ایران'),
        ],
        Row(
          children: [
            Expanded(
              child: buildCard(
                label: 'قیمت پایه',
                amount: PersianUtils.formatToman(price),
                active: !selectedEuro && !selectedSpecial,
                onTap: () => onChanged(special: false, euro: false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: buildCard(
                label: 'حمایت ویژه',
                amount: PersianUtils.formatToman(specialPrice),
                active: !selectedEuro && selectedSpecial,
                onTap: () => onChanged(special: true, euro: false),
                animatedRing: true,
              ),
            ),
          ],
        ),
        buildNote(),
      ],
    );
  }
}
