import 'package:flutter/material.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import 'reader_models.dart';
import 'reader_settings_provider.dart';

/// Floating dark charcoal top pill matching the exact web reader screenshot:
/// Close | Settings | TOC | Search | Footnotes | Offline-Saved Check
class ReaderTopBarPill extends StatelessWidget {
  const ReaderTopBarPill({
    super.key,
    required this.isOfflineSaved,
    required this.onClose,
    required this.onSettings,
    required this.onToc,
    required this.onSearch,
    required this.onFootnotes,
    required this.onToggleOffline,
  });

  final bool isOfflineSaved;
  final VoidCallback onClose;
  final VoidCallback onSettings;
  final VoidCallback onToc;
  final VoidCallback onSearch;
  final VoidCallback onFootnotes;
  final VoidCallback onToggleOffline;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xEE1A1A1A),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PillIcon(icon: Icons.close_rounded, tooltip: 'بستن', onTap: onClose),
          Container(
            width: 1,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: Colors.white24,
          ),
          _PillIcon(
            icon: Icons.settings_outlined,
            tooltip: 'تنظیمات مطالعه',
            onTap: onSettings,
          ),
          _PillIcon(
            icon: Icons.format_list_bulleted_rounded,
            tooltip: 'فهرست مطالب',
            onTap: onToc,
          ),
          _PillIcon(
            icon: Icons.search_rounded,
            tooltip: 'جست‌وجو در متن',
            onTap: onSearch,
          ),
          _PillIcon(
            icon: Icons.menu_book_outlined,
            tooltip: 'پانویس‌ها و نشانک‌ها',
            onTap: onFootnotes,
          ),
          _PillIcon(
            icon: isOfflineSaved
                ? Icons.check_circle_outline_rounded
                : Icons.download_for_offline_outlined,
            tooltip: isOfflineSaved
                ? 'ذخیره‌شده برای مطالعه‌ی آفلاین'
                : 'ذخیره برای مطالعه‌ی آفلاین',
            color: isOfflineSaved ? AsbColors.ochre : Colors.white,
            onTap: onToggleOffline,
          ),
        ],
      ),
    );
  }
}

class _PillIcon extends StatelessWidget {
  const _PillIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 21, color: color),
    );
  }
}

/// Floating dark charcoal bottom progress pill matching the exact web reader screenshot.
class ReaderBottomProgressPill extends StatelessWidget {
  const ReaderBottomProgressPill({
    super.key,
    required this.percent,
    required this.onSeek,
  });

