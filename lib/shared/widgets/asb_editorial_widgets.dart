import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/currency_preference.dart';
import '../../core/services/spotlight_service.dart';
import '../../core/services/update_service.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/platform_utils.dart';
import '../../features/auth/auth_provider.dart';
import 'asb_desktop_update_card.dart';
import 'asb_icons.dart';
import 'asb_notifications_inbox.dart';
import 'asb_support_animations.dart';
import '../../features/home/widgets/free_week_widgets.dart' show AsbSeeAllButton;

/// Returns `null` on wide desktop/tablet screens (`>= 900px`) where
/// [AsbDesktopTopBar] already provides the single unified top header, and
/// returns [AsbWordmarkHeader] on narrow mobile screens so there is no blank
/// 65px `Scaffold.appBar` gap.
PreferredSizeWidget? asbAdaptiveWordmarkHeader(
  BuildContext context, {
  bool showBack = false,
  VoidCallback? onLogoTap,
  VoidCallback? onBack,
}) {
  if (isWideShellWidth(MediaQuery.sizeOf(context).width)) {
    return null;
  }
  return AsbWordmarkHeader(
    showBack: showBack,
    onLogoTap: onLogoTap,
    onBack: onBack,
  );
}

/// Top header mirrored 1:1 from `asbpub.ir` mobile header:
/// height 64px, centered calligraphic `typo_part1.svg` (72x20, without horse),
/// far-left 22px moon/sun toggle, optional far-right back arrow.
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
  Size get preferredSize => const Size.fromHeight(65);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.asb;
    final themeMode = ref.watch(themeModeProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark ||
        themeMode == ThemeMode.dark;
    final isLoggedIn = !showBack && ref.watch(authProvider.select((s) => s.isLoggedIn));
    final updateInfo = !showBack
        ? ref.watch(availableUpdateProvider).valueOrNull
        : null;
    final hasBothLeading = isLoggedIn && updateInfo != null;

    Widget buildLeading() {
      if (showBack) {
        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: IconButton(
              tooltip: 'بازگشت',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: onBack ??
                  () {
                    final nav = Navigator.of(context);
                    if (nav.canPop()) {
                      nav.pop();
                    } else {
                      GoRouter.maybeOf(context)?.go('/');
                    }
                  },
              icon: AsbSvgIcon(
                AsbIcons.backArrow,
                size: 22,
                color: palette.textPrimary,
              ),
            ),
          ),
        );
      }
      if (!isLoggedIn && updateInfo == null) {
        return const SizedBox(width: 56);
      }
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(start: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoggedIn)
                AsbNotificationBellButton(
                  isDesktop: false,
                  iconColor: palette.textPrimary,
                ),
              if (hasBothLeading) const SizedBox(width: 4),
              if (updateInfo != null)
                IconButton(
                  tooltip: 'نسخه‌ی جدیدی در دسترس است.',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 40, height: 40),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () async {
                    final accept =
                        await showAsbDesktopUpdateDialog(context, updateInfo);
                    if (accept == true && context.mounted) {
                      ref
                          .read(asbUpdateDownloadProvider.notifier)
                          .startUpdate(updateInfo);
                    }
                  },
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.file_download_outlined,
                        size: 22,
                        color: AsbColors.ochre,
                      ),
                      Positioned(
                        top: -2,
                        left: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: AsbColors.ochre,
                            shape: BoxShape.circle,
                            border: Border.all(color: palette.body, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 64,
      backgroundColor: palette.body,
      foregroundColor: palette.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      systemOverlayStyle: AsbTheme.overlayStyleFor(
        Colors.transparent,
        navBarColor: palette.surface,
        darkIcons: !isDark,
      ),
      leadingWidth: hasBothLeading ? 104 : 56,
      leading: buildLeading(),
      title: MouseRegion(
        cursor: onLogoTap != null
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          onTap: onLogoTap,
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Semantics(
              label: 'نشر اسب',
              child: SvgPicture.asset(
                'assets/images/typo_part1.svg',
                width: 72,
                height: 20,
                colorFilter: ColorFilter.mode(
                  isDark ? AsbColors.brandCream : palette.textPrimary,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: isDark ? 'حالت روشن' : 'حالت تیره',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          icon: AsbSvgIcon(
            isDark ? AsbIcons.sun : AsbIcons.moon,
            size: 22,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(width: 12),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: palette.border),
      ),
    );
  }
}

/// Three gold dots flanked by fading hairline rules (`mag-rule` / `section-rule`).
class AsbThreeDotRule extends StatelessWidget {
  const AsbThreeDotRule({super.key, this.width = 220});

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
                    AsbColors.ochre.withValues(alpha: 0.45),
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
                _dot(0.7),
                const SizedBox(width: 9),
                _dot(1.0),
                const SizedBox(width: 9),
                _dot(0.7),
              ],
            ),
          ),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AsbColors.ochre.withValues(alpha: 0.45),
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

  Widget _dot(double opacity) => Container(
        width: 4,
        height: 4,
        decoration: BoxDecoration(
          color: AsbColors.ochre.withValues(alpha: opacity),
          shape: BoxShape.circle,
        ),
      );
}

/// Editorial section header matching `asbpub.ir` shelves & Magazine.
/// When [onSeeAll] is provided, renders an aligned top-row header with
/// icon + title + subtitle on the start and [AsbSeeAllButton] on the end.
class AsbSectionHeader extends StatelessWidget {
  const AsbSectionHeader({
    super.key,
    required this.svgIcon,
    required this.title,
    this.subtitle,
    this.showRule = true,
    this.onSeeAll,
    this.seeAllLabel = 'همه',
  });

