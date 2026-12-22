import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import 'payment_service.dart';
import 'paywall_tier_picker.dart';

/// Formats a discount preview amount in either Euro (`cents / 100`) or Toman.
String formatDiscountMoney(int rawAmount, {required bool isEuro}) {
  if (rawAmount <= 0) return 'رایگان';
  return isEuro
      ? formatEuroFa(rawAmount / 100.0)
      : PersianUtils.formatToman(rawAmount);
}

/// Collapsible «کد تخفیف دارید؟» field shared by [CheckoutSheet] and
/// [GiftCheckoutSheet]. Never used inside publisher donation/tip flows.
class AsbDiscountCodeField extends ConsumerStatefulWidget {
  const AsbDiscountCodeField({
    super.key,
    required this.slug,
    required this.tier,
    required this.lane,
    required this.onChanged,
    this.isGift = false,
    this.enabled = true,
  });

  final String slug;
  final String tier; // 'standard' | 'base' | 'special'
  final String lane; // 'rial' | 'eur'
  final bool isGift;
  final bool enabled;
  final ValueChanged<DiscountPreviewResult?> onChanged;

  @override
  ConsumerState<AsbDiscountCodeField> createState() =>
      _AsbDiscountCodeFieldState();
}

class _AsbDiscountCodeFieldState extends ConsumerState<AsbDiscountCodeField> {
  final _ctrl = TextEditingController();
  bool _expanded = false;
  bool _loading = false;
  DiscountPreviewResult? _applied;
  String? _error;
  int _epoch = 0;

  @override
  void didUpdateWidget(covariant AsbDiscountCodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.tier != widget.tier ||
            oldWidget.lane != widget.lane ||
            oldWidget.slug != widget.slug) &&
        _applied != null) {
      Future.microtask(() => _validate(_applied!.code));
    }
  }

  @override
  void dispose() {
    _epoch++;
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _validate(String rawCode) async {
    final clean = rawCode.trim().toUpperCase();
    if (clean.isEmpty) {
      setState(() => _error = 'کد تخفیف را بنویسید.');
      return;
    }
    final reqEpoch = ++_epoch;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ref.read(paymentServiceProvider).previewDiscount(
          code: clean,
          slug: widget.slug,
          tier: widget.tier,
          lane: widget.lane,
          isGift: widget.isGift,
        );
    if (!mounted || reqEpoch != _epoch) return;
    if (res.ok) {
      setState(() {
        _loading = false;
        _expanded = true;
        _applied = res;
        _error = null;
      });
      widget.onChanged(res);
    } else {
      setState(() {
        _loading = false;
        _applied = null;
        _error = res.error ?? 'کد تخفیف معتبر نیست.';
      });
      widget.onChanged(null);
    }
  }

  void _clear() {
    _epoch++;
    _ctrl.clear();
    setState(() {
      _loading = false;
      _applied = null;
      _error = null;
    });
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!_expanded && _applied == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: widget.enabled
                    ? () => setState(() => _expanded = true)
                    : null,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.confirmation_number_outlined,
                        size: 16,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'کد تخفیف دارید؟',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AsbColors.ochre,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: AsbColors.ochre,
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (_applied != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                color: AsbColors.ochre.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AsbColors.ochre.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: AsbColors.ochre,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'کد تخفیف اعمال شد',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                            if (_applied!.label.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AsbColors.ochre.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _applied!.label,
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AsbColors.ochre,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_loading)
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AsbColors.ochre,
                          ),
                        )
                      else if (widget.enabled)
                        IconButton(
                          tooltip: 'حذف کد تخفیف',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          onPressed: _clear,
                          icon: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
                            color: palette.textSecondary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        formatDiscountMoney(
                          _applied!.originalAmount,
                          isEuro: _applied!.isEuro,
                        ),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: palette.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.west_rounded,
                        size: 15,
                        color: AsbColors.ochre,
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _applied!.isFree
                            ? 'رایگان'
                            : formatDiscountMoney(
                                _applied!.finalAmount,
                                isEuro: _applied!.isEuro,
                              ),
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AsbColors.ochre,
                        ),
                      ),
                      const Spacer(),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          _applied!.code,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            letterSpacing: 0.4,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    contextMenuBuilder: buildAsbTextContextMenu,
                    enabled: widget.enabled && !_loading,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    onSubmitted: (_) => _validate(_ctrl.text),
                    decoration: InputDecoration(
                      hintText: 'کد تخفیف خود را بنویسید…',
                      hintTextDirection: TextDirection.rtl,
                      hintStyle: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: palette.textMuted.withValues(alpha: 0.65),
                      ),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: (widget.enabled && !_loading)
                        ? () => _validate(_ctrl.text)
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AsbColors.ochre,
                      side: const BorderSide(color: AsbColors.ochre),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AsbColors.ochre,
                            ),
                          )
                        : const Text(
                            'اعمال',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ],
          if (_error != null && _error!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12,
                color: AsbColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
