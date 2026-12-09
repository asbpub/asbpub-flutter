import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/models/work_summary.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/persian_utils.dart';

/// Top header mirrored 1:1 from `asbpub.ir` mobile header:
/// centered calligraphic `typo_part1.svg` (without horse emblem),
/// far-left moon/sun theme toggle, optional far-right back arrow.
class AsbWordmarkHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AsbWordmarkHeader({
    super.key,
    this.showBack = false,
    this.onLogoTap,
    this.onBack,
  });

  final bool showBack;
  final VoidCallback? onLogoTap;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(61);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 60,
      backgroundColor: palette.body,
      foregroundColor: palette.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      leadingWidth: 56,
      leading: showBack
          ? IconButton(
              tooltip: 'بازگشت',
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              icon: Icon(
                Icons.arrow_back_rounded,
                color: palette.textPrimary,
                size: 22,
              ),
            )
          : const SizedBox(width: 56),
      title: GestureDetector(
        onTap: onLogoTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Semantics(
            label: 'نشر اسب',
            child: SvgPicture.asset(
              'assets/images/typo_part1.svg',
              width: 74,
              height: 21,
              colorFilter: ColorFilter.mode(
                palette.textPrimary,
                BlendMode.srcIn,
              ),
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: isDark ? 'حالت روشن' : 'حالت تیره',
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: Icon(
            isDark ? Icons.wb_sunny_outlined : Icons.dark_mode_outlined,
            color: palette.textPrimary,
            size: 21,
          ),
        ),
        const SizedBox(width: 6),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: palette.border),
      ),
    );
  }
}

/// Three gold dots flanked by fading hairline rules (`mag-rule` in `asbpub.ir`).
class AsbThreeDotRule extends StatelessWidget {
  const AsbThreeDotRule({super.key, this.width = 240});

  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AsbColors.ochre.withValues(alpha: 0.0),
                    AsbColors.ochre.withValues(alpha: 0.65),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dot(),
                const SizedBox(width: 6),
                _dot(),
                const SizedBox(width: 6),
                _dot(),
              ],
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AsbColors.ochre.withValues(alpha: 0.65),
                    AsbColors.ochre.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot() => Container(
        width: 4,
        height: 4,
        decoration: const BoxDecoration(
          color: AsbColors.ochre,
          shape: BoxShape.circle,
        ),
      );
}

/// Centered editorial section header matching `asbpub.ir` shelves & Magazine.
class AsbSectionHeader extends StatelessWidget {
  const AsbSectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.showRule = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool showRule;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 22, color: AsbColors.ochre),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontWeight: FontWeight.w400,
                    fontSize: 24,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13,
                color: palette.textSecondary,
                height: 1.6,
              ),
            ),
          ],
          if (showRule) ...[
            const SizedBox(height: 12),
            const AsbThreeDotRule(),
          ],
        ],
      ),
    );
  }
}

/// Soft pill chip displayed cleanly BELOW card text (never stamped on cover art).
class AsbAccessPill extends StatelessWidget {
  const AsbAccessPill({
    super.key,
    required this.work,
    this.isUnlocked = false,
    this.compact = false,
  });

  final WorkSummary work;
  final bool isUnlocked;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    late final Color bg;
    late final Color fg;
    late final Color border;
    late final String label;
    IconData? icon;

    if (!work.isPremium) {
      bg = palette.badgeFreeBg;
      fg = palette.badgeFree;
      border = palette.badgeFree.withValues(alpha: 0.28);
      label = compact ? 'رایگان' : 'رایگان بخوانید';
    } else if (isUnlocked) {
      bg = palette.badgePaidBg;
      fg = palette.foldForeground;
      border = AsbColors.ochre.withValues(alpha: 0.35);
      label = 'دسترسی فعال';
      icon = Icons.check_rounded;
    } else {
      bg = palette.badgePaidBg;
      fg = palette.foldForeground;
      border = AsbColors.ochre.withValues(alpha: 0.35);
      label = PersianUtils.formatToman(work.price);
      icon = Icons.lock_outline_rounded;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3.5 : 4.5,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: compact ? 10.5 : 11,
                fontWeight: FontWeight.w600,
                color: fg,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Square soft ochre-bordered arrow button (`--arrow-bg` / `--arrow-border`).
class AsbArrowSquareButton extends StatelessWidget {
  const AsbArrowSquareButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.enabled = true,
    this.size = 34,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Opacity(
      opacity: enabled ? 1.0 : 0.42,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: AsbColors.ochre.withValues(alpha: 0.45),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 18,
            color: palette.accentHover,
          ),
        ),
      ),
    );
  }
}
