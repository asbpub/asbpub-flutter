import 'dart:io';

import 'package:asbpub_app/core/network/api_client.dart';
import 'package:asbpub_app/core/services/app_link_handler.dart';
import 'package:asbpub_app/core/theme/asb_theme.dart';
import 'package:asbpub_app/features/commerce/checkout_sheet.dart';
import 'package:asbpub_app/features/commerce/payment_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ScriptedPaymentService extends PaymentService {
  _ScriptedPaymentService(this.handler) : super(AsbApiClient());

  final Future<PaymentInitResult> Function({
    required String slug,
    required String type,
    String? tier,
    String? buyerName,
  }) handler;

  final List<Map<String, String?>> calls = [];

  @override
  Future<PaymentInitResult> initPayment({
    required String slug,
    required String type,
    String? tier,
    String? buyerName,
    String? returnTo,
    String? adoptOrderId,
    String? discountCode,
    bool isGift = false,
    String? senderName,
    String? recipientName,
    String? recipientEmail,
    String? giftMessage,
    String? cardTheme,
  }) {
    calls.add({
      'slug': slug,
      'type': type,
      'tier': tier,
      'buyerName': buyerName,
    });
    return handler(
      slug: slug,
      type: type,
      tier: tier,
      buyerName: buyerName,
    );
  }
}