  final double percent;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0.0, 100.0);
    return Container(
      width: 280,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xEE1A1A1A),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3D000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: AsbColors.ochre,
                inactiveTrackColor: Colors.white24,
                thumbColor: AsbColors.ochre,
              ),
              child: Slider(
                value: clamped,
                min: 0,
                max: 100,
                onChanged: onSeek,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${PersianUtils.toPersianDigits(clamped.round())}٪',
            style: const TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating dark selection action pill matching the exact screenshot:
/// [Ochre] [Red] [Blue] | [Note] [Bookmark] [Share Quote]
class ReaderSelectionPill extends StatelessWidget {
  const ReaderSelectionPill({
    super.key,
    required this.onHighlight,
    required this.onNote,
    required this.onBookmark,
    required this.onShareQuote,
    required this.onDismiss,
  });

  final ValueChanged<String> onHighlight;
  final VoidCallback onNote;
  final VoidCallback onBookmark;
  final VoidCallback onShareQuote;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xF51A1A1A),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ColorDot(color: AsbColors.ochre, onTap: () => onHighlight('yellow')),
          const SizedBox(width: 10),
          _ColorDot(
            color: AsbColors.highlightRed,
            onTap: () => onHighlight('red'),
          ),
          const SizedBox(width: 10),
          _ColorDot(
            color: AsbColors.highlightBlue,
            onTap: () => onHighlight('blue'),
          ),
          Container(
            width: 1,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: Colors.white24,
          ),
          _PillIcon(
            icon: Icons.chat_bubble_outline_rounded,
            tooltip: 'یادداشت',
            onTap: onNote,
          ),
          _PillIcon(
            icon: Icons.bookmark_border_rounded,
            tooltip: 'نشانک',
            onTap: onBookmark,
          ),
          _PillIcon(
            icon: Icons.share_outlined,
            tooltip: 'کارت نقل‌قول',
            onTap: onShareQuote,
          ),
          _PillIcon(
            icon: Icons.close_rounded,
            tooltip: 'بستن',
            color: Colors.white60,
            onTap: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Floating RTL note card matching the exact screenshot:
/// Cream/theme surface with thick ochre right border, RTL prose, edit pencil on left.
class ReaderNoteFloatingCard extends StatelessWidget {
  const ReaderNoteFloatingCard({
    super.key,
    required this.note,
    required this.theme,
    required this.onEdit,
    required this.onClose,
  });

  final ReaderNoteItem note;
  final ReaderThemeKind theme;
  final VoidCallback onEdit;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onTap: onClose,
        child: Container(
          decoration: BoxDecoration(
            color: theme.cardSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2E000000),
                blurRadius: 20,
                offset: Offset(0, 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: AsbColors.ochre),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Directionality(
                            textDirection: TextDirection.rtl,
                            child: Text(
                              note.noteText,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontFamily: AsbFonts.primary,
                                fontSize: 13.5,
                                height: 1.75,
                                color: theme.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: onEdit,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: theme.border),
                            ),
                            child: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: theme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating footnote card matching the exact screenshot:
/// Header: `پانویس ۱ از ۱۵` + close `×`, bidi body, footer `فهرست پانویس‌ها`.
class ReaderFootnoteCard extends StatelessWidget {
  const ReaderFootnoteCard({
    super.key,
    required this.footnote,
    required this.totalFootnotes,
    required this.theme,
    required this.onClose,
    required this.onOpenAllFootnotes,
  });

  final ReaderFootnote footnote;
  final int totalFootnotes;
  final ReaderThemeKind theme;
  final VoidCallback onClose;
  final VoidCallback onOpenAllFootnotes;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: theme.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E000000),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 8),
            child: Row(
              children: [
                const SizedBox(width: 24),
                Expanded(
                  child: Text(
                    'پانویس ${PersianUtils.toPersianDigits(footnote.number)} از ${PersianUtils.toPersianDigits(totalFootnotes)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AsbColors.ochre,
                    ),
                  ),
                ),
                InkWell(
                  onTap: onClose,
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              footnote.text,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                height: 1.75,
                color: theme.textPrimary,
              ),
            ),
          ),
          Divider(height: 1, color: theme.border),
          InkWell(
            onTap: onOpenAllFootnotes,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(16),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 11),
              child: Text(
                'فهرست پانویس‌ها',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AsbColors.ochre,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Settings bottom sheet matching the exact web reader screenshot:
/// رنگ زمینه (3 circles), نوع قلم (2x2), اندازه‌ی قلم (+الف / -الف), فاصله‌ی سطرها (4 buttons).
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.settings,
    required this.onThemeChanged,
    required this.onFontChanged,
    required this.onIncreaseSize,
    required this.onDecreaseSize,
    required this.onLineHeightChanged,
  });

  final ReaderSettings settings;
  final ValueChanged<ReaderThemeKind> onThemeChanged;
  final ValueChanged<ReaderFontKind> onFontChanged;
  final VoidCallback onIncreaseSize;
  final VoidCallback onDecreaseSize;
  final ValueChanged<double> onLineHeightChanged;

  @override
  Widget build(BuildContext context) {
    final t = settings.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      decoration: BoxDecoration(
        color: t.cardSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: t.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'رنگ زمینه',
            style: TextStyle(fontSize: 12.5, color: t.textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _ThemeCircle(
                color: AsbColors.lightSurface,
                selected: settings.theme == ReaderThemeKind.light,
                onTap: () => onThemeChanged(ReaderThemeKind.light),
              ),
              const SizedBox(width: 14),
              _ThemeCircle(
                color: AsbColors.sepiaBody,
                selected: settings.theme == ReaderThemeKind.sepia,
                onTap: () => onThemeChanged(ReaderThemeKind.sepia),
              ),
              const SizedBox(width: 14),
              _ThemeCircle(
                color: AsbColors.charcoalDark,
                selected: settings.theme == ReaderThemeKind.dark,
                onTap: () => onThemeChanged(ReaderThemeKind.dark),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: t.border),
          const SizedBox(height: 12),
          Text(
            'نوع قلم',
            style: TextStyle(fontSize: 12.5, color: t.textSecondary),
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 3.3,
            children: [
              for (final font in ReaderFontKind.values)
                InkWell(
                  onTap: () => onFontChanged(font),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: settings.font == font
                          ? AsbColors.ochre
                          : t.background,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: settings.font == font
                            ? AsbColors.ochre
                            : t.border,
                      ),
                    ),
                    child: Text(
                      font.label,
                      style: TextStyle(
                        fontFamily: font.fontFamily,
                        fontWeight: FontWeight.w600,
                        color: settings.font == font
                            ? Colors.white
                            : t.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: t.border),
          const SizedBox(height: 12),
          Text(
            'اندازه‌ی قلم',
            style: TextStyle(fontSize: 12.5, color: t.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: onIncreaseSize,
                child: Text(
                  'الف+',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              TextButton(
                onPressed: onDecreaseSize,
                child: Text(
                  'الف-',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: t.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: t.border),
          const SizedBox(height: 12),
          Text(
            'فاصله‌ی سطرها',
            style: TextStyle(fontSize: 12.5, color: t.textSecondary),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final lh in readerLineHeightPresets)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: InkWell(
                    onTap: () => onLineHeightChanged(lh),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 44,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (settings.lineHeight - lh).abs() < 0.05
                            ? AsbColors.ochre
                            : t.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (settings.lineHeight - lh).abs() < 0.05
                              ? AsbColors.ochre
                              : t.border,
                        ),
                      ),
                      child: Icon(
                        Icons.format_align_justify_rounded,
                        size: 20,
                        color: (settings.lineHeight - lh).abs() < 0.05
                            ? Colors.white
                            : t.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}

class _ThemeCircle extends StatelessWidget {
  const _ThemeCircle({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AsbColors.ochre : const Color(0xFFBDB5A1),
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

/// In-book search bottom sheet matching the exact screenshot:
/// Ochre-bordered input, `۶۰ مورد پیدا شد`, cards with ochre right accent bar & yellow match.
class ReaderSearchSheet extends StatefulWidget {
  const ReaderSearchSheet({
    super.key,
    required this.blocks,
    required this.theme,
    required this.onSelectMatch,
  });

  final List<ReaderBlock> blocks;
  final ReaderThemeKind theme;
  final void Function(int blockIndex, String query) onSelectMatch;

  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<({int blockIndex, String snippet, String match})> _search() {
    final q = _query.trim();
    if (q.isEmpty) return const [];
    final normQ = PersianUtils.normalizeForSearch(q);
    final results = <({int blockIndex, String snippet, String match})>[];

    for (var i = 0; i < widget.blocks.length; i++) {
      final text = widget.blocks[i].plainText;
      if (text.isEmpty) continue;
      final normText = PersianUtils.normalizeForSearch(text);
      var pos = normText.indexOf(normQ);
      if (pos < 0) continue;
      final start = (pos - 36).clamp(0, text.length);
      final end = (pos + q.length + 54).clamp(0, text.length);
      final prefix = start > 0 ? '… ' : '';
      final suffix = end < text.length ? ' …' : '';
      results.add((
        blockIndex: i,
        snippet: '$prefix${text.substring(start, end)}$suffix',
        match: q,
      ));
    }
    return results;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final matches = _search();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: t.cardSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: t.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(color: t.textPrimary),
                decoration: InputDecoration(
                  hintText: 'جست‌وجو در متن اثر…',
                  hintStyle: TextStyle(color: t.textSecondary),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AsbColors.ochre, width: 1.4),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AsbColors.ochre, width: 1.8),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (_query.trim().isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${PersianUtils.toPersianDigits(matches.length)} مورد پیدا شد',
                    style: TextStyle(fontSize: 12, color: t.textSecondary),
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  itemCount: matches.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = matches[index];
                    return InkWell(
                      onTap: () {
                        Navigator.of(context).pop();
                        widget.onSelectMatch(item.blockIndex, item.match);
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: t.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: t.border),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(width: 3.5, color: AsbColors.ochre),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: _HighlightedSnippet(
                                    snippet: item.snippet,
                                    query: item.match,
                                    textColor: t.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _HighlightedSnippet extends StatelessWidget {
  const _HighlightedSnippet({
    required this.snippet,
    required this.query,
    required this.textColor,
  });

  final String snippet;
  final String query;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final idx = snippet.indexOf(query);
    if (idx < 0 || query.isEmpty) {
      return Text(
        snippet,
        style: TextStyle(color: textColor, height: 1.75),
      );
    }
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontFamily: AsbFonts.primary,
          fontSize: 14,
          color: textColor,
          height: 1.75,
        ),
        children: [
          TextSpan(text: snippet.substring(0, idx)),
          TextSpan(
            text: snippet.substring(idx, idx + query.length),
            style: TextStyle(
              backgroundColor: AsbColors.ochre.withValues(alpha: 0.35),
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: snippet.substring(idx + query.length)),
        ],
      ),
    );
  }
}
