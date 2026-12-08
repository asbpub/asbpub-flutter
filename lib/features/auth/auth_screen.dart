import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'auth_provider.dart';

enum _AuthTab { phone, email }

enum _EmailMode { login, signup, forgot }

/// Native Persian authentication view supporting Iranian SMS OTP (6 digits)
/// and Email/Password (login, signup, password reset), connected to Supabase.
class AuthView extends ConsumerStatefulWidget {
  const AuthView({super.key, this.onAuthenticated});

  final VoidCallback? onAuthenticated;

  @override
  ConsumerState<AuthView> createState() => _AuthViewState();
}

class _AuthViewState extends ConsumerState<AuthView> {
  _AuthTab _tab = _AuthTab.phone;
  _EmailMode _emailMode = _EmailMode.login;

  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();

  String? _pendingPhone;
  int _resendSeconds = 0;
  Timer? _resendTimer;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _sendOtp() async {
    final normalized = await ref
        .read(authProvider.notifier)
        .sendPhoneOtp(_phoneController.text);
    if (normalized != null && mounted) {
      setState(() => _pendingPhone = normalized);
      _startResendCooldown();
    }
  }

  Future<void> _verifyOtp() async {
    final phone = _pendingPhone;
    if (phone == null) return;
    final ok = await ref.read(authProvider.notifier).verifyPhoneOtp(
          normalizedPhone: phone,
          code: _otpController.text,
        );
    if (ok && mounted) {
      widget.onAuthenticated?.call();
    }
  }

  Future<void> _submitEmail() async {
    final notifier = ref.read(authProvider.notifier);
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لطفاً ایمیل معتبر وارد کنید.')),
      );
      return;
    }

    if (_emailMode == _EmailMode.forgot) {
      await notifier.resetPassword(email);
      return;
    }

    final password = _passwordController.text;
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('رمز عبور باید دست‌کم ۶ نویسه باشد.')),
      );
      return;
    }

    final ok = _emailMode == _EmailMode.login
        ? await notifier.signInWithEmail(email: email, password: password)
        : await notifier.signUpWithEmail(
            email: email,
            password: password,
            fullName: _nameController.text,
          );
    if (ok && mounted) {
      widget.onAuthenticated?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ورود به نشر اسب',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontFamily: AsbFonts.brand,
                        fontSize: 24,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  'برای هم‌گام‌سازی کتابخانه، برجسته‌ها و خریدها وارد شوید.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.textMuted,
                      ),
                ),
                const SizedBox(height: 18),
                SegmentedButton<_AuthTab>(
                  segments: const [
                    ButtonSegment(
                      value: _AuthTab.phone,
                      label: Text('پیامک'),
                      icon: Icon(Icons.sms_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: _AuthTab.email,
                      label: Text('ایمیل'),
                      icon: Icon(Icons.email_outlined, size: 18),
                    ),
                  ],
                  selected: {_tab},
                  onSelectionChanged: (s) {
                    ref.read(authProvider.notifier).clearMessages();
                    setState(() => _tab = s.first);
                  },
                ),
                const SizedBox(height: 18),
                if (auth.errorMessage != null)
                  _StatusBanner(
                    text: auth.errorMessage!,
                    isError: true,
                  ),
                if (auth.infoMessage != null)
                  _StatusBanner(
                    text: auth.infoMessage!,
                    isError: false,
                  ),
                if (_tab == _AuthTab.phone)
                  _buildPhoneForm(auth)
                else
                  _buildEmailForm(auth),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneForm(AsbAuthState auth) {
    if (_pendingPhone == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'شماره‌ی موبایل',
              hintText: '09123456789',
              prefixIcon: Icon(Icons.phone_android_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: auth.isLoading ? null : _sendOtp,
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: auth.isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('ارسال کد تأیید'),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'کد ۶رقمی ارسال‌شده به ${PersianUtils.toPersianDigits(_pendingPhone!)} را وارد کنید:',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          maxLength: 6,
          style: const TextStyle(
            fontSize: 22,
            letterSpacing: 8,
            fontWeight: FontWeight.w700,
          ),
          decoration: const InputDecoration(
            counterText: '',
            hintText: '------',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: auth.isLoading ? null : _verifyOtp,
          style: FilledButton.styleFrom(
            backgroundColor: AsbColors.ochre,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: auth.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('تأیید و ورود'),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                ref.read(authProvider.notifier).clearMessages();
                setState(() {
                  _pendingPhone = null;
                  _otpController.clear();
                });
              },
              child: const Text('ویرایش شماره'),
            ),
            TextButton(
              onPressed: (_resendSeconds > 0 || auth.isLoading) ? null : _sendOtp,
              child: Text(
                _resendSeconds > 0
                    ? 'ارسال مجدد (${PersianUtils.toPersianDigits(_resendSeconds)})'
                    : 'ارسال مجدد کد',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmailForm(AsbAuthState auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_emailMode == _EmailMode.signup) ...[
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'نام و نام خانوادگی',
              prefixIcon: Icon(Icons.person_outline_rounded),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'ایمیل',
            hintText: 'name@example.com',
            prefixIcon: Icon(Icons.email_outlined),
            border: OutlineInputBorder(),
          ),
        ),
        if (_emailMode != _EmailMode.forgot) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: 'رمز عبور',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
        ],
        const SizedBox(height: 14),
        FilledButton(
          onPressed: auth.isLoading ? null : _submitEmail,
          style: FilledButton.styleFrom(
            backgroundColor: AsbColors.ochre,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: auth.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  switch (_emailMode) {
                    _EmailMode.login => 'ورود',
                    _EmailMode.signup => 'ساخت حساب کاربری',
                    _EmailMode.forgot => 'ارسال پیوند بازیابی',
                  },
                ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                ref.read(authProvider.notifier).clearMessages();
                setState(() {
                  _emailMode = _emailMode == _EmailMode.login
                      ? _EmailMode.signup
                      : _EmailMode.login;
                });
              },
              child: Text(
                _emailMode == _EmailMode.login
                    ? 'حساب ندارید؟ ثبت‌نام'
                    : 'حساب دارید؟ ورود',
              ),
            ),
            if (_emailMode != _EmailMode.forgot)
              TextButton(
                onPressed: () {
                  ref.read(authProvider.notifier).clearMessages();
                  setState(() => _emailMode = _EmailMode.forgot);
                },
                child: const Text('فراموشی رمز عبور'),
              ),
          ],
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.text, required this.isError});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AsbColors.danger : const Color(0xFF2E7D32);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 12.5,
          color: color,
        ),
      ),
    );
  }
}