  final String svgIcon;
  final String title;
  final String? subtitle;
  final bool showRule;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    if (onSeeAll != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          padding: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: palette.border),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AsbSvgIcon(svgIcon, size: 22, color: AsbColors.ochre),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontWeight: FontWeight.w700,
                              fontSize: 19.5,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          color: palette.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AsbSeeAllButton(
                label: seeAllLabel,
                fontSize: 13.0,
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                onTap: onSeeAll!,
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(svgIcon, size: 24, color: AsbColors.ochre),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontWeight: FontWeight.w700,
                    fontSize: 23,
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
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                color: palette.textSecondary,
                height: 1.6,
              ),
            ),
          ],
          if (showRule) ...[
            const SizedBox(height: 14),
            const AsbThreeDotRule(),
          ],
        ],
      ),
    );
  }
}

/// Soft gradient access pill mirrored 1:1 from `06-cards-carousels.css:372-484`.
/// Resolves the badge label for an unlocked premium work: regular buyers see
/// «خریده‌اید», whereas gifts, creators, admins, and guest readers see
/// «دسترسی فعال».
String asbOwnedPillLabel(String? accessType) {
  final norm = (accessType ?? '').trim().toLowerCase();
  if (norm == 'purchase') return 'خریده‌اید';
  return 'دسترسی فعال';
}

class AsbAccessPill extends StatelessWidget {
  const AsbAccessPill({
    super.key,
    required this.work,
    this.isUnlocked = false,
    this.accessType,
    this.compact = false,
  });

  final WorkSummary work;
  final bool isUnlocked;
  final String? accessType;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FreeWeekOffer?>(
      valueListenable: AsbSpotlightState.activeFreeWeek,
      builder: (context, fw, _) => _buildWithOffer(context, fw),
    );
  }

  Widget _buildWithOffer(BuildContext context, FreeWeekOffer? fw) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isFreeWeek = work.isPremium &&
        !isUnlocked &&
        fw != null &&
        fw.slug == work.slug &&
        !fw.isExpiredAt(DateTime.now());

    late final LinearGradient gradient;
    late final Color fg;
    late final Color border;
    String? svgIcon;

    if (!work.isPremium || isFreeWeek) {
      gradient = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0x242E7D32),
          Color(0x0F2E7D32),
        ],
      );
      fg = palette.badgeFree;
      border = const Color(0x332E7D32);
      if (isFreeWeek) svgIcon = AsbIcons.gift;
    } else {
      gradient = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0x2ED49A00),
          Color(0x12D49A00),
        ],
      );
      fg = isDark ? const Color(0xFFE2B02A) : const Color(0xFF8A6400);
      border = const Color(0x42D49A00);
      svgIcon = isUnlocked ? AsbIcons.check : AsbIcons.lock;
    }

    Widget buildPill(String label, {TextDirection? textDirection}) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: border),
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 7 : 10,
                  vertical: 3,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (svgIcon != null) ...[
                        AsbSvgIcon(svgIcon, size: compact ? 10.5 : 11, color: fg),
                        SizedBox(width: compact ? 3 : 4),
                      ],
                      Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        textDirection: textDirection,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: compact ? 10.8 : 11.5,
                          fontWeight: FontWeight.w600,
                          color: fg,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Positioned.fill(child: AsbPillSheenOverlay()),
            ],
          ),
        ),
      );
    }

    if (!work.isPremium) {
      return buildPill('رایگان بخوانید');
    }
    if (isUnlocked) {
      return buildPill(asbOwnedPillLabel(accessType));
    }
    if (fw != null && isFreeWeek) {
      return buildPill(formatFreeWeekPill(fw.expiresAt));
    }
    return ValueListenableBuilder<bool>(
      valueListenable: AsbCurrencyPreference.preferEuro,
      builder: (context, preferEuro, _) {
        final label = AsbCurrencyPreference.formatAccessPillPrice(
          work,
          preferEuro: preferEuro,
        );
        final dir = AsbCurrencyPreference.usesLtrDirection(
          work,
          preferEuro: preferEuro,
        )
            ? TextDirection.ltr
            : null;
        return buildPill(label, textDirection: dir);
      },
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
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor:
              enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(8),
          hoverColor: AsbColors.ochre.withValues(alpha: 0.10),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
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
      ),
    );
  }
}

/// Renders multi-line excerpt text with a vertical bottom fade only when it
/// overflows [maxLines], matching `.story-row-excerpt` on the website.
class AsbFadingText extends StatelessWidget {
  const AsbFadingText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines = 2,
    this.textAlign,
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final textDirection = Directionality.of(context);
    final textScaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        var overflows = false;
        if (constraints.hasBoundedWidth && constraints.maxWidth > 0) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            maxLines: maxLines,
            textDirection: textDirection,
            textScaler: textScaler,
          )..layout(maxWidth: constraints.maxWidth);
          overflows = painter.didExceedMaxLines;
        }
        final child = Text(
          text,
          maxLines: maxLines,
          overflow: TextOverflow.clip,
          textAlign: textAlign,
          style: style,
        );
        if (!overflows) return child;
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.52, 1.0],
            colors: [Colors.white, Colors.white, Colors.transparent],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}
