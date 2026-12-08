import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../auth/auth_provider.dart';
import '../comments/comments_model.dart';
import '../comments/comments_service.dart';
import '../comments/comments_sheet.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/payment_service.dart';
import '../commerce/tip_sheet.dart';
import '../gift/gift_checkout_sheet.dart';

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
  int _commentCount = 0;
  String? _readingStatus; // 'read' | 'want'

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

    // 1. Fetch rich work JSON if deployed on Vercel (graceful fallback to summary)
    try {
      final detail = await api.fetchWorkDetail(widget.slug);
      if (mounted) setState(() => _detail = detail);
    } catch (_) {
      // Fallback to WorkSummary seamlessly while data/works/*.json is local.
    }

    final workKey = _detail?.key.isNotEmpty == true
        ? _detail!.key
        : (summary?.key ?? '/${widget.slug}');

    // 2. Ownership check if signed in
    if (ref.read(authProvider).isLoggedIn) {
      try {
        final owned =
            await ref.read(paymentServiceProvider).checkOwnership(widget.slug);
        if (mounted) setState(() => _ownership = owned);
      } catch (_) {}
    }

    // 3. Record view & fetch comments count
    try {
      final stats =
          await ref.read(engagementServiceProvider).recordView(workKey);
      if (mounted) setState(() => _stats = stats);
    } catch (_) {}

    try {
      final comments =
          await ref.read(engagementServiceProvider).fetchComments(workKey);
      if (mounted) setState(() => _commentCount = comments.length);
    } catch (_) {}
  }

  Future<void> _toggleLike(String workKey) async {
    final prev = _stats;
    setState(() {
      _stats = prev.copyWith(
        isLiked: !prev.isLiked,
        likes: prev.isLiked ? (prev.likes - 1).clamp(0, 999999) : prev.likes + 1,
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

  void _openComments(String workKey, String title) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CommentsSheet(workKey: workKey, workTitle: title),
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

  void _showExcerptModal(String text) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'گزیده‌ای از اثر',
          style: TextStyle(fontFamily: AsbFonts.reading),
        ),
        content: SingleChildScrollView(
          child: Text(
            text,
            style: const TextStyle(height: 1.9, fontSize: 15),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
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
        appBar: AppBar(title: const Text('اثر')),
        body: Center(
          child: Text(
            'اثر مورد نظر پیدا نشد.',
            style: TextStyle(color: palette.textMuted),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          PersianUtils.categoryLabel(category),
          style: const TextStyle(fontFamily: AsbFonts.ui, fontSize: 15),
        ),
        actions: [
          IconButton(
            tooltip: 'اشتراک‌گذاری',
            onPressed: () => SharePlus.instance.share(
              ShareParams(text: '$title\n$shareUrl'),
            ),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          // Series eyebrow link
          if (detail != null &&
              detail.series.isNotEmpty &&
              detail.seriesSlug.isNotEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ActionChip(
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
                      fontSize: 12,
                      color: AsbColors.ochre,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: () => context.push('/series/${detail.seriesSlug}'),
                ),
              ),
            ),

          // Cover with soft ochre ambient glow
          Center(
            child: Container(
              width: 196,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AsbColors.ochre.withValues(alpha: 0.22),
                    blurRadius: 28,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(imageUrl: coverUrl, fit: BoxFit.cover)
                      : ColoredBox(color: palette.surfaceAlt),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Title
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontFamily: AsbFonts.reading,
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 8),

          // Credits (tappable creator links when slugs exist)
          if (author.isNotEmpty)
            Center(
              child: InkWell(
                onTap: (detail?.authorSlug.isNotEmpty == true)
                    ? () => context.push('/creators/${detail!.authorSlug}')
                    : null,
                child: Text(
                  author,
                  style: const TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15.5,
                    color: AsbColors.ochre,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (translator.isNotEmpty) ...[
            const SizedBox(height: 4),
            Center(
              child: InkWell(
                onTap: (detail?.translatorSlug.isNotEmpty == true)
                    ? () => context.push('/creators/${detail!.translatorSlug}')
                    : null,
                child: Text(
                  'ترجمه‌ی $translator',
                  style: TextStyle(color: palette.textMuted, fontSize: 13.5),
                ),
              ),
            ),
          ],
          if (detail != null &&
              (detail.editor.isNotEmpty || detail.designer.isNotEmpty)) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (detail.editor.isNotEmpty) 'ویراسته‌ی ${detail.editor}',
                if (detail.designer.isNotEmpty) 'طراحی ${detail.designer}',
              ].join(' · '),
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          ],
          if (detail != null &&
              (detail.formattedDate.isNotEmpty || detail.readingTime > 0)) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (detail.formattedDate.isNotEmpty) detail.formattedDate,
                if (detail.readingTime > 0)
                  'زمان مطالعه: ${PersianUtils.toPersianDigits(detail.readingTime)} دقیقه',
              ].join(' · '),
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          ],

          // Preorder banner
          if (isUpcoming) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AsbColors.ochre.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AsbColors.ochre.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                detail?.formattedRelease.isNotEmpty == true
                    ? 'پیش‌فروش ویژه · تاریخ انتشار: ${detail!.formattedRelease}'
                    : 'پیش‌فروش ویژه · به‌زودی منتشر می‌شود',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AsbColors.ochre,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],

          // Ownership / gift badge
          if (_ownership.owned) ...[
            const SizedBox(height: 12),
            Center(
              child: Chip(
                avatar: const Icon(
                  Icons.verified_rounded,
                  size: 18,
                  color: Color(0xFF2E7D32),
                ),
                label: Text(
                  _ownership.senderName != null &&
                          _ownership.senderName!.isNotEmpty
                      ? 'هدیه‌ی ${_ownership.senderName} به شما'
                      : 'در کتابخانه‌ی شما باز است',
                ),
              ),
            ),
          ],

          const SizedBox(height: 18),

          // Primary CTA row
          if (canReadNow)
            FilledButton.icon(
              onPressed: () =>
                  context.push('/reader/${widget.slug}', extra: summary),
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('شروع مطالعه'),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            )
          else if (isPremium) ...[
            FilledButton.icon(
              onPressed: () => _openCheckout(
                title: title,
                price: price,
                specialPrice: specialPrice,
                hasPaypal: detail?.paypal ?? false,
                paypalPrice: detail?.paypalPrice,
              ),
              icon: const Icon(Icons.shopping_bag_outlined),
              label: Text(
                isUpcoming
                    ? 'پیش‌خرید (${PersianUtils.formatToman(price)})'
                    : 'خرید و مطالعه (${PersianUtils.formatToman(price)})',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _openGiftCheckout(
                title: title,
                price: price,
                author: author,
                translator: translator,
              ),
              icon: const Icon(Icons.card_giftcard_rounded),
              label: const Text('هدیه به دوست'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AsbColors.ochre,
                side: const BorderSide(color: AsbColors.ochre),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Reading status buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(
                    () => _readingStatus = _readingStatus == 'want' ? null : 'want',
                  ),
                  icon: Icon(
                    _readingStatus == 'want'
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 18,
                  ),
                  label: const Text('می‌خواهم بخوانم'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(
                    () => _readingStatus = _readingStatus == 'read' ? null : 'read',
                  ),
                  icon: Icon(
                    _readingStatus == 'read'
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: const Text('مطالعه کرده‌ام'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Engagement bar: Views, Likes, Comments
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: palette.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      PersianUtils.toPersianDigits(_stats.views),
                      style: TextStyle(color: palette.textMuted),
                    ),
                  ],
                ),
                InkWell(
                  onTap: () => _toggleLike(workKey),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                          style: TextStyle(color: palette.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _openComments(workKey, title),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 18,
                          color: palette.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'دیدگاه (${PersianUtils.toPersianDigits(_commentCount)})',
                          style: TextStyle(color: palette.textMuted),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Summary
          if (detail != null && detail.summary.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'درباره‌ی اثر',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              detail.summary,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    height: 1.9,
                  ),
            ),
          ],

          // Excerpts
          if (detail != null && detail.excerpts.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'گزیده‌ها',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontFamily: AsbFonts.reading,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            for (final excerpt in detail.excerpts)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  onTap: () => _showExcerptModal(excerpt),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(width: 3.5, color: AsbColors.ochre),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Text(
                                excerpt,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(height: 1.75),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],

          // Free-work creator tip box
          if (!isPremium && (translator.isNotEmpty || author.isNotEmpty)) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: palette.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'حمایت از ${translator.isNotEmpty ? translator : author}',
                    style: const TextStyle(
                      fontFamily: AsbFonts.reading,
                      fontWeight: FontWeight.w600,
                      fontSize: 15.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'اگر از خواندن این اثر رایگان لذت بردید، می‌توانید از پدیدآورنده و ادامه‌ی کار نشر اسب حمایت کنید.',
                    style: TextStyle(fontSize: 12.5, color: palette.textMuted),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _openTip(translator.isNotEmpty ? translator : author),
                    icon: const Icon(Icons.favorite_outline_rounded, size: 18),
                    label: const Text('حمایت مالی'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AsbColors.ochre,
                      side: const BorderSide(color: AsbColors.ochre),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Tags
          if (detail != null && detail.tags.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in detail.tags)
                  Chip(
                    label: Text('#$tag', style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
