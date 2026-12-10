import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../gift/gift_card_widget.dart';

const String _kShareQuoteMarkSvg =
    '<svg viewBox="0 -960 960 960" aria-hidden="true">'
    '<path fill="currentColor" d="m248-240 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T458-480L320-240h-72Zm360 0 94-162q-5 1-11 1.5t-11 .5q-66 0-113-47t-47-113q0-66 47-113t113-47q66 0 113 47t47 113q0 21-5.5 41T818-480L680-240h-72Z"/>'
    '</svg>';

const String _kShareCloseSvg =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round">'
    '<line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/>'
    '</svg>';

/// Exact 6 quote-card themes from `asbpub/css/src/21-reader-annotations.css:33-214`.
class QuoteCardThemeSpec {
  const QuoteCardThemeSpec({
    required this.id,
    required this.label,
    required this.sheetBg,
    required this.boxInk,
    required this.frame,
    required this.background,
    required this.textPrimary,
    required this.soft,
    required this.ink,
    required this.band,
    required this.rule,
    required this.mark,
    this.useMutedRule = false,
  });

  final String id;
  final String label;
  final Color sheetBg;
  final Color boxInk;
  final Color frame;
  final Color background; // --card-bg
  final Color textPrimary; // --card-ink
  final Color soft; // --card-soft
  final Color ink; // --card-muted (alias kept compatible with tests)
  final Color band; // --card-band
  final Color rule; // --card-rule
  final Color mark; // --card-mark
  final bool useMutedRule;

  static const all = [
    QuoteCardThemeSpec(
      id: 'light',
      label: 'روشن',
      sheetBg: Color(0xFFFBF8F0),
      boxInk: Color(0xFF787168),
      frame: Color(0xFFE8E2D4),
      background: Color(0xFFFCFAF5),
      textPrimary: Color(0xFF1B1915),
      soft: Color(0xFF443F37),
      ink: Color(0xFF787168),
      band: Color(0xFFF1ECE1),
      rule: Color(0x211B1915),
      mark: Color(0xFF857A6A),
    ),
    QuoteCardThemeSpec(
      id: 'sepia',
      label: 'کاغذی',
      sheetBg: Color(0xFFF0E6CF),
      boxInk: Color(0xFF6C6047),
      frame: Color(0xFFDFD0AF),
      background: Color(0xFFF5EBD5),
      textPrimary: Color(0xFF2A2217),
      soft: Color(0xFF4E4433),
      ink: Color(0xFF6C6047),
      band: Color(0xFFEADFC3),
      rule: Color(0x292A2217),
      mark: Color(0xFF7E6440),
    ),
    QuoteCardThemeSpec(
      id: 'dark',
      label: 'تیره',
      sheetBg: Color(0xFF1E1E1E),
      boxInk: Color(0xFF9A9488),
      frame: Color(0xFF1A1A1A),
      background: Color(0xFF0D0D0D),
      textPrimary: Color(0xFFF4F1EA),
      soft: Color(0xFFCFC9BE),
      ink: Color(0xFF9A9488),
      band: Color(0xFF181818),
      rule: Color(0x2BF4F1EA),
      mark: Color(0xFFF4F1EA),
      useMutedRule: true,
    ),
    QuoteCardThemeSpec(
      id: 'gold',
      label: 'طلایی',
      sheetBg: Color(0xFFF8E09A),
      boxInk: Color(0xFF5C4708),
      frame: Color(0xFFE2B53A),
      background: Color(0xFFF8E09A),
      textPrimary: Color(0xFF2A1F00),
      soft: Color(0xFF4A3A08),
      ink: Color(0xFF5C4708),
      band: Color(0xFFF0CF6C),
      rule: Color(0x292A1F00),
      mark: Color(0xFF8A5E00),
    ),
    QuoteCardThemeSpec(
      id: 'rose',
      label: 'گلبهی',
      sheetBg: Color(0xFFFBE9E7),
      boxInk: Color(0xFF7A4B4B),
      frame: Color(0xFFEBC3C3),
      background: Color(0xFFFBE9E7),
      textPrimary: Color(0xFF2B1111),
      soft: Color(0xFF4F2B2B),
      ink: Color(0xFF7A4B4B),
      band: Color(0xFFF4D3D0),
      rule: Color(0x262B1111),
      mark: Color(0xFFC93C3C),
    ),
    QuoteCardThemeSpec(
      id: 'sky',
      label: 'آبی',
      sheetBg: Color(0xFFE6F3FA),
      boxInk: Color(0xFF46677B),
      frame: Color(0xFFBFDDEE),
      background: Color(0xFFE6F3FA),
      textPrimary: Color(0xFF0F2330),
      soft: Color(0xFF2C4757),
      ink: Color(0xFF46677B),
      band: Color(0xFFCFE7F4),
      rule: Color(0x260F2330),
      mark: Color(0xFF1F8FC4),
    ),
  ];

