import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';
import '../gift/gift_card_widget.dart';

/// Exact 6 quote-card themes from `asbpub/css/src/21-reader-annotations.css`.
class QuoteCardThemeSpec {
  const QuoteCardThemeSpec({
    required this.id,
    required this.label,
    required this.background,
    required this.ink,
    required this.textPrimary,
  });

  final String id;
  final String label;
  final Color background;
  final Color ink;
  final Color textPrimary;

  static const all = [
    QuoteCardThemeSpec(
      id: 'light',
      label: 'روشن',
      background: Color(0xFFFBF8F0),
      ink: Color(0xFF787168),
      textPrimary: Color(0xFF1A1A1A),
    ),
    QuoteCardThemeSpec(
      id: 'sepia',
      label: 'کاهی',
      background: Color(0xFFF0E6CF),
      ink: Color(0xFF6C6047),
      textPrimary: Color(0xFF2B2118),
    ),
    QuoteCardThemeSpec(
      id: 'dark',
      label: 'تیره',
      background: Color(0xFF1E1E1E),
      ink: Color(0xFF9A9488),
      textPrimary: Color(0xFFEAEAEA),
    ),
    QuoteCardThemeSpec(
      id: 'gold',
      label: 'طلایی',
      background: Color(0xFFF8E09A),
      ink: Color(0xFF5C4708),
      textPrimary: Color(0xFF2B2118),
    ),
    QuoteCardThemeSpec(
      id: 'rose',
      label: 'رز',
      background: Color(0xFFFBE9E7),
      ink: Color(0xFF7A4B4B),
      textPrimary: Color(0xFF2B1C1C),
    ),
    QuoteCardThemeSpec(
      id: 'sky',
      label: 'آسمانی',
      background: Color(0xFFE6F3FA),
      ink: Color(0xFF46677B),
      textPrimary: Color(0xFF1A2833),
    ),
  ];
}

class QuoteCardSheet extends StatefulWidget {
  const QuoteCardSheet({
    super.key,
    required this.quote,
    required this.bookTitle,
    this.author = '',
    this.fontFamily = AsbFonts.reading,
  });

  final String quote;
  final String bookTitle;
  final String author;
  final String fontFamily;

  @override
  State<QuoteCardSheet> createState() => _QuoteCardSheetState();
}

class _QuoteCardSheetState extends State<QuoteCardSheet> {
  final _boundaryKey = GlobalKey();
  QuoteCardThemeSpec _theme = QuoteCardThemeSpec.all.first;
  bool _sharing = false;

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
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      decoration: BoxDecoration(
        color: _theme.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'کارت نقل‌قول',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontWeight: FontWeight.w600,
                    color: _theme.ink,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: _theme.ink),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: RepaintBoundary(
                key: _boundaryKey,
                child: AspectRatio(
                  aspectRatio: 400 / 560,
                  child: Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      color: _theme.background,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _theme.ink.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.topRight,
                          child: Text(
                            '«',
                            style: TextStyle(
                              fontSize: 38,
                              height: 0.8,
                              color: AsbColors.ochre.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Center(
                            child: Text(
                              widget.quote,
                              textAlign: TextAlign.justify,
                              style: TextStyle(
                                fontFamily: widget.fontFamily,
                                fontSize: 16.5,
                                height: 1.9,
                                color: _theme.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Divider(color: _theme.ink.withValues(alpha: 0.2)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.bookTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.reading,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13.5,
                                      color: _theme.textPrimary,
                                    ),
                                  ),
                                  if (widget.author.isNotEmpty)
                                    Text(
                                      widget.author,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: _theme.ink,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            SvgPicture.asset(
                              'assets/images/favicon.svg',
                              width: 24,
                              height: 24,
                              colorFilter: ColorFilter.mode(
                                _theme.ink,
                                BlendMode.srcIn,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 6 theme swatches
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final spec in QuoteCardThemeSpec.all)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: InkWell(
                      onTap: () => setState(() => _theme = spec),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: spec.background,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _theme.id == spec.id
                                ? AsbColors.ochre
                                : spec.ink.withValues(alpha: 0.4),
                            width: _theme.id == spec.id ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _sharing ? null : _sharePng,
                icon: const Icon(Icons.share_rounded, size: 18),
                label: const Text('اشتراک‌گذاری تصویر کارت'),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
