import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import 'search_screen.dart';

/// Slide-down instant search bar anchored directly under `AsbWordmarkHeader`,
/// matching Website `06-inline-smart-search-system.js` + `05-search.css`.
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

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();

    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final works = filterWorksByQuery(catalog.books, _query);
    final media = MediaQuery.of(context);
    final dropdownMaxH =
        (media.size.height - media.viewInsets.bottom - widget.topOffset - 104.0)
            .clamp(220.0, 520.0);

    return Positioned.fill(
      top: widget.topOffset,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: widget.onClose,
              behavior: HitTestBehavior.opaque,
              child: Container(
                color: Colors.black.withValues(alpha: 0.42),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: palette.body,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                  decoration: BoxDecoration(
                    color: palette.body,
                    border: Border(bottom: BorderSide(color: palette.border)),
                  ),
                  child: TextField(
                    controller: _controller,
                    contextMenuBuilder: buildAsbTextContextMenu,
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
                          width: 1.3,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (_query.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: Material(
                    color: palette.surface,
                    elevation: 6,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: palette.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: dropdownMaxH),
                      child: AsbRoundedScrollbarScope(
                        radius: 12,
                        crossAxisMargin: 3.5,
                        child: works.isEmpty
                            ? Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 18,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'متأسفانه نتیجه‌ای یافت نشد.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                itemCount: works.length,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: palette.border,
                                ),
                                itemBuilder: (_, index) {
                                  final w = works[index];
                                  return _WorkResultTile(
                                    work: w,
                                    onTap: () {
                                      widget.onClose();
                                      context.push('/work/${w.slug}', extra: w);
                                    },
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WorkResultTile extends StatefulWidget {
  const _WorkResultTile({required this.work, required this.onTap});

  final WorkSummary work;
  final VoidCallback onTap;

  @override
  State<_WorkResultTile> createState() => _WorkResultTileState();
}

class _WorkResultTileState extends State<_WorkResultTile> {
  bool _highlighted = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final categoryLabel =
        PersianUtils.categoryLabel(widget.work.category).trim();
    final meta = [widget.work.author.trim(), categoryLabel]
        .where((s) => s.isNotEmpty)
        .join(' • ');

    return InkWell(
      mouseCursor: SystemMouseCursors.click,
      onTap: widget.onTap,
      onHighlightChanged: (v) {
        if (_highlighted != v) setState(() => _highlighted = v);
      },
      hoverColor: palette.surfaceHover,
      highlightColor: palette.surfaceHover,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: BorderDirectional(
            start: BorderSide(
              color: _highlighted ? AsbColors.ochre : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.work.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: _highlighted ? AsbColors.ochre : palette.textPrimary,
              ),
            ),
            if (meta.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.5,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
