import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/creator_model.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import 'search_screen.dart';

/// Slide-down instant search bar anchored directly under `AsbWordmarkHeader`,
/// matching `23-mobile-header-pwa.css:55-84` (`step_24.png`).
class AsbSlideDownSearch extends ConsumerStatefulWidget {
  const AsbSlideDownSearch({
    super.key,
    required this.visible,
    required this.onClose,
    this.topOffset = 0.0,
  });

  final bool visible;
  final VoidCallback onClose;
  final double topOffset;

  @override
  ConsumerState<AsbSlideDownSearch> createState() => _AsbSlideDownSearchState();
}

class _AsbSlideDownSearchState extends ConsumerState<AsbSlideDownSearch> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String _query = '';

  @override
  void didUpdateWidget(covariant AsbSlideDownSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      Future.microtask(() {
        if (mounted) _focusNode.requestFocus();
      });
    } else if (!widget.visible && oldWidget.visible) {
      _focusNode.unfocus();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  List<CreatorModel> _filterCreators(List<CreatorModel> creators, String q) {
    final norm = PersianUtils.normalizeForSearch(q);
    if (norm.isEmpty) return const [];
    return creators
        .where((c) => PersianUtils.normalizeForSearch(c.name).contains(norm))
        .take(3)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();

    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final works = filterWorksByQuery(catalog.books, _query);
    final creators = _filterCreators(catalog.creators, _query);

    return Positioned.fill(
      top: widget.topOffset,
      child: Column(
        children: [
          Material(
            color: palette.body,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: palette.body,
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: TextField(
                controller: _controller,
                focusNode: _focusNode,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 15,
                  color: palette.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'جست‌وجو در نشر اسب…',
                  hintStyle: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    color: palette.textMuted,
                  ),
                  filled: true,
                  fillColor: palette.surfaceHover,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'پاک کردن',
                          onPressed: () {
                            _controller.clear();
                            setState(() => _query = '');
                          },
                          icon: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
                            color: palette.textMuted,
                          ),
                        )
                      : null,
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
                    borderSide: const BorderSide(
                      color: AsbColors.ochre,
                      width: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_query.trim().isNotEmpty)
            Material(
              color: palette.surface,
              elevation: 4,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: (works.isEmpty && creators.isEmpty)
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'نتیجه‌ای برای «$_query» پیدا نشد.',
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 13.5,
                            color: palette.textMuted,
                          ),
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        children: [
                          for (final c in creators)
                            _CreatorResultTile(
                              creator: c,
                              onTap: () {
                                widget.onClose();
                                context.push('/creators/${c.slug}');
                              },
                            ),
                          for (final w in works.take(10))
                            _WorkResultTile(
                              work: w,
                              onTap: () {
                                widget.onClose();
                                context.push('/work/${w.slug}', extra: w);
                              },
                            ),
                        ],
                      ),
              ),
            ),
          Expanded(
            child: GestureDetector(
              onTap: widget.onClose,
              behavior: HitTestBehavior.opaque,
              child: Container(
                color: Colors.black.withValues(alpha: 0.36),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkResultTile extends StatelessWidget {
  const _WorkResultTile({required this.work, required this.onTap});

  final WorkSummary work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: SizedBox(
                width: 36,
                height: 48,
                child: work.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        cacheManager: AsbImageCacheManager.instance,
                        imageUrl: work.fullCoverUrl,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(color: palette.surfaceAlt),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    PersianUtils.categoryLabel(work.category),
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AsbColors.ochre,
                    ),
                  ),
                  Text(
                    work.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (work.author.isNotEmpty)
                    Text(
                      work.author,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 12,
                        color: palette.textMuted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreatorResultTile extends StatelessWidget {
  const _CreatorResultTile({required this.creator, required this.onTap});

  final CreatorModel creator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: palette.surfaceAlt,
              backgroundImage: creator.fullImageUrl.isNotEmpty
                  ? CachedNetworkImageProvider(
                      creator.fullImageUrl,
                      cacheManager: AsbImageCacheManager.instance,
                    )
                  : null,
              child: creator.fullImageUrl.isEmpty
                  ? Icon(Icons.person_outline, size: 18, color: palette.textMuted)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'پدیدآورنده',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AsbColors.ochre,
                    ),
                  ),
                  Text(
                    creator.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
