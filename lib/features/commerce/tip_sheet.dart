import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import 'payment_service.dart';

const _tipPresets = [40000, 80000, 120000];
const int _minTipAmount = 20000;
const int _maxTipAmount = 50000000;

/// 1:1 mirror of `#tip-sheet-overlay` in `asbpub/js/src/13-donation-system.js`.
class TipSheet extends ConsumerStatefulWidget {
  const TipSheet({
    super.key,
    required this.slug,
    required this.creatorName,
    this.workTitle = '',
    this.isTranslator,
    this.initialAmount,
    this.returnTo,
  });

  final String slug;
  final String creatorName;
  final String workTitle;
  final bool? isTranslator;
  final int? initialAmount;
  final String? returnTo;

  @override
  ConsumerState<TipSheet> createState() => _TipSheetState();
}

class _TipSheetState extends ConsumerState<TipSheet> {
  late int _selectedAmount;
  final _nameCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialAmount;
    _selectedAmount =
        (initial != null && initial >= _minTipAmount) ? initial : 80000;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _formatRoundToman(int amount) {
    if (amount % 1000 == 0) {
      return '${PersianUtils.formatNumber(amount ~/ 1000)} هزار تومان';
    }
    return PersianUtils.formatToman(amount);
  }

  Future<void> _openDarametFallback(int amount) async {
    final msg = widget.workTitle.trim().isNotEmpty
        ? 'حمایت از «${widget.workTitle.trim()}»💛'
        : 'حمایت از نشر اسب💛';
    final uri = Uri.https('daramet.com', '/asbpub', {
      'webintent': '',
      'donate': '$amount',
      'message': msg,
    });
    await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _submitTip() async {
    if (_busy) return;
    if (_selectedAmount < _minTipAmount) {
      setState(
        () => _error =
            'حداقل مبلغ برای حمایت ${PersianUtils.formatNumber(_minTipAmount)} تومان است.',
      );
      return;
    }

    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(
        context,
        description:
            'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
      );
      if (!ok || !mounted) return;
    }

    final amount =
        _selectedAmount > _maxTipAmount ? _maxTipAmount : _selectedAmount;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final res = await ref.read(paymentServiceProvider).initTip(
            slug: widget.slug,
            amount: amount,
            name: _nameCtrl.text.trim(),
            note: _noteCtrl.text.trim(),
            returnTo: widget.returnTo ?? '/',
          );

      final url =
          (res['paymentUrl'] ?? res['payment_url'] ?? res['url'])?.toString();
      if (url != null && url.isNotEmpty) {
        await PaymentService.launchBitpayGateway(url);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final status = res['status'];
      final fallback = res['fallback']?.toString();
      if (status == 404 || fallback == 'off') {
        await _openDarametFallback(amount);
        return;
      }
      if (status == 401 && mounted) {
        setState(() => _busy = false);
        await showAsbAuthModal(
          context,
          description:
              'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
        );
        return;
      }

      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'پرداخت حمایتی انجام نشد. لطفاً دوباره تلاش کنید.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'پرداخت حمایتی انجام نشد. لطفاً دوباره تلاش کنید.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final creator = widget.creatorName.trim();
    final workTitle = widget.workTitle.trim();
    final String subtitle;
    if (creator.isNotEmpty && workTitle.isNotEmpty) {
      final roleWord = widget.isTranslator == null
          ? null
          : (widget.isTranslator! ? 'مترجم' : 'نویسنده‌ی');
      subtitle = roleWord != null
          ? '$creator، $roleWord «$workTitle»'
          : '$creator · «$workTitle»';
    } else if (creator.isNotEmpty) {
      subtitle = creator;
    } else if (workTitle.isNotEmpty) {
      subtitle = '«$workTitle»';
    } else {
      subtitle = '';
    }

    final showPresetChips =
        widget.initialAmount == null || widget.initialAmount! < _minTipAmount;
    final presetSet = <int>{..._tipPresets, _selectedAmount}.toList()..sort();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: isDesktopNative
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          isDesktopNative ? 18 : 12,
          20,
          MediaQuery.viewInsetsOf(context).bottom +
              (isDesktopNative ? 0 : MediaQuery.viewPaddingOf(context).bottom) +
              20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isDesktopNative)
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'حمایت از پدیدآورنده',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.8,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'بستن',
                    icon: AsbSvgIcon(
                      AsbIcons.close,
                      size: 20,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      color: palette.textSecondary,
                    ),
                    children: [
                      const TextSpan(text: 'مبلغ: '),
                      TextSpan(
                        text: _formatRoundToman(_selectedAmount),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (showPresetChips) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final amount in presetSet)
                      ChoiceChip(
                        mouseCursor: SystemMouseCursors.click,
                        label: Text(
                          _formatRoundToman(amount),
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                          ),
                        ),
                        selected: _selectedAmount == amount,
                        selectedColor: AsbColors.ochre.withValues(alpha: 0.16),
                        side: BorderSide(
                          color: _selectedAmount == amount
                              ? AsbColors.ochre
                              : palette.border,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedAmount = amount),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'نام و نام خانوادگی شما (اختیاری)',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _nameCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                maxLength: 60,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                    null,
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: palette.body,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AsbColors.ochre),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'پیام شما برای پدیدآورنده',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _noteCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                maxLines: 3,
                maxLength: 500,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                    null,
                decoration: InputDecoration(
                  hintText: 'می‌توانید دیدگاهتان را درباره‌ی این اثر بنویسید…',
                  hintStyle: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    color: palette.textMuted,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: palette.body,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AsbColors.ochre),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'لطفاً قبل از پرداخت فیلترشکن خود را خاموش کنید. 💛',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 13.5,
                  color: palette.textPrimary.withValues(alpha: 0.9),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    color: AsbColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _submitTip,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: const Color(0xFF100F0D),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF100F0D),
                        ),
                      )
                    : const Text(
                        'پرداخت حمایتی',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              if (creator.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'پیام و بخشی از مبلغ حمایتی شما مستقیم به دست «$creator» می‌رسد. با تشکر از همراهی‌تان.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.2,
                    height: 1.75,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
