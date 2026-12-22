import 'dart:async';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/push_notification_service.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_toast.dart';
import '../profile/profile_service.dart';

const String kAsbWelcomedPrefsKey = 'asb_welcomed';

/// Tracks whether Name/Welcome onboarding dialogs are open.
final asbOnboardingBusyProvider = StateProvider<bool>((ref) => false);

/// Increments once onboarding dialogs finish (or immediately for named users).
final asbOnboardingReadyTickProvider = StateProvider<int>((ref) => 0);

/// Returns `true` when [metadata] already carries a non-empty user name.
bool asbHasDisplayName(Map<String, dynamic>? metadata) {
  if (metadata == null) return false;
  final full =
      (metadata['full_name'] ?? metadata['name'] ?? metadata['first_name'] ?? '')
          .toString()
          .trim();
  return full.isNotEmpty;
}

/// Non-dismissible first-time name dialog shown after signup/first login when
/// the account still has no `full_name` (`15-unified-auth-navigation-system.js:1315-1335`
/// & `profile_template.html:512-532`). Once saved, opens [showAsbWelcomeModal].
Future<bool> showFirstRunNameModal(
  BuildContext context,
  WidgetRef ref, {
  ScaffoldMessengerState? messenger,
}) async {
  final rootNav = Navigator.of(context, rootNavigator: true);
  final saved = await showGeneralDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierLabel: 'تکمیل نام حساب',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) {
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
            child: _FirstRunNameDialogBox(ref: ref),
          ),
        ),
      );
      return PopScope(
        canPop: false,
        child: isDesktopNative
            ? inner
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                child: inner,
              ),
      );
    },
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
  if (saved != true) return false;

  if (messenger != null) {
    showAsbToastWithMessenger(messenger, 'نام شما ذخیره شد.');
  }
  final hostCtx = rootNav.context;
  if (hostCtx.mounted) {
    await showAsbWelcomeModal(hostCtx);
  }
  return true;
}

class _FirstRunNameDialogBox extends StatefulWidget {
  const _FirstRunNameDialogBox({required this.ref});

  final WidgetRef ref;

  @override
  State<_FirstRunNameDialogBox> createState() => _FirstRunNameDialogBoxState();
}

class _FirstRunNameDialogBoxState extends State<_FirstRunNameDialogBox> {
  final _ctrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final clean = _ctrl.text.trim();
    if (clean.isEmpty) {
      setState(() => _error = 'نام و نام خانوادگی خود را بنویسید.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final ok = await widget.ref
          .read(profileServiceProvider)
          .updateDisplayName(clean);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _saving = false;
          _error = 'خطا در ذخیره‌ی اطلاعات.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'خطا در ذخیره‌ی اطلاعات.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'اطلاعات حساب',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'نام و نام خانوادگی',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'نام و نام خانوادگی خود را بنویسید.',
                    hintStyle: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      color: palette.textMuted,
                    ),
                    filled: true,
                    fillColor: palette.body,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AsbColors.ochre),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: AsbColors.danger,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: const Color(0xFF100F0D),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFF100F0D),
                          ),
                        )
                      : const Text(
                          'ذخیره',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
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

/// 1:1 mirror of `#welcome-modal` in `asbpub/templates/profile_template.html:649-680`
/// and `css/src/35-profile.css:760-845`. Guarded by `asb_welcomed` so it shows once.
Future<void> showAsbWelcomeModal(
  BuildContext context, {
  bool forceShow = false,
}) async {
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
    if (!forceShow && prefs.getBool(kAsbWelcomedPrefsKey) == true) return;
    await prefs.setBool(kAsbWelcomedPrefsKey, true);
  } catch (_) {}

  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'بستن',
    barrierColor: Colors.black.withValues(alpha: 0.55),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, _, _) {
      final inner = SafeArea(
        top: true,
        bottom: false,
        child: Center(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: const _AsbWelcomeBox(),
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
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
      child: child,
    ),
  );
}

class _AsbWelcomeBox extends StatefulWidget {
  const _AsbWelcomeBox();

  @override
  State<_AsbWelcomeBox> createState() => _AsbWelcomeBoxState();
}

