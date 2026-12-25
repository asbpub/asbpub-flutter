import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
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

class GiftEligibilityResult {
  const GiftEligibilityResult({this.role = '', this.verified = false});

  /// Empty for regular paid buyers; `'admin'` or `'creator'` when eligible to
  /// issue a free instant gift card without checkout.
  final String role;
  final bool verified;

  bool get eligible => role == 'admin' || role == 'creator';
  bool get isAdmin => role == 'admin';
  bool get isCreator => role == 'creator';
}

class DiscountPreviewResult {
  const DiscountPreviewResult({
    required this.ok,
    this.code = '',
    this.discountType = '',
    this.discountValue = 0,
    this.originalAmount = 0,
    this.discountAmount = 0,
    this.finalAmount = 0,
    this.currency = 'toman',
    this.label = '',
    this.error,
  });

  final bool ok;
  final String code;
  final String discountType;
  final int discountValue;
  final int originalAmount;
  final int discountAmount;
  final int finalAmount;
  final String currency;
  final String label;
  final String? error;

  bool get isEuro => currency == 'eur';
  bool get isFree => ok && finalAmount <= 0;

  static int _asInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  factory DiscountPreviewResult.fromJson(Map<String, dynamic> json) {
    final hasValidFlag = json.containsKey('valid');
    final isValid = hasValidFlag
        ? json['valid'] == true
        : (json['ok'] == true && (json['code'] ?? '').toString().isNotEmpty);
    return DiscountPreviewResult(
      ok: isValid,
      code: (json['code'] ?? '').toString().trim().toUpperCase(),
      discountType: (json['discountType'] ?? '').toString(),
      discountValue: _asInt(json['discountValue']),
      originalAmount: _asInt(json['originalAmount']),
      discountAmount: _asInt(json['discountAmount']),
      finalAmount: _asInt(json['finalAmount']),
      currency: (json['currency'] ?? 'toman').toString(),
      label: (json['label'] ?? '').toString(),
      error: json['error']?.toString(),
    );
  }
}

class PaymentInitResult {
  const PaymentInitResult({
    this.paymentUrl,
    this.trackingCode,
    this.amount,
    this.finalAmount,
    this.amountEur,
    this.provider,
    this.cardNumber,
    this.cardOwner,
    this.telegramUrl,
    this.paypalEmail,
    this.fallback,
    this.fallbackReason,
    this.needsDecision = false,
    this.pendingOrderId,
    this.pendingCode,
    this.pendingProvider,
    this.pendingAmount,
    this.completedInstant = false,
    this.isGift = false,
    this.giftCode,
    this.cardTheme,
    this.recipientName,
    this.recipientEmail,
    this.recipientPhone,
    this.recipientIsMember,
    this.senderName,
    this.giftMessage,
    this.workTitle,
    this.workCreator,
    this.workTranslator,
    this.workCover,
    this.originalAmount,
    this.discountAmount,
    this.discountCode,
    this.statusCode,
    this.networkOrServerError = false,
    this.error,
  });

  final String? paymentUrl;
  final String? trackingCode;
  final int? amount;
  final int? finalAmount;
  final String? amountEur;
  final String? provider;
  final String? cardNumber;
  final String? cardOwner;
  final String? telegramUrl;
  final String? paypalEmail;
  final String? fallback;
  final String? fallbackReason;
  final bool needsDecision;
  final String? pendingOrderId;
  final String? pendingCode;
  final String? pendingProvider;
  final int? pendingAmount;
  final bool completedInstant;
  final bool isGift;
  final String? giftCode;
  final String? cardTheme;
  final String? recipientName;
  final String? recipientEmail;
  final String? recipientPhone;
  final bool? recipientIsMember;
  final String? senderName;
  final String? giftMessage;
  final String? workTitle;
  final String? workCreator;
  final String? workTranslator;
  final String? workCover;
  final int? originalAmount;
  final int? discountAmount;
  final String? discountCode;
  final int? statusCode;
  final bool networkOrServerError;
  final String? error;

  bool get isManualFallback => fallback == 'manual';
  bool get shouldTriggerManualFallback =>
      isManualFallback || networkOrServerError;

