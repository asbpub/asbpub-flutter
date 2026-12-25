import 'dart:isolate';

import 'package:flutter/material.dart' show TextAlign, visibleForTesting;

import '../../core/config/app_config.dart';
import '../../core/models/work_detail.dart';
import '../../core/utils/persian_utils.dart';
import 'reader_models.dart';

/// Deterministic HTML-to-ReaderBlock parser tailored to `build.py`'s frozen
/// `#p-xxxxxxxx` HTML output and Python-Markdown footnotes.
///
/// Preserves exact UTF-16 character offsets per paragraph so highlights and
/// notes stay 100% compatible with the web reader in Supabase.
abstract final class ReaderHtmlParser {
  static const int _maxCachedDocs = 6;
  static const int _isolateThresholdChars = 24000;
  static final Map<String, ParsedReaderDocument> _parsedCache =
      <String, ParsedReaderDocument>{};

  @visibleForTesting
  static void clearCacheForTest() => _parsedCache.clear();

  static String buildCacheKey({
    required String slug,
    required String html,
    required bool isSampleLocked,
    required bool stopAtSoftPaywall,
    int lockedHeadingsCount = 0,
  }) =>
      '${slug.trim()}:${html.length}:${html.hashCode}:${isSampleLocked ? 1 : 0}:${stopAtSoftPaywall ? 1 : 0}:$lockedHeadingsCount';

  static ParsedReaderDocument? getCached(String cacheKey) {
    if (cacheKey.isEmpty) return null;
    final hit = _parsedCache.remove(cacheKey);
    if (hit != null) {
      _parsedCache[cacheKey] = hit;
    }
    return hit;
  }

  static void _rememberDoc(String cacheKey, ParsedReaderDocument doc) {
    if (cacheKey.isEmpty || doc.blocks.isEmpty) return;
    _parsedCache.remove(cacheKey);
    _parsedCache[cacheKey] = doc;
    while (_parsedCache.length > _maxCachedDocs) {
      _parsedCache.remove(_parsedCache.keys.first);
    }
  }

  /// Parses [html] off the UI isolate when large and caches the result in RAM.
  static Future<ParsedReaderDocument> parseAsync(
    String html, {
    String? cacheKey,
    List<LockedHeading> lockedHeadings = const [],
    bool isSampleLocked = false,
    bool stopAtSoftPaywall = false,
  }) async {
    if (cacheKey != null) {
      final cached = getCached(cacheKey);
      if (cached != null) return cached;
    }
    final ParsedReaderDocument parsed;
    if (html.length > _isolateThresholdChars) {
      final headingsCopy = List<LockedHeading>.from(lockedHeadings);
      parsed = await Isolate.run(
        () => ReaderHtmlParser.parse(
          html,
          lockedHeadings: headingsCopy,
          isSampleLocked: isSampleLocked,
          stopAtSoftPaywall: stopAtSoftPaywall,
        ),
      );
    } else {
      parsed = ReaderHtmlParser.parse(
        html,
        lockedHeadings: lockedHeadings,
        isSampleLocked: isSampleLocked,
        stopAtSoftPaywall: stopAtSoftPaywall,
      );
    }
    if (cacheKey != null) {
      _rememberDoc(cacheKey, parsed);
    }
    return parsed;
  }
  static final _footnoteSectionRe = RegExp(
    r'<div[^>]*class="[^"]*\bfootnote\b[^"]*"[^>]*>([\s\S]*?)</div>',
    caseSensitive: false,
  );
  static final _footnoteLiRe = RegExp(
    r'<li[^>]*id="([^"]+)"[^>]*>([\s\S]*?)</li>',
    caseSensitive: false,
  );
  static final _blockRe = RegExp(
    r'(<div\b[^>]*class="[^"]*\b(?:scene-break|page-break)\b[^"]*"[^>]*>[\s\S]*?</div>)|'
    r'(<details\b([^>]*)>([\s\S]*?)</details>)|'
    r'(<div\b([^>]*)class="[^"]*\badmonition\b([^"]*)"[^>]*>([\s\S]*?)</div>)|'
    r'(<figure\b([^>]*)>([\s\S]*?)</figure>)|'
    r'(<(ol|ul)\b([^>]*)>([\s\S]*?)</\13>)|'
    r'(<(h[234]|p|blockquote|hr)\b([^>]*)>(?:([\s\S]*?)</\17>)?)',
    caseSensitive: false,
  );
  static final _summaryRe = RegExp(
    r'<summary\b[^>]*>([\s\S]*?)</summary>',
    caseSensitive: false,
  );
  static final _admonitionTitleRe = RegExp(
    r'<p\b[^>]*class="[^"]*\badmonition-title\b[^"]*"[^>]*>([\s\S]*?)</p>',
    caseSensitive: false,
  );
  static final _idAttrRe = RegExp(r'\bid="([^"]+)"', caseSensitive: false);
  static final _classAttrRe = RegExp(r'\bclass="([^"]+)"', caseSensitive: false);
  static final _dirAttrRe = RegExp(r'\bdir="([^"]+)"', caseSensitive: false);
  static final _imgRe = RegExp(
    r'<img\b([^>]*)>',
    caseSensitive: false,
  );
  static final _srcAttrRe = RegExp(r'\bsrc="([^"]+)"', caseSensitive: false);
  static final _altAttrRe = RegExp(r'\balt="([^"]*)"', caseSensitive: false);
  static final _figcaptionRe = RegExp(
    r'<figcaption\b[^>]*>([\s\S]*?)</figcaption>',
    caseSensitive: false,
  );
  static final _liRe = RegExp(
    r'<li\b([^>]*)>([\s\S]*?)</li>',
    caseSensitive: false,
  );
  static final _fnRefRe = RegExp(
    r'<sup[^>]*id="fnref\d*[:-]([^"]+)"[^>]*>[\s\S]*?</sup>',
    caseSensitive: false,
  );
  static final _tooltipAttrRe = RegExp(
    r'\bdata-tooltip="([^"]+)"',
    caseSensitive: false,
  );