class _AsbWelcomeBoxState extends State<_AsbWelcomeBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _heartCtrl;
  late final TapGestureRecognizer _latestRec;
  late final TapGestureRecognizer _telegramRec;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat();
    _latestRec = TapGestureRecognizer()
      ..onTap = () {
        Navigator.of(context).pop();
        GoRouter.of(context).go('/latest');
      };
    _telegramRec = TapGestureRecognizer()
      ..onTap = () {
        launchUrl(
          Uri.parse('https://t.me/asb_pub_contact'),
          mode: LaunchMode.externalApplication,
        );
      };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _heartCtrl.stop();
      _heartCtrl.value = 0;
    }
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
    _latestRec.dispose();
    _telegramRec.dispose();
    super.dispose();
  }

  double _heartScale(double t) {
    if (t < 0.14) return 1.0 + 0.18 * (t / 0.14);
    if (t < 0.30) return 1.18 - 0.18 * ((t - 0.14) / 0.16);
    if (t < 0.44) return 1.0 + 0.12 * ((t - 0.30) / 0.14);
    if (t < 0.60) return 1.12 - 0.12 * ((t - 0.44) / 0.16);
    return 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final bodyStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 15.2,
      height: 2.05,
      color: palette.textSecondary,
    );
    final linkStyle = TextStyle(
      fontFamily: AsbFonts.primary,
      fontSize: 15.2,
      fontWeight: FontWeight.w700,
      color: AsbColors.ochreHover,
      decoration: TextDecoration.underline,
      decorationColor: AsbColors.ochre.withValues(alpha: 0.45),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: palette.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'بستن',
                    icon: AsbSvgIcon(
                      AsbIcons.close,
                      size: 20,
                      color: palette.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        'به نشر اسب خوش آمدید ',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 20.8,
                          fontWeight: FontWeight.w700,
                          height: 1.7,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    AnimatedBuilder(
                      animation: _heartCtrl,
                      builder: (_, child) => Transform.scale(
                        scale: _heartScale(_heartCtrl.value),
                        child: child,
                      ),
                      child: const Text(
                        '💛',
                        style: TextStyle(fontSize: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'از این‌که به جمع خوانندگان نشر اسب پیوسته‌اید، بسیار خوش‌حالیم.',
                  style: bodyStyle,
                ),
                const SizedBox(height: 10),
                Text.rich(
                  TextSpan(
                    style: bodyStyle,
                    children: [
                      const TextSpan(text: 'برای شروع می‌توانید به بخش '),
                      TextSpan(
                        text: 'آثار و نوشته‌ها',
                        style: linkStyle,
                        recognizer: _latestRec,
                      ),
                      const TextSpan(text: ' سر بزنید و خواندن را آغاز کنید.'),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text.rich(
                  TextSpan(
                    style: bodyStyle,
                    children: [
                      const TextSpan(text: 'همواره می‌توانید از طریق '),
                      TextSpan(
                        text: 'پیام‌گیر تلگرام',
                        style: linkStyle,
                        recognizer: _telegramRec,
                      ),
                      const TextSpan(
                        text:
                            ' با ما در ارتباط باشید و دیدگاه‌ها و پیشنهادهای خود را با ما در میان بگذارید.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'ماندن در این راه، تنها با همراهی شما ممکن است.',
                  style: bodyStyle.copyWith(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.only(top: 18),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: palette.border)),
                  ),
                  child: Column(
                    children: [
                      SvgPicture.asset(
                        'assets/images/favicon.svg',
                        width: 60,
                        height: 60,
                        colorFilter: ColorFilter.mode(
                          Theme.of(context).brightness == Brightness.dark
                              ? AsbColors.brandCream
                              : palette.textPrimary,
                          BlendMode.srcIn,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'نشر اسب  |  سر در پی افق‌ها',
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    GoRouter.of(context).go('/');
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: const Color(0xFF100F0D),
                    padding: const EdgeInsets.symmetric(vertical: 13.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'نقطه‌ی شروع',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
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

/// 1:1 mirror of the notification opt-in card in `asbpub/js/src/48-app-push.js:53-95`
/// and `49-web-push-card.js:24-45`: asks gently in Persian first, and triggers
/// Android's runtime `POST_NOTIFICATIONS` permission + FCM registration only on opt-in.
Future<void> showAsbPushPromptDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final push = ref.read(pushNotificationServiceProvider);
  await push.markFirstRunPromptShown();
  if (!context.mounted) return;

  final yes = await showDialog<bool>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    builder: (ctx) {
      final palette = ctx.asb;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: palette.surface,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: palette.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'با روشن کردن اعلان‌های اسب، خبرهای نشر را زودتر به شما می‌رسانیم. 💛',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14.8,
                      fontWeight: FontWeight.w500,
                      height: 1.85,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          style: FilledButton.styleFrom(
                            backgroundColor: AsbColors.ochre,
                            foregroundColor: const Color(0xFF100F0D),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'بله، روشن کن',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.textSecondary,
                            side: BorderSide(color: palette.border),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'خیر',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  if (yes == true) {
    unawaited(push.subscribe());
  }
}
