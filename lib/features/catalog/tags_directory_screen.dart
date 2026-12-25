import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/topic_taxonomy.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_icons.dart';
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
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 700;
    final hPad = asbCenteredHorizontalPadding(
      width,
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

    Widget buildSectionCard({
      required String title,
      required String badgeLabel,
      required List<AsbTopicItem> items,
    }) {
      return Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: EdgeInsets.all(isWide ? 22 : 16),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 12),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: isWide ? 19.5 : 17.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.body,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final item in items) buildChip(item)],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(
        context,
        showBack: true,
        onLogoTap: () => context.go('/'),
      ),
      backgroundColor: palette.body,
      body: AsbPullToRefresh(
        onRefresh: () => ref.read(catalogProvider.notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            hPad,
            asbPageTopPadding(context, mobile: 22, desktop: 42),
            hPad,
            AsbSpacing.screenBottomClearance,
          ),
          children: [
            // Centered editorial masthead matching /magazine
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AsbSvgIcon(
                      AsbIcons.topicsCompass,
                      size: isWide ? 28 : 24,
                      color: AsbColors.ochre,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'موضوع‌ها و جغرافیای ادبی',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: isWide ? 34 : 24,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'کاوش در آثار نشر اسب بر پایه‌ی موضوع و جغرافیای ادبی',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: isWide ? 14.5 : 13.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                AsbThreeDotRule(width: isWide ? 280 : 210),
              ],
            ),
            const SizedBox(height: 26),
            // Centered search box
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: TextField(
                  controller: _searchCtrl,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  onChanged: (_) => setState(() {}),
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14.5,
                    color: palette.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'جست‌وجو در موضوع‌ها…',
                    hintStyle: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      color: palette.textMuted,
                    ),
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
                      horizontal: 16,
                      vertical: 13,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AsbColors.ochre),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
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
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    color: palette.textSecondary,
                  ),
                ),
              )
            else ...[
              if (topics.isNotEmpty)
                buildSectionCard(
                  title: 'موضوع‌ها',
                  badgeLabel:
                      '${PersianUtils.toPersianDigits(topics.length.toString())} موضوع',
                  items: topics,
                ),
              if (geography.isNotEmpty)
                buildSectionCard(
                  title: 'جغرافیای ادبی',
                  badgeLabel:
                      '${PersianUtils.toPersianDigits(geography.length.toString())} سرزمین',
                  items: geography,
                ),
              if (other.isNotEmpty)
                Container(
                  padding: EdgeInsets.all(isWide ? 22 : 16),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(AsbSpacing.radiusLg),
                    border: Border.all(color: palette.border),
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
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'سایر برچسب‌ها (${PersianUtils.toPersianDigits(other.length.toString())})',
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: 17,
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
                        const SizedBox(height: 14),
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
        ),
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
                ? AsbColors.ochre.withValues(alpha: 0.1)
                : palette.body,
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