  static ParsedReaderDocument parse(
    String html, {
    List<LockedHeading> lockedHeadings = const [],
    bool isSampleLocked = false,
    bool stopAtSoftPaywall = false,
  }) {
    var working = html.trim();
    final footnotes = <ReaderFootnote>[];

    // 1. Extract ALL footnote blocks anywhere in the document (e.g. when
    // `teaserHtml` and `paidHtml` are concatenated on unlocked paid works, both
    // carry `<div class="footnote">`) and deduplicate by normalized ID so body
    // notes stay unique and never leak as unstyled list items.
    final seenFnIds = <String>{};
    var fnNum = 1;
    for (final fnSectionMatch in _footnoteSectionRe.allMatches(working)) {
      final fnHtml = fnSectionMatch.group(1) ?? '';
      for (final m in _footnoteLiRe.allMatches(fnHtml)) {
        final fullMatch = m.group(0) ?? '';
        final gtIdx = fullMatch.indexOf('>');
        final openTag = gtIdx > 0 ? fullMatch.substring(0, gtIdx) : '';
        final rawId = m.group(1) ?? 'fn:$fnNum';
        final normId = rawId.trim().toLowerCase();
        if (normId.isNotEmpty && seenFnIds.contains(normId)) {
          continue;
        }
        final isTitleNote = normId == 'fn-title' ||
            RegExp(r'\btitle-note\b', caseSensitive: false).hasMatch(openTag);
        final rawBody = (m.group(2) ?? '').replaceAll(
          RegExp(
            r'<a[^>]*class="[^"]*footnote-backref[^"]*"[^>]*>[\s\S]*?</a>',
            caseSensitive: false,
          ),
          '',
        );
        final parsedFn = _parseInline(rawBody, const []);
        if (parsedFn.plainText.isNotEmpty) {
          if (normId.isNotEmpty) seenFnIds.add(normId);
          if (isTitleNote) {
            footnotes.add(
              ReaderFootnote(
                number: 0,
                id: rawId,
                text: parsedFn.plainText,
                inlineSpans: parsedFn.spans,
                isTitleNote: true,
              ),
            );
          } else {
            footnotes.add(
              ReaderFootnote(
                number: fnNum,
                id: rawId,
                text: parsedFn.plainText,
                inlineSpans: parsedFn.spans,
              ),
            );
            fnNum += 1;
          }
        }
      }
    }
    working = working.replaceAll(_footnoteSectionRe, '').trim();

    if (stopAtSoftPaywall) {
      final softMatch = RegExp(
        r'<div\b[^>]*class="[^"]*\bsoft-paywall-(?:fade|cta)\b[^"]*"|ASBSOFTSPLITPOINT',
        caseSensitive: false,
      ).firstMatch(working);
      if (softMatch != null) {
        working = working.substring(0, softMatch.start).trim();
      }
    }

    if (isSampleLocked) {
      final srcMatch = RegExp(
        r'<div\b[^>]*class="[^"]*\bsources-container\b[^"]*"',
        caseSensitive: false,
      ).firstMatch(working);
      if (srcMatch != null) {
        working = working.substring(0, srcMatch.start).trim();
      }
    }

    // 2. Parse blocks in exact document order preserving #p-* IDs and UTF-16 offsets
    final blocks = <ReaderBlock>[];
    final toc = <ReaderTocEntry>[];
    final sourcesToc = <ReaderTocEntry>[];
    int? sourcesStartBlockIndex;
    const sourcesWords = [
      'سرچشمه‌ها',
      'سرچشمه',
      'کتابنامه',
      'کتاب‌نامه',
      'منابع',
    ];
    final footnotesTitleRe = RegExp(r'^پانویس(?:[\s\u200C]*ها)?$');
    var prevWasParagraph = false;
    var prevWasColophon = false;
    var prevWasSceneOrHeading = false;
    var seenFirstProse = false;
    var autoIdx = 0;

    String toneFromClass(String cls) {
      final lower = cls.toLowerCase();
      if (lower.contains('tip')) return 'blue';
      if (lower.contains('warning') ||
          lower.contains('attention') ||
          lower.contains('caution') ||
          lower.contains('danger') ||
          lower.contains('error')) {
        return 'red';
      }
      return 'ochre';
    }

    String? colorFromClass(String cls) {
      if (cls.contains('color-ochre')) return 'ochre';
      if (cls.contains('color-blue')) return 'blue';
      if (cls.contains('color-red')) return 'red';
      if (cls.contains('color-white')) return 'white';
      if (cls.contains('color-gray')) return 'gray';
      return null;
    }

    for (final m in _blockRe.allMatches(working)) {
      if (m.group(1) != null) {
        // <div class="scene-break"> / <div class="page-break">
        blocks.add(
          ReaderBlock(
            id: 'sb-${autoIdx++}',
            type: ReaderBlockType.divider,
            plainText: '',
          ),
        );
        prevWasParagraph = false;
        prevWasColophon = false;
        prevWasSceneOrHeading = true;
        continue;
      }

      if (m.group(2) != null) {
        // <details ...><summary>Title</summary>...</details>
        final dAttrs = m.group(3) ?? '';
        final dInner = m.group(4) ?? '';
        final dCls = _classAttrRe.firstMatch(dAttrs)?.group(1) ?? '';
        final dId = _idAttrRe.firstMatch(dAttrs)?.group(1) ?? 'details-${autoIdx++}';
        final sumMatch = _summaryRe.firstMatch(dInner);
        final titleParsed = _parseInline(sumMatch?.group(1) ?? 'توضیحات', footnotes);
        final bodyRaw = sumMatch == null
            ? dInner
            : dInner.substring(0, sumMatch.start) + dInner.substring(sumMatch.end);
        final normalizedBody = bodyRaw
            .replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '<br><br>');
        final bodyParsed = _parseInline(normalizedBody, footnotes);
        if (bodyParsed.plainText.isNotEmpty || titleParsed.plainText.isNotEmpty) {
          blocks.add(
            ReaderBlock(
              id: dId,
              type: ReaderBlockType.details,
              plainText: bodyParsed.plainText,
              inlineSpans: bodyParsed.spans,
              footnoteRefs: bodyParsed.fnRefs,
              boxTitle: titleParsed.plainText,
              boxTone: toneFromClass(dCls),
            ),
          );
          prevWasParagraph = false;
          prevWasColophon = false;
          prevWasSceneOrHeading = false;
        }
        continue;
      }

      if (m.group(5) != null) {
        // <div class="admonition ...">...</div>
        final aPreAttrs = m.group(6) ?? '';
        final aCls = m.group(7) ?? '';
        final aInner = m.group(8) ?? '';
        final aId = _idAttrRe.firstMatch(aPreAttrs)?.group(1) ?? 'adm-${autoIdx++}';
        final titleMatch = _admonitionTitleRe.firstMatch(aInner);
        final titleParsed = titleMatch != null
            ? _parseInline(titleMatch.group(1) ?? '', footnotes)
            : null;
        final bodyRaw = titleMatch == null
            ? aInner
            : aInner.substring(0, titleMatch.start) +
                aInner.substring(titleMatch.end);
        final normalizedBody = bodyRaw
            .replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '<br><br>');
        final bodyParsed = _parseInline(normalizedBody, footnotes);
        if (bodyParsed.plainText.isNotEmpty) {
          blocks.add(
            ReaderBlock(
              id: aId,
              type: ReaderBlockType.admonition,
              plainText: bodyParsed.plainText,
              inlineSpans: bodyParsed.spans,
              footnoteRefs: bodyParsed.fnRefs,
              boxTitle: (titleParsed != null && titleParsed.plainText.isNotEmpty)
                  ? titleParsed.plainText
                  : null,
              boxTone: toneFromClass(aCls),
              colorClass: colorFromClass(aCls),
            ),
          );
          prevWasParagraph = false;
          prevWasColophon = false;
          prevWasSceneOrHeading = false;
        }
        continue;
      }

