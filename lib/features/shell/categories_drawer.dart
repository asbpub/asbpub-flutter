import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_support_animations.dart';

class AsbCategoryDrawerEntry {
  const AsbCategoryDrawerEntry({
    required this.title,
    required this.route,
    required this.svgIcon,
  });

  final String title;
  final String route;
  final String svgIcon;
}

const kAsbCategoryDrawerEntries = <AsbCategoryDrawerEntry>[
  AsbCategoryDrawerEntry(
    title: 'داستان برق‌آسا',
    route: '/category/flash-fiction',
    svgIcon: AsbIcons.flashFiction,
  ),
  AsbCategoryDrawerEntry(
    title: 'داستان کوتاه',
    route: '/category/short-story',
    svgIcon: AsbIcons.shortStory,
  ),
  AsbCategoryDrawerEntry(
    title: 'داستان بلند',
    route: '/category/novelette',
    svgIcon: AsbIcons.novelette,
  ),
  AsbCategoryDrawerEntry(
    title: 'رمان',
    route: '/category/novel',
    svgIcon: AsbIcons.novel,
  ),
  AsbCategoryDrawerEntry(
    title: 'ناداستان',
    route: '/category/non-fiction',
    svgIcon: AsbIcons.nonFiction,
  ),
  AsbCategoryDrawerEntry(
    title: 'مجله‌ی اسب',
    route: '/category/magazine',
    svgIcon: AsbIcons.magazine,
  ),
  AsbCategoryDrawerEntry(
    title: 'حمایت',
    route: '/support',
    svgIcon: AsbIcons.heart,
  ),
];

/// Opens the 7-row categories bottom sheet drawer matching `asbpub.ir` (`step_16.png`).
Future<void> showAsbCategoriesDrawer(BuildContext context) {
  final rootRouter = GoRouter.of(context);
  return showAsbAdaptiveSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    desktopMaxWidth: 420.0,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (sheetCtx) {
      final palette = sheetCtx.asb;
      final bottomInset =
          isDesktopNative ? 0.0 : MediaQuery.of(sheetCtx).padding.bottom;
      return Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: isDesktopNative
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(24)),
          border: isDesktopNative ? Border.all(color: palette.border) : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 24,
              offset: isDesktopNative ? const Offset(0, 14) : const Offset(0, -8),
            ),
          ],
        ),
        padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < kAsbCategoryDrawerEntries.length; i++) ...[
                _DrawerCategoryRow(
                  entry: kAsbCategoryDrawerEntries[i],
                  onTap: () {
                    final target = kAsbCategoryDrawerEntries[i].route;
                    Navigator.of(sheetCtx).pop();
                    rootRouter.push(target);
                  },
                ),
                if (i < kAsbCategoryDrawerEntries.length - 1)
                  const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _DrawerCategoryRow extends StatelessWidget {
  const _DrawerCategoryRow({
    required this.entry,
    required this.onTap,
  });

  final AsbCategoryDrawerEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.body,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              if (entry.route == '/support')
                const AsbSupportHeartIcon(
                  size: 20,
                  color: AsbColors.ochre,
                )
              else
                AsbSvgIcon(
                  entry.svgIcon,
                  size: 20,
                  color: AsbColors.ochre,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  entry.title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
