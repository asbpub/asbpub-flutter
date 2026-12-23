import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/persian_input_formatters.dart';
import 'auth_provider.dart';
import 'turnstile_service.dart';
import 'windows_turnstile_box.dart';

enum AsbAuthChannel { email, phone }

/// Opens the 1:1 site authentication dialog (`_footer.html:338-391`,
/// `17-magazine-auth.css`, `34-phone-login.css`, `33-prelaunch-otp.css`).
Future<bool> showAsbAuthModal(
  BuildContext context, {
  String? title,
  String? description,
  ThemeData? themeOverride,
}) async {
  AsbAuthModalBox.isOpen.value = true;
  try {
    final res = await showGeneralDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierLabel: 'بستن',
      barrierColor: Colors.black.withValues(alpha: 0.55),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, _, _) {
        final modal = SizedBox.expand(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: Builder(
              builder: (_) {
                final inner = SafeArea(
                  top: true,
                  bottom: false,
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        MediaQuery.viewInsetsOf(ctx).bottom + 16,
                      ),
                      child: AsbAuthModalBox(
                        title: title,
                        description: description,
                      ),
                    ),
                  ),
                );
                return isDesktopNative
                    ? inner
                    : BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                        child: inner,
                      );
              },
            ),
          ),
        );
        return themeOverride != null
            ? Theme(data: themeOverride, child: modal)
            : modal;
      },
      transitionBuilder: (ctx, anim, _, child) {
        final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
    return res == true;
  } finally {
    AsbAuthModalBox.isOpen.value = false;
  }
}

class AsbAuthModalBox extends ConsumerStatefulWidget {
  const AsbAuthModalBox({
    super.key,
    this.title,
    this.description,
  });

  static final ValueNotifier<bool> isOpen = ValueNotifier<bool>(false);

  final String? title;
  final String? description;

  @override
  ConsumerState<AsbAuthModalBox> createState() => _AsbAuthModalBoxState();
}

class _AsbAuthModalBoxState extends ConsumerState<AsbAuthModalBox> {
  static const String _kPhoneNotice =
      'اگر پیش‌تر با ایمیل عضو شده‌اید، از بخش ایمیل وارد شوید. ورود با شماره‌ی همراه، حساب کاربری مجزایی می‌سازد.';
  static const MethodChannel _smsOtpChannel =
      MethodChannel('ir.asbpub.app/sms_otp');

  AsbAuthChannel _channel = AsbAuthChannel.email;
  bool _onCodeStep = false;
  bool _waitingToken = false;
  bool _sending = false;
  bool _verifying = false;
  TurnstileController? _turnstileCtrl;

  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _otpFocus = FocusNode();

  String _targetEmail = '';
  String _targetPhoneNormalized = '';
  String _statusMsg = '';
  bool _statusIsSuccess = false;
  bool _statusIsError = false;