      if (m.group(9) != null) {
        // <figure ...>...</figure>
        final attrs = m.group(10) ?? '';
        final inner = m.group(11) ?? '';
        final imgMatch = _imgRe.firstMatch(inner);
        final imgAttrs = imgMatch?.group(1) ?? '';
        final rawSrc = _srcAttrRe.firstMatch(imgAttrs)?.group(1) ?? '';
        final rawAlt = _altAttrRe.firstMatch(imgAttrs)?.group(1) ?? '';
        final resolvedUrl =
            rawSrc.isNotEmpty ? AppConfig.resolveSiteUrl(rawSrc) : '';
        final figCapRaw = _figcaptionRe.firstMatch(inner)?.group(1) ?? '';
        final captionParsed = _parseInline(figCapRaw, footnotes);
        if (resolvedUrl.isNotEmpty || captionParsed.plainText.isNotEmpty) {
          final id =
              _idAttrRe.firstMatch(attrs)?.group(1) ?? 'fig-${autoIdx++}';
          blocks.add(
            ReaderBlock(
              id: id,
              type: ReaderBlockType.figure,
              plainText: captionParsed.plainText,
              inlineSpans: captionParsed.spans,
              footnoteRefs: captionParsed.fnRefs,
              imageUrl: resolvedUrl,
              imageAlt: _decodeEntities(rawAlt),
            ),
          );
          // Matches `.story-body figure+p` indent in `31-magazine-pages.css:483`
          prevWasParagraph = true;
          prevWasColophon = false;
          prevWasSceneOrHeading = false;
        }
        continue;
      }

