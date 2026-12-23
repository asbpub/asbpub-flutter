import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_rounded_frame.dart';
import '../../../shared/widgets/asb_text_context_menu.dart';
import '../../../shared/widgets/asb_toast.dart';
import '../../reader/reader_sync_service.dart';
import '../library_service.dart';

class LibraryOfflineView extends ConsumerStatefulWidget {
  const LibraryOfflineView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;

  @override
  ConsumerState<LibraryOfflineView> createState() => _LibraryOfflineViewState();
}

class _LibraryOfflineViewState extends ConsumerState<LibraryOfflineView> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final normQ = PersianUtils.normalizeForSearch(_query);
    final rows = widget.snapshot.offlineWorks.where((w) {
      if (normQ.isEmpty) return true;
      return PersianUtils.normalizeForSearch('${w.title} ${w.author}')
          .contains(normQ);
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 44,
          child: TextField(
            controller: _searchCtrl,
            contextMenuBuilder: buildAsbTextContextMenu,
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 13.5,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: palette.surface,
              hintText: 'جست‌وجو در آثار بارگیری‌شده',
              hintStyle: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13,
                color: palette.textMuted,
              ),
              contentPadding: const EdgeInsetsDirectional.fromSTEB(
                16,
                11,
                12,
                11,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_query.isNotEmpty)
                    IconButton(
                      tooltip: 'پاک کردن',
                      splashRadius: 16,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: palette.textMuted,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: 14,
                      start: 4,
                    ),
                    child: Icon(
                      Icons.search_rounded,
                      size: 19,
                      color: palette.textMuted,
                    ),
                  ),
                ],
              ),
              suffixIconConstraints: const BoxConstraints(
                minHeight: 44,
                minWidth: 40,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: const BorderSide(color: AsbColors.ochre),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'بارگیری‌شده',
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        if (widget.snapshot.offlineWorks.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 44),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: palette.body,
                    border: Border.all(color: palette.border),
                  ),
                  alignment: Alignment.center,
                  child: const AsbSvgIcon(
                    AsbIcons.libTileOffline,
                    size: 22,
                    color: AsbColors.ochre,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'هنوز اثری برای مطالعه‌ی آفلاین ذخیره نشده‌است.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'با اتصال به اینترنت این اثر خودکار در دستگاه شما ذخیره می‌شود و می‌توانید آفلاین هم مطالعه‌اش کنید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.primary,
                    fontSize: 13,
                    height: 1.75,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                const AsbSvgIcon(
                  AsbIcons.libTileOffline,
                  size: 18,
                  color: AsbColors.ochre,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${PersianUtils.toPersianDigits(rows.length)} اثر در این دستگاه ذخیره شده و بدون اینترنت در دسترس است.',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final w in rows) ...[
            Builder(
              builder: (ctx) {
                final summary = widget.bookBySlug[w.slug];
                final rawCover = w.cover.isNotEmpty
                    ? w.cover
                    : (summary?.cover ?? '');
                final coverUrl = rawCover.isNotEmpty
                    ? AppConfig.resolveSiteUrl(rawCover)
                    : '';

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: palette.border),
                  ),
                  child: LayoutBuilder(
                    builder: (context, cardConstraints) {
                      final isWideCard = cardConstraints.maxWidth >= 640;
                      final readBtn = FilledButton.icon(
                        onPressed: () => context.push(
                          '/reader/${w.slug}',
                          extra: summary,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AsbColors.ochre,
                          foregroundColor: const Color(0xFF100F0D),
                          padding: isWideCard
                              ? const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 10,
                                )
                              : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const AsbSvgIcon(
                          AsbIcons.glasses,
                          size: 17,
                          color: Color(0xFF100F0D),
                        ),
                        label: const Text(
                          'مطالعه',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );
                      final deleteBtn = OutlinedButton.icon(
                        onPressed: () async {
                          await ref
                              .read(readerSyncServiceProvider)
                              .removeOffline(w.slug);
                          await ref
                              .read(librarySnapshotProvider.notifier)
                              .refresh();
                          if (context.mounted) {
                            showAsbToast(
                              context,
                              'نسخه‌ی آفلاین این اثر از دستگاه حذف شد.',
                            );
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AsbColors.danger,
                          side: BorderSide(
                            color: AsbColors.danger.withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const AsbSvgIcon(
                          AsbIcons.privacyTrash,
                          size: 16,
                          color: AsbColors.danger,
                        ),
                        label: const Text(
                          'حذف',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                          ),
                        ),
                      );
                      final coverAndInfo = Row(
                        children: [
                          AsbRoundedFrame(
                            width: 48,
                            height: 64,
                            radius: 6,
                            backgroundColor: palette.surfaceAlt,
                            border: Border.all(color: palette.border),
                            child: coverUrl.isNotEmpty
                                ? CachedNetworkImage(
                                    cacheManager: AsbImageCacheManager.instance,
                                    imageUrl: coverUrl,
                                    fit: BoxFit.cover,
                                  )
                                : Icon(Icons.menu_book_rounded,
                                    color: palette.textMuted),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  w.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                  ),
                                ),
                                if (w.author.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    w.author,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    AsbSvgIcon(
                                      AsbIcons.checkCircle,
                                      size: 14,
                                      color: palette.badgeFree,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'آماده‌ی مطالعه‌ی آفلاین',
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: palette.badgeFree,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      );

                      if (isWideCard) {
                        return Row(
                          children: [
                            Expanded(child: coverAndInfo),
                            const SizedBox(width: 16),
                            readBtn,
                            const SizedBox(width: 8),
                            deleteBtn,
                          ],
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          coverAndInfo,
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: readBtn),
                              const SizedBox(width: 8),
                              deleteBtn,
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ],
      ],
    );
  }
}
