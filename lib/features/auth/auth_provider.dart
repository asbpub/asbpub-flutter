import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/providers/core_providers.dart';
import '../../core/utils/persian_utils.dart';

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
    if (phone.isNotEmpty) return PersianUtils.toPersianDigits(phone);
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
        errorMessage: _translateAuthError(e.message),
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
        errorMessage: _translateAuthError(e.message),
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
        redirectTo: 'https://www.asbpub.ir/profile',
      );
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'پیوند بازیابی رمز عبور به ایمیل شما ارسال شد.',
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _translateAuthError(e.message),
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

  Future<String?> sendPhoneOtp(String rawPhone) async {
    final normalized = PersianUtils.normalizeIranPhone(rawPhone);
    if (normalized == null) {
      state = state.copyWith(
        errorMessage: 'شماره‌ی موبایل معتبر نیست (مثال: ۰۹۱۲۳۴۵۶۷۸۹).',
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
      await client.auth.signInWithOtp(phone: normalized);
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'کد تأیید ۶رقمی پیامک شد.',
      );
      return normalized;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _translateAuthError(e.message),
      );
      return null;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'ارسال پیامک ناموفق بود. چند لحظه بعد دوباره تلاش کنید.',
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
      state = state.copyWith(
        isLoading: false,
        errorMessage: _translateAuthError(e.message),
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'کد واردشده نادرست یا منقضی شده است.',
      );
      return false;
    }
  }

  Future<void> signOut() async {
    final client = _client;
    state = state.copyWith(isLoading: true, clearMessages: true);
    try {
      await client?.auth.signOut();
    } finally {
      state = const AsbAuthState();
    }
  }

  String _translateAuthError(String msg) {
    final m = msg.toLowerCase();
    if (m.contains('invalid login credentials')) {
      return 'ایمیل یا رمز عبور نادرست است.';
    }
    if (m.contains('already registered') || m.contains('already exists')) {
      return 'این ایمیل پیش‌تر ثبت شده است.';
    }
    if (m.contains('expired') || m.contains('invalid') && m.contains('otp')) {
      return 'کد تأیید نادرست یا منقضی شده است.';
    }
    if (m.contains('rate limit') || m.contains('too many')) {
      return 'تعداد درخواست‌ها زیاد است؛ کمی بعد دوباره تلاش کنید.';
    }
    return msg;
  }
}

final authProvider = NotifierProvider<AuthNotifier, AsbAuthState>(
  AuthNotifier.new,
);
