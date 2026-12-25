import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import 'asb_feedback_sheet.dart';
import 'asb_icons.dart';
import 'asb_support_animations.dart';
import 'asb_text_context_menu.dart';

const String _kThreeMountainsSvg =
    '<svg viewBox="0 0 300 46" xmlns="http://www.w3.org/2000/svg">'
    '<polygon points="10,46 60,12 110,46" fill="#34AAE1" />'
    '<polygon points="88,46 128,20 168,46" fill="#D94848" />'
    '<polygon points="146,46 216,4 286,46" fill="#D49A00" />'
    '</svg>';

/// Global site footer mirrored 1:1 from `templates/_footer.html`,
/// `css/src/13-footer.css`, `css/src/46-header-footer-fit.css`, and
/// `js/src/25-newsletter-subscription.js`.
class AsbSiteFooter extends ConsumerStatefulWidget {
  const AsbSiteFooter({super.key, this.topSpacing = 40});

  final double topSpacing;

  @override
  ConsumerState<AsbSiteFooter> createState() => _AsbSiteFooterState();
}

class _AsbSiteFooterState extends ConsumerState<AsbSiteFooter> {
  final _emailCtrl = TextEditingController();
  bool _submitting = false;
  String _statusText = '';
  bool _statusOk = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitNewsletter() async {
    if (_submitting) return;
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() {
        _statusText = 'نشانی ایمیلتان را وارد کنید.';
        _statusOk = false;
      });
      return;
    }
    final validEmail = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
    if (!validEmail.hasMatch(email)) {
      setState(() {
        _statusText = 'این نشانی ایمیل درست به نظر نمی‌رسد.';
        _statusOk = false;
      });
      return;
    }

    setState(() {
      _submitting = true;
      _statusText = '';
      _statusOk = true;
    });

    try {
      final api = ref.read(apiClientProvider);
      final resp = await api.dio.post<Map<String, dynamic>>(
        '${AppConfig.apiBaseUrl}/newsletter',
        data: {'email': email},
        options: Options(contentType: Headers.jsonContentType),
      );
      final data = resp.data ?? const <String, dynamic>{};
      if (resp.statusCode != null &&
          resp.statusCode! >= 200 &&
          resp.statusCode! < 300 &&
          data['success'] == true) {
        _emailCtrl.clear();
        if (mounted) {
          setState(() {
            _statusText =
                (data['message'] as String?) ??
                'شما عضو خبرنامه‌ی اسب شدید. سپاسگزاریم.';
            _statusOk = true;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _statusText =
                (data['error'] as String?) ?? 'خطا در ثبت عضویت.';
            _statusOk = false;
          });
        }
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      final serverErr = body is Map ? body['error']?.toString() : null;
      if (mounted) {
        setState(() {
          _statusText = (serverErr != null && serverErr.isNotEmpty)
              ? serverErr
              : 'ارتباط با سرور برقرار نشد.';
          _statusOk = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _statusText = 'ارتباط با سرور برقرار نشد.';
          _statusOk = false;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openExternal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: widget.topSpacing),
      child: Material(
        color: AsbColors.charcoalMain,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Horizon Line & Support Bar
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.46, 0.72, 1.0],
                  colors: [
                    Color(0xFF080808),
                    Color(0xFF0C0C0C),
                    Color(0xFF121212),
                    AsbColors.charcoalMain,
                  ],
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final isPhone = w <= 480;
                  final isDesktop = w > 860;
                  final skyHeight = (w * 0.065).clamp(48.0, 110.0);
                  final bottomAir = (w * 0.025).clamp(18.0, 30.0);

                  final textBlock = Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      IntrinsicWidth(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: const [
                            Text(
                              'با همراهی‌تان اسب چابک‌تر می‌تازد',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                height: 1.5,
                              ),
                            ),
                            SizedBox(height: 8),
                            AsbSupportSweepLine(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'حمایت شما امکان انتشار آثار مستقل و ارزشمند بیش‌تری را فراهم می‌کند.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 14,
                          color: Color(0xFFB4B4B4),
                          height: 1.85,
                        ),
                      ),
                    ],
                  );

                  final supportBtn = SizedBox(
                    width: isPhone ? double.infinity : null,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () => context.push('/support'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AsbColors.ochre,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 26),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const AsbSupportHeartIcon(
                        size: 17,
                        color: Colors.white,
                      ),
                      label: const Text(
                        'حمایت مالی',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );

                  final supportBox = ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 660),
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                        horizontal: isDesktop ? 34 : 20,
                        vertical: isDesktop ? 30 : 22,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFF181818),
                            Color(0xFF101010),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AsbColors.ochre.withValues(alpha: 0.30),
                        ),
                      ),
                      child: isDesktop
                          ? Row(
                              children: [
                                Expanded(child: textBlock),
                                const SizedBox(width: 36),
                                supportBtn,
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                textBlock,
                                const SizedBox(height: 18),
                                Center(child: supportBtn),
                              ],
                            ),
                    ),
                  );

                  return Padding(
                    padding: EdgeInsets.only(top: skyHeight, bottom: bottomAir),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1300),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (isDesktop) ...[
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: 0,
                                  bottom: 0,
                                  child: IgnorePointer(
                                    child: Center(
                                      child: ShaderMask(
                                        blendMode: BlendMode.dstIn,
                                        shaderCallback: (bounds) =>
                                            const LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          stops: [0.0, 0.28, 0.72, 1.0],
                                          colors: [
                                            Colors.transparent,
                                            Colors.white,
                                            Colors.white,
                                            Colors.transparent,
                                          ],
                                        ).createShader(bounds),
                                        child: Container(
                                          height: 52,
                                          decoration: const BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              stops: [
                                                0.0,
                                                0.34,
                                                0.46,
                                                0.50,
                                                0.54,
                                                0.66,
                                                1.0,
                                              ],
                                              colors: [
                                                Color(0x00E2B02A),
                                                Color(0x05E2B02A),
                                                Color(0x0FEEC246),
                                                Color(0x1AF8D66E),
                                                Color(0x0DEEC246),
                                                Color(0x04E2B02A),
                                                Color(0x00E2B02A),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        height: 1,
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerRight,
                                            end: Alignment.centerLeft,
                                            stops: [0.0, 0.30, 1.0],
                                            colors: [
                                              Color(0x00D49A00),
                                              Color(0x29D49A00),
                                              Color(0x8CE2B02A),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    supportBox,
                                    Expanded(
                                      child: Container(
                                        height: 1,
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.centerRight,
                                            end: Alignment.centerLeft,
                                            stops: [0.0, 0.70, 1.0],
                                            colors: [
                                              Color(0x8CE2B02A),
                                              Color(0x29D49A00),
                                              Color(0x00D49A00),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else
                                Center(child: supportBox),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // 2. Main Footer Body
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1300),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final brandCol = _FooterBrandBlock();
                  final linksCol = _FooterLinksCol();
                  final socialCol = _FooterSocialCol(
                    onOpenUrl: _openExternal,
                  );
                  final trustCol = _FooterTrustCol(
                    onOpenUrl: _openExternal,
                  );
                  final newsletterCol = _FooterNewsletterCol(
                    controller: _emailCtrl,
                    submitting: _submitting,
                    statusText: _statusText,
                    statusOk: _statusOk,
                    onSubmit: _submitNewsletter,
                  );

                  if (w >= 960) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 32, bottom: 44),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 12, child: brandCol),
                          const SizedBox(width: 24),
                          Expanded(flex: 11, child: linksCol),
                          const SizedBox(width: 24),
                          Expanded(flex: 10, child: socialCol),
                          const SizedBox(width: 24),
                          Expanded(flex: 9, child: trustCol),
                          const SizedBox(width: 24),
                          Expanded(flex: 13, child: newsletterCol),
                        ],
                      ),
                    );
                  }

                  if (w >= 621) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 24, bottom: 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(child: brandCol),
                              const SizedBox(width: 32),
                              Expanded(child: newsletterCol),
                            ],
                          ),
                          const SizedBox(height: 24),
                          const Divider(color: Color(0xFF333333), height: 1),
                          const SizedBox(height: 22),
                          linksCol,
                          const SizedBox(height: 22),
                          const Divider(color: Color(0xFF333333), height: 1),
                          const SizedBox(height: 22),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: socialCol),
                              const SizedBox(width: 28),
                              Expanded(child: trustCol),
                            ],
                          ),
                        ],
                      ),
                    );
                  }

                  // Phone layout (`<= 620px`) with 1px dark hairlines between sections
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: brandCol,
                      ),
                      const Divider(color: Color(0xFF333333), height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: linksCol,
                      ),
                      const Divider(color: Color(0xFF333333), height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: socialCol,
                      ),
                      const Divider(color: Color(0xFF333333), height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: trustCol,
                      ),
                      const Divider(color: Color(0xFF333333), height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: newsletterCol,
                      ),
                    ],
                  );
                },
              ),
                ),
              ),
            ),

            // 3. Bottom Copyright Bar (extra bottom clearance only on mobile for bottom nav & FAB)
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1300),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0xFF2B2B2B), width: 1),
                    ),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    0,
                    22,
                    0,
                    isWideShellWidth(MediaQuery.sizeOf(context).width)
                        ? 36.0
                        : AsbSpacing.screenBottomClearance + 8,
                  ),
                  child: const Text(
                    '© ۱۴۰۵ نشر اسب. تمامی حقوق محفوظ است.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 13.5,
                      color: Color(0xFFA3A3A3),
                      height: 1.9,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FooterBrandBlock extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SvgPicture.asset(
          'assets/images/typo_part1.svg',
          width: 150,
          height: 42,
          fit: BoxFit.contain,
          colorFilter: const ColorFilter.mode(
            AsbColors.brandCream,
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(height: 12),
        SvgPicture.string(
          _kThreeMountainsSvg,
          width: 126,
          height: 19.3,
        ),
        const SizedBox(height: 10),
        SvgPicture.asset(
          'assets/images/typo_part2.svg',
          width: 206,
          height: 34,
          fit: BoxFit.contain,
          colorFilter: const ColorFilter.mode(
            Color(0xFFD8D2C2),
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'خانه‌ی داستان و ناداستان، و مجله‌ی تخصصی ادبیات.',
          style: TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: 14.5,
            color: Color(0xFF9F9F9F),
            height: 2.1,
          ),
        ),
      ],
    );
  }
}

