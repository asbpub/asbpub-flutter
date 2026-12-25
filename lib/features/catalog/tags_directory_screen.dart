import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/topic_taxonomy.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../shell/desktop_top_bar.dart';

class TagsDirectoryScreen extends ConsumerStatefulWidget {
  const TagsDirectoryScreen({super.key});

  @override
  ConsumerState<TagsDirectoryScreen> createState() =>
      _TagsDirectoryScreenState();
}

class _TagsDirectoryScreenState extends ConsumerState<TagsDirectoryScreen> {
  final _searchCtrl = TextEditingController();
  bool _otherExpanded = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final slugTags =
        ref.watch(searchIndexBySlugTagsProvider).valueOrNull ?? const {};
    final palette = context.asb;
    final hPad = asbCenteredHorizontalPadding(
      MediaQuery.sizeOf(context).width,
      maxWidth: 1120,
      minPadding: 16,
    );

    final dir = buildAllTagDirectory(catalog.books, slugTags);
    final q = normalizePersianSearch(_searchCtrl.text);

    List<AsbTopicItem> filterItems(List<AsbTopicItem> list) {
      if (q.isEmpty) return list;
      return list
          .where((item) => normalizePersianSearch(item.name).contains(q))
          .toList(growable: false);
    }

    final topics = filterItems(dir.topics);
    final geography = filterItems(dir.geography);
    final other = filterItems(dir.other);
    final totalMatches = topics.length + geography.length + other.length;

    Widget buildChip(AsbTopicItem item) {
      final countFa = PersianUtils.toPersianDigits(item.count.toString());
      return _DirectoryTopicChip(
        label: '${item.name}: $countFa اثر',
        onTap: () => context.push('/tags/${Uri.encodeComponent(item.name)}'),
      );
    }

    Widget buildSectionTitle(String title) {
      return Container(
        padding: const EdgeInsets.only(bottom: 10),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: palette.border)),
        ),
        child: Text(
          title,
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
      );
    }

    return AsbPullToRefresh(
      onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          hPad,
          asbPageTopPadding(context, mobile: 18, desktop: 40),
          hPad,
          AsbSpacing.screenBottomClearance,
        ),
        children: [
          Text(
            'موضوع‌ها و جغرافیای ادبی',
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Container(height: 2, color: AsbColors.ochre),
          const SizedBox(height: 18),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: TextField(
                controller: _searchCtrl,
                contextMenuBuilder: buildAsbTextContextMenu,
                onChanged: (_) => setState(() {}),
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(
                  hintText: 'جست‌وجو در موضوع‌ها…',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: palette.textMuted,
                    size: 20,
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'پاک کردن',
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() {});
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            color: palette.textMuted,
                            size: 18,
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: palette.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AsbColors.ochre),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 26),
          if (catalog.isInitialLoading && catalog.books.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: AsbColors.ochre),
              ),
            )
          else if (q.isNotEmpty && totalMatches == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Text(
                'موضوعی با این عبارت پیدا نشد.',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 15,
                  color: palette.textSecondary,
                ),
              ),
            )
          else ...[
            if (topics.isNotEmpty) ...[
              buildSectionTitle('موضوع‌ها'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final item in topics) buildChip(item)],
              ),
              const SizedBox(height: 28),
            ],
            if (geography.isNotEmpty) ...[
              buildSectionTitle('جغرافیای ادبی'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final item in geography) buildChip(item)],
              ),
              const SizedBox(height: 28),
            ],
            if (other.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.only(top: 14),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: palette.border)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(8),
                      onTap: () =>
                          setState(() => _otherExpanded = !_otherExpanded),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'سایر برچسب‌ها (${PersianUtils.toPersianDigits(other.length.toString())})',
                              style: TextStyle(
                                fontFamily: AsbFonts.display,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                                color: (_otherExpanded || q.isNotEmpty)
                                    ? palette.textPrimary
                                    : palette.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              (_otherExpanded || q.isNotEmpty)
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: palette.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_otherExpanded || q.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [for (final item in other) buildChip(item)],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DirectoryTopicChip extends StatefulWidget {
  const _DirectoryTopicChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_DirectoryTopicChip> createState() => _DirectoryTopicChipState();
}

class _DirectoryTopicChipState extends State<_DirectoryTopicChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 13.5, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered
                ? AsbColors.ochre.withValues(alpha: 0.08)
                : palette.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: _hovered ? AsbColors.ochre : palette.border,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.2,
              color: _hovered ? AsbColors.ochre : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