      if (m.group(12) != null) {
        // <ol> or <ul> list
        final listTag = (m.group(13) ?? 'ul').toLowerCase();
        final listAttrs = m.group(14) ?? '';
        final listInner = m.group(15) ?? '';
        final listDir =
            _dirAttrRe.firstMatch(listAttrs)?.group(1)?.toLowerCase();
        var itemIdx = 0;
        for (final li in _liRe.allMatches(listInner)) {
          itemIdx += 1;
          final liAttrs = li.group(1) ?? '';
          final liInner = li.group(2) ?? '';
          final liDir = _dirAttrRe.firstMatch(liAttrs)?.group(1)?.toLowerCase();
          final liCls = _classAttrRe.firstMatch(liAttrs)?.group(1) ?? '';
          final isLtr = (liDir ?? listDir) == 'ltr';
          final parsed = _parseInline(liInner, footnotes);
          if (parsed.plainText.isEmpty) continue;
          final marker = listTag == 'ol'
              ? (isLtr
                  ? '$itemIdx.'
                  : '${PersianUtils.toPersianDigits(itemIdx)}.')
              : '•';
          blocks.add(
            ReaderBlock(
              id: _idAttrRe.firstMatch(liAttrs)?.group(1) ??
                  'li-${autoIdx++}',
              type: ReaderBlockType.listItem,
              plainText: parsed.plainText,
              inlineSpans: parsed.spans,
              footnoteRefs: parsed.fnRefs,
              listMarker: marker,
              isLtr: isLtr,
              colorClass: colorFromClass(liCls),
            ),
          );
        }
        prevWasParagraph = false;
        prevWasColophon = false;
        prevWasSceneOrHeading = false;
        continue;
      }

      // <(h2|h3|h4|p|blockquote|hr) ...>
      final tag = (m.group(17) ?? '').toLowerCase();
      final attrs = m.group(18) ?? '';
      final inner = m.group(19) ?? '';

      if (tag == 'hr') {
        blocks.add(
          ReaderBlock(
            id: 'hr-${autoIdx++}',
            type: ReaderBlockType.horizontalRule,
            plainText: '',
          ),
        );
        prevWasParagraph = false;
        prevWasColophon = false;
        prevWasSceneOrHeading = true;
        continue;
      }

      // Skip soft-paywall CTA boxes if present in HTML
      final cls = _classAttrRe.firstMatch(attrs)?.group(1) ?? '';
      if (cls.contains('soft-paywall-cta')) continue;