  static QuoteCardThemeSpec byId(String id) {
    for (final spec in all) {
      if (spec.id == id) return spec;
    }
    return all.first;
  }
}

class QuoteStyledRun {
  const QuoteStyledRun({
    required this.text,
    this.bold = false,
    this.italic = false,
  });

  final String text;
  final bool bold;
  final bool italic;
}

class QuoteCardSheet extends StatefulWidget {
  const QuoteCardSheet({
    super.key,
    required this.quote,
    required this.bookTitle,
    this.author = '',
    this.fontFamily = AsbFonts.ui,
    this.initialThemeId = 'light',
    this.styledParagraphs,
  });

  final String quote;
  final String bookTitle;
  final String author;
  final String fontFamily;
  final String initialThemeId;
  final List<List<QuoteStyledRun>>? styledParagraphs;

  @override
  State<QuoteCardSheet> createState() => _QuoteCardSheetState();
}

class _QuoteCardSheetState extends State<QuoteCardSheet> {
  final _boundaryKey = GlobalKey();
  late QuoteCardThemeSpec _theme;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _theme = QuoteCardThemeSpec.byId(widget.initialThemeId);
  }

  Future<void> _sharePng() async {
    setState(() => _sharing = true);
    try {
      await shareBoundaryAsPng(
        boundaryKey: _boundaryKey,
        filename: 'asbpub-quote-${DateTime.now().millisecondsSinceEpoch}.png',
        shareText: '«${widget.quote}»\n— ${widget.bookTitle} | نشر اسب',
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaH = MediaQuery.sizeOf(context).height;
    final cardMaxW = math.min(400.0, (mediaH * 0.56) * (400 / 560));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(
        18,
        10,
        18,
        math.max(MediaQuery.paddingOf(context).bottom, 12) + 14,
      ),
      decoration: BoxDecoration(
        color: _theme.sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Bottom-sheet drag handle + website top-left close icon (no header title)
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: _theme.boxInk.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Row(
                children: [
                  const Spacer(),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => Navigator.of(context).pop(),
                      child: SizedBox(
                        width: 34,
                        height: 34,
                        child: Center(
                          child: SvgPicture.string(
                            _kShareCloseSvg,
                            width: 19,
                            height: 19,
                            colorFilter: ColorFilter.mode(
                              _theme.boxInk,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: cardMaxW),
                child: RepaintBoundary(
                  key: _boundaryKey,
                  child: AspectRatio(
                    aspectRatio: 400 / 560,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: _QuoteCardCanvas(
                        quote: widget.quote,
                        styledParagraphs: widget.styledParagraphs,
                        bookTitle: widget.bookTitle,
                        author: widget.author,
                        theme: _theme,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // 6 two-tone ring swatches (`21-reader-annotations.css:395-419`)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final spec in QuoteCardThemeSpec.all) ...[
                    _TwoToneCardSwatch(
                      spec: spec,
                      selected: _theme.id == spec.id,
                      onTap: () => setState(() => _theme = spec),
                    ),
                    if (spec != QuoteCardThemeSpec.all.last)
                      const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _sharing ? null : _sharePng,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'اشتراک‌گذاری',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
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

/// Fixed 400×560 virtual canvas matching `.share-card-export-wrapper` + `.share-card-canvas`.
class _QuoteCardCanvas extends StatelessWidget {
  const _QuoteCardCanvas({
    required this.quote,
    this.styledParagraphs,
    required this.bookTitle,
    required this.author,
    required this.theme,
  });

  final String quote;
  final List<List<QuoteStyledRun>>? styledParagraphs;
  final String bookTitle;
  final String author;
  final QuoteCardThemeSpec theme;

  @override
  Widget build(BuildContext context) {
    final sepColor = theme.useMutedRule
        ? theme.ink.withValues(alpha: 0.55)
        : theme.mark;

    return Container(
      width: 400,
      height: 560,
      color: theme.frame,
      padding: const EdgeInsets.all(12),
      child: Container(
        decoration: BoxDecoration(
          color: theme.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.rule, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // `.share-card-top` (20px 22px 0, 44px high, 40×40 quote mark + 40×40 horse)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                child: SizedBox(
                  height: 44,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Transform.translate(
                        offset: const Offset(0, -3),
                        child: SvgPicture.string(
                          _kShareQuoteMarkSvg,
                          width: 40,
                          height: 40,
                          colorFilter: ColorFilter.mode(
                            theme.mark,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                      SvgPicture.asset(
                        'assets/images/favicon.svg',
                        width: 40,
                        height: 40,
                        colorFilter: ColorFilter.mode(
                          theme.mark,
                          BlendMode.srcIn,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // `.share-card-text-container` (`padding: 20px 23px 24px`, centered, fitted)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(23, 20, 23, 24),
                  child: _FittedQuoteText(
                    quote: quote,
                    styledParagraphs: styledParagraphs,
                    color: theme.textPrimary,
                  ),
                ),
              ),
              // `.share-card-bar` (`margin: 0` inside canvas, `padding: 11px 22px 13px`)
              Container(
                padding: const EdgeInsets.fromLTRB(22, 11, 22, 13),
                decoration: BoxDecoration(
                  color: theme.band,
                  border: Border(
                    top: BorderSide(color: theme.rule, width: 1),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (author.trim().isNotEmpty) ...[
                      Text(
                        author.trim(),
                        textAlign: TextAlign.center,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          color: theme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        width: 46,
                        height: theme.useMutedRule ? 1 : 2,
                        color: sepColor,
                      ),
                      const SizedBox(height: 5),
                    ],
                    Text(
                      '«${bookTitle.trim()}»',
                      textAlign: TextAlign.center,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w400,
                        height: 1.35,
                        color: theme.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Exact Flutter port of `14-e-reader-engine.js:scaleShareCardText()`.
class _FittedQuoteText extends StatelessWidget {
  const _FittedQuoteText({
    required this.quote,
    this.styledParagraphs,
    required this.color,
  });

  final String quote;
  final List<List<QuoteStyledRun>>? styledParagraphs;
  final Color color;

  static double _leading(double px) =>
      px >= 25 ? 1.60 : px >= 21 ? 1.70 : px >= 18 ? 1.78 : 1.86;

  TextSpan _buildSpan(TextStyle baseStyle) {
    final paras = styledParagraphs;
    if (paras == null || paras.isEmpty) {
      return TextSpan(text: quote, style: baseStyle);
    }
    final children = <InlineSpan>[];
    for (var pIdx = 0; pIdx < paras.length; pIdx++) {
      if (pIdx > 0) {
        children.add(TextSpan(text: '\n', style: baseStyle));
      }
      for (final run in paras[pIdx]) {
        children.add(
          TextSpan(
            text: run.text,
            style: baseStyle.copyWith(
              fontWeight: run.bold ? FontWeight.w700 : FontWeight.w400,
              fontStyle: run.italic ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        );
      }
    }
    return TextSpan(style: baseStyle, children: children);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;

        bool fits(double fontSize, double height) {
          final span = _buildSpan(
            TextStyle(
              fontFamily: AsbFonts.ui,
              fontWeight: FontWeight.w400,
              fontSize: fontSize,
              height: height,
            ),
          );
          final painter = TextPainter(
            text: span,
            textAlign: TextAlign.start,
            textDirection: TextDirection.rtl,
            textScaler: TextScaler.noScaling,
          )..layout(maxWidth: maxW);
          return painter.height <= maxH + 0.5;
        }

        var px = 30.0;
        var lead = _leading(px);

        while (!fits(px, lead) && px > 15.0) {
          px -= 0.5;
          lead = _leading(px);
        }
        while (!fits(px, lead) && px > 13.0) {
          px -= 0.5;
          lead = _leading(px);
        }
        while (!fits(px, lead) && lead > 1.40) {
          lead -= 0.03;
        }
        while (!fits(px, _leading(px)) && px > 9.0) {
          px -= 0.5;
          lead = _leading(px);
        }
        while (!fits(px, lead) && lead > 1.20) {
          lead -= 0.03;
        }

        return Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text.rich(
            _buildSpan(
              TextStyle(
                fontFamily: AsbFonts.ui,
                fontWeight: FontWeight.w400,
                fontSize: px,
                height: lead,
                color: color,
              ),
            ),
            textAlign: TextAlign.start,
            textDirection: TextDirection.rtl,
            textScaler: TextScaler.noScaling,
          ),
        );
      },
    );
  }
}

class _TwoToneCardSwatch extends StatelessWidget {
  const _TwoToneCardSwatch({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final QuoteCardThemeSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: spec.label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AsbColors.ochre : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: spec.background,
              shape: BoxShape.circle,
              border: Border.all(color: spec.frame, width: 5),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x2E000000),
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