class _FooterLinksCol extends ConsumerWidget {
  static const _links = <(String, String)>[
    ('داستان ما', '/about'),
    ('همکاری با ما', '/collab'),
    ('ارتباط با ما', '/contact'),
    ('حریم خصوصی', '/privacy'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leftLinks = <Widget>[];
    final rightLinks = <Widget>[];
    for (var i = 0; i < _links.length; i++) {
      final (label, route) = _links[i];
      final item = _FooterHoverLink(
        label: label,
        onTap: () => context.push(route),
      );
      if (i.isEven) {
        rightLinks.add(item);
      } else {
        leftLinks.add(item);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'بیش‌تر بدانید',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 36,
          runSpacing: 0,
          crossAxisAlignment: WrapCrossAlignment.start,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rightLinks,
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: leftLinks,
            ),
          ],
        ),
        _FooterHoverLink(
          label: 'پیشنهاد شما و گزارش مشکل',
          onTap: () => showAsbFeedbackSheet(context, ref),
        ),
      ],
    );
  }
}

class _FooterSocialCol extends StatelessWidget {
  const _FooterSocialCol({required this.onOpenUrl});

  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'همراه ما باشید',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _SocialCircleButton(
              svg: AsbIcons.telegram,
              onTap: () => onOpenUrl('https://t.me/asb_pub'),
            ),
            _SocialCircleButton(
              svg: AsbIcons.xTwitter,
              iconSize: 17,
              onTap: () => onOpenUrl('https://x.com/AsbPub'),
            ),
            _SocialCircleButton(
              svg: AsbIcons.instagram,
              onTap: () => onOpenUrl('https://www.instagram.com/asb.pub'),
            ),
          ],
        ),
      ],
    );
  }
}

