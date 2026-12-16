import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/work_summary.dart';
import '../../../core/network/asb_image_cache.dart';
import '../../../core/providers/catalog_providers.dart';
import '../../../core/theme/asb_tokens.dart';
import '../../../core/utils/persian_utils.dart';
import '../../../shared/widgets/asb_confirm_dialog.dart';
import '../../../shared/widgets/asb_icons.dart';
import '../../../shared/widgets/asb_rounded_frame.dart';
import '../library_service.dart';

enum NotebookFilter { all, highlights, notes, comments }

class LibraryNotebookView extends ConsumerStatefulWidget {
  const LibraryNotebookView({
    super.key,
    required this.snapshot,
    required this.bookBySlug,
    this.initialFilter = NotebookFilter.all,
  });

  final LibrarySnapshot snapshot;
  final Map<String, WorkSummary> bookBySlug;
  final NotebookFilter initialFilter;

  @override
  ConsumerState<LibraryNotebookView> createState() =>
      _LibraryNotebookViewState();
}

class _LibraryNotebookViewState extends ConsumerState<LibraryNotebookView> {
  late NotebookFilter _filter;
  final Set<String> _expandedSlugs = {};

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  @override
  void didUpdateWidget(covariant LibraryNotebookView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter) {
      _filter = widget.initialFilter;
    }
  }

  Color _accentForColor(String colorName) {
    return switch (colorName.toLowerCase()) {
      'red' => AsbColors.highlightRed,
      'blue' => AsbColors.highlightBlue,
      _ => AsbColors.ochre,
    };
  }

  String _commentBody(Map<String, dynamic> c) {
    final raw =
        c['excerpt'] ?? c['content'] ?? c['text'] ?? c['comment'] ?? c['body'];
    return (raw ?? '').toString().trim();
  }

  int _parseTimestampMs(Object? raw) {
    if (raw == null) return 0;
    if (raw is num) {
      final n = raw.toInt();
      if (n <= 0) return 0;
      return n < 1000000000000 ? n * 1000 : n;
    }
    final str = raw.toString().trim();
    if (str.isEmpty) return 0;
    final asNum = num.tryParse(str);
    if (asNum != null && asNum > 0) {
      final n = asNum.toInt();
      return n < 1000000000000 ? n * 1000 : n;
    }
    return DateTime.tryParse(str)?.millisecondsSinceEpoch ?? 0;
  }

  String _formatFlexibleDate(Object? raw) {
    if (raw == null) return '';
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return '';
      final iso = PersianUtils.formatJalaliIso(trimmed);
      if (iso.isNotEmpty) return iso;
    }
    final ms = _parseTimestampMs(raw);
    if (ms <= 0) return '';
    final tehran = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        .add(const Duration(hours: 3, minutes: 30));
    return PersianUtils.formatJalaliDate(
      DateTime(tehran.year, tehran.month, tehran.day),
    );
  }

  String _commentDate(Map<String, dynamic> c) {
    final formatted = (c['date'] ?? '').toString().trim();
    if (formatted.isNotEmpty) return formatted;
    return _formatFlexibleDate(c['created_at']);
  }

  Future<void> _confirmDelete(LibraryAnnotationItem item) async {
    if (!item.isNote) {
      await ref.read(libraryServiceProvider).deleteAnnotation(item);
      if (!mounted) return;
      await ref.read(librarySnapshotProvider.notifier).refresh();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                'برجسته‌سازی برداشته شد.',
                style: TextStyle(fontFamily: AsbFonts.ui),
              ),
            ),
          );
      }
      return;
    }

    final confirm = await showAsbConfirmDialog(
      context,
      message: 'آیا از حذف این یادداشت اطمینان دارید؟',
    );
    if (confirm != true || !mounted) return;
    await ref.read(libraryServiceProvider).deleteAnnotation(item);
    if (!mounted) return;
    await ref.read(librarySnapshotProvider.notifier).refresh();
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'یادداشت حذف شد.',
              style: TextStyle(fontFamily: AsbFonts.ui),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter pills (`همه`, `برجسته‌ها`, `یادداشت‌ها`, `دیدگاه‌ها`)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in [
                (NotebookFilter.all, 'همه'),
                (NotebookFilter.highlights, 'برجسته‌ها'),
                (NotebookFilter.notes, 'یادداشت‌ها'),
                (NotebookFilter.comments, 'دیدگاه‌ها'),
              ]) ...[
                _NotebookFilterChip(
                  label: f.$2,
                  active: _filter == f.$1,
                  onTap: () => setState(() => _filter = f.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_filter == NotebookFilter.comments)
          _buildCommentsList(palette)
        else
          _buildAnnotationsList(palette),
      ],
    );
  }

  Widget _buildReplyCountBadge(AsbPalette palette, int replyCount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
        color: palette.surfaceAlt,
      ),
      child: Text(
        '${PersianUtils.toPersianDigits(replyCount)} پاسخ',
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      ),
    );
  }

  Widget _buildCommentStatusBadge(AsbPalette palette, bool isApproved) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isApproved ? palette.badgeFree : AsbColors.ochre,
        ),
        color: isApproved
            ? palette.badgeFreeBg
            : AsbColors.ochre.withValues(alpha: 0.12),
      ),
      child: Text(
        isApproved ? 'ثبت‌شده' : 'در انتظار تأیید',
        style: TextStyle(
          fontFamily: AsbFonts.ui,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isApproved ? palette.badgeFree : AsbColors.ochre,
        ),
      ),
    );
  }

  Widget _buildCommentsList(AsbPalette palette) {
    final comments = widget.snapshot.myComments;
    if (comments.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            AsbSvgIcon(AsbIcons.commentBubble, size: 28, color: AsbColors.ochre),
            const SizedBox(height: 12),
            Text(
              'هنوز دیدگاهی ننوشته‌اید. هر دیدگاهی که بنویسید در این‌جا ذخیره می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in comments) ...[
          Builder(
            builder: (ctx) {
              final url = (c['url'] ?? '').toString();
              final slug = normalizeWorkSlug(url);
              final work = widget.bookBySlug[slug];
              final status = (c['status'] ?? '').toString();
              final isApproved = status == 'approved';
              final body = _commentBody(c);
              final dateStr = _commentDate(c);
              final replyTo = (c['reply_to_name'] ?? '').toString().trim();
              final replyCount = (c['reply_count'] as num?)?.toInt() ?? 0;

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _buildCommentStatusBadge(palette, isApproved),
                        if (replyCount > 0) ...[
                          const SizedBox(width: 6),
                          _buildReplyCountBadge(palette, replyCount),
                        ],
                        const Spacer(),
                        if (dateStr.isNotEmpty)
                          Text(
                            dateStr,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 11.5,
                              color: palette.textMuted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      work?.title ?? slug,
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (replyTo.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'در پاسخ به $replyTo',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    if (body.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: palette.body.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: palette.border),
                        ),
                        child: Text(
                          body,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14,
                            height: 1.75,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: OutlinedButton(
                        onPressed: slug.isEmpty
                            ? null
                            : () => context.push('/work/$slug?section=comments', extra: work),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AsbColors.ochre,
                          side: BorderSide(
                            color: AsbColors.ochre.withValues(alpha: 0.55),
                          ),
                          backgroundColor:
                              AsbColors.ochre.withValues(alpha: 0.08),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        child: const Text(
                          'رفتن به دیدگاه‌های اثر',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildAnnotationsList(AsbPalette palette) {
    final items = widget.snapshot.annotations.where((a) {
      if (_filter == NotebookFilter.highlights) return !a.isNote;
      if (_filter == NotebookFilter.notes) return a.isNote;
      return true;
    }).toList();

    final comments = _filter == NotebookFilter.all
        ? widget.snapshot.myComments
            .where((c) =>
                normalizeWorkSlug((c['url'] ?? '').toString()).isNotEmpty ||
                _commentBody(c).isNotEmpty)
            .toList()
        : const <Map<String, dynamic>>[];

    if (items.isEmpty && comments.isEmpty) {
      final emptyMsg = switch (_filter) {
        NotebookFilter.highlights => 'هنوز برجسته‌سازی‌ای ثبت نکرده‌اید.',
        NotebookFilter.notes => 'هنوز یادداشتی ننوشته‌اید.',
        _ =>
          'دفترچه‌ی شما خالی است. هنگام مطالعه بخش‌های برجسته‌شده، یادداشت‌ها و دیدگاه‌هایتان این‌جا ذخیره می‌شوند.',
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            AsbSvgIcon(AsbIcons.pencil, size: 28, color: AsbColors.ochre),
            const SizedBox(height: 12),
            Text(
              emptyMsg,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    // Group annotations and comments by normalized work slug, newest activity first.
    final groupedAnnotations = <String, List<LibraryAnnotationItem>>{};
    for (final item in items) {
      groupedAnnotations.putIfAbsent(item.slug, () => []).add(item);
    }
    final groupedComments = <String, List<Map<String, dynamic>>>{};
    for (final c in comments) {
      final slug = normalizeWorkSlug((c['url'] ?? '').toString());
      groupedComments.putIfAbsent(slug, () => []).add(c);
    }

    final allSlugs = <String>{
      ...groupedAnnotations.keys,
      ...groupedComments.keys,
    }.toList();

    int latestSlugMs(String slug) {
      var best = 0;
      for (final a in groupedAnnotations[slug] ?? const <LibraryAnnotationItem>[]) {
        final ms = _parseTimestampMs(a.createdAt);
        if (ms > best) best = ms;
      }
      for (final c in groupedComments[slug] ?? const <Map<String, dynamic>>[]) {
        final ms = _parseTimestampMs(c['created_at']);
        if (ms > best) best = ms;
      }
      return best;
    }

    allSlugs.sort((a, b) => latestSlugMs(b).compareTo(latestSlugMs(a)));
    if (allSlugs.length == 1) {
      _expandedSlugs.add(allSlugs.first);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slug in allSlugs) ...[
          _buildWorkGroup(
            slug,
            groupedAnnotations[slug] ?? const [],
            groupedComments[slug] ?? const [],
            palette,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildWorkGroup(
    String slug,
    List<LibraryAnnotationItem> items,
    List<Map<String, dynamic>> comments,
    AsbPalette palette,
  ) {
    final work = widget.bookBySlug[slug];
    final isExpanded = _expandedSlugs.contains(slug);
    final countNotes = items.where((i) => i.isNote).length;
    final countHl = items.length - countNotes;
    final countComments = comments.length;
    final subtitleParts = [
      if (countHl > 0) '${PersianUtils.toPersianDigits(countHl)} برجسته',
      if (countNotes > 0) '${PersianUtils.toPersianDigits(countNotes)} یادداشت',
      if (countComments > 0)
        '${PersianUtils.toPersianDigits(countComments)} دیدگاه',
    ].join(' · ');

    final entries = <({int ts, LibraryAnnotationItem? annotation, Map<String, dynamic>? comment})>[
      for (final item in items)
        (ts: _parseTimestampMs(item.createdAt), annotation: item, comment: null),
      for (final c in comments)
        (ts: _parseTimestampMs(c['created_at']), annotation: null, comment: c),
    ]..sort((a, b) => b.ts.compareTo(a.ts));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() {
            if (isExpanded) {
              _expandedSlugs.remove(slug);
            } else {
              _expandedSlugs.add(slug);
            }
          }),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(
              children: [
                AsbRoundedFrame(
                  width: 40,
                  height: 54,
                  radius: 5,
                  backgroundColor: palette.surfaceAlt,
                  border: Border.all(color: palette.border),
                  child: work != null && work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : Icon(Icons.menu_book_rounded,
                          size: 16, color: palette.textMuted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        work?.title ?? slug,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                AsbSvgIcon(
                  isExpanded ? AsbIcons.chevronUp : AsbIcons.chevronDown,
                  size: 18,
                  color: palette.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) ...[
          const SizedBox(height: 6),
          for (final entry in entries)
            if (entry.comment != null)
              _buildGroupCommentCard(entry.comment!, slug, work, palette)
            else if (entry.annotation != null)
              _buildAnnotationCard(entry.annotation!, work, palette),
        ],
        Divider(height: 1, color: palette.border),
      ],
    );
  }

  Widget _buildGroupCommentCard(
    Map<String, dynamic> c,
    String slug,
    WorkSummary? work,
    AsbPalette palette,
  ) {
    final status = (c['status'] ?? '').toString();
    final isApproved = status == 'approved';
    final body = _commentBody(c);
    final dateStr = _commentDate(c);
    final replyTo = (c['reply_to_name'] ?? '').toString().trim();
    final replyCount = (c['reply_count'] as num?)?.toInt() ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AsbColors.ochre.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.5),
                  ),
                ),
                child: const Text(
                  'دیدگاه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AsbColors.ochre,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _buildCommentStatusBadge(palette, isApproved),
              if (replyCount > 0) ...[
                const SizedBox(width: 6),
                _buildReplyCountBadge(palette, replyCount),
              ],
              const Spacer(),
              if (dateStr.isNotEmpty)
                Text(
                  dateStr,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 11.5,
                    color: palette.textMuted,
                  ),
                ),
            ],
          ),
          if (replyTo.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'در پاسخ به $replyTo',
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12,
                color: palette.textSecondary,
              ),
            ),
          ],
          if (body.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: palette.body.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Text(
                body,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 13.5,
                  height: 1.7,
                  color: palette.textPrimary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton(
              onPressed: slug.isEmpty
                  ? null
                  : () => context.push('/work/$slug?section=comments', extra: work),
              style: OutlinedButton.styleFrom(
                foregroundColor: AsbColors.ochre,
                side: BorderSide(
                  color: AsbColors.ochre.withValues(alpha: 0.55),
                ),
                backgroundColor: AsbColors.ochre.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'رفتن به دیدگاه‌های اثر',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnotationCard(
    LibraryAnnotationItem item,
    WorkSummary? work,
    AsbPalette palette,
  ) {
    return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AsbColors.ochre.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AsbColors.ochre.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          item.isNote ? 'یادداشت' : 'برجسته',
                          style: const TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AsbColors.ochre,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (item.createdAt.isNotEmpty)
                        Text(
                          _formatFlexibleDate(item.createdAt),
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.5,
                            color: palette.textMuted,
                          ),
                        ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _confirmDelete(item),
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: AsbSvgIcon(
                            AsbIcons.privacyTrash,
                            size: 16,
                            color: palette.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (item.selectedText.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsetsDirectional.only(
                        start: 12,
                        top: 2,
                        bottom: 2,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          right: BorderSide(
                            color: _accentForColor(item.color),
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Text(
                        item.selectedText,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 14.8,
                          height: 1.9,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                  if (item.noteText.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: palette.body.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette.border),
                      ),
                      child: Text(
                        item.noteText.trim(),
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 13.5,
                          height: 1.7,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: () => context.push(
                        '/reader/${item.slug}',
                        extra: work,
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AsbColors.ochre,
                        backgroundColor: AsbColors.ochre.withValues(alpha: 0.1),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: const Text(
                        'رفتن به متن',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
  }
}

class _NotebookFilterChip extends StatelessWidget {
  const _NotebookFilterChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? AsbColors.ochre.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? AsbColors.ochre : palette.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: AsbFonts.ui,
            fontSize: 13,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            color: active ? AsbColors.ochre : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}
