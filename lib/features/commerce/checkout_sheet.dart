import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../auth/auth_provider.dart';
import 'payment_celebrations.dart';
import 'payment_service.dart';

const String kPendingPaymentLastSlugKey = 'asb_pending_payment_last_slug';
String pendingPaymentCodeKey(String slug) => 'asb_pending_payment_$slug';

enum _PaymentMethod { bitpay, telegram, paypal }

class CheckoutSheet extends ConsumerStatefulWidget {
  const CheckoutSheet({
    super.key,
    required this.slug,
    required this.title,
    required this.price,
    this.specialPrice = 0,
    this.hasPaypal = false,
    this.paypalPrice,
    this.preselectedSpecialTier,
    this.returnTo,
    this.onUnlocked,
  });

  final String slug;
  final String title;
  final int price;
  final int specialPrice;
  final bool hasPaypal;
  final double? paypalPrice;
  final bool? preselectedSpecialTier;
  final String? returnTo;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<CheckoutSheet> {
  late bool _specialTier;
  _PaymentMethod _method = _PaymentMethod.bitpay;
  bool _manualFallbackAvailable = false;
  final _buyerNameController = TextEditingController();
  bool _busy = false;
  PaymentInitResult? _pendingOrder;
  String? _message;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _specialTier = widget.preselectedSpecialTier ?? false;
  }

  @override
  void dispose() {
    _buyerNameController.dispose();
    super.dispose();
  }

