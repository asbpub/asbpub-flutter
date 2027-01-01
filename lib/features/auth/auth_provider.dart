import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/database/app_database.dart';
import '../../core/network/asb_paid_content_cache.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/active_devices_service.dart';
import '../../core/services/push_notification_service.dart';
import '../../core/utils/persian_utils.dart';
import '../reader/reader_sync_service.dart';

const String kLastSignedInUserIdKey = 'asb_last_signed_in_uid_v1';

/// In-memory session cache for admin and per-work gift-role eligibility so
/// checkout sheets render immediately on frame 0 without flashing paid tiers.
abstract final class AsbRoleCache {
  static final Map<String, bool> _adminByUid = <String, bool>{};
  static final Map<String, String> _giftRoleByKey = <String, String>{};

  static bool isKnownAdmin(String? uid) =>
      uid != null && uid.isNotEmpty && _adminByUid[uid] == true;

  static void setKnownAdmin(String uid, bool isAdmin) {
    if (uid.isEmpty) return;
    _adminByUid[uid] = isAdmin;
  }

  static String knownGiftRole(String? uid, String slug) {
    if (uid == null || uid.isEmpty || slug.isEmpty) return '';
    return _giftRoleByKey['$uid:$slug'] ?? '';
  }

  static void setKnownGiftRole(String uid, String slug, String role) {
    if (uid.isEmpty || slug.isEmpty) return;
    _giftRoleByKey['$uid:$slug'] = role;
  }

  static void clear() {
    _adminByUid.clear();
    _giftRoleByKey.clear();
  }
}

/// Clears all local user-owned tables and SharedPreferences entries when
/// signing out, deleting an account, or switching accounts.
Future<void> clearLocalAccountCaches(AsbDatabase? db) async {
  AsbRoleCache.clear();
  ReaderSyncService.clearPrewarmCache();
  if (db != null) {
    try {
      await db.clearUserData();
    } catch (_) {}
  }
  try {
    await AsbPaidContentCache.clearAll();
  } catch (_) {}
  try {
    final prefs = await SharedPreferences.getInstance();
    const fixedKeys = <String>[
      'asb_custom_shelves_v1',
      'asb_saved_works_v1',
      'asb_liked_works',
      'asb_welcomed',
      'asb_pending_payment_last_slug',
      'asb_push_view',
      'asb_notifications_enabled',
      'asb_notif_prefs_v1',
      'asb_offline_opted_out_slugs',
      'asb_push_device_token',
      'asb_app_push_auto',
      'asb_push_user_opted_out',
      kLastSignedInUserIdKey,
    ];
    for (final k in fixedKeys) {
      await prefs.remove(k);
    }
    final dynamicKeys = prefs
        .getKeys()
        .where(
          (k) =>
              k.startsWith('asb_pending_payment_') ||
              k.startsWith('asb_profile_orders_v1_') ||
              k.startsWith('asb_profile_newsletter_v1_') ||
              k.startsWith('asb_lib_snapshot_v1_') ||
              k.startsWith('asb_pending_gift_order_') ||
              k.startsWith('asb_owned_slugs_v1_') ||
              k.startsWith('asb_owned_access_types_v1_') ||
              k.startsWith('asb_is_admin_v1_') ||
              k.startsWith('asb_cloud_progress_v1_'),
        )
        .toList(growable: false);
    for (final k in dynamicKeys) {
      await prefs.remove(k);
    }
  } catch (_) {}
}

class AsbAuthState {
  const AsbAuthState({
    this.user,
    this.isLoading = false,
    this.errorMessage,
    this.infoMessage,
  });

  final User? user;
  final bool isLoading;
  final String? errorMessage;
  final String? infoMessage;

  bool get isLoggedIn => user != null;

