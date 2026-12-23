import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/app_config.dart';
import '../../core/models/landing_model.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../features/work/excerpt_deck.dart';
import '../../features/work/preorder_screen.dart';
import 'asb_rounded_frame.dart';
import 'work_card.dart';

Color _parseBlockColor(String raw, Color fallback) {
  final s = raw.trim();
  if (!s.startsWith('#')) return fallback;
  final hex = s.substring(1);
  if (hex.length == 6) {
    final v = int.tryParse('FF$hex', radix: 16);
    if (v != null) return Color(v);
  } else if (hex.length == 8) {
    final v = int.tryParse(hex, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

String _stripHtml(String raw) {
  return raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&zwnj;', '\u200C')
      .replaceAll('&laquo;', '«')
      .replaceAll('&raquo;', '»')
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// Renders server-driven `landing_blocks` from `works/<slug>.json`,
/// `preorder.json`, or `series.json`. Unknown block types are silently skipped
/// so newer website designs never crash older app releases.
class AsbLandingBlocksView extends ConsumerWidget {
  const AsbLandingBlocksView({
    super.key,
    required this.blocks,
    this.workTitle = '',
    this.defaultReleaseIso = '',
    this.accentColor = AsbColors.ochre,
    this.darkCanvas = false,
    this.onAction,
  });

  final List<AsbLandingBlock> blocks;
  final String workTitle;
  final String defaultReleaseIso;
  final Color accentColor;
  final bool darkCanvas;
  final ValueChanged<AsbLandingAction>? onAction;

  void _dispatchAction(
    BuildContext context, {
    required String action,
    String slug = '',
    String url = '',
  }) {
    final cleanAction = action.trim().toLowerCase();
    if (cleanAction.isEmpty) return;
    final parsed = AsbLandingAction(
      action: cleanAction,
      slug: slug.trim(),
      url: url.trim(),
    );
    if (onAction != null) {
      onAction!(parsed);
      return;
    }
    if (cleanAction == 'open_work' && parsed.slug.isNotEmpty) {
      context.push('/work/${Uri.encodeComponent(parsed.slug)}');
    } else if (cleanAction == 'open_series' && parsed.slug.isNotEmpty) {
      context.push('/series/${Uri.encodeComponent(parsed.slug)}');
    } else if (cleanAction == 'read' && parsed.slug.isNotEmpty) {
      context.push('/reader/${Uri.encodeComponent(parsed.slug)}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (blocks.isEmpty) return const SizedBox.shrink();

    final rendered = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      final widget = _buildBlock(context, ref, blocks[i]);
      if (widget != null) {
        if (rendered.isNotEmpty) rendered.add(const SizedBox(height: 18));
        rendered.add(widget);
      }
    }
    if (rendered.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rendered,
    );
  }

  Widget? _buildBlock(
    BuildContext context,
    WidgetRef ref,
    AsbLandingBlock block,
  ) {
    final palette = context.asb;
    final accent = _parseBlockColor(block.accent, accentColor);
    final cardBg = darkCanvas ? const Color(0xFF171614) : palette.surface;
    final borderCol = darkCanvas
        ? const Color(0xFFF5F1E6).withValues(alpha: 0.12)
        : palette.border;
    final fgPrimary =
        darkCanvas ? const Color(0xFFF5F1E6) : palette.textPrimary;
    final fgSecondary = darkCanvas
        ? const Color(0xFFF5F1E6).withValues(alpha: 0.78)
        : palette.textSecondary;

    switch (block.type) {
      case 'hero':
        return _buildHero(
          context,
          block: block,
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          fgPrimary: fgPrimary,
          fgSecondary: fgSecondary,
        );

      case 'countdown':
        final iso = block.releaseIso.isNotEmpty
            ? block.releaseIso
            : defaultReleaseIso;
        if (iso.isEmpty) return null;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            color: const Color(0xFF141311),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              if (block.title.isNotEmpty) ...[
                Text(
                  block.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: PreorderCountdownTiles(
                    releaseIso: iso,
                    goldColor: accent,
                  ),
                ),
              ),
              if (block.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  block.note,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: const Color(0xFFF5F1E6).withValues(alpha: 0.65),
                  ),
                ),
              ],
            ],
          ),
        );

      case 'quote':
        final quoteText = _stripHtml(
          block.text.isNotEmpty ? block.text : block.body,
        );
        if (quoteText.isEmpty) return null;
        return Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '«$quoteText»',
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 18,
                  height: 1.85,
                  color: fgPrimary,
                ),
              ),
              if (block.source.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '— ${block.source}',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ],
          ),
        );

      case 'richtext':
        final bodyText = _stripHtml(
          block.body.isNotEmpty ? block.body : block.text,
        );
        if (block.title.isEmpty && bodyText.isEmpty) return null;
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (block.title.isNotEmpty) ...[
                Text(
                  block.title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (bodyText.isNotEmpty)
                Text(
                  bodyText,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 15,
                    height: 1.9,
                    color: fgSecondary,
                  ),
                ),
            ],
          ),
        );

      case 'excerpts':
        final items = <WorkExcerpt>[];
        for (final entry in block.items) {
          final txt = _stripHtml(entry['text'] ?? entry['body'] ?? '');
          if (txt.isNotEmpty) {
            items.add(
              WorkExcerpt(
                text: txt,
                source: entry['source'] ?? entry['attribution'] ?? '',
              ),
            );
          }
        }
        if (items.isEmpty && block.text.isNotEmpty) {
          items.add(
            WorkExcerpt(
              text: _stripHtml(block.text),
              source: block.source,
            ),
          );
        }
        if (items.isEmpty) return null;
        return AsbExcerptDeck(
          workTitle: block.title.isNotEmpty ? block.title : workTitle,
          items: items,
        );

      case 'highlights':
      case 'why':
        if (block.items.isEmpty) return null;
        return _buildTitledCard(
          title: block.title,
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < block.items.length; i++) ...[
                if (i > 0) Divider(height: 20, thickness: 1, color: borderCol),
                _buildHighlightRow(
                  block.items[i],
                  accent: accent,
                  fgPrimary: fgPrimary,
                  fgSecondary: fgSecondary,
                ),
              ],
            ],
          ),
        );

      case 'timeline':
        if (block.items.isEmpty) return null;
        return _buildTitledCard(
          title: block.title,
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < block.items.length; i++)
                _buildTimelineItem(
                  block.items[i],
                  isLast: i == block.items.length - 1,
                  accent: accent,
                  borderCol: borderCol,
                  fgPrimary: fgPrimary,
                  fgSecondary: fgSecondary,
                ),
            ],
          ),
        );

      case 'accolades':
        final labels = <String>[
          for (final item in block.items)
            if ((item['label'] ?? item['text'] ?? '').trim().isNotEmpty)
              (item['label'] ?? item['text'] ?? '').trim(),
        ];
        if (labels.isEmpty) return null;
        return _buildTitledCard(
          title: block.title,
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final label in labels)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                    color: accent.withValues(alpha: 0.1),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: fgPrimary,
                    ),
                  ),
                ),
            ],
          ),
        );

      case 'faq':
        if (block.items.isEmpty) return null;
        return _buildTitledCard(
          title: block.title.isNotEmpty ? block.title : 'پرسش‌های متداول',
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          child: Column(
            children: [
              for (final item in block.items) ...[
                Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: Colors.transparent,
                  ),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 10),
                    iconColor: accent,
                    collapsedIconColor: fgSecondary,
                    title: Text(
                      item['q'] ?? item['question'] ?? item['title'] ?? '',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: fgPrimary,
                      ),
                    ),
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          _stripHtml(
                            item['a'] ??
                                item['answer'] ??
                                item['body'] ??
                                item['text'] ??
                                '',
                          ),
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14,
                            height: 1.85,
                            color: fgSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );

      case 'works':
        if (block.slugs.isEmpty) return null;
        final catalog = ref.watch(catalogProvider);
        final bySlug = <String, WorkSummary>{
          for (final w in catalog.books) w.slug: w,
        };
        final matched = <WorkSummary>[
          for (final s in block.slugs)
            if (bySlug[s] != null) bySlug[s]!,
        ];
        if (matched.isEmpty) return null;
        return _buildTitledCard(
          title: block.title,
          accent: accent,
          cardBg: cardBg,
          borderCol: borderCol,
          child: SizedBox(
            height: 268,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: matched.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, idx) {
                final work = matched[idx];
                return WorkCard(
                  work: work,
                  width: 126,
                  compact: true,
                  onTap: () => _dispatchAction(
                    context,
                    action: 'open_work',
                    slug: work.slug,
                    url: work.url,
                  ),
                );
              },
            ),
          ),
        );

      case 'image':
        final rawSrc = block.src.isNotEmpty ? block.src : block.cover;
        if (rawSrc.isEmpty) return null;
        final resolvedUrl = AppConfig.resolveSiteUrl(rawSrc);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AsbRoundedFrame(
              radius: 14,
              border: Border.all(color: borderCol),
              child: CachedNetworkImage(
                cacheManager: AsbImageCacheManager.instance,
                imageUrl: resolvedUrl,
                fit: BoxFit.cover,
              ),
            ),
            if (block.caption.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                block.caption,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  color: fgSecondary,
                ),
              ),
            ],
          ],
        );

      case 'cta':
        final label = block.label.isNotEmpty ? block.label : block.title;
        if (label.isEmpty || block.action.isEmpty) return null;
        final ink =
            accent.computeLuminance() > 0.45 ? const Color(0xFF100F0D) : Colors.white;
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (block.body.isNotEmpty) ...[
                Text(
                  _stripHtml(block.body),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14.5,
                    height: 1.85,
                    color: fgSecondary,
                  ),
                ),
                const SizedBox(height: 14),
              ],
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: ink,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => _dispatchAction(
                    context,
                    action: block.action,
                    slug: block.slug,
                    url: block.url,
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (block.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  block.note,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: fgSecondary,
                  ),
                ),
              ],
            ],
          ),
        );

      default:
        // Forward-compatible: unknown future block types are silently ignored.
        return null;
    }
  }

  Widget _buildHero(
    BuildContext context, {
    required AsbLandingBlock block,
    required Color accent,
    required Color cardBg,
    required Color borderCol,
    required Color fgPrimary,
    required Color fgSecondary,
  }) {
    final coverUrl =
        block.cover.isNotEmpty ? AppConfig.resolveSiteUrl(block.cover) : '';
    final ink =
        accent.computeLuminance() > 0.45 ? const Color(0xFF100F0D) : Colors.white;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (block.eyebrow.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: accent.withValues(alpha: 0.45)),
                color: accent.withValues(alpha: 0.12),
              ),
              child: Text(
                block.eyebrow,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (coverUrl.isNotEmpty) ...[
            SizedBox(
              width: 150,
              child: AsbRoundedFrame(
                radius: 8,
                border: Border.all(color: borderCol),
                child: AspectRatio(
                  aspectRatio: AsbSpacing.bookCoverAspectRatio,
                  child: CachedNetworkImage(
                    cacheManager: AsbImageCacheManager.instance,
                    imageUrl: coverUrl,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (block.title.isNotEmpty)
            Text(
              block.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                height: 1.4,
                color: fgPrimary,
              ),
            ),
          if (block.subtitle.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              block.subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 14.5,
                height: 1.85,
                color: fgSecondary,
              ),
            ),
          ],
          if (block.label.isNotEmpty && block.action.isNotEmpty) ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 44,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: ink,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => _dispatchAction(
                  context,
                  action: block.action,
                  slug: block.slug,
                  url: block.url,
                ),
                child: Text(
                  block.label,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTitledCard({
    required String title,
    required Color accent,
    required Color cardBg,
    required Color borderCol,
    required Widget child,
  }) {
    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderCol),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title.isNotEmpty) ...[
              Text(
                title,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightRow(
    Map<String, String> item, {
    required Color accent,
    required Color fgPrimary,
    required Color fgSecondary,
  }) {
    final title = item['title'] ?? item['label'] ?? '';
    final body = _stripHtml(item['body'] ?? item['text'] ?? '');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 7,
          height: 7,
          margin: const EdgeInsets.only(top: 9, left: 10),
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty)
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: fgPrimary,
                  ),
                ),
              if (body.isNotEmpty) ...[
                if (title.isNotEmpty) const SizedBox(height: 4),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 14,
                    height: 1.8,
                    color: fgSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineItem(
    Map<String, String> item, {
    required bool isLast,
    required Color accent,
    required Color borderCol,
    required Color fgPrimary,
    required Color fgSecondary,
  }) {
    final label = item['date'] ?? item['label'] ?? item['year'] ?? '';
    final title = item['title'] ?? '';
    final body = _stripHtml(item['body'] ?? item['text'] ?? '');
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 1.5,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: borderCol,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (label.isNotEmpty)
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  if (title.isNotEmpty)
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: fgPrimary,
                      ),
                    ),
                  if (body.isNotEmpty)
                    Text(
                      body,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 13.8,
                        height: 1.8,
                        color: fgSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
