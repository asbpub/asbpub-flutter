import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../auth/auth_provider.dart';

class LibraryTabScreen extends ConsumerWidget {
  const LibraryTabScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final palette = context.asb;

    if (!auth.isLoggedIn) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_stories_outlined,
                size: 52,
                color: AsbColors.ochre,
              ),
              const SizedBox(height: 14),
              Text(
                'کتابخانه‌ی شخصی نشر اسب',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontFamily: AsbFonts.reading,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'برای دسترسی به کتاب‌های خریداری‌شده، قفسه‌ها، برجسته‌ها و مطالعه‌ی آفلاین وارد حساب کاربری شوید.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textMuted, height: 1.6),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => context.go('/profile'),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
                child: const Text('ورود | ثبت‌نام'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'کتابخانه‌ی ${auth.displayName}',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontFamily: AsbFonts.reading,
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            'کتاب‌های خریداری‌شده، قفسه‌ها، دفترچه‌ی یادداشت و کارنامه‌ی مطالعه در فاز ۴ به‌صورت کامل با سوپابیس و پایگاه‌داده‌ی آفلاین هم‌گام می‌شوند.',
            style: TextStyle(color: palette.textMuted, height: 1.7),
          ),
        ),
      ],
    );
  }
}
