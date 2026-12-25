import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'asb_icons.dart';

const double kAsbArchiveControlHeight = 36.0;

class AsbArchivePickerTrigger extends StatelessWidget {
  const AsbArchivePickerTrigger({
    super.key,
    this.leadingSvg,
    required this.label,
    this.isActive = false,
    required this.isOpen,
    required this.onTap,
  });

  final String? leadingSvg;
  final String label;
  final bool isActive;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final accent = isActive ? AsbColors.ochre : palette.textSecondary;
    return Material(
      color: isActive
          ? AsbColors.ochre.withValues(alpha: 0.1)
          : palette.surface,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        hoverColor: AsbColors.ochre.withValues(alpha: 0.08),
        child: Container(
          height: kAsbArchiveControlHeight,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: (isOpen || isActive) ? AsbColors.ochre : palette.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leadingSvg != null) ...[
                AsbSvgIcon(
                  leadingSvg!,
                  size: 14,
                  color: accent,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    height: 1.0,
                    fontWeight: FontWeight.w500,
                    color: isActive ? AsbColors.ochre : palette.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              AnimatedRotation(
                turns: isOpen ? 0.5 : 0.0,
                duration: const Duration(milliseconds: 160),
                child: AsbSvgIcon(
                  AsbIcons.chevronDown,
                  size: 14,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AsbArchiveSheetOption<T> {
  const AsbArchiveSheetOption({
    required this.value,
    required this.label,
    this.count,
    required this.selected,
  });

  final T value;
  final String label;
  final int? count;
  final bool selected;
}

class AsbArchiveOptionTile extends StatelessWidget {
  const AsbArchiveOptionTile({
    super.key,
    required this.label,
    this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: selected
          ? AsbColors.ochre.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: selected
            ? AsbColors.ochre.withValues(alpha: 0.16)
            : palette.textPrimary.withValues(alpha: 0.05),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9.5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? AsbColors.ochre : palette.textSecondary,
                  ),
                ),
              ),
              if (count != null)
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Text(
                    PersianUtils.toPersianDigits(count!),
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textMuted,
                    ),
                  ),
                ),
              if (selected)
                const Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: AsbColors.ochre,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<T?> showAsbAnchoredArchiveDialog<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required bool alignRightEdge,
  required WidgetBuilder builder,
  double minWidth = 210.0,
  double maxWidthCap = 280.0,
}) {
  final palette = context.asb;
  final anchorBox = anchorContext.findRenderObject() as RenderBox?;
  final overlayBox = Navigator.of(context, rootNavigator: true)
      .overlay
      ?.context
      .findRenderObject() as RenderBox?;
  final Offset origin = (anchorBox != null && anchorBox.hasSize)
      ? anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox)
      : Offset.zero;
  final Size anchorSize = (anchorBox != null && anchorBox.hasSize)
      ? anchorBox.size
      : const Size(120, kAsbArchiveControlHeight);
  final Rect anchorRect = origin & anchorSize;

  return showGeneralDialog<T>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 140),
    pageBuilder: (dialogCtx, _, _) {
      final mq = MediaQuery.of(dialogCtx);
      final maxWidth = math.min(maxWidthCap, mq.size.width - 24.0);
      final maxHeight = math.min(400.0, mq.size.height * 0.65);
      return Material(
        type: MaterialType.transparency,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: CustomSingleChildLayout(
            delegate: _AsbArchivePopoverDelegate(
              anchorRect: anchorRect,
              alignRightEdge: alignRightEdge,
              safeTop: mq.padding.top,
              safeBottom: mq.padding.bottom,
              minWidth: minWidth,
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: Container(
              key: const ValueKey<String>('archive_picker_popover'),
              constraints: BoxConstraints(
                minWidth: minWidth,
                maxWidth: maxWidth,
                maxHeight: maxHeight,
              ),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(6),
                child: builder(dialogCtx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          alignment: alignRightEdge ? Alignment.topRight : Alignment.topLeft,
          child: child,
        ),
      );
    },
  );
}

Future<T?> showAsbArchivePickerPopover<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required bool alignStartInRtl,
  required String title,
  required List<AsbArchiveSheetOption<T>> options,
}) {
  final palette = context.asb;
  return showAsbAnchoredArchiveDialog<T>(
    context: context,
    anchorContext: anchorContext,
    alignRightEdge: alignStartInRtl,
    builder: (dialogCtx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
          child: Text(
            title,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.textMuted,
            ),
          ),
        ),
        Divider(height: 1, color: palette.border),
        const SizedBox(height: 4),
        for (final opt in options)
          AsbArchiveOptionTile(
            label: opt.label,
            count: opt.count,
            selected: opt.selected,
            onTap: () => Navigator.of(dialogCtx).pop(opt.value),
          ),
      ],
    ),
  );
}

class _AsbArchivePopoverDelegate extends SingleChildLayoutDelegate {
  _AsbArchivePopoverDelegate({
    required this.anchorRect,
    required this.alignRightEdge,
    required this.safeTop,
    required this.safeBottom,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
  });

  final Rect anchorRect;
  final bool alignRightEdge;
  final double safeTop;
  final double safeBottom;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;

  static const double _gap = 8.0;
  static const double _edge = 12.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      minWidth: math.min(minWidth, maxWidth),
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final desiredLeft = alignRightEdge
        ? (anchorRect.right - childSize.width)
        : anchorRect.left;
    final left = desiredLeft
        .clamp(_edge, math.max(_edge, size.width - childSize.width - _edge))
        .toDouble();

    final minTop = safeTop + 8.0;
    final maxTop = math.max(
      minTop,
      size.height - safeBottom - childSize.height - 8.0,
    );
    var top = anchorRect.bottom + _gap;
    if (top > maxTop && (anchorRect.top - _gap - childSize.height) >= minTop) {
      top = anchorRect.top - _gap - childSize.height;
    }
    top = top.clamp(minTop, maxTop).toDouble();
    return Offset(left, top);
  }

  @override
  bool shouldRelayout(covariant _AsbArchivePopoverDelegate oldDelegate) {
    return oldDelegate.anchorRect != anchorRect ||
        oldDelegate.alignRightEdge != alignRightEdge ||
        oldDelegate.safeTop != safeTop ||
        oldDelegate.safeBottom != safeBottom;
  }
}

class AsbSegmentPillItem extends StatelessWidget {
  const AsbSegmentPillItem({
    super.key,
    required this.label,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11),
          decoration: BoxDecoration(
            color: selected ? palette.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              height: 1.0,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? palette.textPrimary : palette.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
