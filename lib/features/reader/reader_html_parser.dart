import '../../core/models/work_detail.dart';
import 'reader_models.dart';

/// Deterministic HTML-to-ReaderBlock parser tailored to `build.py`'s frozen
/// `#p-xxxxxxxx` HTML output and Python-Markdown footnotes.
///
/// Preserves exact UTF-16 character offsets per paragraph so highlights and
/// notes stay 100% compatible with the web reader in Supabase.
abstract final class ReaderHtmlParser {
  static final _footnoteSectionRe = RegExp(
    r'<div[^>]*class="[^"]*footnote[^"]*"[^>]*>([\s\S]*?)</div>\s*$',
    caseSensitive: false,
  );
  static final _footnoteLiRe = RegExp(
    r'<li[^>]*id="([^"]+)"[^>]*>([\s\S]*?)</li>',
    caseSensitive: false,
  );
  static final _blockRe = RegExp(
    r'<(h[234]|p|blockquote|hr)\b([^>]*)>(?:([\s\S]*?)</\1>)?',
    caseSensitive: false,
  );
  static final _idAttrRe = RegExp(r'\bid="([^"]+)"', caseSensitive: false);
  static final _classAttrRe = RegExp(r'\bclass="([^"]+)"', caseSensitive: false);
  static final _fnRefRe = RegExp(
    r'<sup[^>]*id="fnref:([^"]+)"[^>]*>[\s\S]*?</sup>',
    caseSensitive: false,
  );

  static ParsedReaderDocument parse(
    String html, {
    List<LockedHeading> lockedHeadings = const [],
  }) {
    var working = html.trim();
    final footnotes = <ReaderFootnote>[];

    // 1. Extract trailing footnote block if present
    final fnSectionMatch = _footnoteSectionRe.firstMatch(working);
    if (fnSectionMatch != null) {
      final fnHtml = fnSectionMatch.group(1) ?? '';
      working = working.substring(0, fnSectionMatch.start).trim();
      var num = 1;
      for (final m in _footnoteLiRe.allMatches(fnHtml)) {
        final rawId = m.group(1) ?? 'fn:$num';
        final rawBody = (m.group(2) ?? '')
            .replaceAll(
              RegExp(r'<a[^>]*class="[^"]*footnote-backref[^"]*"[^>]*>[\s\S]*?</a>',
                  caseSensitive: false),
              '',
            );
        final text = _decodeEntities(_stripTags(rawBody)).trim();
        if (text.isNotEmpty) {
          footnotes.add(ReaderFootnote(number: num, id: rawId, text: text));
          num += 1;
        }
      }
    }

    // 2. Parse blocks preserving exact #p-* IDs and UTF-16 offsets
    final blocks = <ReaderBlock>[];
    final toc = <ReaderTocEntry>[];
    var prevWasParagraph = false;
    var autoIdx = 0;

    for (final m in _blockRe.allMatches(working)) {
      final tag = (m.group(1) ?? '').toLowerCase();
      final attrs = m.group(2) ?? '';
      final inner = m.group(3) ?? '';

      if (tag == 'hr') {
        blocks.add(
          ReaderBlock(
            id: 'hr-${autoIdx++}',
            type: ReaderBlockType.divider,
            plainText: '',
          ),
        );
        prevWasParagraph = false;
        continue;
      }

      // Skip soft-paywall CTA boxes if present in HTML
      final cls = _classAttrRe.firstMatch(attrs)?.group(1) ?? '';
      if (cls.contains('soft-paywall-cta')) continue;

      final id = _idAttrRe.firstMatch(attrs)?.group(1) ?? 'p-auto-${autoIdx++}';
      final parsed = _parseInline(inner, footnotes);
      if (parsed.plainText.isEmpty) continue;

      final type = switch (tag) {
        'h2' => ReaderBlockType.heading2,
        'h3' => ReaderBlockType.heading3,
        'h4' => ReaderBlockType.heading4,
        'blockquote' => ReaderBlockType.blockquote,
        _ => ReaderBlockType.paragraph,
      };

      final shouldIndent = type == ReaderBlockType.paragraph &&
          (prevWasParagraph || cls.contains('cont-para'));

      final blockIndex = blocks.length;
      blocks.add(
        ReaderBlock(
          id: id,
          type: type,
          plainText: parsed.plainText,
          inlineSpans: parsed.spans,
          footnoteRefs: parsed.fnRefs,
          indentFirstLine: shouldIndent,
        ),
      );

      if (type == ReaderBlockType.heading2 ||
          type == ReaderBlockType.heading3 ||
          type == ReaderBlockType.heading4) {
        toc.add(
          ReaderTocEntry(
            id: id,
            level: int.tryParse(tag.substring(1)) ?? 2,
            title: parsed.plainText,
            blockIndex: blockIndex,
          ),
        );
        prevWasParagraph = false;
      } else {
        prevWasParagraph = type == ReaderBlockType.paragraph;
      }
    }

    // 3. Append locked headings for premium previews
    for (var i = 0; i < lockedHeadings.length; i++) {
      final h = lockedHeadings[i];
      toc.add(
        ReaderTocEntry(
          id: 'locked-$i',
          level: int.tryParse(h.level.replaceAll(RegExp(r'[^0-9]'), '')) ?? 2,
          title: h.text,
          blockIndex: -1,
          isLocked: true,
        ),
      );
    }

    return ParsedReaderDocument(
      blocks: blocks,
      footnotes: footnotes,
      toc: toc,
    );
  }

