import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../shell/categories_drawer.dart';
import '../shell/desktop_top_bar.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider);
    final palette = context.asb;
    final hPad = asbCenteredHorizontalPadding(
      MediaQuery.sizeOf(context).width,
      maxWidth: 860,
      minPadding: 16,
    );

    return AsbPullToRefresh(
      onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            asbPageTopPadding(context, mobile: 16, desktop: 40),
            hPad,
            AsbSpacing.screenBottomClearance,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AsbSvgIcon(
                    AsbIcons.categoriesOutline,
                    color: AsbColors.ochre,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'دسته‌بندی آثار',
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(height: 2, color: AsbColors.ochre),
              const SizedBox(height: 16),
              for (var i = 0; i < kAsbCategoryDrawerEntries.length; i++) ...[
                Material(
                  color: palette.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(color: palette.border),
                  ),
                  child: InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () =>
                        context.push(kAsbCategoryDrawerEntries[i].route),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          kAsbCategoryDrawerEntries[i].route == '/support'
                              ? const AsbSupportHeartIcon(
                                  size: 22,
                                  color: AsbColors.ochre,
                                )
                              : AsbSvgIcon(
                                  kAsbCategoryDrawerEntries[i].svgIcon,
                                  color: AsbColors.ochre,
                                  size: 22,
                                ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              kAsbCategoryDrawerEntries[i].title,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          AsbSvgIcon(
                            AsbIcons.chevronLeft,
                            size: 18,
                            color: palette.textMuted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (i < kAsbCategoryDrawerEntries.length - 1)
                  const SizedBox(height: 10),
              ],
              const SizedBox(height: 20),
              Material(
                color: palette.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.border),
                ),
                child: ListTile(
                  leading: const AsbSvgIcon(
                    AsbIcons.creators,
                    color: AsbColors.ochre,
                    size: 22,
                  ),
                  title: const Text(
                    'پدیدآورندگان',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'فهرست نویسندگان، مترجمان، ویراستاران و طراحان',
                    style: TextStyle(fontSize: 12, color: palette.textMuted),
                  ),
                  trailing: AsbSvgIcon(
                    AsbIcons.chevronLeft,
                    size: 18,
                    color: palette.textMuted,
                  ),
                  onTap: () => context.push('/creators'),
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: palette.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.border),
                ),
                child: ListTile(
                  leading: const AsbSvgIcon(
                    AsbIcons.topicsCompass,
                    color: AsbColors.ochre,
                    size: 22,
                  ),
                  title: const Text(
                    'موضوع‌ها و جغرافیای ادبی',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'فهرست کامل موضوع‌ها و ادبیات سرزمین‌ها',
                    style: TextStyle(fontSize: 12, color: palette.textMuted),
                  ),
                  trailing: AsbSvgIcon(
                    AsbIcons.chevronLeft,
                    size: 18,
                    color: palette.textMuted,
                  ),
                  onTap: () => context.push('/tags'),
                ),
              ),
              if (catalog.series.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'مجموعه‌ها',
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                for (final s in catalog.series)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: palette.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: palette.border),
                      ),
                      child: ListTile(
                        leading: const AsbSvgIcon(
                          AsbIcons.seriesStack,
                          color: AsbColors.ochre,
                          size: 22,
                        ),
                        title: Text(
                          s.name,
                          style: const TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '${PersianUtils.toPersianDigits(s.works.length)} اثر',
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.textMuted,
                          ),
                        ),
                        trailing: AsbSvgIcon(
                          AsbIcons.chevronLeft,
                          size: 18,
                          color: palette.textMuted,
                        ),
                        onTap: () => context.push('/series/${s.slug}'),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
      ),
    );
  }
}
