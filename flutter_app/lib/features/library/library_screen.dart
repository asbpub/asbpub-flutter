import 'package:flutter/material.dart';

import '../../core/theme/asb_colors.dart';
import '../../core/theme/asb_theme.dart';
import '../../shared/widgets/asb_widgets.dart';

/// Phase 1 placeholder shell for Personal Library (fully wired in Phase 4).
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.onExploreCatalog});

  final VoidCallback onExploreCatalog;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 48),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: p.bgSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.border),
          ),
          child: Column(
            children: [
              const AsbLogoMark(size: 46, color: AsbColors.accentOchre),
              const SizedBox(height: 16),
              Text(
                'کتابخانه‌ی شخصی شما',
                style: TextStyle(
                  fontFamily: AsbTheme.fontDisplay,
                  fontSize: 22,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'در حال مطالعه، آثار خریداری‌شده، قفسه‌های دلخواه، یادداشت‌ها، هایلایت‌ها و ذخیره‌ی آفلاین در مراحل ۲ تا ۴ به حساب کاربری Supabase شما متصل می‌شوند.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 13.5,
                  color: p.textSecondary,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 20),
              const AsbOrnamentRule(),
              const SizedBox(height: 18),
              const _UpcomingFeatureRow(
                icon: Icons.auto_stories_outlined,
                title: 'در حال مطالعه و پیشرفت ابری',
                subtitle: 'ادامه‌ی خواندن از همان پاراگراف بین گوشی و وبگاه',
              ),
              const SizedBox(height: 12),
              const _UpcomingFeatureRow(
                icon: Icons.bookmarks_outlined,
                title: 'قفسه‌های شخصی و نشانک‌ها',
                subtitle: 'دسته‌بندی آثار محبوب و هایلایت‌های سه‌رنگ',
              ),
              const SizedBox(height: 12),
              const _UpcomingFeatureRow(
                icon: Icons.cloud_done_outlined,
                title: 'مطالعه‌ی آفلاین',
                subtitle: 'ذخیره‌ی آثار رایگان و خریداری‌شده روی دستگاه',
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: onExploreCatalog,
                  child: const Text('گشت‌وگذار در تازه‌های نشر اسب'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _UpcomingFeatureRow extends StatelessWidget {
  const _UpcomingFeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = context.asb;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AsbColors.accentOchre.withAlpha(28),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: AsbColors.accentOchre),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: AsbTheme.fontUi,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontFamily: AsbTheme.fontBody,
                  fontSize: 12,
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
