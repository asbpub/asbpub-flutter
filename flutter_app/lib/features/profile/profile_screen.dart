import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../shared/widgets/asb_widgets.dart';
import '../creators/creators_screen.dart';

/// Account & Settings tab (Phase 1); Supabase Email/Phone OTP auth lands in Phase 2.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _openUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    final themeCtrl = context.watch<ThemeController>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 48),
      children: [
        // Auth Preview Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AsbColors.accentOchre.withAlpha(28),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  size: 30,
                  color: AsbColors.accentOchre,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'ورود | ثبت‌نام',
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 21,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'ورود با کد تأیید ایمیل و شماره‌ی موبایل (متصل به حساب فعلی شما در وبگاه نشر اسب) در مرحله‌ی ۲ فعال می‌شود.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 13,
                  color: p.textSecondary,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Appearance Setting
        Container(
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: SwitchListTile(
            value: themeCtrl.isDark,
            onChanged: (_) => themeCtrl.toggleTheme(),
            activeColor: AsbColors.accentOchre,
            secondary: Icon(
              themeCtrl.isDark
                  ? Icons.dark_mode_rounded
                  : Icons.light_mode_rounded,
              color: AsbColors.accentOchre,
            ),
            title: Text(
              'حالت تاریک (شب)',
              style: TextStyle(
                fontFamily: AsbTheme.fontUi,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            subtitle: Text(
              themeCtrl.isDark ? 'پس‌زمینه‌ی زغالی شب' : 'پس‌زمینه‌ی کاغذی روشن',
              style: TextStyle(
                fontFamily: AsbTheme.fontBody,
                fontSize: 12,
                color: p.textSecondary,
              ),
            ),
          ),
        ),

        const SizedBox(height: 16),

        // Useful Publisher Links (matching _footer.html "بیش‌تر بدانید")
        Container(
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              _LinkRow(
                icon: Icons.groups_outlined,
                title: 'پدیدآورندگان',
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreatorsScreen(),
                    ),
                  );
                },
              ),
              Divider(height: 1, color: p.border),
              _LinkRow(
                icon: Icons.favorite_border_rounded,
                title: 'حمایت مالی از نشر اسب',
                accent: true,
                onTap: () => _openUrl(AsbConfig.supportUrl),
              ),
              Divider(height: 1, color: p.border),
              _LinkRow(
                icon: Icons.info_outline_rounded,
                title: 'داستان ما',
                onTap: () => _openUrl(AsbConfig.aboutUrl),
              ),
              Divider(height: 1, color: p.border),
              _LinkRow(
                icon: Icons.handshake_outlined,
                title: 'همکاری با ما',
                onTap: () => _openUrl(AsbConfig.collabUrl),
              ),
              Divider(height: 1, color: p.border),
              _LinkRow(
                icon: Icons.mail_outline_rounded,
                title: 'ارتباط با ما',
                onTap: () => _openUrl(AsbConfig.contactUrl),
              ),
              Divider(height: 1, color: p.border),
              _LinkRow(
                icon: Icons.shield_outlined,
                title: 'حریم خصوصی',
                onTap: () => _openUrl(AsbConfig.privacyUrl),
              ),
            ],
          ),
        ),

        const SizedBox(height: 22),

        Center(
          child: Column(
            children: [
              const AsbMountainsMark(width: 120, height: 20),
              const SizedBox(height: 8),
              Text(
                AsbConfig.copyright,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 11.5,
                  color: p.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return ListTile(
      onTap: onTap,
      leading: Icon(
        icon,
        size: 20,
        color: accent ? AsbColors.accentOchre : p.textSecondary,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontFamily: AsbTheme.fontUi,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: accent ? AsbColors.accentOchre : p.textPrimary,
        ),
      ),
      trailing: Icon(
        Icons.chevron_left_rounded,
        size: 20,
        color: p.textSecondary,
      ),
    );
  }
}