  static ({
    String plainText,
    List<ReaderInlineSpan> spans,
    List<ReaderFootnoteRef> fnRefs,
  }) _parseInline(String rawHtml, List<ReaderFootnote> footnotes) {
    final buffer = StringBuffer();
    final spans = <ReaderInlineSpan>[];
    final fnRefs = <ReaderFootnoteRef>[];

    // Replace footnote <sup> markers with a sentinel so we know exact UTF-16 offsets
    var cursor = 0;
    final tokenRe = RegExp(
      r'(<sup[^>]*id="fnref:([^"]+)"[^>]*>[\s\S]*?</sup>)|(</?(?:strong|b|em|i|br)\b[^>]*>)|(<[^>]+>)',
      caseSensitive: false,
    );

    var boldDepth = 0;
    var italicDepth = 0;

    void appendText(String rawSegment) {
      if (rawSegment.isEmpty) return;
      final decoded = _decodeEntities(rawSegment)
          .replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      if (decoded.isEmpty) return;
      final start = buffer.length;
      buffer.write(decoded);
      final end = buffer.length;
      if (boldDepth > 0 || italicDepth > 0) {
        spans.add(
          ReaderInlineSpan(
            start: start,
            end: end,
            bold: boldDepth > 0,
            italic: italicDepth > 0,
          ),
        );
      }
    }

    for (final m in tokenRe.allMatches(rawHtml)) {
      if (m.start > cursor) {
        appendText(rawHtml.substring(cursor, m.start));
      }

      if (m.group(1) != null) {
        // Footnote superscript marker
        final refKey = m.group(2) ?? '';
        final fnId = 'fn:$refKey';
        var number = int.tryParse(refKey) ?? (fnRefs.length + 1);
        for (final f in footnotes) {
          if (f.id == fnId) {
            number = f.number;
            break;
          }
        }
        fnRefs.add(
          ReaderFootnoteRef(
            number: number,
            id: fnId,
            offset: buffer.length,
          ),
        );
      } else if (m.group(3) != null) {
        final tag = m.group(3)!.toLowerCase();
        if (tag.startsWith('<br')) {
          buffer.write('\n');
        } else if (tag.startsWith('<strong') || tag.startsWith('<b')) {
          boldDepth += 1;
        } else if (tag.startsWith('</strong') || tag.startsWith('</b')) {
          if (boldDepth > 0) boldDepth -= 1;
        } else if (tag.startsWith('<em') || tag.startsWith('<i')) {
          italicDepth += 1;
        } else if (tag.startsWith('</em') || tag.startsWith('</i')) {
          if (italicDepth > 0) italicDepth -= 1;
        }
      }
      cursor = m.end;
    }

    if (cursor < rawHtml.length) {
      appendText(rawHtml.substring(cursor));
    }

    // Trim leading/trailing spaces while adjusting offsets cleanly
    final raw = buffer.toString();
    final trimmedLeft = raw.trimLeft();
    final leftShift = raw.length - trimmedLeft.length;
    final finalStr = trimmedLeft.trimRight();

    final adjustedSpans = <ReaderInlineSpan>[];
    for (final s in spans) {
      final ns = (s.start - leftShift).clamp(0, finalStr.length);
      final ne = (s.end - leftShift).clamp(0, finalStr.length);
      if (ne > ns) {
        adjustedSpans.add(
          ReaderInlineSpan(
            start: ns,
            end: ne,
            bold: s.bold,
            italic: s.italic,
          ),
        );
      }
    }

    final adjustedFnRefs = [
      for (final f in fnRefs)
        ReaderFootnoteRef(
          number: f.number,
          id: f.id,
          offset: (f.offset - leftShift).clamp(0, finalStr.length),
        ),
    ];

    return (plainText: finalStr, spans: adjustedSpans, fnRefs: adjustedFnRefs);
  }

  static String _stripTags(String input) =>
      input.replaceAll(_fnRefRe, '').replaceAll(RegExp(r'<[^>]+>'), '');

  static String _decodeEntities(String input) {
    return input
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&zwnj;', '\u200c')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&hellip;', '…');
  }
}