      final id = _idAttrRe.firstMatch(attrs)?.group(1) ?? 'p-auto-${autoIdx++}';
      final dir = _dirAttrRe.firstMatch(attrs)?.group(1)?.toLowerCase();
      final isLtr = dir == 'ltr';

      // Image-only <p><img ...></p> without figcaption
      if (tag == 'p') {
        final imgMatch = _imgRe.firstMatch(inner);
        if (imgMatch != null) {
          final withoutImg = _stripTags(inner.replaceAll(_imgRe, '')).trim();
          if (withoutImg.isEmpty) {
            final imgAttrs = imgMatch.group(1) ?? '';
            final rawSrc = _srcAttrRe.firstMatch(imgAttrs)?.group(1) ?? '';
            final rawAlt = _altAttrRe.firstMatch(imgAttrs)?.group(1) ?? '';
            final resolvedUrl =
                rawSrc.isNotEmpty ? AppConfig.resolveSiteUrl(rawSrc) : '';
            if (resolvedUrl.isNotEmpty) {
              blocks.add(
                ReaderBlock(
                  id: id,
                  type: ReaderBlockType.figure,
                  plainText: '',
                  imageUrl: resolvedUrl,
                  imageAlt: _decodeEntities(rawAlt),
                ),
              );
              prevWasParagraph = true;
              prevWasColophon = false;
              continue;
            }
          }
        }
      }

