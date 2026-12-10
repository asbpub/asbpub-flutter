import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'payment_celebrations.dart';
import 'payment_service.dart';
import 'vpn_notice_dialog.dart';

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
    this.returnTo,
    this.onUnlocked,
  });

  final String slug;
  final String title;
  final int price;
  final int specialPrice;
  final bool hasPaypal;
  final double? paypalPrice;
  final String? returnTo;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<CheckoutSheet> {
  bool _specialTier = false;
  _PaymentMethod _method = _PaymentMethod.bitpay;
  final _buyerNameController = TextEditingController();
  bool _busy = false;
  PaymentInitResult? _pendingOrder;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _buyerNameController.dispose();
    super.dispose();
  }

  Future<void> _startPayment() async {
    if (_method == _PaymentMethod.bitpay) {
      final proceed = await showVpnOffBeforeGatewayDialog(context);
      if (!proceed || !mounted) return;
    }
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
        final uri = Uri.tryParse(result.paymentUrl!);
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

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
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
            const SizedBox(height: 14),
            Text(
              'خرید «${widget.title}»',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 14),
            if (hasSpecial) ...[
              Row(
                children: [
                  Expanded(
                    child: _TierCard(
                      title: 'نسخه‌ی عادی',
                      price: PersianUtils.formatToman(widget.price),
                      selected: !_specialTier,
                      onTap: () => setState(() => _specialTier = false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TierCard(
                      title: 'حمایت ویژه',
                      price: PersianUtils.formatToman(widget.specialPrice),
                      selected: _specialTier,
                      onTap: () => setState(() => _specialTier = true),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            Text(
              'روش پرداخت',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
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
                  RadioListTile<_PaymentMethod>(
                    value: _PaymentMethod.bitpay,
                    title: const Text('درگاه بانکی شتاب (بیت‌پی)'),
                    subtitle: const Text('باز شدن خودکار بلافاصله پس از پرداخت'),
                    activeColor: AsbColors.ochre,
                    contentPadding: EdgeInsets.zero,
                  ),
                  RadioListTile<_PaymentMethod>(
                    value: _PaymentMethod.telegram,
                    title: const Text('کارت‌به‌کارت'),
                    subtitle: const Text('واریز مستقیم و ارسال رسید'),
                    activeColor: AsbColors.ochre,
                    contentPadding: EdgeInsets.zero,
                  ),
                  if (widget.hasPaypal)
                    RadioListTile<_PaymentMethod>(
                      value: _PaymentMethod.paypal,
                      title: Text(
                        widget.paypalPrice != null
                            ? 'پی‌پال (ارزی — ${widget.paypalPrice!.toStringAsFixed(2)} یورو)'
                            : 'پی‌پال (ارزی)',
                      ),
                      activeColor: AsbColors.ochre,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            if (_method == _PaymentMethod.bitpay) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.4),
                  ),
                ),
                child: const Text(
                  'لطفاً قبل از پرداخت فیلترشکن خود را خاموش کنید. 💛',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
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
                        Expanded(
                          child: Text(
                            'کد پیگیری: ${_pendingOrder!.trackingCode}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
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
                    : Text(
                        'ادامه‌ی پرداخت (${PersianUtils.formatToman(_specialTier ? widget.specialPrice : widget.price)})',
                      ),
              )
            else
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
          ],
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
  });

  final String title;
  final String price;
  final bool selected;
  final VoidCallback onTap;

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
          border: Border.all(
            color: selected ? AsbColors.ochre : palette.border,
            width: selected ? 1.6 : 1,
          ),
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
