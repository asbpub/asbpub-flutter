import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../features/reader/reader_models.dart';

const List<ContextMenuButtonType> _kAllowedMenuTypes = <ContextMenuButtonType>[
  ContextMenuButtonType.cut,
  ContextMenuButtonType.copy,
  ContextMenuButtonType.paste,
  ContextMenuButtonType.selectAll,
];

String _labelForType(ContextMenuButtonType type) => switch (type) {
      ContextMenuButtonType.cut => 'برش',
      ContextMenuButtonType.copy => 'کپی',
      ContextMenuButtonType.paste => 'چسباندن',
      ContextMenuButtonType.selectAll => 'انتخاب همه',
      _ => '',
    };

/// Custom Persian text-selection menu for read-only [SelectionArea] prose
/// (free flash-fiction and magazine articles) styled with نشر اسب tokens so
/// system entries like `Ask Bing` / `هم‌رسانی کردن` never appear.
Widget buildAsbSelectableRegionContextMenu(
  BuildContext context,
  SelectableRegionState selectableRegionState,
) {
  const allowed = <ContextMenuButtonType>[
    ContextMenuButtonType.copy,
    ContextMenuButtonType.selectAll,
  ];
  final byType = <ContextMenuButtonType, ContextMenuButtonItem>{};
  for (final item in selectableRegionState.contextMenuButtonItems) {
    if (allowed.contains(item.type) && !byType.containsKey(item.type)) {
      byType[item.type] = item;
    }
  }
  final filtered = <ContextMenuButtonItem>[
    for (final type in allowed)
      if (byType.containsKey(type)) byType[type]!,
  ];
  if (filtered.isEmpty) {
    return const SizedBox.shrink();
  }

  final palette = context.asb;
  final anchors = selectableRegionState.contextMenuAnchors;

  return TextSelectionToolbar(
    anchorAbove: anchors.primaryAnchor,
    anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
    toolbarBuilder: (ctx, child) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Material(
          key: const ValueKey<String>('asb_selectable_context_menu'),
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: palette.border),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      );
    },
    children: [
      for (var i = 0; i < filtered.length; i++)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (i > 0)
              Container(
                width: 1,
                height: 18,
                color: palette.border,
              ),
            InkWell(
              mouseCursor: SystemMouseCursors.click,
              onTap: filtered[i].onPressed,
              splashColor: AsbColors.ochre.withValues(alpha: 0.14),
              highlightColor: AsbColors.ochre.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(
                  _labelForType(filtered[i].type),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
    ],
  );
}

/// Custom Persian text-selection menu styled with نشر اسب tokens so system
/// entries like `Ask Bing` / `هم‌رسانی کردن` and unthemed white toolbars
/// never appear when selecting text inside app fields.
Widget buildAsbTextContextMenu(
  BuildContext context,
  EditableTextState editableTextState, {
  ReaderThemeKind? readerTheme,
}) {
  final byType = <ContextMenuButtonType, ContextMenuButtonItem>{};
  for (final item in editableTextState.contextMenuButtonItems) {
    if (_kAllowedMenuTypes.contains(item.type) &&
        !byType.containsKey(item.type)) {
      byType[item.type] = item;
    }
  }

  final filtered = <ContextMenuButtonItem>[
    for (final type in _kAllowedMenuTypes)
      if (byType.containsKey(type)) byType[type]!,
  ];

  if (filtered.isEmpty) {
    return const SizedBox.shrink();
  }

  final Color bgColor;
  final Color borderColor;
  final Color textColor;
  final Color dividerColor;
  if (readerTheme != null) {
    bgColor = readerTheme.cardSurface;
    borderColor = readerTheme.sheetBorder;
    textColor = readerTheme.textPrimary;
    dividerColor = readerTheme.border;
  } else {
    final palette = context.asb;
    bgColor = palette.surface;
    borderColor = palette.border;
    textColor = palette.textPrimary;
    dividerColor = palette.border;
  }

  final anchors = editableTextState.contextMenuAnchors;

  return TextSelectionToolbar(
    anchorAbove: anchors.primaryAnchor,
    anchorBelow: anchors.secondaryAnchor ?? anchors.primaryAnchor,
    toolbarBuilder: (ctx, child) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Material(
          key: const ValueKey<String>('asb_text_context_menu'),
          color: Colors.transparent,
          child: Container(
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      );
    },
    children: [
      for (var i = 0; i < filtered.length; i++)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (i > 0)
              Container(
                width: 1,
                height: 18,
                color: dividerColor,
              ),
            InkWell(
              mouseCursor: SystemMouseCursors.click,
              onTap: filtered[i].onPressed,
              splashColor: AsbColors.ochre.withValues(alpha: 0.14),
              highlightColor: AsbColors.ochre.withValues(alpha: 0.10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(
                  _labelForType(filtered[i].type),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
              ),
            ),
          ],
        ),
    ],
  );
}