void main() {
  test('AsbAppLinkHandler ignores /api/payment/bitpay/go URLs so gateway links do not loop back into app', () {
    expect(
      AsbAppLinkHandler.resolveUri(
        Uri.parse('https://www.asbpub.ir/api/payment/bitpay/go?id=554433'),
      ),
      isNull,
    );
    expect(
      AsbAppLinkHandler.resolveUri(
        Uri.parse('https://asbpub.ir/api/payment/bitpay/callback?trans_id=1&id_get=2'),
      ),
      isNull,
    );
  });

  test('PaymentService.isValidManualBuyerName matches website Persian/PayPal name validation', () {
    expect(PaymentService.isValidManualBuyerName(''), isFalse);
    expect(PaymentService.isValidManualBuyerName('اب'), isFalse);
    expect(PaymentService.isValidManualBuyerName('Ali Reza'), isFalse);
    expect(PaymentService.isValidManualBuyerName('امیر۱۲۳'), isFalse);
    expect(PaymentService.isValidManualBuyerName('امیرمحمد شیرازیان'), isTrue);
    expect(PaymentService.isValidManualBuyerName('Sara K', isPaypal: true), isTrue);
  });

  testWidgets(
      'BitPay pending order launches external browser channel cleanly and never renders empty Card-to-Card box',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final launchedUrls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('ir.asbpub.app/system_bars'),
      (call) async {
        if (call.method == 'openExternalBrowser') {
          launchedUrls.add((call.arguments as Map)['url'].toString());
          return true;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('ir.asbpub.app/system_bars'),
        null,
      );
    });

    final fakePay = _ScriptedPaymentService(({
      required String slug,
      required String type,
      String? tier,
      String? buyerName,
    }) async {
      return const PaymentInitResult(
        paymentUrl: 'https://bitpay.ir/payment/gateway-778899-get',
        trackingCode: 'BUY-dont-look-behind-you-ABCDEF-9646',
        amount: 60000,
        provider: 'bitpay',
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePay)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: CheckoutSheet(
                slug: 'dont-look-behind-you',
                title: 'پشت‌سرت را نگاه نکن',
                price: 60000,
                specialPrice: 120000,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final payBtn = find.text('پرداخت');
    await tester.ensureVisible(payBtn);
    await tester.pump();
    await tester.tap(payBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      launchedUrls,
      ['https://www.asbpub.ir/api/payment/bitpay/go?id=778899'],
    );
    expect(find.text('پرداخت تازه'), findsOneWidget);
    expect(
      find.textContaining('مبلغ دقیق را با سه‌رقم آخرِ یکتا'),
      findsNothing,
    );
  });

  testWidgets(
      'Manual fallback activates کارت‌به‌کارت cleanly, requires valid Persian buyer name, and shows real card + suffixed amount',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final fakePay = _ScriptedPaymentService(({
      required String slug,
      required String type,
      String? tier,
      String? buyerName,
    }) async {
      if (type == 'bitpay') {
        return const PaymentInitResult(fallback: 'manual', fallbackReason: 'off');
      }
      return const PaymentInitResult(
        trackingCode: 'ORD-MAG-318',
        amount: 45000,
        finalAmount: 45318,
        cardNumber: '6037991122334455',
        cardOwner: 'امیرمحمد شیرازیان',
        provider: 'telegram',
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePay)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: CheckoutSheet(
                slug: 'sample-mag-paid',
                title: 'جستار پولی مجله',
                price: 45000,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final payBtn = find.text('پرداخت');
    await tester.ensureVisible(payBtn);
    await tester.pump();
    await tester.tap(payBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Must not submit telegram order with blank buyer name yet
    expect(fakePay.calls.length, 1);
    expect(fakePay.calls.single['type'], 'bitpay');
    expect(find.text('کارت‌به‌کارت'), findsOneWidget);
    expect(find.text('پرداخت کارت‌به‌کارت'), findsOneWidget);

    // Reject empty/Latin name before hitting network
    await tester.enterText(find.byType(TextField).first, 'Ali');
    final manualPayBtn = find.text('پرداخت کارت‌به‌کارت');
    await tester.ensureVisible(manualPayBtn);
    await tester.pump();
    await tester.tap(manualPayBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(fakePay.calls.length, 1);
    expect(
      find.text('لطفاً نام و نام خانوادگی خود را وارد کنید.'),
      findsOneWidget,
    );

    // Valid Persian full name creates telegram card-to-card order
    await tester.enterText(find.byType(TextField).first, 'سارا احمدی');
    await tester.ensureVisible(manualPayBtn);
    await tester.pump();
    await tester.tap(manualPayBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(fakePay.calls.length, 2);
    expect(fakePay.calls.last['type'], 'telegram');
    expect(fakePay.calls.last['buyerName'], 'سارا احمدی');
    expect(find.textContaining('۶۰۳۷'), findsOneWidget);
    expect(find.text('۴۵٬۳۱۸ تومان'), findsOneWidget);
  });

  test('payment_service sends returnOrigin and checkout_sheet safely closes only its own route', () {
    final svcSrc =
        File('lib/features/commerce/payment_service.dart').readAsStringSync();
    expect(
      RegExp(r"'returnOrigin':\s*AppConfig\.siteBaseUrl").allMatches(svcSrc).length,
      greaterThanOrEqualTo(2),
    );
    final sheetSrc =
        File('lib/features/commerce/checkout_sheet.dart').readAsStringSync();
    expect(sheetSrc.contains('void _closeSelf('), isTrue);
    expect(sheetSrc.contains('finally {'), isTrue);
    expect(sheetSrc.contains('asbWorkOwnershipTickNotifier'), isTrue);
    expect(sheetSrc.contains('asbPendingPaymentTickNotifier'), isTrue);
    final mainSrc = File('lib/main.dart').readAsStringSync();
    expect(mainSrc.contains('_lastPaymentVerifyAt'), isTrue);
  });

  testWidgets('CheckoutSheet presented as a modal auto-closes when BitPay launches in browser',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    const barsChannel = MethodChannel('ir.asbpub.app/system_bars');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(barsChannel, (call) async {
      if (call.method == 'openExternalBrowser') return true;
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(barsChannel, null);
    });

    final fakePay = _ScriptedPaymentService(({
      required String slug,
      required String type,
      String? tier,
      String? buyerName,
    }) async {
      return const PaymentInitResult(
        paymentUrl: 'https://bitpay.ir/payment/gateway-554433-get',
        trackingCode: 'BUY-test-auto-close-1234',
        amount: 50000,
        provider: 'bitpay',
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [paymentServiceProvider.overrideWithValue(fakePay)],
        child: MaterialApp(
          theme: AsbTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showModalBottomSheet<bool>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => const CheckoutSheet(
                    slug: 'test-auto-close',
                    title: 'اثر تستی',
                    price: 50000,
                  ),
                ),
                child: const Text('open_sheet'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open_sheet'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckoutSheet), findsOneWidget);

    final payBtn = find.text('پرداخت');
    await tester.ensureVisible(payBtn);
    await tester.tap(payBtn);
    await tester.pumpAndSettle();

    expect(find.byType(CheckoutSheet), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(pendingPaymentCodeKey('test-auto-close')),
        'BUY-test-auto-close-1234');
  });
}