  int _resendSeconds = 0;
  Timer? _resendTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _turnstileCtrl = ref.read(turnstileControllerProvider.notifier);
      final isDark = Theme.of(context).brightness == Brightness.dark;
      unawaited(
        _turnstileCtrl!.prepare(
          isDark: isDark,
          forceRetryIfGaveUp: true,
          allowInteractive: true,
        ),
      );
    });
    _emailCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _phoneCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _otpCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _otpFocus.addListener(() {
      if (mounted) setState(() {});
    });
    if (isAndroidNative) {
      _smsOtpChannel.setMethodCallHandler((call) async {
        if (call.method == 'onOtpReceived') {
          final raw = call.arguments?.toString() ?? '';
          final clean = PersianUtils.toLatinDigits(raw)
              .replaceAll(RegExp(r'[^0-9]'), '');
          if (clean.length == 6 && mounted && _onCodeStep) {
            _otpCtrl.value = TextEditingValue(
              text: clean,
              selection: TextSelection.collapsed(offset: clean.length),
            );
            unawaited(_submitOtp());
          }
        }
      });
    }
  }

  Future<void> _startSmsConsentListener() async {
    if (!isAndroidNative) return;
    try {
      await _smsOtpChannel.invokeMethod<bool>('startListening');
    } catch (_) {}
  }

  Future<void> _stopSmsConsentListener() async {
    if (!isAndroidNative) return;
    try {
      await _smsOtpChannel.invokeMethod<bool>('stopListening');
    } catch (_) {}
  }

  @override
  void dispose() {
    if (isAndroidNative) {
      _smsOtpChannel.setMethodCallHandler(null);
      unawaited(_stopSmsConsentListener());
    }
    unawaited(_turnstileCtrl?.hideInteractive());
    _resendTimer?.cancel();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _focusOtpAtEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_onCodeStep) return;
      _otpFocus.requestFocus();
      _otpCtrl.selection = TextSelection.collapsed(offset: _otpCtrl.text.length);
    });
  }

  void _clearStatus() {
    _statusMsg = '';
    _statusIsSuccess = false;
    _statusIsError = false;
  }

  void _switchChannel(AsbAuthChannel next) {
    if (_channel == next) return;
    setState(() {
      _channel = next;
      _onCodeStep = false;
      _otpCtrl.clear();
      _clearStatus();
    });
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(
      () => _resendSeconds = _channel == AsbAuthChannel.phone ? 120 : 60,
    );
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() => _resendSeconds = 0);
      } else {
        setState(() => _resendSeconds -= 1);
      }
    });
  }

  Future<void> _submitTarget() async {
    if (_waitingToken || _sending) return;

    final validEmail = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
    if (_channel == AsbAuthChannel.email) {
      final email = _emailCtrl.text.trim();
      if (email.isEmpty) {
        setState(() {
          _statusMsg = 'نشانی ایمیلتان را وارد کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
      if (!validEmail.hasMatch(email)) {
        setState(() {
          _statusMsg =
              'نشانی ایمیل معتبر نیست. لطفاً دوباره بررسی و وارد کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
      if (!AsbEmailAllowlist.isAllowed(email)) {
        setState(() {
          _statusMsg = kEmailAllowlistError;
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
      _targetEmail = email;
    } else {
      final raw = _phoneCtrl.text.trim();
      if (raw.isEmpty) {
        setState(() {
          _statusMsg = 'شماره‌ی همراه خود را وارد کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
      final normalized = PersianUtils.normalizeIranPhone(raw);
      if (normalized == null) {
        setState(() {
          _statusMsg =
              'شماره‌ی همراه معتبر نیست. لطفاً دوباره بررسی و وارد کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
      _targetPhoneNormalized = normalized;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final turnstileCtrl = ref.read(turnstileControllerProvider.notifier);
    var token = ref.read(turnstileControllerProvider).token;

    if (token.isEmpty) {
      setState(() {
        _clearStatus();
        _waitingToken = true;
      });
      token = await turnstileCtrl.waitForToken(
        isDark: isDark,
        allowInteractive: true,
      );
      if (!mounted) return;
      if (token.isEmpty) {
        setState(() {
          _waitingToken = false;
          _statusMsg = kTurnstileFailedMsg;
          _statusIsError = true;
          _statusIsSuccess = false;
        });
        return;
      }
    }

    setState(() {
      _clearStatus();
      _waitingToken = false;
      _sending = true;
    });

    final notifier = ref.read(authProvider.notifier);
    if (_channel == AsbAuthChannel.email) {
      final ok = await notifier.sendEmailOtp(
        email: _targetEmail,
        captchaToken: token,
      );
      if (ok) {
        unawaited(turnstileCtrl.clearTokenAndHide());
      } else {
        unawaited(
          turnstileCtrl.consumeTokenAndReset(
            isDark: isDark,
            allowInteractive: false,
          ),
        );
      }
      final authState = ref.read(authProvider);
      if (!mounted) return;
      setState(() {
        _sending = false;
        if (ok) {
          _onCodeStep = true;
          _otpCtrl.clear();
          _statusMsg = authState.infoMessage ??
              'کد شش‌رقمی به ایمیلتان ارسال شد.';
          _statusIsSuccess = true;
          _statusIsError = false;
        } else {
          _statusMsg =
              authState.errorMessage ?? 'ارسال کد انجام نشد. دوباره تلاش کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        }
      });
      if (ok) {
        _startResendCooldown();
        _focusOtpAtEnd();
      }
    } else {
      final normalized = await notifier.sendPhoneOtp(
        _targetPhoneNormalized,
        captchaToken: token,
      );
      if (normalized != null) {
        unawaited(turnstileCtrl.clearTokenAndHide());
      } else {
        unawaited(
          turnstileCtrl.consumeTokenAndReset(
            isDark: isDark,
            allowInteractive: false,
          ),
        );
      }
      final authState = ref.read(authProvider);
      if (!mounted) return;
      setState(() {
        _sending = false;
        if (normalized != null) {
          _onCodeStep = true;
          _otpCtrl.clear();
          _statusMsg = '';
          _statusIsSuccess = false;
          _statusIsError = false;
        } else {
          _statusMsg =
              authState.errorMessage ?? 'ارسال کد انجام نشد. دوباره تلاش کنید.';
          _statusIsError = true;
          _statusIsSuccess = false;
        }
      });
      if (normalized != null) {
        _startResendCooldown();
        unawaited(_startSmsConsentListener());
        _focusOtpAtEnd();
      }
    }
  }

  Future<void> _submitOtp() async {
    if (_verifying) return;
    final code = PersianUtils.toLatinDigits(_otpCtrl.text).trim();
    if (code.length != 6) {
      setState(() {
        _statusMsg = 'کد شش‌رقمی است. لطفاً تمام خانه‌ها را پُر کنید.';
        _statusIsError = true;
        _statusIsSuccess = false;
      });
      return;
    }

    setState(() {
      _clearStatus();
      _verifying = true;
    });

    final notifier = ref.read(authProvider.notifier);
    final ok = _channel == AsbAuthChannel.email
        ? await notifier.verifyEmailOtp(email: _targetEmail, code: code)
        : await notifier.verifyPhoneOtp(
            normalizedPhone: _targetPhoneNormalized,
            code: code,
          );
    final authState = ref.read(authProvider);
    if (!mounted) return;

    setState(() {
      _verifying = false;
      if (ok) {
        _statusMsg = 'با موفقیت وارد شدید.';
        _statusIsSuccess = true;
        _statusIsError = false;
      } else {
        _statusMsg =
            authState.errorMessage ?? 'کد واردشده نامعتبر یا منقضی شده‌است.';
        _statusIsError = true;
        _statusIsSuccess = false;
      }
    });

    if (ok) {
      TextInput.finishAutofillContext();
      await Future.delayed(const Duration(milliseconds: 450));
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        Navigator.of(context).pop(true);
      }
    } else {
      _focusOtpAtEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final ts = ref.watch(turnstileControllerProvider);
    final mq = MediaQuery.of(context);
    final clampedScaler = mq.textScaler.clamp(
      minScaleFactor: 0.88,
      maxScaleFactor: 1.12,
    );
    final screenW = mq.size.width;
    final kbOpen = mq.viewInsets.bottom > 0;
    final availH = mq.size.height - mq.viewPadding.top - mq.viewInsets.bottom;
    final isCompactV = kbOpen || availH < 520;
    final isVeryNarrow = screenW <= 360;
    final isSmall = screenW <= 480;
    final maxBoxWidth = _onCodeStep ? 460.0 : 400.0;
    final hPad = isVeryNarrow ? 15.0 : (isSmall ? 18.0 : 32.0);
    final vPad = isCompactV ? 20.0 : (isVeryNarrow ? 26.0 : (isSmall ? 30.0 : 38.0));

    final effectiveTitle = widget.title ?? 'ورود | ثبت‌نام';
    final effectiveDesc = widget.description ??
        (_onCodeStep
            ? (_channel == AsbAuthChannel.email
                ? 'کد شش‌رقمی به \u2066$_targetEmail\u2069 فرستاده شد. لطفاً آن را وارد کنید.'
                : 'کد شش‌رقمی به \u2066${PersianUtils.toPersianDigits(PersianUtils.toLocalIranPhone(_targetPhoneNormalized))}\u2069 پیامک شد. لطفاً آن را وارد کنید.')
            : (_channel == AsbAuthChannel.email
                ? 'برای ورود یا ثبت‌نام ایمیل خود را وارد کنید تا کد تأیید برایتان ارسال شود.'
                : 'برای ورود یا ثبت‌نام شماره‌ی همراه خود را وارد کنید تا کد تأیید برایتان ارسال شود.'));

    final step1CanSubmit = !_sending && !_waitingToken && ts.canSubmit;
    final step1Label = _sending
        ? 'در حال ارسال…'
        : ((!ts.canSubmit || _waitingToken)
            ? 'در حال بررسی امنیتی…'
            : 'ارسال کد تأیید');
    final effectiveStatus = _statusMsg.isNotEmpty
        ? _statusMsg
        : (!_onCodeStep ? (ts.noticeMessage ?? '') : '');
    final effectiveStatusIsError = _statusMsg.isNotEmpty
        ? _statusIsError
        : (!_onCodeStep && ts.noticeIsError);
    final effectiveStatusIsSuccess = _statusMsg.isNotEmpty && _statusIsSuccess;

    return MediaQuery(
      data: mq.copyWith(textScaler: clampedScaler),
      child: Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBoxWidth),
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 35,
                offset: Offset(0, 15),
              ),
            ],
          ),
          child: Stack(
            children: [
              AsbRoundedScrollbarScope(
                radius: 16,
                child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          effectiveTitle,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: isCompactV ? 20 : 24,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: isCompactV ? 6 : 8),
                    Text(
                      effectiveDesc,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: isCompactV ? 14.2 : 15.2,
                        color: palette.textSecondary,
                        height: 1.55,
                      ),
                    ),
                    SizedBox(height: isCompactV ? 14 : 24),

                    // Underline tabs matching `34-phone-login.css` (hidden on OTP step 2)
                    if (!_onCodeStep) ...[
                      Container(
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: palette.border, width: 1),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _UnderlineAuthTab(
                                label: 'ایمیل',
                                hint: 'تمام کاربران',
                                selected: _channel == AsbAuthChannel.email,
                                onTap: () => _switchChannel(AsbAuthChannel.email),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _UnderlineAuthTab(
                                label: 'شماره‌ی همراه',
                                hint: 'فقط ایران',
                                selected: _channel == AsbAuthChannel.phone,
                                onTap: () => _switchChannel(AsbAuthChannel.phone),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (!_onCodeStep) ...[
                      if (_channel == AsbAuthChannel.email)
                        _AuthModalField(
                          controller: _emailCtrl,
                          hintText: 'نشانی ایمیل (name@domain.com)',
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textDirection: _emailCtrl.text.isEmpty
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          onSubmitted: (_) => _submitTarget(),
                        )
                      else ...[
                        _AuthModalField(
                          controller: _phoneCtrl,
                          hintText: 'شماره‌ی همراه',
                          keyboardType: TextInputType.phone,
                          autofillHints: const [AutofillHints.telephoneNumber],
                          textDirection: _phoneCtrl.text.isEmpty
                              ? TextDirection.rtl
                              : TextDirection.ltr,
                          inputFormatters: const [PersianDigitsInputFormatter()],
                          onSubmitted: (_) => _submitTarget(),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _kPhoneNotice,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 13.5,
                            color: palette.textSecondary,
                            height: 1.6,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const AsbWindowsTurnstileBox(),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: step1CanSubmit ? _submitTarget : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            step1Label,
                            style: const TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      // 6-box OTP grid backed by a single numeric TextField (`33-prelaunch-otp.css:2585-2680`)
                      _OtpSixBoxGrid(
                        controller: _otpCtrl,
                        focusNode: _otpFocus,
                        onCompleted: _submitOtp,
                      ),
                      const SizedBox(height: 16),
                      if (_waitingToken) const AsbWindowsTurnstileBox(),
                      SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: _verifying ? null : _submitOtp,
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: Text(
                            _verifying ? 'در حال بررسی…' : 'تأیید و ورود',
                            style: const TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: (_resendSeconds > 0 ||
                                  _waitingToken ||
                                  _sending)
                              ? null
                              : _submitTarget,
                          child: Text(
                            _resendSeconds > 0
                                ? 'ارسال دوباره تا ${PersianUtils.toPersianDigits(_resendSeconds)} ثانیه‌ی دیگر'
                                : 'ارسال دوباره',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              color: _resendSeconds > 0
                                  ? palette.textSecondary
                                  : AsbColors.ochre,
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: TextButton(
                          onPressed: () {
                            unawaited(_stopSmsConsentListener());
                            setState(() {
                              _onCodeStep = false;
                              _otpCtrl.clear();
                              _clearStatus();
                            });
                          },
                          child: Text(
                            _channel == AsbAuthChannel.email
                                ? 'اصلاح ایمیل'
                                : 'اصلاح شماره',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              color: palette.textSecondary,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ),
                    ],

                    if (effectiveStatus.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        effectiveStatus,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: effectiveStatusIsError
                              ? const Color(0xFFD32F2F)
                              : (effectiveStatusIsSuccess
                                  ? const Color(0xFF2E7D32)
                                  : palette.textSecondary),
                          height: 1.5,
                        ),
                      ),
                    ],
                    if (!_onCodeStep &&
                        (ts.gaveUp ||
                            (_statusIsError &&
                                _statusMsg == kTurnstileFailedMsg)) &&
                        !ts.hasToken &&
                        !_waitingToken &&
                        !_sending) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: TextButton.icon(
                          key: const ValueKey<String>('auth_turnstile_retry_btn'),
                          onPressed: () {
                            final isDark =
                                Theme.of(context).brightness == Brightness.dark;
                            setState(_clearStatus);
                            unawaited(
                              ref.read(turnstileControllerProvider.notifier).retry(
                                    isDark: isDark,
                                    allowInteractive: true,
                                  ),
                            );
                          },
                          icon: const Icon(
                            Icons.refresh_rounded,
                            size: 17,
                            color: AsbColors.ochre,
                          ),
                          label: const Text(
                            'تلاش دوباره برای بررسی امنیتی',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ),
              ),
              Positioned(
                top: 14,
                left: 14,
                child: Semantics(
                  button: true,
                  label: 'بستن کادر',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      key: const ValueKey<String>('auth_close_btn'),
                      onTap: () => Navigator.of(context).pop(false),
                      borderRadius: BorderRadius.circular(999),
                      child: SizedBox(
                        width: 32,
                        height: 32,
                        child: Center(
                          child: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _UnderlineAuthTab extends StatelessWidget {
  const _UnderlineAuthTab({
    required this.label,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? AsbColors.ochre : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 15.2,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? palette.textPrimary : palette.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                hint,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: palette.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthModalField extends StatelessWidget {
  const _AuthModalField({
    required this.controller,
    required this.hintText,
    required this.keyboardType,
    required this.autofillHints,
    required this.textDirection,
    required this.onSubmitted,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String hintText;
  final TextInputType keyboardType;
  final List<String> autofillHints;
  final TextDirection textDirection;
  final void Function(String) onSubmitted;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return TextField(
      controller: controller,
      contextMenuBuilder: buildAsbTextContextMenu,
      keyboardType: keyboardType,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      textDirection: textDirection,
      textAlign:
          textDirection == TextDirection.ltr ? TextAlign.left : TextAlign.right,
      onSubmitted: onSubmitted,
      style: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: 15.2,
        color: palette.textPrimary,
      ),
      decoration: InputDecoration(
        hintText: hintText,
        hintTextDirection: textDirection,
        hintStyle: TextStyle(
          fontFamily: AsbFonts.primary,
          fontSize: 15.2,
          color: palette.textSecondary,
        ),
        filled: true,
        fillColor: palette.body,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 13.6, vertical: 12.5),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: palette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AsbColors.ochre, width: 2),
        ),
      ),
    );
  }
}

/// Extracts a 6-digit OTP code from pasted or typed text, converting
/// Persian/Arabic numerals and tolerating spaces, hyphens, or surrounding text.
String extractAsbOtpCode(String raw) {
  final latin = PersianUtils.toLatinDigits(raw);
  final grouped = RegExp(
    r'(?<!\d)(\d[\s\-]?\d[\s\-]?\d[\s\-]?\d[\s\-]?\d[\s\-]?\d)(?!\d)',
  ).firstMatch(latin);
  if (grouped != null) {
    return grouped.group(1)!.replaceAll(RegExp(r'[^0-9]'), '');
  }
  final digitsOnly = latin.replaceAll(RegExp(r'[^0-9]'), '');
  return digitsOnly.length > 6 ? digitsOnly.substring(0, 6) : digitsOnly;
}

class _OtpDigitsFormatter extends TextInputFormatter {
  const _OtpDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final clean = extractAsbOtpCode(newValue.text);
    return TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(offset: clean.length),
    );
  }
}

class _OtpSixBoxGrid extends StatelessWidget {
  const _OtpSixBoxGrid({
    required this.controller,
    required this.focusNode,
    required this.onCompleted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onCompleted;

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final clean = extractAsbOtpCode(data?.text ?? '');
    if (clean.isEmpty) return;
    focusNode.requestFocus();
    controller.value = TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(offset: clean.length),
    );
    if (clean.length == 6) {
      onCompleted();
    }
  }

  Future<void> _showPasteMenu(BuildContext context, Offset globalPos) async {
    final palette = context.asb;
    final overlayBox =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final overlaySize = overlayBox?.size ?? Size.zero;
    final selected = await showMenu<String>(
      context: context,
      color: palette.surface,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: palette.border),
      ),
      position: RelativeRect.fromLTRB(
        globalPos.dx,
        globalPos.dy,
        overlaySize.width - globalPos.dx,
        overlaySize.height - globalPos.dy,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'paste',
          height: 38,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.content_paste_rounded,
                  size: 17,
                  color: AsbColors.ochre,
                ),
                const SizedBox(width: 8),
                Text(
                  'جای‌گذاری',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (controller.text.isNotEmpty)
          PopupMenuItem<String>(
            value: 'clear',
            height: 38,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.backspace_outlined,
                    size: 17,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'پاک کردن',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    if (selected == 'paste') {
      await _pasteFromClipboard();
    } else if (selected == 'clear') {
      controller.clear();
      focusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final digits = PersianUtils.toLatinDigits(controller.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final activeIdx = digits.length.clamp(0, 5);
    final hasFocus = focusNode.hasFocus;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyV, control: true): () =>
            unawaited(_pasteFromClipboard()),
        const SingleActivator(LogicalKeyboardKey.keyV, meta: true): () =>
            unawaited(_pasteFromClipboard()),
        const SingleActivator(LogicalKeyboardKey.insert, shift: true): () =>
            unawaited(_pasteFromClipboard()),
      },
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(6, (i) {
                final hasChar = i < digits.length;
                final isActive = hasFocus &&
                    (digits.length < 6 ? i == activeIdx : i == 5);
                return Flexible(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: i == 0 || i == 5 ? 2 : 5),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 52),
                      child: Container(
                        height: 60,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: hasChar ? palette.body : palette.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isActive
                                ? AsbColors.ochre
                                : (hasChar
                                    ? AsbColors.ochre.withValues(alpha: 0.45)
                                    : palette.border),
                            width: isActive ? 2 : 1.5,
                          ),
                          boxShadow: isActive
                              ? [
                                  BoxShadow(
                                    color: AsbColors.ochre.withValues(alpha: 0.22),
                                    blurRadius: 0,
                                    spreadRadius: 3,
                                  ),
                                ]
                              : null,
                        ),
                        child: hasChar
                            ? Text(
                                PersianUtils.toPersianDigits(digits[i]),
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w500,
                                  color: palette.textPrimary,
                                ),
                              )
                            : (isActive
                                ? Container(
                                    width: 2,
                                    height: 24,
                                    decoration: BoxDecoration(
                                      color: AsbColors.ochre,
                                      borderRadius: BorderRadius.circular(1),
                                    ),
                                  )
                                : const SizedBox.shrink()),
                      ),
                    ),
                  ),
                );
              }),
            ),
            // Interactive field wrapped in IgnorePointer so Android touch never spawns
            // the yellow teardrop selection handle; top GestureDetector handles focus/IME
            // and paste menu cleanly on both desktop and mobile.
            Positioned.fill(
              child: IgnorePointer(
                ignoring: true,
                child: Theme(
                  data: Theme.of(context).copyWith(
                    textSelectionTheme: const TextSelectionThemeData(
                      cursorColor: Colors.transparent,
                      selectionColor: Colors.transparent,
                      selectionHandleColor: Colors.transparent,
                    ),
                  ),
                  child: AutofillGroup(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      enableInteractiveSelection: false,
                      magnifierConfiguration: TextMagnifierConfiguration.disabled,
                      selectionControls: EmptyTextSelectionControls(),
                      contextMenuBuilder: null,
                      showCursor: false,
                      cursorColor: Colors.transparent,
                      cursorWidth: 0,
                      style: const TextStyle(
                        color: Colors.transparent,
                        fontSize: 1,
                        height: 1,
                      ),
                      inputFormatters: const [
                        _OtpDigitsFormatter(),
                      ],
                      onChanged: (v) {
                        final clean = extractAsbOtpCode(v);
                        if (clean.length == 6) {
                          onCompleted();
                        }
                      },
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        fillColor: Colors.transparent,
                        filled: true,
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  focusNode.requestFocus();
                  final len = controller.text.length;
                  controller.selection = TextSelection.collapsed(offset: len);
                  SystemChannels.textInput.invokeMethod<void>('TextInput.show');
                },
                onSecondaryTapDown: (details) =>
                    unawaited(_showPasteMenu(context, details.globalPosition)),
                onLongPressStart: (details) =>
                    unawaited(_showPasteMenu(context, details.globalPosition)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
