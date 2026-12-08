import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/providers/core_providers.dart';

class OwnershipStatus {
  const OwnershipStatus({
    this.owned = false,
    this.accessType,
    this.senderName,
  });

  final bool owned;
  final String? accessType;
  final String? senderName;

  factory OwnershipStatus.fromJson(Map<String, dynamic> json) {
    return OwnershipStatus(
      owned: json['owned'] == true,
      accessType: json['accessType']?.toString(),
      senderName: json['senderName']?.toString(),
    );
  }
}

class PaymentInitResult {
  const PaymentInitResult({
    this.paymentUrl,
    this.trackingCode,
    this.amount,
    this.cardNumber,
    this.cardOwner,
    this.telegramUrl,
    this.paypalEmail,
    this.error,
  });

  final String? paymentUrl;
  final String? trackingCode;
  final int? amount;
  final String? cardNumber;
  final String? cardOwner;
  final String? telegramUrl;
  final String? paypalEmail;
  final String? error;

  factory PaymentInitResult.fromJson(Map<String, dynamic> json) {
    return PaymentInitResult(
      paymentUrl:
          (json['paymentUrl'] ?? json['payment_url'] ?? json['url'])?.toString(),
      trackingCode: (json['trackingCode'] ?? json['orderCode'] ?? json['order_code'])
          ?.toString(),
      amount: json['amount'] is num ? (json['amount'] as num).round() : null,
      cardNumber: json['cardNumber']?.toString(),
      cardOwner: json['cardOwner']?.toString(),
      telegramUrl: json['telegramUrl']?.toString(),
      paypalEmail: json['paypalEmail']?.toString(),
      error: json['error']?.toString(),
    );
  }
}

class GiftLookupResult {
  const GiftLookupResult({
    required this.valid,
    this.code = '',
    this.slug = '',
    this.title = '',
    this.author = '',
    this.translator = '',
    this.senderName = '',
    this.recipientName = '',
    this.message = '',
    this.cardTheme = 'cream',
    this.status = '',
    this.error,
  });

  final bool valid;
  final String code;
  final String slug;
  final String title;
  final String author;
  final String translator;
  final String senderName;
  final String recipientName;
  final String message;
  final String cardTheme;
  final String status;
  final String? error;

  factory GiftLookupResult.fromJson(Map<String, dynamic> json) {
    final gift = json['gift'] is Map<String, dynamic>
        ? json['gift'] as Map<String, dynamic>
        : json;
    return GiftLookupResult(
      valid: json['ok'] == true || gift['content_slug'] != null || gift['slug'] != null,
      code: (gift['code'] ?? json['code'] ?? '').toString(),
      slug: (gift['content_slug'] ?? gift['slug'] ?? '').toString(),
      title: (gift['title'] ?? '').toString(),
      author: (gift['author'] ?? '').toString(),
      translator: (gift['translator'] ?? '').toString(),
      senderName: (gift['sender_name'] ?? gift['senderName'] ?? '').toString(),
      recipientName:
          (gift['recipient_name'] ?? gift['recipientName'] ?? '').toString(),
      message: (gift['message'] ?? gift['gift_message'] ?? '').toString(),
      cardTheme: (gift['card_theme'] ?? gift['cardTheme'] ?? 'cream').toString(),
      status: (gift['status'] ?? '').toString(),
      error: json['error']?.toString(),
    );
  }
}

class PaymentService {
  PaymentService(this._api);

  final AsbApiClient _api;

  Future<OwnershipStatus> checkOwnership(String slug) async {
    final res = await _api.getApi(
      '/payment/owned',
      queryParameters: {'slug': slug},
    );
    return OwnershipStatus.fromJson(res);
  }

  Future<PaymentInitResult> initPayment({
    required String slug,
    required String type, // bitpay | telegram | paypal
    String? tier,
    String? buyerName,
    bool isGift = false,
    String? senderName,
    String? recipientName,
    String? recipientEmail,
    String? giftMessage,
    String? cardTheme,
  }) async {
    final res = await _api.postApi(
      '/payment/init',
      data: {
        'slug': slug,
        'type': type,
        'tier': ?tier,
        if (buyerName != null && buyerName.trim().isNotEmpty)
          'buyerName': buyerName.trim(),
        if (isGift) ...{
          'isGift': true,
          'senderName': senderName ?? '',
          'recipientName': recipientName ?? '',
          'recipientEmail': recipientEmail ?? '',
          'giftMessage': giftMessage ?? '',
          'cardTheme': cardTheme ?? 'cream',
        },
      },
    );
    return PaymentInitResult.fromJson(res);
  }

  Future<Map<String, dynamic>> verifyPayment(String trackingCode) {
    return _api.postApi(
      '/payment/verify',
      data: {'trackingCode': trackingCode},
    );
  }

  Future<Map<String, dynamic>> cancelPayment(String trackingCode) {
    return _api.postApi(
      '/payment/cancel',
      data: {'trackingCode': trackingCode},
    );
  }

  Future<Map<String, dynamic>> initTip({
    required String slug,
    required int amount,
  }) {
    return _api.postApi(
      '/tip/init',
      data: {'slug': slug, 'amount': amount},
    );
  }

  Future<GiftLookupResult> lookupGift(String code) async {
    final res = await _api.getApi(
      '/gift/lookup',
      queryParameters: {'code': code},
    );
    return GiftLookupResult.fromJson(res);
  }

  Future<Map<String, dynamic>> redeemGift(String code) {
    return _api.postApi('/gift/redeem', data: {'code': code});
  }
}

final paymentServiceProvider = Provider<PaymentService>((ref) {
  return PaymentService(ref.watch(apiClientProvider));
});