  String get displayName {
    final meta = user?.userMetadata;
    final full = (meta?['full_name'] ?? meta?['name'] ?? meta?['first_name'] ?? '')
        .toString()
        .trim();
    if (full.isNotEmpty) return full;
    final email = user?.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    final phone = user?.phone ?? '';
    if (phone.isNotEmpty) {
      return PersianUtils.toPersianDigits(PersianUtils.toLocalIranPhone(phone));
    }
    return 'حساب من';
  }

  String get shortTabLabel {
    if (!isLoggedIn) return 'ورود';
    final first = displayName.split(RegExp(r'\s+')).first;
    return first.length > 10 ? 'حساب من' : first;
  }

  AsbAuthState copyWith({
    User? user,
    bool clearUser = false,
    bool? isLoading,
    String? errorMessage,
    String? infoMessage,
    bool clearMessages = false,
  }) {
    return AsbAuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearMessages ? null : (errorMessage ?? this.errorMessage),
      infoMessage: clearMessages ? null : (infoMessage ?? this.infoMessage),
    );
  }
}

class AuthNotifier extends Notifier<AsbAuthState> {
  StreamSubscription<AuthState>? _sub;

  @override
  AsbAuthState build() {
    final client = ref.watch(supabaseClientProvider);
    _sub?.cancel();
    if (client != null) {
      _sub = client.auth.onAuthStateChange.listen((event) {
        final u = event.session?.user;
        state = state.copyWith(
          user: u,
          clearUser: u == null,
          isLoading: false,
        );
      });
      ref.onDispose(() => _sub?.cancel());
      return AsbAuthState(user: client.auth.currentUser);
    }
    return const AsbAuthState();
  }

  SupabaseClient? get _client => ref.read(supabaseClientProvider);

