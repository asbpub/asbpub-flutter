import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/database/app_database.dart';
import '../../core/network/api_client.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/utils/persian_utils.dart';
import '../auth/auth_provider.dart';

const _ordersCachePrefix = 'asb_profile_orders_v1_';
const _newsletterCachePrefix = 'asb_profile_newsletter_v1_';
const _notifEnabledKey = 'asb_notifications_enabled';
const _notifPrefsKey = 'asb_notif_prefs_v1';

class UserOrderRecord {
  const UserOrderRecord({
    required this.orderCode,
    required this.status,
    required this.totalAmount,
    required this.provider,
    required this.createdAt,
    this.isGift = false,
    this.slug = '',
    this.slugs = const [],
  });

  final String orderCode;
  final String status;
  final int totalAmount;
  final String provider;
  final String createdAt;
  final bool isGift;
  final String slug;
  final List<String> slugs;

  static final RegExp _freeIssuerPrefixRe =
      RegExp(r'^(ADMIN|CREATOR)-', caseSensitive: false);

  /// True for $0 admin/creator gift issuances that belong in the Gifts card,
  /// never in the user's financial Transactions card.
  static bool isFreeIssuerGiftRow(Map<String, dynamic> row) {
    final provider = (row['provider'] ?? '').toString().trim().toLowerCase();
    if (provider == 'admin' || provider == 'creator') return true;
    final amount = row['total_amount'] is num
        ? (row['total_amount'] as num).round()
        : int.tryParse((row['total_amount'] ?? '').toString()) ?? -1;
    final isGift = row['is_gift'] == true;
    final code = (row['order_code'] ?? '').toString().trim();
    return amount == 0 && (isGift || _freeIssuerPrefixRe.hasMatch(code));
  }

  bool get isFreeIssuerGift => isFreeIssuerGiftRow({
        'provider': provider,
        'total_amount': totalAmount,
        'is_gift': isGift,
        'order_code': orderCode,
      });

  String get groupKey {
    final s = status.toLowerCase();
    if (s == 'completed' || s == 'approved' || s == 'paid') return 'completed';
    if (s == 'failed' || s == 'cancelled' || s == 'canceled' || s == 'expired' || s == 'rejected') {
      return 'closed';
    }
    return 'pending';
  }

  String get statusLabel => switch (status.toLowerCase()) {
        'completed' || 'approved' || 'paid' => 'پرداخت موفق',
        'pending' || 'pending_payment' => 'در انتظار پرداخت',
        'expired' => 'پایان مهلت پرداخت',
        'cancelled' || 'canceled' => 'انصراف خریدار',
        'rejected' || 'failed' => 'پرداخت ناموفق',
        _ => status,
      };

  Map<String, dynamic> toJson() => {
        'order_code': orderCode,
        'status': status,
        'total_amount': totalAmount,
        'provider': provider,
        'is_gift': isGift,
        'created_at': createdAt,
        'slugs': slugs,
      };