      final isPoem = tag == 'p' && cls.contains('poem');
      final isPullquote = tag == 'p' && cls.contains('pullquote');
      final isEditorialNote = tag == 'p' &&
          (cls.contains('author-note') ||
              cls.contains('translator-note') ||
              cls.contains('editor-note') ||
              cls.contains('note-line'));
      final normalizedInner = tag == 'blockquote'
          ? inner.replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '<br><br>')
          : inner;
      final parsed = _parseInline(
        normalizedInner,
        footnotes,
        preserveNewlines: isPoem,
      );
      if (parsed.plainText.isEmpty) continue;

      final type = switch (tag) {
        'h2' => ReaderBlockType.heading2,
        'h3' => ReaderBlockType.heading3,
        'h4' => ReaderBlockType.heading4,
        'blockquote' => ReaderBlockType.blockquote,
        _ when isEditorialNote => ReaderBlockType.editorialNote,
        _ when isPullquote => ReaderBlockType.pullquote,
        _ when isPoem => ReaderBlockType.poem,
        _ => ReaderBlockType.paragraph,
      };

      if (isSampleLocked &&
          (type == ReaderBlockType.heading2 ||
              type == ReaderBlockType.heading3 ||
              type == ReaderBlockType.heading4)) {
        if (sourcesWords.any((w) => parsed.plainText.contains(w))) {
          break;
        }
      }

      final isColophon = cls.contains('colophon');
      final isSmall = cls.contains('small');
      final isAlignedSpecial = cls.contains('text-center') ||
          cls.contains('text-end') ||
          cls.contains('text-start');
      final hasNoIndentClass = cls.contains('no-indent') ||
          isAlignedSpecial ||
          isColophon ||
          isEditorialNote;
      final TextAlign? blockAlign = cls.contains('text-center')
          ? TextAlign.center
          : (cls.contains('text-end') || isColophon)
              ? TextAlign.end
              : (cls.contains('text-start') || isEditorialNote)
                  ? TextAlign.start
                  : null;

      final shouldIndent = type == ReaderBlockType.paragraph &&
          !hasNoIndentClass &&
          (prevWasParagraph || cls.contains('cont-para'));

      var isFirstProseParagraph = false;
      if (type == ReaderBlockType.paragraph &&
          !seenFirstProse &&
          !isColophon &&
          !isEditorialNote &&
          !isAlignedSpecial) {
        isFirstProseParagraph = true;
        seenFirstProse = true;
      }
      final isSceneStartParagraph = type == ReaderBlockType.paragraph &&
          prevWasSceneOrHeading &&
          !isColophon &&
          !isEditorialNote &&
          !isAlignedSpecial;

      final tightTop = isColophon && prevWasColophon;
      final afterColophon = !isColophon && prevWasColophon;
      final blockIndex = blocks.length;
      blocks.add(
        ReaderBlock(
          id: id,
          type: type,
          plainText: parsed.plainText,
          inlineSpans: parsed.spans,
          footnoteRefs: parsed.fnRefs,
          indentFirstLine: shouldIndent,
          isLtr: isLtr,
          isFirstProseParagraph: isFirstProseParagraph,
          isSceneStartParagraph: isSceneStartParagraph,
          isColophon: isColophon,
          isSmall: isSmall,
          tightTop: tightTop,
          afterColophon: afterColophon,
          colorClass: colorFromClass(cls),
          textAlign: blockAlign,
        ),
      );

      prevWasColophon = isColophon;
      if (type == ReaderBlockType.heading2 ||
          type == ReaderBlockType.heading3 ||
          type == ReaderBlockType.heading4) {
        if (footnotesTitleRe.hasMatch(parsed.plainText.trim())) {
          prevWasParagraph = false;
          prevWasSceneOrHeading = true;
          continue;
        }
        if (sourcesStartBlockIndex == null &&
            sourcesWords.any((w) => parsed.plainText.contains(w))) {
          sourcesStartBlockIndex = blockIndex;
        }
        final parsedLevel = int.tryParse(tag.substring(1)) ?? 2;
        final isRootSourcesHeading =
            sourcesStartBlockIndex != null && sourcesToc.isEmpty;
        final entry = ReaderTocEntry(
          id: id,
          level: isRootSourcesHeading ? 2 : parsedLevel,
          title: parsed.plainText,
          blockIndex: blockIndex,
        );
        if (sourcesStartBlockIndex != null) {
          sourcesToc.add(entry);
        } else {
          toc.add(entry);
        }
        prevWasParagraph = false;
        prevWasSceneOrHeading = true;
      } else if ((type == ReaderBlockType.paragraph ||
              type == ReaderBlockType.pullquote) &&
          !isColophon) {
        prevWasParagraph = true;
        prevWasSceneOrHeading = false;
      } else {
        prevWasParagraph = false;
        prevWasSceneOrHeading = false;
      }
    }

    // 3. When gated (sample or soft paywall), expose ONLY footnotes that were
    // actually referenced in the visible blocks so paid-section footnotes never
    // leak above the paywall.
    if (isSampleLocked || stopAtSoftPaywall) {
      final referencedIds = <String>{};
      final referencedNumbers = <int>{};
      for (final b in blocks) {
        for (final r in b.footnoteRefs) {
          if (r.id.isNotEmpty) referencedIds.add(r.id);
          referencedNumbers.add(r.number);
        }
      }
      footnotes.retainWhere(
        (fn) =>
            fn.isTitleNote ||
            referencedIds.contains(fn.id) ||
            referencedNumbers.contains(fn.number),
      );
    }
    footnotes.sort(
      (a, b) => a.isTitleNote == b.isTitleNote
          ? a.number.compareTo(b.number)
          : (a.isTitleNote ? -1 : 1),
    );

    // 4. Append locked headings for premium previews (never lock footnotes;
    // keep sources after footnotes).
    final lockedSources = <ReaderTocEntry>[];
    for (var i = 0; i < lockedHeadings.length; i++) {
      final h = lockedHeadings[i];
      final trimmed = h.text.trim();
      if (trimmed.isEmpty || footnotesTitleRe.hasMatch(trimmed)) continue;
      final entry = ReaderTocEntry(
        id: 'locked-$i',
        level: int.tryParse(h.level.replaceAll(RegExp(r'[^0-9]'), '')) ?? 2,
        title: trimmed,
        blockIndex: -1,
        isLocked: true,
      );
      if (sourcesWords.any((w) => trimmed.contains(w))) {
        lockedSources.add(entry);
      } else {
        toc.add(entry);
      }
    }

    // 5. Footnotes (always unlocked when visible) followed by Sources.
    if (footnotes.isNotEmpty) {
      toc.add(
        ReaderTocEntry(
          id: '__footnotes__',
          level: 2,
          title: footnotes.length == 1 ? 'پانویس' : 'پانویس‌ها',
          blockIndex: -2,
          isLocked: false,
        ),
      );
    }
    toc.addAll(sourcesToc);
    toc.addAll(lockedSources);

    return ParsedReaderDocument(
      blocks: blocks,
      footnotes: footnotes,
      toc: toc,
      sourcesStartBlockIndex: sourcesStartBlockIndex,
    );
  }

  static ({
    String plainText,
    List<ReaderInlineSpan> spans,
    List<ReaderFootnoteRef> fnRefs,
  }) _parseInline(
    String rawHtml,
    List<ReaderFootnote> footnotes, {
    bool preserveNewlines = false,
  }) {
    final buffer = StringBuffer();
    final spans = <ReaderInlineSpan>[];
    final fnRefs = <ReaderFootnoteRef>[];

    var cursor = 0;
    final tokenRe = RegExp(
      r'(<sup[^>]*id="fnref\d*([:-])([^"]+)"[^>]*>([\s\S]*?)</sup>)|'
      r'(<a\b[^>]*href="([^"]+)"[^>]*>)|'
      r'(</a>)|'
      r'(<span\b([^>]*)>)|'
      r'(</span>)|'
      r'(</?(?:strong|b|em|i|mark|del|sub|br)\b[^>]*>)|'
      r'(<[^>]+>)',
      caseSensitive: false,
    );

    var boldDepth = 0;
    var italicDepth = 0;
    var markDepth = 0;
    var strikeDepth = 0;
    var subDepth = 0;
    String? currentHref;
    final spanStack =
        <({String? colorClass, bool isSceneStart, bool isDropCap})>[];

    String? currentColorClass() {
      for (var i = spanStack.length - 1; i >= 0; i--) {
        if (spanStack[i].colorClass != null) return spanStack[i].colorClass;
      }
      return null;
    }

    bool inSceneStartSpan() => spanStack.any((s) => s.isSceneStart);
    bool inDropCapSpan() => spanStack.any((s) => s.isDropCap);

    void appendText(String rawSegment) {
      if (rawSegment.isEmpty) return;
      var decoded = _decodeEntities(rawSegment);
      if (preserveNewlines) {
        decoded = decoded
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n')
            .replaceAll(RegExp(r'[ \t]+'), ' ');
      } else {
        decoded = decoded.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      }
      if (decoded.isEmpty) return;
      final start = buffer.length;
      buffer.write(decoded);
      final end = buffer.length;
      final colorCls = currentColorClass();
      final sceneStart = inSceneStartSpan();
      final dropCap = inDropCapSpan();
      if (boldDepth > 0 ||
          italicDepth > 0 ||
          markDepth > 0 ||
          strikeDepth > 0 ||
          subDepth > 0 ||
          currentHref != null ||
          colorCls != null ||
          sceneStart ||
          dropCap) {
        spans.add(
          ReaderInlineSpan(
            start: start,
            end: end,
            bold: boldDepth > 0,
            italic: italicDepth > 0,
            href: currentHref,
            colorClass: colorCls,
            isSceneStart: sceneStart,
            isDropCap: dropCap,
            isMark: markDepth > 0,
            isStrike: strikeDepth > 0,
            isSub: subDepth > 0,
          ),
        );
      }
    }

    for (final m in tokenRe.allMatches(rawHtml)) {
      if (m.start > cursor) {
        appendText(rawHtml.substring(cursor, m.start));
      }

      if (m.group(1) != null) {
        // Footnote superscript marker (supports `fnref-1`, `fnref:1`, and `fnref2-1`)
        final sep = m.group(2) ?? '-';
        final refKey = m.group(3) ?? '';
        final supInner = m.group(4) ?? '';
        ReaderFootnote? matched;
        for (final f in footnotes) {
          if (f.id == 'fn-$refKey' ||
              f.id == 'fn:$refKey' ||
              f.id == 'fn$sep$refKey') {
            matched = f;
            break;
          }
        }
        final innerDigits = int.tryParse(
          PersianUtils.toLatinDigits(_stripTags(supInner)).trim(),
        );
        final number = matched?.number ??
            int.tryParse(refKey) ??
            innerDigits ??
            (fnRefs.length + 1);
        final fnId = matched?.id ?? 'fn$sep$refKey';
        if (matched == null && !footnotes.any((f) => f.id == fnId)) {
          final rawTooltip = _tooltipAttrRe.firstMatch(supInner)?.group(1);
          if (rawTooltip != null) {
            final tooltipText = _decodeEntities(rawTooltip).trim();
            if (tooltipText.isNotEmpty) {
              footnotes.add(
                ReaderFootnote(
                  number: number,
                  id: fnId,
                  text: tooltipText,
                ),
              );
            }
          }
        }
        fnRefs.add(
          ReaderFootnoteRef(
            number: number,
            id: fnId,
            offset: buffer.length,
          ),
        );
      } else if (m.group(5) != null) {
        currentHref = _decodeEntities(m.group(6) ?? '').trim();
        if (currentHref.isEmpty) currentHref = null;
      } else if (m.group(7) != null) {
        currentHref = null;
      } else if (m.group(8) != null) {
        final sAttrs = m.group(9) ?? '';
        final cls = _classAttrRe.firstMatch(sAttrs)?.group(1) ?? '';
        String? color;
        if (cls.contains('color-ochre')) {
          color = 'ochre';
        } else if (cls.contains('color-blue')) {
          color = 'blue';
        } else if (cls.contains('color-red')) {
          color = 'red';
        } else if (cls.contains('color-white')) {
          color = 'white';
        } else if (cls.contains('color-gray')) {
          color = 'gray';
        }
        final isSceneStart = cls.contains('scene-start');
        final isDropCap = cls.contains('drop-cap');
        spanStack.add((
          colorClass: color,
          isSceneStart: isSceneStart,
          isDropCap: isDropCap,
        ));
      } else if (m.group(10) != null) {
        if (spanStack.isNotEmpty) spanStack.removeLast();
      } else if (m.group(11) != null) {
        final tag = m.group(11)!.toLowerCase();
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
        } else if (tag.startsWith('<mark')) {
          markDepth += 1;
        } else if (tag.startsWith('</mark')) {
          if (markDepth > 0) markDepth -= 1;
        } else if (tag.startsWith('<del')) {
          strikeDepth += 1;
        } else if (tag.startsWith('</del')) {
          if (strikeDepth > 0) strikeDepth -= 1;
        } else if (tag.startsWith('<sub')) {
          subDepth += 1;
        } else if (tag.startsWith('</sub')) {
          if (subDepth > 0) subDepth -= 1;
        }
      }
      cursor = m.end;
    }

    if (cursor < rawHtml.length) {
      appendText(rawHtml.substring(cursor));
    }

    // Trim leading/trailing whitespace while adjusting offsets cleanly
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
            href: s.href,
            colorClass: s.colorClass,
            isSceneStart: s.isSceneStart,
            isDropCap: s.isDropCap,
            isMark: s.isMark,
            isStrike: s.isStrike,
            isSub: s.isSub,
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

  /// Parses a work's `title_note` (HTML from `build_work_json` or lightweight
  /// inline Markdown `**bold**` / `*italic*`) into a starred [ReaderFootnote].
  static ReaderFootnote parseTitleNote(String raw) {
    final normalized = raw
        .trim()
        .replaceAllMapped(
          RegExp(r'\*\*([^*]+)\*\*'),
          (m) => '<strong>${m.group(1)}</strong>',
        )
        .replaceAllMapped(
          RegExp(r'\*([^*]+)\*'),
          (m) => '<em>${m.group(1)}</em>',
        );
    final parsed = _parseInline(normalized, const []);
    return ReaderFootnote(
      number: 0,
      id: 'fn-title',
      text: parsed.plainText,
      inlineSpans: parsed.spans,
      isTitleNote: true,
    );
  }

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

