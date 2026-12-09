import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/asb_tokens.dart';

class AsbCategoryDrawerEntry {
  const AsbCategoryDrawerEntry({
    required this.title,
    required this.route,
    required this.icon,
  });

  final String title;
  final String route;
  final IconData icon;
}

const kAsbCategoryDrawerEntries = <AsbCategoryDrawerEntry>[
  AsbCategoryDrawerEntry(
    title: 'داستان برق‌آسا',
    route: '/category/flash-fiction',
    icon: Icons.bolt_rounded,
  ),
  AsbCategoryDrawerEntry(
    title: 'داستان کوتاه',
    route: '/category/short-story',
    icon: Icons.menu_book_outlined,
  ),
  AsbCategoryDrawerEntry(
    title: 'داستان بلند',
    route: '/category/novelette',
    icon: Icons.bookmark_border_rounded,
  ),
  AsbCategoryDrawerEntry(
    title: 'رمان',
    route: '/category/novel',
    icon: Icons.auto_stories_outlined,
  ),
  AsbCategoryDrawerEntry(
    title: 'ناداستان',
    route: '/category/non-fiction',
    icon: Icons.history_edu_outlined,
  ),
  AsbCategoryDrawerEntry(
    title: 'مجله‌ی اسب',
    route: '/category/magazine',
    icon: Icons.newspaper_outlined,
  ),
  AsbCategoryDrawerEntry(
    title: 'حمایت',
    route: '/support',
    icon: Icons.favorite_border_rounded,
  ),
];

/// Opens the 7-row categories bottom sheet drawer matching `asbpub.ir` (`step_16.png`).
Future<void> showAsbCategoriesDrawer(BuildContext context) {
  final rootRouter = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (sheetCtx) {
      final palette = sheetCtx.asb;
      final bottomInset = MediaQuery.of(sheetCtx).padding.bottom;
      return Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: palette.border)),
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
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
                  const SizedBox(height: 10),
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
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(entry.icon, size: 22, color: AsbColors.ochre),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  entry.title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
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