class _FooterHoverLink extends StatefulWidget {
  const _FooterHoverLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_FooterHoverLink> createState() => _FooterHoverLinkState();
}

class _FooterHoverLinkState extends State<_FooterHoverLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 140),
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 15,
              color: _hovered ? AsbColors.ochre : const Color(0xFFB0B0B0),
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}

class _SocialCircleButton extends StatefulWidget {
  const _SocialCircleButton({
    required this.svg,
    this.iconSize = 20,
    required this.onTap,
  });

  final String svg;
  final double iconSize;
  final VoidCallback onTap;

  @override
  State<_SocialCircleButton> createState() => _SocialCircleButtonState();
}

class _SocialCircleButtonState extends State<_SocialCircleButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _hovered
                ? AsbColors.ochre.withValues(alpha: 0.12)
                : Colors.transparent,
            border: Border.all(
              color: _hovered ? AsbColors.ochre : const Color(0xFF333333),
            ),
          ),
          child: Center(
            child: AsbSvgIcon(
              widget.svg,
              size: widget.iconSize,
              color: _hovered ? AsbColors.ochre : const Color(0xFFB0B0B0),
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterTrustCol extends StatelessWidget {
  const _FooterTrustCol({required this.onOpenUrl});

  final Future<void> Function(String url) onOpenUrl;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'نمادها و مجوزها',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _TrustSealTile(
              onTap: () => onOpenUrl(
                'https://trustseal.enamad.ir/?id=7468132&Code=bGfiWIUyJHoV3gw4x7KPvDkevaY7qsri',
              ),
              child: Image.asset(
                'assets/images/enamad_seal.png',
                fit: BoxFit.contain,
              ),
            ),
            _TrustSealTile(
              onTap: () => onOpenUrl(
                'https://bitpay.ir/certificate-781883-asbpub.ir',
              ),
              child: SvgPicture.asset(
                'assets/images/bitpay_seal.svg',
                fit: BoxFit.contain,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TrustSealTile extends StatelessWidget {
  const _TrustSealTile({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 64,
        height: 64,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
        ),
        child: child,
      ),
    );
  }
}

class _FooterNewsletterCol extends StatelessWidget {
  const _FooterNewsletterCol({
    required this.controller,
    required this.submitting,
    required this.statusText,
    required this.statusOk,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final bool submitting;
  final String statusText;
  final bool statusOk;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'خبرنامه‌ی نشر اسب',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'تازه‌های نشر اسب را در ایمیل خود بخوانید.',
          style: TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: 13.5,
            color: Color(0xFF9F9F9F),
            height: 1.9,
          ),
        ),
        const SizedBox(height: 14),
        Container(
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => onSubmit(),
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    color: Colors.white,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'نشانی ایمیل',
                    hintStyle: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      color: Color(0xFF8A8A8A),
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
              ),
              Container(
                width: 1,
                height: 46,
                color: Colors.white.withValues(alpha: 0.16),
              ),
              InkWell(
                mouseCursor: submitting
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.click,
                onTap: submitting ? null : onSubmit,
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  color: Colors.white.withValues(alpha: 0.06),
                  child: Center(
                    child: Text(
                      submitting ? 'در حال ثبت…' : 'عضویت',
                      style: const TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB0B0B0),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (statusText.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            statusText,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13,
              color: statusOk
                  ? const Color(0xFF81C784)
                  : const Color(0xFFE57373),
            ),
          ),
        ],
      ],
    );
  }
}