/// Resolves which unlocked [ReaderTocEntry.id] is currently active for the
/// visible viewport anchor block [topBlockIdx].
///
/// Negative sentinel indices (e.g. `__footnotes__` with `blockIndex == -2`)
/// never match numeric block comparisons; footnotes only become active when
/// [footnotesVisible] is true and sources are not already in view.
String resolveActiveReaderTocId(
  List<ReaderTocEntry> toc,
  int topBlockIdx, {
  required bool footnotesVisible,
  int? sourcesStartBlockIndex,
}) {
  if (toc.isEmpty) return '';

  if (sourcesStartBlockIndex != null && topBlockIdx >= sourcesStartBlockIndex) {
    var srcId = '';
    for (final entry in toc) {
      if (!entry.isLocked &&
          entry.blockIndex >= sourcesStartBlockIndex &&
          entry.blockIndex <= topBlockIdx) {
        srcId = entry.id;
      }
    }
    if (srcId.isNotEmpty) return srcId;
  }

  if (footnotesVisible && toc.any((e) => !e.isLocked && e.id == '__footnotes__')) {
    return '__footnotes__';
  }

  var activeId = '';
  for (final entry in toc) {
    if (!entry.isLocked &&
        entry.blockIndex >= 0 &&
        entry.blockIndex <= topBlockIdx) {
      activeId = entry.id;
    }
  }
  return activeId;
}

final RegExp _leadingOpenPunctRe = RegExp(r'^[\s«"\(\[]+$');

/// Returns the character range of the opening lead bold word when a paragraph
/// starts a story or follows a scene break (allowing leading punctuation such as `«`).
({int start, int end})? findAsbOpeningLeadRange(ReaderBlock block) {
  final text = block.plainText;
  if (text.isEmpty) return null;
  final trimmedLen = text.trimRight().length;
  for (final s in block.inlineSpans) {
    if (!s.bold || s.end <= s.start || s.end >= trimmedLen) continue;
    final prefixOk = s.start == 0 ||
        _leadingOpenPunctRe.hasMatch(text.substring(0, s.start));
    if (prefixOk) {
      return (
        start: s.start.clamp(0, text.length),
        end: s.end.clamp(0, text.length),
      );
    }
  }
  return null;
}