  static int? _parseInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  factory PaymentInitResult.fromJson(Map<String, dynamic> json) {
    return PaymentInitResult(
      paymentUrl:
          (json['paymentUrl'] ?? json['payment_url'] ?? json['url'])?.toString(),
      trackingCode: (json['trackingCode'] ?? json['orderCode'] ?? json['order_code'])
          ?.toString(),
      amount: _parseInt(json['amount']),
      finalAmount: _parseInt(json['finalAmount'] ?? json['final_amount']),
      amountEur: json['amountEur']?.toString(),
      provider: json['provider']?.toString(),
      cardNumber: json['cardNumber']?.toString(),
      cardOwner: json['cardOwner']?.toString(),
      telegramUrl: json['telegramUrl']?.toString(),
      paypalEmail: json['paypalEmail']?.toString(),
      fallback: json['fallback']?.toString(),
      fallbackReason: json['reason']?.toString(),
      needsDecision: json['needsDecision'] == true,
      pendingOrderId: json['pendingOrderId']?.toString(),
      pendingCode: json['pendingCode']?.toString(),
      pendingProvider: json['pendingProvider']?.toString(),
      pendingAmount: _parseInt(json['pendingAmount']),
      completedInstant: json['completedInstant'] == true,
      isGift: json['isGift'] == true,
      giftCode: json['giftCode']?.toString(),
      cardTheme: json['cardTheme']?.toString(),
      recipientName: json['recipientName']?.toString(),
      recipientEmail: json['recipientEmail']?.toString(),
      recipientPhone: json['recipientPhone']?.toString(),
      recipientIsMember: json['recipientIsMember'] is bool
          ? json['recipientIsMember'] as bool
          : null,
      senderName: json['senderName']?.toString(),
      giftMessage: json['giftMessage']?.toString(),
      workTitle: json['workTitle']?.toString(),
      workCreator: json['workCreator']?.toString(),
      workTranslator: json['workTranslator']?.toString(),
      workCover: (json['cover'] ?? json['workCover'])?.toString(),
      originalAmount: _parseInt(json['originalAmount']),
      discountAmount: _parseInt(json['discountAmount']),
      discountCode: json['discountCode']?.toString(),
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
    this.cover = '',
    this.senderName = '',
    this.recipientName = '',
    this.message = '',
    this.cardTheme = 'night',
    this.status = '',
    this.error,
  });

  final bool valid;
  final String code;
  final String slug;
  final String title;
  final String author;
  final String translator;
  final String cover;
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
      title: (gift['workTitle'] ?? gift['title'] ?? '').toString(),
      author: (gift['workCreator'] ?? gift['author'] ?? '').toString(),
      translator: (gift['workTranslator'] ?? gift['translator'] ?? '').toString(),
      cover: (gift['cover'] ?? json['cover'] ?? '').toString(),
      senderName: (gift['sender_name'] ?? gift['senderName'] ?? '').toString(),
      recipientName:
          (gift['recipient_name'] ?? gift['recipientName'] ?? '').toString(),
      message: (gift['message'] ?? gift['gift_message'] ?? '').toString(),
      cardTheme: (gift['card_theme'] ?? gift['cardTheme'] ?? 'night').toString(),
      status: (gift['status'] ?? '').toString(),
      error: json['error']?.toString(),
    );
  }
}

class PaymentService {
  PaymentService(this._api);

  final AsbApiClient _api;

  static final RegExp _bitpayGatewayPathRe = RegExp(
    r'^/payment/gateway-(\d{1,20})-get/?$',
  );