  Future<void> _openBillingTelegram(String trackingCode) async {
    final user = ref.read(authProvider).user;
    final email = user?.email ?? '';
    final phone = user?.phone ?? '';
    final contactLine = (email.isEmpty && phone.isNotEmpty)
        ? 'شماره‌ی من: $phone'
        : 'ایمیل من: ${email.isNotEmpty ? email : '—'}';
    final msg = [
      'سلام. وقت به‌خیر.',
      'پرداخت من با کد پیگیری $trackingCode انجام شده، اما قفل اثر هنوز باز نشده‌است.',
      contactLine,
      'کد پیگیری من: $trackingCode',
      'لطفاً بررسی بفرمایید.',
      'با تشکر.',
    ].join('\n');
    final uri = Uri.https('t.me', '/asb_pub_billing', {'text': msg});
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _startPayment() async {
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });
    try {
      final type = switch (_method) {
        _PaymentMethod.bitpay => 'bitpay',
        _PaymentMethod.telegram => 'telegram',
        _PaymentMethod.paypal => 'paypal',
      };
      final result = await ref.read(paymentServiceProvider).initPayment(
            slug: widget.slug,
            type: type,
            tier: _specialTier ? 'special' : 'standard',
            buyerName: _buyerNameController.text,
            returnTo: widget.returnTo ?? '/work/${widget.slug}',
          );
      if (result.error != null && result.error!.isNotEmpty) {
        setState(() {
          _busy = false;
          _isError = true;
          _message = result.error;
        });
        return;
      }
      if (_method == _PaymentMethod.bitpay && result.isManualFallback) {
        setState(() {
          _busy = false;
          _manualFallbackAvailable = true;
          _method = _PaymentMethod.telegram;
          _isError = false;
          _message =
              'درگاه بانکی شتاب موقتاً در دسترس نیست؛ می‌توانید پرداخت را با کارت‌به‌کارت انجام دهید.';
        });
        return;
      }
      if (_method == _PaymentMethod.bitpay &&
          result.trackingCode != null &&
          result.trackingCode!.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(kPendingPaymentLastSlugKey, widget.slug);
          await prefs.setString(
            pendingPaymentCodeKey(widget.slug),
            result.trackingCode!,
          );
        } catch (_) {}
      }
      setState(() {
        _busy = false;
        _pendingOrder = result;
      });
      if (result.paymentUrl != null && result.paymentUrl!.isNotEmpty) {
        final uri = PaymentService.resolveBitpayLaunchUri(result.paymentUrl!);
        if (uri != null) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      }
    } catch (_) {
      setState(() {
        _busy = false;
        _isError = true;
        _message = 'خطا در شروع پرداخت. اتصال اینترنت را بررسی کنید.';
      });
    }
  }

  Future<void> _verifyOrder() async {
    final code = _pendingOrder?.trackingCode;
    if (code == null || code.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
    });
    try {
      final res = await ref.read(paymentServiceProvider).verifyPayment(code);
      if (res['success'] == true || res['status'] == 'approved') {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingPaymentLastSlugKey);
          await prefs.remove(pendingPaymentCodeKey(widget.slug));
        } catch (_) {}
        if (mounted) {
          final rootCtx = Navigator.of(context, rootNavigator: true).context;
          widget.onUnlocked?.call();
          Navigator.of(context).pop(true);
          if (rootCtx.mounted) {
            unawaited(showAsbPurchaseThanksDialog(rootCtx));
          }
        }
      } else {
        setState(() {
          _busy = false;
          _isError = false;
          _message = (res['error'] ??
                  'پرداخت هنوز تأیید نشده است. چند لحظه بعد دوباره بررسی کنید.')
              .toString();
        });
      }
    } catch (_) {
      setState(() {
        _busy = false;
        _isError = true;
        _message = 'بررسی وضعیت سفارش ناموفق بود.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final hasSpecial = widget.specialPrice > widget.price;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'خرید «${widget.title}»',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'بستن',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
            if (hasSpecial && widget.preselectedSpecialTier == null) ...[
              Row(
                children: [
                  Expanded(
                    child: _TierCard(
                      title: 'قیمت پایه',
                      price: PersianUtils.formatToman(widget.price),
                      selected: !_specialTier,
                      onTap: () => setState(() => _specialTier = false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AsbTravelingRingBox(
                      selected: _specialTier,
                      borderRadius: 12,
                      child: _TierCard(
                        title: 'حمایت ویژه',
                        price: PersianUtils.formatToman(widget.specialPrice),
                        selected: _specialTier,
                        showBorder: false,
                        onTap: () => setState(() => _specialTier = true),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            Text(
              'روش پرداخت',
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            RadioGroup<_PaymentMethod>(
              groupValue: _method,
              onChanged: (v) {
                if (v != null) setState(() => _method = v);
              },
              child: Column(
                children: [
                  _PaymentOptionTile(
                    selected: _method == _PaymentMethod.bitpay,
                    onTap: () => setState(() => _method = _PaymentMethod.bitpay),
                    child: RadioListTile<_PaymentMethod>(
                      value: _PaymentMethod.bitpay,
                      title: Text(
                        'درگاه بانکی شتاب (بیت‌پی)',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'باز شدن خودکار بلافاصله پس از پرداخت',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      activeColor: AsbColors.ochre,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
                  if (_manualFallbackAvailable) ...[
                    const SizedBox(height: 8),
                    _PaymentOptionTile(
                      selected: _method == _PaymentMethod.telegram,
                      onTap: () =>
                          setState(() => _method = _PaymentMethod.telegram),
                      child: RadioListTile<_PaymentMethod>(
                        value: _PaymentMethod.telegram,
                        title: Text(
                          'کارت‌به‌کارت',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          'واریز مستقیم و ارسال رسید',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            color: palette.textSecondary,
                          ),
                        ),
                        activeColor: AsbColors.ochre,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                  ],
                  if (widget.hasPaypal) ...[
                    const SizedBox(height: 8),
                    _PaymentOptionTile(
                      selected: _method == _PaymentMethod.paypal,
                      onTap: () =>
                          setState(() => _method = _PaymentMethod.paypal),
                      child: RadioListTile<_PaymentMethod>(
                        value: _PaymentMethod.paypal,
                        title: Text(
                          widget.paypalPrice != null
                              ? 'پی‌پال (ارزی — ${PersianUtils.toPersianDigits(widget.paypalPrice!.toStringAsFixed(2))} یورو)'
                              : 'پی‌پال (ارزی)',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        activeColor: AsbColors.ochre,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (_method == _PaymentMethod.bitpay) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  'لطفاً قبل از پرداخت فیلترشکن خود را خاموش کنید. 💛',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
            if (_method != _PaymentMethod.bitpay) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _buyerNameController,
                decoration: const InputDecoration(
                  labelText: 'نام صاحب کارت یا حساب (برای تطبیق رسید)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            if (_pendingOrder?.trackingCode != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'کد پیگیری:',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: SelectableText(
                                  _pendingOrder!.trackingCode!,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'کپی کد',
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _pendingOrder!.trackingCode!),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                      ],
                    ),
                    if (_pendingOrder!.cardNumber != null)
                      Text('شماره کارت: ${_pendingOrder!.cardNumber}'),
                  ],
                ),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: TextStyle(
                  color: _isError ? AsbColors.danger : AsbColors.ochre,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (_pendingOrder == null)
              FilledButton(
                onPressed: _busy ? null : _startPayment,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('پرداخت'),
              )
            else ...[
              FilledButton(
                onPressed: _busy ? null : _verifyOrder,
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('بررسی و باز کردن اثر'),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _pendingOrder = null;
                              _message = null;
                              _isError = false;
                            }),
                    child: const Text('تلاش دوباره با درگاه'),
                  ),
                  if (_pendingOrder?.trackingCode != null &&
                      _pendingOrder!.trackingCode!.isNotEmpty)
                    TextButton(
                      onPressed: () =>
                          _openBillingTelegram(_pendingOrder!.trackingCode!),
                      child: const Text('پشتیبانی تلگرام'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
          ),
        ),
      ),
    );
  }
}

class _PaymentOptionTile extends StatelessWidget {
  const _PaymentOptionTile({
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: selected
          ? AsbColors.ochre.withValues(alpha: 0.08)
          : palette.body,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AsbColors.ochre : palette.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  const _TierCard({
    required this.title,
    required this.price,
    required this.selected,
    required this.onTap,
    this.showBorder = true,
  });

  final String title;
  final String price;
  final bool selected;
  final VoidCallback onTap;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: showBorder
              ? Border.all(
                  color: selected ? AsbColors.ochre : palette.border,
                  width: selected ? 1.6 : 1,
                )
              : null,
        ),
        child: Column(
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              price,
              style: const TextStyle(
                color: AsbColors.ochre,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