  factory UserOrderRecord.fromJson(Map<String, dynamic> json) {
    final parsedSlugs = <String>[];
    final items = json['order_items'];
    if (items is List) {
      for (final item in items.whereType<Map>()) {
        final s = normalizeWorkSlug((item['content_slug'] ?? '').toString());
        if (s.isNotEmpty) parsedSlugs.add(s);
      }
    } else if (json['slugs'] is List) {
      for (final item in (json['slugs'] as List)) {
        final s = normalizeWorkSlug(item.toString());
        if (s.isNotEmpty) parsedSlugs.add(s);
      }
    }
    return UserOrderRecord(
      orderCode: (json['order_code'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      totalAmount: json['total_amount'] is num
          ? (json['total_amount'] as num).round()
          : 0,
      provider: (json['provider'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      isGift: json['is_gift'] == true,
      slug: parsedSlugs.firstOrNull ?? '',
      slugs: parsedSlugs,
    );
  }
}

class NotificationPrefs {
  const NotificationPrefs({
    this.enabled = false,
    this.newWorks = true,
    this.comments = true,
    this.news = true,
    this.preorder = true,
  });

  final bool enabled;
  final bool newWorks;
  final bool comments;
  final bool news;
  final bool preorder;

  int get enabledKindsCount =>
      (newWorks ? 1 : 0) +
      (comments ? 1 : 0) +
      (news ? 1 : 0) +
      (preorder ? 1 : 0);

  NotificationPrefs copyWith({
    bool? enabled,
    bool? newWorks,
    bool? comments,
    bool? news,
    bool? preorder,
  }) =>
      NotificationPrefs(
        enabled: enabled ?? this.enabled,
        newWorks: newWorks ?? this.newWorks,
        comments: comments ?? this.comments,
        news: news ?? this.news,
        preorder: preorder ?? this.preorder,
      );

  Map<String, dynamic> toJson() => {
        'newWorks': newWorks,
        'comments': comments,
        'news': news,
        'preorder': preorder,
      };

  factory NotificationPrefs.fromJson(Map<String, dynamic> json, bool enabled) =>
      NotificationPrefs(
        enabled: enabled,
        newWorks: json['newWorks'] != false,
        comments: json['comments'] != false,
        news: json['news'] != false,
        preorder: json['preorder'] != false,
      );
}

class ProfileService {
  ProfileService({
    required this.api,
    required this.supabase,
    this.db,
    this.onBeforeSignOut,
  });

  final AsbApiClient api;
  final SupabaseClient? supabase;
  final AsbDatabase? db;
  final Future<void> Function()? onBeforeSignOut;

  Future<bool> updateDisplayName(String fullName) async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return false;
    final clean = fullName.trim();
    await client.auth.updateUser(UserAttributes(data: {'full_name': clean}));
    try {
      await client.from('profiles').update({'full_name': clean}).eq('id', user.id);
    } catch (_) {}
    return true;
  }

  String _translateProfileAuthError(String msg, {required String fallback}) {
    final m = msg.toLowerCase();
    if (m.contains('email_domain_not_allowed') ||
        (m.contains('domain') && m.contains('allow'))) {
      return kEmailAllowlistError;
    }
    if (m.contains('already registered') ||
        m.contains('already exists') ||
        m.contains('duplicate')) {
      return 'این ایمیل یا شماره پیش‌تر برای حساب دیگری ثبت شده‌است.';
    }
    if (m.contains('rate limit') || m.contains('too many') || m.contains('429')) {
      return 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
    }
    if (m.contains('expired') ||
        m.contains('invalid') ||
        m.contains('otp') ||
        m.contains('token')) {
      return 'کد واردشده نامعتبر یا منقضی شده‌است.';
    }
    if (m.contains('fetch') || m.contains('network') || m.contains('socket')) {
      return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
    }
    return fallback;
  }

  Future<String?> requestEmailChange(String email) async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return 'ابتدا وارد حساب شوید.';
    final clean = email.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(clean)) {
      return 'نشانی ایمیل معتبر نیست.';
    }
    if (!AsbEmailAllowlist.isAllowed(clean)) {
      return kEmailAllowlistError;
    }
    if ((user.email ?? '').toLowerCase() == clean.toLowerCase()) {
      return 'این نشانی همین الان روی حساب شما ثبت است.';
    }
    try {
      await api.postApi('/newsletter/prepare-email-change').catchError((_) => <String, dynamic>{});
      await client.auth.updateUser(UserAttributes(email: clean));
      return null;
    } on AuthException catch (e) {
      return _translateProfileAuthError(
        e.message,
        fallback: 'ارسال کد تأیید ایمیل انجام نشد.',
      );
    } catch (_) {
      return 'ارسال کد تأیید ایمیل انجام نشد.';
    }
  }

  Future<String?> verifyEmailChange(String email, String code) async {
    final client = supabase;
    if (client == null) return 'ارتباط با سرور برقرار نیست.';
    final cleanCode = PersianUtils.toLatinDigits(code).trim();
    try {
      await client.auth.verifyOTP(
        email: email.trim(),
        token: cleanCode,
        type: OtpType.emailChange,
      );
      await api.postApi('/newsletter/finish-email-change').catchError((_) => <String, dynamic>{});
      return null;
    } on AuthException catch (e) {
      return _translateProfileAuthError(
        e.message,
        fallback: 'کد واردشده نامعتبر یا منقضی شده‌است.',
      );
    } catch (_) {
      return 'کد واردشده نامعتبر یا منقضی شده است.';
    }
  }

  Future<({String? normalizedPhone, String? error})> requestPhoneChange(
    String rawPhone,
  ) async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      return (normalizedPhone: null, error: 'ابتدا وارد حساب شوید.');
    }
    final normalized = PersianUtils.normalizeIranPhone(rawPhone);
    if (normalized == null) {
      return (normalizedPhone: null, error: 'شماره‌ی همراه معتبر نیست.');
    }
    if (PersianUtils.normalizeIranPhone(user.phone ?? '') == normalized) {
      return (normalizedPhone: null, error: 'این شماره همین الان ثبت است.');
    }
    try {
      await client.auth.updateUser(UserAttributes(phone: normalized));
      return (normalizedPhone: normalized, error: null);
    } on AuthException catch (e) {
      return (
        normalizedPhone: null,
        error: _translateProfileAuthError(
          e.message,
          fallback: 'ارسال پیامک تأیید انجام نشد.',
        ),
      );
    } catch (_) {
      return (normalizedPhone: null, error: 'ارسال پیامک تأیید انجام نشد.');
    }
  }

  Future<String?> verifyPhoneChange(String normalizedPhone, String code) async {
    final client = supabase;
    if (client == null) return 'ارتباط با سرور برقرار نیست.';
    final cleanCode = PersianUtils.toLatinDigits(code).trim();
    try {
      await client.auth.verifyOTP(
        phone: normalizedPhone,
        token: cleanCode,
        type: OtpType.phoneChange,
      );
      return null;
    } on AuthException catch (e) {
      return _translateProfileAuthError(
        e.message,
        fallback: 'کد واردشده نامعتبر یا منقضی شده‌است.',
      );
    } catch (_) {
      return 'کد واردشده نامعتبر یا منقضی شده است.';
    }
  }

  Future<bool> deleteOwnAccount() async {
    final client = supabase;
    if (client == null || client.auth.currentUser == null) return false;
    try {
      await onBeforeSignOut?.call();
    } catch (_) {}
    await client.rpc('delete_own_account');
    await clearLocalAccountCaches(db);
    await client.auth.signOut();
    return true;
  }

  Future<List<UserOrderRecord>> fetchOrders() async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) return const [];

    SharedPreferences? prefs;
    List<UserOrderRecord> cached = const [];
    try {
      prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_ordersCachePrefix${user.id}');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          cached = decoded
              .whereType<Map<String, dynamic>>()
              .map(UserOrderRecord.fromJson)
              .where((o) => !o.isFreeIssuerGift)
              .toList(growable: false);
        }
      }
    } catch (_) {}

    try {
      final rows = await client
          .from('orders')
          .select(
            'order_code,status,total_amount,provider,is_gift,created_at,order_items(content_slug)',
          )
          .eq('user_id', user.id)
          .order('created_at', ascending: false)
          .timeout(const Duration(seconds: 3));
      final parsed = (rows as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(UserOrderRecord.fromJson)
          .where((o) => !o.isFreeIssuerGift)
          .toList(growable: false);
      try {
        await prefs?.setString(
          '$_ordersCachePrefix${user.id}',
          jsonEncode([for (final o in parsed) o.toJson()]),
        );
      } catch (_) {}
      return parsed;
    } catch (_) {
      return cached;
    }
  }

  Future<bool> verifyPendingOrder(String trackingCode) async {
    try {
      final res = await api.postApi(
        '/payment/verify',
        data: {'trackingCode': trackingCode},
      );
      return res['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> cancelPendingOrder(String trackingCode) async {
    try {
      final res = await api.postApi(
        '/payment/cancel',
        data: {'trackingCode': trackingCode},
      );
      return res['success'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> fetchNewsletterStatus() async {
    final user = supabase?.auth.currentUser;
    final uid = user?.id ?? '';
    SharedPreferences? prefs;
    bool? cached;
    if (uid.isNotEmpty) {
      try {
        prefs = await SharedPreferences.getInstance();
        if (prefs.containsKey('$_newsletterCachePrefix$uid')) {
          cached = prefs.getBool('$_newsletterCachePrefix$uid');
        }
      } catch (_) {}
    }

    if ((user?.email ?? '').isEmpty) return false;
    try {
      final res = await api
          .getApi('/newsletter/status')
          .timeout(const Duration(seconds: 3));
      final sub = res['subscribed'] == true;
      if (uid.isNotEmpty) {
        await prefs?.setBool('$_newsletterCachePrefix$uid', sub);
      }
      return sub;
    } catch (_) {
      return cached ?? false;
    }
  }

  Future<bool> toggleNewsletter(bool subscribe) async {
    final user = supabase?.auth.currentUser;
    final uid = user?.id ?? '';
    final res = await api.postApi(
      '/newsletter/toggle',
      data: {'subscribe': subscribe},
    );
    final next = res['subscribed'] == true;
    if (uid.isNotEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('$_newsletterCachePrefix$uid', next);
      } catch (_) {}
    }
    return next;
  }

  Future<NotificationPrefs> loadNotificationPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool(_notifEnabledKey) ?? false;
      final raw = prefs.getString(_notifPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return NotificationPrefs.fromJson(decoded, enabled);
        }
      }
      return NotificationPrefs(enabled: enabled);
    } catch (_) {
      return const NotificationPrefs();
    }
  }

  Future<void> saveNotificationPrefs(NotificationPrefs value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_notifEnabledKey, value.enabled);
      await prefs.setString(_notifPrefsKey, jsonEncode(value.toJson()));
    } catch (_) {}
  }
}

final profileServiceProvider = Provider<ProfileService>((ref) {
  return ProfileService(
    api: ref.watch(apiClientProvider),
    supabase: ref.watch(supabaseClientProvider),
    db: ref.watch(appDatabaseProvider),
    onBeforeSignOut: () async {
      await ref
          .read(pushNotificationServiceProvider)
          .unsubscribe(silent: true)
          .timeout(const Duration(seconds: 2));
    },
  );
});

final profileOrdersProvider = FutureProvider<List<UserOrderRecord>>((ref) async {
  ref.watch(authProvider.select((a) => a.user?.id));
  return ref.read(profileServiceProvider).fetchOrders();
});

final profileNewsletterProvider = FutureProvider<bool>((ref) async {
  ref.watch(authProvider.select((a) => a.user?.id));
  return ref.read(profileServiceProvider).fetchNewsletterStatus();
});