  /// Routes direct `bitpay.ir/payment/gateway-<id>-get` URLs through
  /// `https://www.asbpub.ir/api/payment/bitpay/go?id=<id>` so external mobile
  /// browsers send an `https://www.asbpub.ir/` `Referer` header instead of
  /// hitting BitPay's `آدرس ارجاعی نامعتبر!` error when launched from an app.
  static Uri? resolveBitpayLaunchUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host == 'bitpay.ir' || host.endsWith('.bitpay.ir')) {
      final m = _bitpayGatewayPathRe.firstMatch(uri.path);
      if (m != null) {
        return Uri.https(
          'www.asbpub.ir',
          '/api/payment/bitpay/go',
          {'id': m.group(1)!},
        );
      }
    }
    return uri;
  }

  static const MethodChannel _systemBarsChannel =
      MethodChannel('ir.asbpub.app/system_bars');

  /// Validates the buyer full name on manual Card-to-Card / PayPal orders,
  /// matching `16-premium-content-payments.js` (`>= 3` Persian letters without
  /// digits for domestic receipts, `>= 2` letters for PayPal).
  static bool isValidManualBuyerName(String raw, {bool isPaypal = false}) {
    final nameCore = raw
        .trim()
        .replaceAll(RegExp(r'[\s\u200c\u200e\u200f]+'), '');
    if (isPaypal) return nameCore.length >= 2;
    return nameCore.length >= 3 &&
        RegExp(r'^[\u0621-\u06FF]+$').hasMatch(nameCore) &&
        !RegExp(r'[0-9\u0660-\u0669\u06F0-\u06F9]').hasMatch(nameCore);
  }

  /// Launches BitPay via an explicit external browser on Android so App Links on
  /// `www.asbpub.ir` never loop `/api/payment/bitpay/go` back into this app.
  static Future<bool> launchBitpayGateway(String rawUrl) async {
    final uri = resolveBitpayLaunchUri(rawUrl);
    if (uri == null ||
        uri.host == 't.me' ||
        uri.host.endsWith('.t.me')) {
      return false;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final opened = await _systemBarsChannel.invokeMethod<bool>(
          'openExternalBrowser',
          {'url': uri.toString()},
        );
        if (opened == true) return true;
      } catch (_) {}
    }
    try {
      if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) {
        return true;
      }
    } catch (_) {}
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<OwnershipStatus> checkOwnership(String slug) async {
    final res = await _api.getApi(
      '/payment/owned',
      queryParameters: {'slug': slug},
    );
    return OwnershipStatus.fromJson(res);
  }

  Future<DiscountPreviewResult> previewDiscount({
    required String code,
    required String slug,
    String tier = 'standard',
    String lane = 'rial',
    bool isGift = false,
  }) async {
    try {
      final res = await _api.postApi(
        '/discount/preview',
        data: {
          'code': code.trim().toUpperCase(),
          'slug': slug,
          'tier': tier == 'special' ? 'special' : 'base',
          'lane': lane == 'eur' ? 'eur' : 'rial',
          'isGift': isGift,
        },
      );
      return DiscountPreviewResult.fromJson(res);
    } on DioException catch (e) {
      final decoded = _decodeErrorBody(e.response?.data);
      return DiscountPreviewResult(
        ok: false,
        error: decoded?['error']?.toString() ??
            'خطا در بررسی کد تخفیف.',
      );
    } catch (_) {
      return const DiscountPreviewResult(
        ok: false,
        error: 'خطا در بررسی کد تخفیف.',
      );
    }
  }

  Future<PaymentInitResult> initPayment({
    required String slug,
    required String type, // bitpay | telegram | paypal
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
  }) async {
    try {
      final cleanDiscount = discountCode?.trim().toUpperCase() ?? '';
      final res = await _api.postApi(
        '/payment/init',
        data: {
          'slug': slug,
          'type': type,
          'tier': ?tier,
          'returnOrigin': AppConfig.siteBaseUrl,
          if (cleanDiscount.isNotEmpty) 'discountCode': cleanDiscount,
          if (returnTo != null && returnTo.trim().isNotEmpty)
            'returnTo': returnTo.trim(),
          if (buyerName != null && buyerName.trim().isNotEmpty)
            'buyerName': buyerName.trim(),
          if (adoptOrderId != null && adoptOrderId.trim().isNotEmpty)
            'adoptOrderId': adoptOrderId.trim(),
          if (isGift) ...{
            'isGift': true,
            'senderName': senderName ?? '',
            'recipientName': recipientName ?? '',
            'recipientEmail': recipientEmail ?? '',
            'giftMessage': giftMessage ?? '',
            'cardTheme': cardTheme ?? 'night',
          },
        },
      );
      return PaymentInitResult.fromJson(res);
    } on DioException catch (e) {
      final decoded = _decodeErrorBody(e.response?.data);
      final status = e.response?.statusCode;
      return PaymentInitResult(
        statusCode: status,
        networkOrServerError: status == null || status >= 500,
        error: decoded?['error']?.toString() ??
            'خطا در برقراری ارتباط با سرور.',
      );
    } catch (_) {
      return const PaymentInitResult(
        networkOrServerError: true,
        error: 'خطا در برقراری ارتباط با سرور.',
      );
    }
  }

  Future<GiftEligibilityResult> checkGiftEligibility(String slug) async {
    try {
      final res = await _api.getApi(
        '/gift/eligibility',
        queryParameters: {'slug': slug},
      );
      if (res['ok'] == true) {
        return GiftEligibilityResult(
          role: (res['role'] ?? '').toString(),
          verified: true,
        );
      }
      return const GiftEligibilityResult();
    } catch (_) {
      return const GiftEligibilityResult();
    }
  }

  Future<Map<String, dynamic>> issueInstantGift({
    required String slug,
    String? senderName,
    required String recipientName,
    String? recipientEmail,
    String? giftMessage,
    String cardTheme = 'night',
  }) async {
    try {
      return await _api.postApi(
        '/gift/instant',
        data: {
          'slug': slug,
          if (senderName != null && senderName.trim().isNotEmpty)
            'senderName': senderName.trim(),
          'recipientName': recipientName.trim(),
          'recipientEmail': (recipientEmail ?? '').trim(),
          'giftMessage': (giftMessage ?? '').trim(),
          'cardTheme': cardTheme,
        },
      );
    } on DioException catch (e) {
      final decoded = _decodeErrorBody(e.response?.data) ?? {};
      return {
        'ok': false,
        'status': e.response?.statusCode ?? 500,
        if (decoded['error'] != null) 'error': decoded['error'],
        if (decoded['message'] != null) 'message': decoded['message'],
      };
    }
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
    String? name,
    String? note,
    String? returnTo,
  }) async {
    try {
      return await _api.postApi(
        '/tip/init',
        data: {
          'slug': slug,
          'amount': amount,
          'returnOrigin': AppConfig.siteBaseUrl,
          if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          if (returnTo != null && returnTo.trim().isNotEmpty)
            'returnTo': returnTo.trim(),
        },
      );
    } on DioException catch (e) {
      final decoded = _decodeErrorBody(e.response?.data) ?? {};
      return {
        'ok': false,
        'status': e.response?.statusCode ?? 500,
        ...decoded,
      };
    }
  }

  Map<String, dynamic>? _decodeErrorBody(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().startsWith('{')) {
      try {
        final parsed = jsonDecode(data);
        if (parsed is Map<String, dynamic>) return parsed;
      } catch (_) {}
    }
    return null;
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