  void clearMessages() {
    state = state.copyWith(clearMessages: true);
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      final res = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      state = state.copyWith(user: res.user, isLoading: false);
      return res.user != null;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateAuthException(e),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'خطا در ورود. دوباره تلاش کنید.',
      );
      return false;
    }
  }

  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      final res = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: fullName.trim().isNotEmpty ? {'full_name': fullName.trim()} : null,
      );
      state = state.copyWith(
        user: res.user,
        isLoading: false,
        infoMessage: res.session == null
            ? 'پیوند تأیید به ایمیل شما ارسال شد.'
            : null,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateAuthException(e),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'خطا در ثبت‌نام. دوباره تلاش کنید.',
      );
      return false;
    }
  }

  Future<bool> resetPassword(String email) async {
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      await client.auth.resetPasswordForEmail(
        email.trim(),
        redirectTo: 'https://www.asbpub.org/profile',
      );
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'پیوند بازیابی رمز عبور به ایمیل شما ارسال شد.',
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateAuthException(e),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'ارسال ایمیل بازیابی ناموفق بود.',
      );
      return false;
    }
  }

  Future<bool> sendEmailOtp({
    required String email,
    required String captchaToken,
  }) async {
    final trimmed = email.trim();
    final valid = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(trimmed);
    if (!valid) {
      state = state.copyWith(
        errorMessage: 'نشانی ایمیل معتبر نیست. لطفاً دوباره بررسی و وارد کنید.',
      );
      return false;
    }
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      await _retryOnceOnGatewayGlitch(
        () => client.auth.signInWithOtp(
          email: trimmed,
          captchaToken: captchaToken,
        ),
      );
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'کد تأیید شش‌رقمی به ایمیلتان ارسال شد.',
      );
      return true;
    } on AuthException catch (e) {
      debugPrint(
        '[AsbAuth] sendEmailOtp AuthException: status=${e.statusCode} code=${e.code} ${e.message}',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateAuthException(e),
      );
      return false;
    } catch (e) {
      debugPrint('[AsbAuth] sendEmailOtp unexpected error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.',
      );
      return false;
    }
  }

  Future<bool> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    final latinCode = PersianUtils.toLatinDigits(code).trim();
    if (latinCode.length != 6) {
      state = state.copyWith(
        errorMessage: 'کد شش‌رقمی است. لطفاً تمام خانه‌ها را پُر کنید.',
      );
      return false;
    }
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      final res = await client.auth.verifyOTP(
        email: email.trim(),
        token: latinCode,
        type: OtpType.email,
      );
      state = state.copyWith(
        user: res.user,
        isLoading: false,
        infoMessage: res.user != null ? 'با موفقیت وارد شدید.' : null,
      );
      return res.user != null;
    } on AuthException catch (e) {
      debugPrint(
        '[AsbAuth] verifyEmailOtp AuthException: status=${e.statusCode} code=${e.code} ${e.message}',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateOtpVerifyException(e),
      );
      return false;
    } catch (e) {
      debugPrint('[AsbAuth] verifyEmailOtp unexpected error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.',
      );
      return false;
    }
  }

  Future<String?> sendPhoneOtp(
    String rawPhone, {
    String? captchaToken,
  }) async {
    final normalized = PersianUtils.normalizeIranPhone(rawPhone);
    if (normalized == null) {
      state = state.copyWith(
        errorMessage:
            'شماره‌ی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.',
      );
      return null;
    }
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return null;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      await _retryOnceOnGatewayGlitch(
        () => client.auth.signInWithOtp(
          phone: normalized,
          captchaToken: captchaToken,
        ),
      );
      final formatted = PersianUtils.toPersianDigits(
        PersianUtils.toLocalIranPhone(normalized),
      );
      state = state.copyWith(
        isLoading: false,
        infoMessage:
            'کد شش‌رقمی به \u2066$formatted\u2069 پیامک شد. لطفاً آن را وارد کنید.',
      );
      return normalized;
    } on AuthException catch (e) {
      debugPrint(
        '[AsbAuth] sendPhoneOtp AuthException: status=${e.statusCode} code=${e.code} ${e.message}',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateAuthException(e),
      );
      return null;
    } catch (e) {
      debugPrint('[AsbAuth] sendPhoneOtp unexpected error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'ارسال کد انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.',
      );
      return null;
    }
  }

  Future<bool> verifyPhoneOtp({
    required String normalizedPhone,
    required String code,
  }) async {
    final latinCode = PersianUtils.toLatinDigits(code).trim();
    if (latinCode.length != 6) {
      state = state.copyWith(errorMessage: 'کد تأیید باید ۶ رقم باشد.');
      return false;
    }
    final client = _client;
    if (client == null) {
      state = state.copyWith(errorMessage: 'اتصال به سرور برقرار نیست.');
      return false;
    }
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      final res = await client.auth.verifyOTP(
        phone: normalizedPhone,
        token: latinCode,
        type: OtpType.sms,
      );
      state = state.copyWith(user: res.user, isLoading: false);
      return res.user != null;
    } on AuthException catch (e) {
      debugPrint(
        '[AsbAuth] verifyPhoneOtp AuthException: status=${e.statusCode} code=${e.code} ${e.message}',
      );
      state = state.copyWith(
        isLoading: false,
        errorMessage: translateOtpVerifyException(e),
      );
      return false;
    } catch (e) {
      debugPrint('[AsbAuth] verifyPhoneOtp unexpected error: $e');
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.',
      );
      return false;
    }
  }

  Future<void> signOut({bool unregisterDevice = true}) async {
    final client = _client;
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      await ref
          .read(pushNotificationServiceProvider)
          .unsubscribe(silent: true)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (unregisterDevice) {
      try {
        await ref
            .read(activeDevicesServiceProvider)
            .unregisterCurrentDevice()
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    try {
      await client?.auth.signOut(scope: SignOutScope.local);
    } finally {
      await clearLocalAccountCaches(ref.read(appDatabaseProvider));
      state = const AsbAuthState();
    }
  }

  Future<void> _retryOnceOnGatewayGlitch(Future<void> Function() action) async {
    try {
      await action();
    } on AuthRetryableFetchException {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await action();
    }
  }
}

/// Maps Supabase [AuthException] errors (status code, error code, and message)
/// to Persian user-facing copy when sending an OTP or signing in.
@visibleForTesting
String translateAuthException(AuthException e) {
  final status = (e.statusCode ?? '').trim();
  if (e is AuthRetryableFetchException) {
    if (status == '502' || status == '503' || status == '504') {
      return 'ارتباط با سرور موقتاً با اختلال روبه‌رو شد. لطفاً لحظاتی بعد دوباره تلاش کنید.';
    }
    return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
  }
  final code = (e.code ?? '').toLowerCase();
  final m = e.message.toLowerCase();
  if ((m.contains('phone') && m.contains('disabled')) ||
      (m.contains('sms') && m.contains('disabled')) ||
      code.contains('phone_provider_disabled')) {
    return 'سامانه‌ی پیامک در دسترس نیست. لطفاً از طریق ایمیل وارد شوید.';
  }
  if (code.contains('captcha') ||
      m.contains('captcha') ||
      m.contains('turnstile')) {
    return 'تأیید امنیتی ناموفق بود. لطفاً دوباره تلاش کنید.';
  }
  if (status == '429' ||
      code.contains('rate_limit') ||
      code.contains('too_many') ||
      m.contains('rate limit') ||
      m.contains('too many') ||
      m.contains('429') ||
      m.contains('only request this after') ||
      m.contains('security purposes')) {
    return 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
  }
  if (code.contains('expired') ||
      m.contains('expired') ||
      (m.contains('invalid') && m.contains('otp'))) {
    return 'کد واردشده نامعتبر یا منقضی شده‌است.';
  }
  if (code.contains('email_domain_not_allowed') ||
      m.contains('email_domain_not_allowed') ||
      (m.contains('domain') && m.contains('allow'))) {
    return kEmailAllowlistError;
  }
  if (m.contains('already registered') || m.contains('already exists')) {
    return 'این نشانی پیش‌تر ثبت شده است.';
  }
  if (m.contains('fetch') ||
      m.contains('network') ||
      m.contains('socket') ||
      m.contains('timeout') ||
      m.contains('handshake') ||
      m.contains('connection')) {
    return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
  }
  return 'ارسال کد انجام نشد. لطفاً کمی بعد دوباره تلاش کنید.';
}

/// Maps Supabase [AuthException] errors during OTP verification to Persian copy.
@visibleForTesting
String translateOtpVerifyException(AuthException e) {
  final status = (e.statusCode ?? '').trim();
  if (e is AuthRetryableFetchException) {
    if (status == '502' || status == '503' || status == '504') {
      return 'ارتباط با سرور موقتاً با اختلال روبه‌رو شد. لطفاً لحظاتی بعد دوباره تلاش کنید.';
    }
    return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
  }
  final code = (e.code ?? '').toLowerCase();
  final m = e.message.toLowerCase();
  if (status == '429' ||
      code.contains('rate_limit') ||
      code.contains('too_many') ||
      m.contains('rate limit') ||
      m.contains('too many') ||
      m.contains('429')) {
    return 'تعداد درخواست‌ها بیش از حد مجاز است. لطفاً کمی بعد دوباره تلاش کنید.';
  }
  if (code.contains('expired') ||
      code.contains('invalid') ||
      m.contains('expired') ||
      m.contains('invalid') ||
      m.contains('otp') ||
      m.contains('token')) {
    return 'کد واردشده نامعتبر یا منقضی شده‌است.';
  }
  if (m.contains('fetch') ||
      m.contains('network') ||
      m.contains('socket') ||
      m.contains('timeout') ||
      m.contains('handshake') ||
      m.contains('connection')) {
    return 'ارتباط با سرور برقرار نشد. لطفاً اتصال اینترنت خود را بررسی کنید.';
  }
  return 'بررسی کد با خطا مواجه شد. لطفاً دوباره تلاش کنید.';
}

final authProvider = NotifierProvider<AuthNotifier, AsbAuthState>(
  AuthNotifier.new,
);
