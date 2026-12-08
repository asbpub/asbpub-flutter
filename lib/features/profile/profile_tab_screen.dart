import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../auth/auth_provider.dart';
import '../auth/auth_screen.dart';

class ProfileTabScreen extends ConsumerWidget {
  const ProfileTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final themeMode = ref.watch(themeModeProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn) {
      return const AuthView();
    }

    final user = auth.user!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AsbColors.ochre.withValues(alpha: 0.16),
                child: const Icon(
                  Icons.person_rounded,
                  color: AsbColors.ochre,
                  size: 30,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      auth.displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontFamily: AsbFonts.reading,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.email ?? user.phone ?? '',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          tileColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: palette.border),
          ),
          title: const Text('حالت شب (تیره)'),
          value: themeMode == ThemeMode.dark,
          activeThumbColor: AsbColors.ochre,
          onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: auth.isLoading
              ? null
              : () => ref.read(authProvider.notifier).signOut(),
          icon: const Icon(Icons.logout_rounded, color: AsbColors.danger),
          label: const Text(
            'خروج از حساب کاربری',
            style: TextStyle(color: AsbColors.danger),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AsbColors.danger),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }
}
