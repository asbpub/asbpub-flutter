import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_close_button.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../auth/auth_provider.dart';
import 'discount_code_field.dart';
import 'payment_celebrations.dart';
import 'payment_service.dart';
import 'paywall_tier_picker.dart';

const String kPendingPaymentLastSlugKey = 'asb_pending_payment_last_slug';
String pendingPaymentCodeKey(String slug) => 'asb_pending_payment_$slug';
String pendingPaymentAtKey(String slug) => 'asb_pending_payment_at_$slug';

/// Signals any open [CheckoutSheet] that its order was unlocked from resume
/// verification so it pops cleanly before the single thank-you dialog opens.
final ValueNotifier<String?> asbUnlockedOrderSlugNotifier =
    ValueNotifier<String?>(null);

/// Notifies open [WorkDetailScreen] instances to re-check ownership right away
/// when a BitPay return deep-link or resume verification unlocks a work.
final ValueNotifier<int> asbWorkOwnershipTickNotifier = ValueNotifier<int>(0);

/// Notifies open [WorkDetailScreen] instances whenever a local pending BitPay
/// order code is saved, verified, failed, or dismissed.
final ValueNotifier<int> asbPendingPaymentTickNotifier = ValueNotifier<int>(0);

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
    this.specialPaypalPrice,
    this.preselectedSpecialTier,
    this.preselectedEuroLane,
    this.returnTo,
    this.onUnlocked,
  });

  final String slug;
  final String title;
  final int price;
  final int specialPrice;
  final bool hasPaypal;
  final double? paypalPrice;
  final double? specialPaypalPrice;
  final bool? preselectedSpecialTier;
  final bool? preselectedEuroLane;
  final String? returnTo;
  final VoidCallback? onUnlocked;

  @override
  ConsumerState<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends ConsumerState<CheckoutSheet> {
  late bool _specialTier;
  late bool _euroLane;
  late _PaymentMethod _method;
  bool _manualFallbackAvailable = false;
  final _buyerNameController = TextEditingController();
  bool _busy = false;
  DiscountPreviewResult? _appliedDiscount;
  PaymentInitResult? _pendingOrder;
  PaymentInitResult? _decisionPending;
  String? _message;
  bool _isError = false;

  bool get _hasEurOption =>
      widget.hasPaypal && (widget.paypalPrice ?? 0) > 0;

  double? get _activePaypalPrice {
    final base = widget.paypalPrice;
    if (base == null || base <= 0) return null;
    final spec = widget.specialPaypalPrice;
    if (_specialTier && spec != null && spec > base) return spec;
    return base;
  }

  @override
  void initState() {
    super.initState();
    _specialTier = widget.preselectedSpecialTier ?? false;
    _euroLane = widget.preselectedEuroLane == true && _hasEurOption;
    _method = _euroLane ? _PaymentMethod.paypal : _PaymentMethod.bitpay;
    asbUnlockedOrderSlugNotifier.addListener(_onExternalUnlock);
  }

  void _closeSelf([bool? result]) {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route == null || route.isFirst) return;
    final nav = Navigator.of(context);
    if (route.isCurrent) {
      nav.pop(result);
    } else if (route.isActive) {
      nav.removeRoute(route);
    }
  }

  void _onExternalUnlock() {
    if (!mounted) return;
    if (asbUnlockedOrderSlugNotifier.value == widget.slug) {
      widget.onUnlocked?.call();
      _closeSelf(true);
    }
  }

  @override
  void dispose() {
    asbUnlockedOrderSlugNotifier.removeListener(_onExternalUnlock);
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

  Future<void> _startPayment({String? adoptOrderId}) async {
    if ((_method == _PaymentMethod.telegram ||
            _method == _PaymentMethod.paypal) &&
        adoptOrderId == null &&
        !PaymentService.isValidManualBuyerName(
          _buyerNameController.text,
          isPaypal: _method == _PaymentMethod.paypal,
        )) {
      setState(() {
        _isError = true;
        _message = 'لطفاً نام و نام خانوادگی خود را وارد کنید.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
      _isError = false;
      if (adoptOrderId == null) _decisionPending = null;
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
            buyerName: _buyerNameController.text.trim(),
            returnTo: widget.returnTo ?? '/',
            adoptOrderId: adoptOrderId,
            discountCode: _appliedDiscount?.code,
          );
      if (!mounted) return;

      if (_method == _PaymentMethod.bitpay &&
          result.shouldTriggerManualFallback) {
        // Mirror website parity: switch to manual Card-to-Card and ask for
        // the buyer's full Persian name before creating the manual order.
        setState(() {
          _busy = false;
          _manualFallbackAvailable = true;
          _method = _PaymentMethod.telegram;
          _pendingOrder = null;
          _decisionPending = null;
          _isError = false;
          _message =
              'پرداخت آنلاین موقتاً در دسترس نیست؛ نام و نام خانوادگی صاحب کارت را بنویسید و با کارت‌به‌کارت پرداخت کنید.';
        });
        return;
      }

      if (result.error != null && result.error!.isNotEmpty) {
        setState(() {
          _busy = false;
          _isError = true;
          _message = result.error;
        });
        return;
      }
      if (result.completedInstant) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingPaymentLastSlugKey);
          await prefs.remove(pendingPaymentCodeKey(widget.slug));
          await prefs.remove(pendingPaymentAtKey(widget.slug));
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
        asbWorkOwnershipTickNotifier.value++;
        if (!mounted) return;
        final rootCtx = Navigator.of(context, rootNavigator: true).context;
        widget.onUnlocked?.call();
        _closeSelf(true);
        if (rootCtx.mounted) {
          unawaited(showAsbPurchaseThanksDialog(rootCtx));
        }
        return;
      }
      if (result.needsDecision) {
        setState(() {
          _busy = false;
          _decisionPending = result;
        });
        return;
      }
      if (result.trackingCode != null && result.trackingCode!.isNotEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(kPendingPaymentLastSlugKey, widget.slug);
          await prefs.setString(
            pendingPaymentCodeKey(widget.slug),
            result.trackingCode!,
          );
          await prefs.setInt(
            pendingPaymentAtKey(widget.slug),
            DateTime.now().millisecondsSinceEpoch,
          );
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
      }
      setState(() {
        _busy = false;
        _pendingOrder = result;
        if (type == 'telegram') {
          _manualFallbackAvailable = true;
          _method = _PaymentMethod.telegram;
        }
      });
      if (type == 'bitpay' &&
          result.paymentUrl != null &&
          result.paymentUrl!.isNotEmpty) {
        final opened =
            await PaymentService.launchBitpayGateway(result.paymentUrl!);
        if (!mounted) return;
        if (opened) {
          // Close the checkout sheet right away so returning from BitPay
          // never leaves a stale waiting modal behind or blocks the thank-you.
          final route = ModalRoute.of(context);
          if (route != null && !route.isFirst) {
            _closeSelf(false);
          }
        } else {
          setState(() {
            _manualFallbackAvailable = true;
            _isError = false;
            _message =
                'مرورگر به صورت خودکار باز نشد؛ روی «پرداخت تازه» بزنید یا با کارت‌به‌کارت ادامه دهید.';
          });
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (_method == _PaymentMethod.bitpay) {
          _manualFallbackAvailable = true;
          _method = _PaymentMethod.telegram;
          _isError = false;
          _message =
              'پرداخت آنلاین موقتاً در دسترس نیست؛ نام و نام خانوادگی صاحب کارت را بنویسید و با کارت‌به‌کارت پرداخت کنید.';
        } else {
          _isError = true;
          _message = 'خطا در شروع پرداخت. اتصال اینترنت را بررسی کنید.';
        }
      });
    }
  }

  Future<void> _decidePendingOrder({required bool adopt}) async {
    final pending = _decisionPending;
    if (pending == null) return;
    if (adopt) {
      final orderId = pending.pendingOrderId;
      setState(() => _decisionPending = null);
      await _startPayment(adoptOrderId: orderId);
      return;
    }
    final code = (pending.pendingCode ?? '').trim();
    setState(() => _busy = true);
    if (code.isNotEmpty) {
      try {
        await ref.read(paymentServiceProvider).cancelPayment(code);
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _decisionPending = null;
        _pendingOrder = null;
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
    final payment = ref.read(paymentServiceProvider);
    var unlocked = false;
    var orderClosed = false;
    String? pendingErr;
    try {
      try {
        final res = await payment.verifyPayment(code);
        final orderStatus = (res['orderStatus'] ?? '').toString();
        orderClosed = orderStatus == 'cancelled' ||
            orderStatus == 'failed' ||
            orderStatus == 'expired';
        if (res['success'] == true || res['status'] == 'approved') {
          unlocked = true;
        } else {
          pendingErr = (res['error'] ??
                  'پرداخت هنوز تأیید نشده است. چند لحظه بعد دوباره بررسی کنید.')
              .toString();
        }
      } catch (_) {
        pendingErr = 'بررسی وضعیت سفارش ناموفق بود.';
      }
      if (!unlocked && !orderClosed) {
        try {
          final own = await payment.checkOwnership(widget.slug);
          if (own.owned) unlocked = true;
        } catch (_) {}
      }
      if (orderClosed && !unlocked) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingPaymentLastSlugKey);
          await prefs.remove(pendingPaymentCodeKey(widget.slug));
          await prefs.remove(pendingPaymentAtKey(widget.slug));
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
        if (mounted) {
          setState(() {
            _pendingOrder = null;
            _isError = true;
            _message = pendingErr ?? 'این پرداخت کامل نشده است.';
          });
        }
        return;
      }
      if (unlocked) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(kPendingPaymentLastSlugKey);
          await prefs.remove(pendingPaymentCodeKey(widget.slug));
          await prefs.remove(pendingPaymentAtKey(widget.slug));
        } catch (_) {}
        asbPendingPaymentTickNotifier.value++;
        asbWorkOwnershipTickNotifier.value++;
        if (mounted) {
          final rootCtx = Navigator.of(context, rootNavigator: true).context;
          widget.onUnlocked?.call();
          _closeSelf(true);
          if (rootCtx.mounted) {
            unawaited(showAsbPurchaseThanksDialog(rootCtx));
          }
        }
        return;
      }
      if (mounted) {
        setState(() {
          _isError = pendingErr == 'بررسی وضعیت سفارش ناموفق بود.';
          _message = pendingErr ??
              'پرداخت هنوز تأیید نشده است. چند لحظه بعد دوباره بررسی کنید.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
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
        shape: isDesktopNative
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: palette.border),
              )
            : const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          bottom: !isDesktopNative,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              isDesktopNative ? 18 : 14,
              20,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isDesktopNative) ...[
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
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          _pendingOrder != null
                              ? ((_pendingOrder!.provider == 'paypal' ||
                                      _method == _PaymentMethod.paypal)
                                  ? 'پرداخت با پی‌پال'
                                  : ((_pendingOrder!.provider == 'telegram' ||
                                          (_pendingOrder!.cardNumber ?? '')
                                              .trim()
                                              .isNotEmpty)
                                      ? 'پرداخت کارت‌به‌کارت'
                                      : 'پرداخت آنلاین'))
                              : 'خرید «${widget.title}»',
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18.5,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      AsbCloseButton(
                        color: palette.textSecondary,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_decisionPending == null && _pendingOrder == null) ...[
                    if (widget.preselectedSpecialTier == null &&
                        widget.preselectedEuroLane == null &&
                        (hasSpecial || _hasEurOption)) ...[
                      AsbPaywallTierPicker(
                        price: widget.price,
                        specialPrice: widget.specialPrice,
                        hasPaypal: widget.hasPaypal,
                        paypalPrice: widget.paypalPrice,
                        specialPaypalPrice: widget.specialPaypalPrice,
                        selectedSpecial: _specialTier,
                        selectedEuro: _euroLane,
                        onChanged: ({required special, required euro}) {
                          setState(() {
                            _specialTier = special;
                            _euroLane = euro;
                            _method = euro
                                ? _PaymentMethod.paypal
                                : (_manualFallbackAvailable
                                    ? _PaymentMethod.telegram
                                    : _PaymentMethod.bitpay);
                          });
                        },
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
                        if (v == null) return;
                        setState(() {
                          _method = v;
                          _euroLane = v == _PaymentMethod.paypal;
                        });
                      },
                      child: Column(
                        children: [
                          _PaymentOptionTile(
                            selected: _method == _PaymentMethod.bitpay,
                            onTap: () => setState(() {
                              _method = _PaymentMethod.bitpay;
                              _euroLane = false;
                            }),
                            child: RadioListTile<_PaymentMethod>(
                              value: _PaymentMethod.bitpay,
                              title: Text(
                                'پرداخت آنلاین',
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
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                            ),
                          ),
                          if (_manualFallbackAvailable) ...[
                            const SizedBox(height: 8),
                            _PaymentOptionTile(
                              selected: _method == _PaymentMethod.telegram,
                              onTap: () => setState(() {
                                _method = _PaymentMethod.telegram;
                                _euroLane = false;
                              }),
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
                              onTap: () => setState(() {
                                _method = _PaymentMethod.paypal;
                                _euroLane = true;
                              }),
                              child: RadioListTile<_PaymentMethod>(
                                value: _PaymentMethod.paypal,
                                title: Text(
                                  _activePaypalPrice != null
                                      ? 'پی‌پال (ارزی، ${formatEuroFa(_activePaypalPrice!)})'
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
                    if (_method != _PaymentMethod.bitpay) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _buyerNameController,
                        contextMenuBuilder: buildAsbTextContextMenu,
                        decoration: const InputDecoration(
                          labelText: 'نام صاحب کارت یا حساب (برای تطبیق رسید)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ],
            if (_decisionPending != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: palette.surfaceAlt,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AsbColors.ochre.withValues(alpha: 0.45)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'سفارش پیشین شما هنوز پرداخت نشده‌است',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'شما چند لحظه پیش برای این اثر یک سفارش با شیوه‌ی ${_decisionPending!.pendingProvider == 'paypal' ? 'پی‌پال' : 'کارت‌به‌کارت'} ثبت کرده‌اید و هنوز پرداخت نشده‌است. آیا همان سفارش را ادامه می‌دهید؟',
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 13,
                        height: 1.75,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _decidePendingOrder(adopt: true),
                            style: FilledButton.styleFrom(
                              backgroundColor: AsbColors.ochre,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('بله، ادامه می‌دهم'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _decidePendingOrder(adopt: false),
                          child: const Text('خیر، سفارش جدید'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (_pendingOrder?.trackingCode != null) ...[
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
                    if (_pendingOrder!.provider == 'paypal' ||
                        _method == _PaymentMethod.paypal) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Text(
                            'ایمیل مقصد:',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: palette.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: SelectableText(
                                'ashoolius@yahoo.com',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'کپی ایمیل',
                            onPressed: () {
                              Clipboard.setData(
                                const ClipboardData(
                                  text: 'ashoolius@yahoo.com',
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 17),
                          ),
                        ],
                      ),
                      Text(
                        'به نام Arash Gitu',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                      if ((_pendingOrder!.amountEur ?? '').isNotEmpty ||
                          _activePaypalPrice != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              'مبلغ قابل پرداخت:',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: palette.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                formatEuroFa(
                                  double.tryParse(
                                        _pendingOrder!.amountEur ?? '',
                                      ) ??
                                      (_activePaypalPrice ?? 0),
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: palette.accent,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'کپی مبلغ',
                              onPressed: () {
                                final copyVal = _pendingOrder!.amountEur ??
                                    _activePaypalPrice?.toStringAsFixed(2) ??
                                    '';
                                Clipboard.setData(ClipboardData(text: copyVal));
                              },
                              icon: const Icon(Icons.copy_rounded, size: 17),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'مبلغ بالا را در پی‌پال به ایمیل مقصد بفرستید و کد پیگیری را در یادداشت (Note) بنویسید؛ سپس رسید را به پشتیبانی نشر اسب بفرستید.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.6,
                          color: palette.textSecondary,
                        ),
                      ),
                    ] else if (_pendingOrder!.provider == 'telegram' ||
                        (_pendingOrder!.cardNumber ?? '').trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      AsbCardToCardDetailsBox(
                        order: _pendingOrder!,
                        showTrackingCode: false,
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text(
                        'صفحه‌ی پرداخت در مرورگر باز شد. پس از تکمیل پرداخت، برگردید و دکمه‌ی زیر را بزنید تا اثر باز شود.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.7,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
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
            if (_decisionPending == null && _pendingOrder == null) ...[
              const SizedBox(height: 12),
              AsbDiscountCodeField(
                slug: widget.slug,
                tier: _specialTier ? 'special' : 'standard',
                lane: _euroLane ? 'eur' : 'rial',
                isGift: false,
                enabled: !_busy,
                onChanged: (d) => setState(() => _appliedDiscount = d),
              ),
            ],
            if (_decisionPending == null &&
                _pendingOrder == null &&
                _method == _PaymentMethod.bitpay &&
                !(_appliedDiscount?.isFree ?? false)) ...[
              const SizedBox(height: 12),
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
            const SizedBox(height: 16),
            if (_decisionPending == null && _pendingOrder == null)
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
                        _appliedDiscount != null
                            ? (_appliedDiscount!.isFree
                                ? 'دریافت رایگان با کد تخفیف'
                                : 'پرداخت (${formatDiscountMoney(_appliedDiscount!.finalAmount, isEuro: _appliedDiscount!.isEuro)})')
                            : (_method == _PaymentMethod.telegram
                                ? 'پرداخت کارت‌به‌کارت'
                                : 'پرداخت'),
                      ),
              )
            else if (_pendingOrder != null) ...[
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
                        : () {
                            setState(() {
                              _pendingOrder = null;
                              _method = _PaymentMethod.bitpay;
                              _euroLane = false;
                              _message = null;
                              _isError = false;
                            });
                            unawaited(_startPayment());
                          },
                    child: const Text('پرداخت تازه'),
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

/// Reusable Card-to-Card deposit panel matching
/// `16-premium-content-payments.js:1654-1736`: 4-digit Persian card display,
/// cardholder name, suffixed Toman display + plain Rial copy, and optional
/// tracking code row.
class AsbCardToCardDetailsBox extends StatefulWidget {
  const AsbCardToCardDetailsBox({
    super.key,
    required this.order,
    this.showTrackingCode = true,
  });

  final PaymentInitResult order;
  final bool showTrackingCode;

  @override
  State<AsbCardToCardDetailsBox> createState() =>
      _AsbCardToCardDetailsBoxState();
}

class _AsbCardToCardDetailsBoxState extends State<AsbCardToCardDetailsBox> {
  String? _copiedKey;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  void _copy(String key, String value) {
    Clipboard.setData(ClipboardData(text: value));
    _copyTimer?.cancel();
    setState(() => _copiedKey = key);
    _copyTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _copiedKey = null);
    });
  }

  String _formatCardDisplay(String rawDigits) {
    final buf = StringBuffer();
    for (var i = 0; i < rawDigits.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(rawDigits[i]);
    }
    return PersianUtils.toPersianDigits(buf.toString());
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final rawCard =
        (widget.order.cardNumber ?? '').replaceAll(RegExp(r'\D'), '');
    final owner = (widget.order.cardOwner ?? '').trim().isNotEmpty
        ? widget.order.cardOwner!.trim()
        : 'امیرمحمد شیرازیان';
    final displayToman = widget.order.finalAmount ?? widget.order.amount ?? 0;
    final copyRial = displayToman > 0 ? '${displayToman * 10}' : '';
    final code = (widget.order.trackingCode ?? '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showTrackingCode && code.isNotEmpty) ...[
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
                    child: SelectableText(
                      code,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _copy('code', code),
                child: Text(_copiedKey == 'code' ? 'کپی شد' : 'کپی'),
              ),
            ],
          ),
          const Divider(height: 16),
        ],
        if (rawCard.isNotEmpty) ...[
          Row(
            children: [
              Text(
                'شماره‌کارت:',
                style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: SelectableText(
                    _formatCardDisplay(rawCard),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _copy('card', rawCard),
                child: Text(
                  _copiedKey == 'card' ? 'کپی شد' : 'کپی شماره‌کارت',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          Text(
            'به نام $owner',
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
          ),
          const SizedBox(height: 8),
        ],
        if (displayToman > 0) ...[
          Row(
            children: [
              Text(
                'مبلغ قابل پرداخت:',
                style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  PersianUtils.formatToman(displayToman),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: palette.accent,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _copy('amount', copyRial),
                child: Text(
                  _copiedKey == 'amount' ? 'کپی شد' : 'کپی مبلغ',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        Text(
          'مبلغ دقیق را با سه‌رقم آخرِ یکتا (برای شناسایی خودکار واریز) به کارت بالا واریز کنید؛ با زدن «کپی مبلغ»، معادل ریالی آماده برای برنامه‌های بانکی کپی می‌شود.',
          style: TextStyle(
            fontSize: 12,
            height: 1.7,
            color: palette.textSecondary,
          ),
        ),
      ],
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
        mouseCursor: SystemMouseCursors.click,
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
