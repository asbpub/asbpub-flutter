import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../auth/auth_provider.dart';
import '../comments/comments_model.dart';
import '../comments/comments_service.dart';
import '../comments/comments_sheet.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/payment_service.dart';
import '../commerce/tip_sheet.dart';
import '../gift/gift_checkout_sheet.dart';
import '../library/library_service.dart';

class WorkDetailScreen extends ConsumerStatefulWidget {
  const WorkDetailScreen({
    super.key,
    required this.slug,
    this.initialWork,
  });

  final String slug;
  final WorkSummary? initialWork;

  @override
  ConsumerState<WorkDetailScreen> createState() => _WorkDetailScreenState();
}

class _WorkDetailScreenState extends ConsumerState<WorkDetailScreen> {
  WorkDetail? _detail;
  OwnershipStatus _ownership = const OwnershipStatus();
  WorkEngagementStats _stats = const WorkEngagementStats();
  List<WorkComment> _comments = const [];
  String? _readingStatus; // 'read' | 'want'
  int _excerptIndex = 0;
  bool _excerptExpanded = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadAll);
  }

  WorkSummary? _resolveSummary() {
    if (widget.initialWork != null) return widget.initialWork;
    final books = ref.read(catalogProvider).books;
    for (final b in books) {
      if (b.slug == widget.slug) return b;
    }
    return null;
  }

  Future<void> _loadAll() async {
    final summary = _resolveSummary();
    final api = ref.read(apiClientProvider);

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedStatus = prefs.getString('asb_reading_status_${widget.slug}');
      if (mounted && savedStatus != null) {
        setState(() => _readingStatus = savedStatus);
      }
    } catch (_) {}

    try {
      final detail = await api.fetchWorkDetail(widget.slug);
      if (mounted) setState(() => _detail = detail);
    } catch (_) {}

    final workKey = _detail?.key.isNotEmpty == true
        ? _detail!.key
        : (summary?.key ?? '/${widget.slug}');

    if (ref.read(authProvider).isLoggedIn) {
      try {
        final owned =
            await ref.read(paymentServiceProvider).checkOwnership(widget.slug);
        if (mounted) setState(() => _ownership = owned);
      } catch (_) {}
    }

    try {
      final stats =
          await ref.read(engagementServiceProvider).recordView(workKey);
      if (mounted) setState(() => _stats = stats);
    } catch (_) {}

    await _reloadComments(workKey);
  }

  Future<void> _reloadComments(String workKey) async {
    try {
      final comments =
          await ref.read(engagementServiceProvider).fetchComments(workKey);
      if (mounted) setState(() => _comments = comments);
    } catch (_) {}
  }

  Future<void> _setReadingStatus(String status) async {
    final next = _readingStatus == status ? null : status;
    setState(() => _readingStatus = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'asb_reading_status_${widget.slug}';
      if (next == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, next);
      }
    } catch (_) {}
  }

  Future<void> _toggleLike(String workKey) async {
    final prev = _stats;
    setState(() {
      _stats = prev.copyWith(
        isLiked: !prev.isLiked,
        likes:
            prev.isLiked ? (prev.likes - 1).clamp(0, 999999) : prev.likes + 1,
      );
    });
    try {
      final updated = await ref.read(engagementServiceProvider).toggleLike(
            workKey: workKey,
            currentlyLiked: prev.isLiked,
          );
      if (mounted) setState(() => _stats = updated);
    } catch (_) {
      if (mounted) setState(() => _stats = prev);
    }
  }

  Future<void> _openComments(String workKey, String title) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CommentsSheet(workKey: workKey, workTitle: title),
    );
    await _reloadComments(workKey);
  }

  Future<void> _openShelfPicker() async {
    final lib = ref.read(libraryServiceProvider);
    var shelves = await lib.loadShelves();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final palette = ctx.asb;
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'افزودن به قفسه‌ی شخصی',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w400,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (shelves.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          'هنوز قفسه‌ای نساخته‌اید. از بخش «کتابخانه» یک قفسه‌ی جدید بسازید.',
                          style: TextStyle(color: palette.textMuted),
                        ),
                      )
                    else
                      for (final shelf in shelves)
                        CheckboxListTile(
                          activeColor: AsbColors.ochre,
                          title: Text(shelf.name),
                          value: shelf.bookSlugs.contains(widget.slug),
                          onChanged: (checked) async {
                            final nextSlugs = List<String>.from(shelf.bookSlugs);
                            if (checked == true &&
                                !nextSlugs.contains(widget.slug)) {
                              nextSlugs.add(widget.slug);
                            } else if (checked == false) {
                              nextSlugs.remove(widget.slug);
                            }
                            shelves = [
                              for (final s in shelves)
                                if (s.id == shelf.id)
                                  s.copyWith(bookSlugs: nextSlugs)
                                else
                                  s,
                            ];
                            await lib.saveShelves(shelves);
                            setSheetState(() {});
                          },
                        ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openCheckout({
    required String title,
    required int price,
    required int specialPrice,
    required bool hasPaypal,
    double? paypalPrice,
  }) {
    if (!ref.read(authProvider).isLoggedIn) {
      context.go('/profile');
      return;
    }
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => CheckoutSheet(
        slug: widget.slug,
        title: title,
        price: price,
        specialPrice: specialPrice,
        hasPaypal: hasPaypal,
        paypalPrice: paypalPrice,
        onUnlocked: () {
          ref.invalidate(ownedSlugsProvider);
          setState(() {
            _ownership = const OwnershipStatus(owned: true, accessType: 'paid');
          });
        },
      ),
    );
  }

  void _openGiftCheckout({
    required String title,
    required int price,
    required String author,
    required String translator,
  }) {
    if (!ref.read(authProvider).isLoggedIn) {
      context.go('/profile');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => GiftCheckoutSheet(
        slug: widget.slug,
        title: title,
        price: price,
        author: author,
        translator: translator,
      ),
    );
  }

  void _openTip(String creatorName) {
    if (!ref.read(authProvider).isLoggedIn) {
      context.go('/profile');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => TipSheet(slug: widget.slug, creatorName: creatorName),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final summary = _resolveSummary();
    final detail = _detail;

    final title = detail?.title.isNotEmpty == true
        ? detail!.title
        : (summary?.title ?? 'اثر');
    final author = detail?.author.isNotEmpty == true
        ? detail!.author
        : (summary?.author ?? '');
    final translator = detail?.translator.isNotEmpty == true
        ? detail!.translator
        : (summary?.translator ?? '');
    final category = detail?.category.isNotEmpty == true
        ? detail!.category
        : (summary?.category ?? '');
    final coverUrl = detail?.fullCoverUrl.isNotEmpty == true
        ? detail!.fullCoverUrl
        : (summary?.fullCoverUrl ?? '');
    final isPremium = detail?.isPremium ?? summary?.isPremium ?? false;
    final isUpcoming = detail?.isUpcoming ?? false;
    final price = (detail?.activePrice ?? 0) > 0
        ? detail!.activePrice
        : (detail?.price ?? summary?.price ?? 0);
    final specialPrice = detail?.specialPrice ?? 0;
    final workKey = detail?.key.isNotEmpty == true
        ? detail!.key
        : (summary?.key ?? '/${widget.slug}');
    final shareUrl = detail?.canonicalUrl.isNotEmpty == true
        ? detail!.canonicalUrl
        : AppConfig.resolveSiteUrl(summary?.url ?? '/${widget.slug}');
    final canReadNow = (!isPremium || _ownership.owned) && !isUpcoming;

    if (summary == null && detail == null) {
      return Scaffold(
        appBar: const AsbWordmarkHeader(showBack: true),
        body: Center(
          child: Text(
            'اثر مورد نظر پیدا نشد.',
            style: TextStyle(color: palette.textMuted),
          ),
        ),
      );
    }

    // Compute Prev / Next neighbors within the same primary category
    final primaryPrefix = category.split('/').first;
    final peers = catalog.books
        .where((b) =>
            b.category == primaryPrefix ||
            b.category.startsWith('$primaryPrefix/'))
        .toList(growable: false);
    final myIdx = peers.indexWhere((b) => b.slug == widget.slug);
    final prevWork = myIdx > 0 ? peers[myIdx - 1] : null;
    final nextWork =
        (myIdx >= 0 && myIdx + 1 < peers.length) ? peers[myIdx + 1] : null;

    final quotesList = (detail?.excerpts.isNotEmpty == true)
        ? detail!.excerpts
        : (detail?.quotes ?? const <String>[]);
    final safeIdx =
        quotesList.isEmpty ? 0 : _excerptIndex.clamp(0, quotesList.length - 1);

    final topLevelComments = _comments
        .where((c) => c.parentId == null || c.parentId!.isEmpty)
        .toList(growable: false);

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          // Series badge if applicable
          if (detail != null &&
              detail.series.isNotEmpty &&
              detail.seriesSlug.isNotEmpty) ...[
            Center(
              child: ActionChip(
                backgroundColor: palette.surface,
                side: BorderSide(color: palette.border),
                avatar: const Icon(
                  Icons.collections_bookmark_outlined,
                  size: 16,
                  color: AsbColors.ochre,
                ),
                label: Text(
                  detail.seriesOrder != null
                      ? '${detail.series} · شماره‌ی ${PersianUtils.toPersianDigits(detail.seriesOrder!)}'
                      : detail.series,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: AsbColors.ochre,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () => context.push('/series/${detail.seriesSlug}'),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Card 1: Top Work Identity Card (matches step_40.png)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 116,
                          height: 166,
                          child: coverUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: coverUrl,
                                  fit: BoxFit.cover,
                                )
                              : ColoredBox(color: palette.surfaceAlt),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            PersianUtils.categoryLabel(category),
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AsbColors.ochre,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            title,
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 22,
                              fontWeight: FontWeight.w400,
                              color: palette.textPrimary,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (author.isNotEmpty)
                            _CreditLine(
                              label: 'نویسنده',
                              value: author,
                              onTap: detail?.authorSlug.isNotEmpty == true
                                  ? () => context.push(
                                        '/creators/${detail!.authorSlug}',
                                      )
                                  : null,
                            ),
                          if (translator.isNotEmpty)
                            _CreditLine(
                              label: 'مترجم',
                              value: translator,
                              onTap: detail?.translatorSlug.isNotEmpty == true
                                  ? () => context.push(
                                        '/creators/${detail!.translatorSlug}',
                                      )
                                  : null,
                            ),
                          if (detail != null && detail.editor.isNotEmpty)
                            _CreditLine(
                              label: 'ویراستار',
                              value: detail.editor,
                              onTap: detail.editorSlug.isNotEmpty
                                  ? () => context.push(
                                        '/creators/${detail.editorSlug}',
                                      )
                                  : null,
                            ),
                          if (detail != null && detail.designer.isNotEmpty)
                            _CreditLine(
                              label: 'طراح جلد',
                              value: detail.designer,
                              onTap: detail.designerSlug.isNotEmpty
                                  ? () => context.push(
                                        '/creators/${detail.designerSlug}',
                                      )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Divider(height: 1, color: palette.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (detail != null && detail.formattedDate.isNotEmpty) ...[
                      _MetaPill(
                        icon: Icons.calendar_today_outlined,
                        label: detail.formattedDate,
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (detail != null && detail.readingTime > 0)
                      _MetaPill(
                        icon: Icons.access_time_rounded,
                        label:
                            '${PersianUtils.toPersianDigits(detail.readingTime)} دقیقه',
                      ),
                    const Spacer(),
                    _CircleActionIcon(
                      icon: Icons.library_books_outlined,
                      tooltip: 'قفسه',
                      onTap: _openShelfPicker,
                    ),
                    const SizedBox(width: 6),
                    _CircleActionIcon(
                      icon: Icons.share_outlined,
                      tooltip: 'اشتراک‌گذاری',
                      onTap: () => SharePlus.instance.share(
                        ShareParams(text: '$title\n$shareUrl'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    _CircleActionIcon(
                      icon: Icons.card_giftcard_outlined,
                      tooltip: 'هدیه',
                      ochreBorder: true,
                      onTap: () => _openGiftCheckout(
                        title: title,
                        price: price,
                        author: author,
                        translator: translator,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Preorder banner
          if (isUpcoming) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.badgePaidBg,
                borderRadius: BorderRadius.circular(12),
                border:
                    Border.all(color: AsbColors.ochre.withValues(alpha: 0.4)),
              ),
              child: Text(
                detail?.formattedRelease.isNotEmpty == true
                    ? 'پیش‌فروش ویژه · تاریخ انتشار: ${detail!.formattedRelease}'
                    : 'پیش‌فروش ویژه · به‌زودی منتشر می‌شود',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: AsbColors.ochre,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          // Ownership status chip
          if (_ownership.owned) ...[
            const SizedBox(height: 12),
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: palette.badgePaidBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: AsbColors.ochre,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _ownership.senderName != null &&
                              _ownership.senderName!.isNotEmpty
                          ? 'هدیه‌ی ${_ownership.senderName} به شما'
                          : 'دسترسی فعال در کتابخانه‌ی شما',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.foldForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Card 2: «درباره‌ی ...» Summary card
          if (detail != null && detail.summary.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                children: [
                  Text(
                    'درباره‌ی «$title»',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 18,
                      fontWeight: FontWeight.w400,
                      color: AsbColors.ochre,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    detail.summary,
                    textAlign: TextAlign.justify,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      color: palette.textPrimary,
                      height: 1.95,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Card 3: Stacked «برش‌هایی از ...» Card (matches step_40.png)
          if (quotesList.isNotEmpty) ...[
            const SizedBox(height: 18),
            Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: -8,
                  height: 24,
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: palette.border),
                    ),
                  ),
                ),
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: -4,
                  height: 24,
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: palette.border),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    children: [
                      Text(
                        'برش‌هایی از «$title»',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w400,
                          color: AsbColors.ochre,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: Icon(
                          Icons.format_quote_rounded,
                          color: AsbColors.ochre,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        quotesList[safeIdx],
                        maxLines: _excerptExpanded ? null : 5,
                        overflow: _excerptExpanded
                            ? TextOverflow.visible
                            : TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: 14,
                          color: palette.textPrimary,
                          height: 1.9,
                        ),
                      ),
                      if (quotesList[safeIdx].length > 160) ...[
                        const SizedBox(height: 10),
                        Center(
                          child: InkWell(
                            onTap: () => setState(
                              () => _excerptExpanded = !_excerptExpanded,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: palette.body,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: palette.border),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _excerptExpanded ? 'بستن' : 'ادامه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.foldForeground,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    _excerptExpanded
                                        ? Icons.keyboard_arrow_up_rounded
                                        : Icons.keyboard_arrow_down_rounded,
                                    size: 16,
                                    color: palette.foldForeground,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (quotesList.length > 1) ...[
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AsbArrowSquareButton(
                              icon: Icons.chevron_right_rounded,
                              enabled: safeIdx > 0,
                              onTap: () => setState(() {
                                _excerptIndex = safeIdx - 1;
                                _excerptExpanded = false;
                              }),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              '${PersianUtils.toPersianDigits(safeIdx + 1)} از ${PersianUtils.toPersianDigits(quotesList.length)}',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                color: palette.textMuted,
                              ),
                            ),
                            const SizedBox(width: 14),
                            AsbArrowSquareButton(
                              icon: Icons.chevron_left_rounded,
                              enabled: safeIdx + 1 < quotesList.length,
                              onTap: () => setState(() {
                                _excerptIndex = safeIdx + 1;
                                _excerptExpanded = false;
                              }),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],

          // Card 4: Views / Likes + 3-column Reading Status Bar (step_44_shot_1.png)
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 18,
                        color: palette.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        PersianUtils.toPersianDigits(_stats.views),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14,
                          color: palette.textPrimary,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 18,
                        margin: const EdgeInsets.symmetric(horizontal: 18),
                        color: palette.border,
                      ),
                      InkWell(
                        onTap: () => _toggleLike(workKey),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _stats.isLiked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                size: 19,
                                color: _stats.isLiked
                                    ? AsbColors.highlightRed
                                    : palette.textMuted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                PersianUtils.toPersianDigits(_stats.likes),
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 14,
                                  color: palette.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      _StatusBarCell(
                        label: 'مطالعه کرده‌ام',
                        active: _readingStatus == 'read',
                        onTap: () => _setReadingStatus('read'),
                      ),
                      VerticalDivider(width: 1, color: palette.border),
                      _StatusBarCell(
                        label: 'می‌خواهم مطالعه کنم',
                        active: _readingStatus == 'want',
                        onTap: () => _setReadingStatus('want'),
                      ),
                      VerticalDivider(width: 1, color: palette.border),
                      _StatusBarCell(
                        label: 'افزودن به قفسه',
                        active: false,
                        onTap: _openShelfPicker,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Full-width Gold Primary CTA Button (matches step_44_shot_1.png)
          const SizedBox(height: 14),
          if (canReadNow)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: () =>
                    context.push('/reader/${widget.slug}', extra: summary),
                icon: const Icon(Icons.visibility_outlined, size: 20),
                label: const Text(
                  'مطالعه',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            )
          else if (isPremium) ...[
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: () => _openCheckout(
                  title: title,
                  price: price,
                  specialPrice: specialPrice,
                  hasPaypal: detail?.paypal ?? false,
                  paypalPrice: detail?.paypalPrice,
                ),
                icon: const Icon(Icons.lock_open_rounded, size: 19),
                label: Text(
                  isUpcoming
                      ? 'پیش‌خرید — ${PersianUtils.formatToman(price)}'
                      : 'خرید و باز کردن قفل — ${PersianUtils.formatToman(price)}',
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            if (detail?.hasSoftPaywall == true) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton(
                  onPressed: () =>
                      context.push('/reader/${widget.slug}', extra: summary),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AsbColors.ochre,
                    side: const BorderSide(color: AsbColors.ochre),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'مطالعه‌ی پیش‌نمایش رایگان',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],

          // Free-work creator tip link
          if (!isPremium && (translator.isNotEmpty || author.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    _openTip(translator.isNotEmpty ? translator : author),
                icon: const Icon(Icons.favorite_outline_rounded, size: 17),
                label: Text(
                  'حمایت از ${translator.isNotEmpty ? translator : author}',
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: TextButton.styleFrom(foregroundColor: AsbColors.ochre),
              ),
            ),
          ],

          // Tags
          if (detail != null && detail.tags.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in detail.tags)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.border),
                    ),
                    child: Text(
                      '#$tag',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // Prev / Next Work Cards (matches step_44.png)
          if (prevWork != null || nextWork != null) ...[
            const SizedBox(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (prevWork != null)
                  Expanded(
                    child: _NeighborWorkCard(
                      label: 'اثر قبلی',
                      isPrev: true,
                      work: prevWork,
                      onTap: () => context.push(
                        '/work/${prevWork.slug}',
                        extra: prevWork,
                      ),
                    ),
                  ),
                if (prevWork != null && nextWork != null)
                  const SizedBox(width: 12),
                if (nextWork != null)
                  Expanded(
                    child: _NeighborWorkCard(
                      label: 'اثر بعدی',
                      isPrev: false,
                      work: nextWork,
                      onTap: () => context.push(
                        '/work/${nextWork.slug}',
                        extra: nextWork,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // Inline «دیدگاه خوانندگان» Card (matches step_44.png)
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: AsbColors.ochre,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            'دیدگاه خوانندگان',
                            style: TextStyle(
                              fontFamily: AsbFonts.display,
                              fontSize: 19,
                              fontWeight: FontWeight.w400,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '(${PersianUtils.toPersianDigits(_comments.length)})',
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              color: palette.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openComments(workKey, title),
                      style: TextButton.styleFrom(
                        foregroundColor: AsbColors.ochre,
                      ),
                      child: const Text(
                        'نوشتن دیدگاه',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (topLevelComments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      'هنوز دیدگاهی ثبت نشده است. اولین دیدگاه را بنویسید!',
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 13,
                        color: palette.textMuted,
                      ),
                    ),
                  )
                else
                  for (var i = 0;
                      i < topLevelComments.take(3).length;
                      i++) ...[
                    _InlineCommentCard(
                      comment: topLevelComments[i],
                      replyCount: _comments
                          .where((c) => c.parentId == topLevelComments[i].id)
                          .length,
                      hasCreatorReply: _comments.any(
                        (c) =>
                            c.parentId == topLevelComments[i].id &&
                            c.isCreatorReply,
                      ),
                      onTap: () => _openComments(workKey, title),
                    ),
                    if (i < topLevelComments.take(3).length - 1)
                      const SizedBox(height: 10),
                  ],
                if (topLevelComments.length > 3) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => _openComments(workKey, title),
                    child: const Text('مشاهده‌ی همه‌ی دیدگاه‌ها'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CreditLine extends StatelessWidget {
  const _CreditLine({
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$label ',
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
              TextSpan(
                text: value,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 13,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: palette.body,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: palette.textMuted),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleActionIcon extends StatelessWidget {
  const _CircleActionIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.ochreBorder = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool ochreBorder;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: palette.body,
            shape: BoxShape.circle,
            border: Border.all(
              color: ochreBorder ? AsbColors.ochre : palette.border,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 16,
            color: ochreBorder ? AsbColors.ochre : palette.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _StatusBarCell extends StatelessWidget {
  const _StatusBarCell({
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
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
          color: active ? palette.badgePaidBg : Colors.transparent,
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? palette.foldForeground : palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _NeighborWorkCard extends StatelessWidget {
  const _NeighborWorkCard({
    required this.label,
    required this.isPrev,
    required this.work,
    required this.onTap,
  });

  final String label;
  final bool isPrev;
  final WorkSummary work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          children: [
            Row(
              children: [
                if (isPrev) ...[
                  AsbArrowSquareButton(
                    icon: Icons.chevron_right_rounded,
                    onTap: onTap,
                    size: 28,
                  ),
                  const Spacer(),
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      color: palette.textMuted,
                    ),
                  ),
                ] else ...[
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 11.5,
                      color: palette.textMuted,
                    ),
                  ),
                  const Spacer(),
                  AsbArrowSquareButton(
                    icon: Icons.chevron_left_rounded,
                    onTap: onTap,
                    size: 28,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 62,
                height: 88,
                child: work.fullCoverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: work.fullCoverUrl,
                        fit: BoxFit.cover,
                      )
                    : ColoredBox(color: palette.surfaceAlt),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              work.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            if (work.author.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                work.author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 11.5,
                  color: palette.textMuted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InlineCommentCard extends StatelessWidget {
  const _InlineCommentCard({
    required this.comment,
    required this.replyCount,
    required this.hasCreatorReply,
    required this.onTap,
  });

  final WorkComment comment;
  final int replyCount;
  final bool hasCreatorReply;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: palette.body.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment.name,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(width: 24, height: 1.5, color: AsbColors.ochre),
                  ],
                ),
                const Spacer(),
                Text(
                  comment.date,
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
              comment.text,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 13.5,
                color: palette.textPrimary,
                height: 1.8,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (replyCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.badgePaidBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      hasCreatorReply
                          ? '${PersianUtils.toPersianDigits(replyCount)} پاسخ · مترجم پاسخ داده'
                          : '${PersianUtils.toPersianDigits(replyCount)} پاسخ',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: palette.foldForeground,
                      ),
                    ),
                  ),
                const Spacer(),
                Icon(
                  Icons.favorite_border_rounded,
                  size: 16,
                  color: palette.textMuted,
                ),
                const SizedBox(width: 4),
                Text(
                  PersianUtils.toPersianDigits(comment.likes),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12,
                    color: palette.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
