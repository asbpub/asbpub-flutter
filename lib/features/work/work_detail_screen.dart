import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_footnote_popover.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../../shared/widgets/asb_tag_works_sheet.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../comments/comments_model.dart';
import '../comments/comments_service.dart';
import '../comments/comments_sheet.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/payment_service.dart';
import '../commerce/tip_sheet.dart';
import '../gift/gift_checkout_sheet.dart';
import '../library/library_service.dart';
import '../reader/reader_html_parser.dart';
import '../reader/reader_models.dart';
import '../reader/reader_sync_service.dart';
import 'excerpt_deck.dart';
import 'work_share_card.dart';

bool isAsbNoReaderCategory(String category) {
  final c = category.trim().toLowerCase();
  return c == 'magazine' ||
      c == 'article' ||
      c == 'مجله' ||
      c == 'مجله‌ی اسب' ||
      c == 'flash-fiction/single';
}

class WorkDetailScreen extends ConsumerStatefulWidget {
  const WorkDetailScreen({
    super.key,
    required this.slug,
    this.initialWork,
    this.initialDetailOverride,
  });

  final String slug;
  final WorkSummary? initialWork;
  final WorkDetail? initialDetailOverride;

  @override
  ConsumerState<WorkDetailScreen> createState() => _WorkDetailScreenState();
}

const _savedWorksPrefsKey = 'asb_saved_works_v1';

class _WorkDetailScreenState extends ConsumerState<WorkDetailScreen> {
  WorkDetail? _detail;
  OwnershipStatus _ownership = const OwnershipStatus();
  WorkEngagementStats _stats = const WorkEngagementStats();
  List<WorkComment> _comments = const [];
  final Set<String> _likedCommentIds = <String>{};
  String? _readingStatus; // 'read' | 'want'
  bool _isSavedInLibrary = false;
  String? _unlockedInlineHtml;
  bool _commentFormOpen = false;
  bool _commentNameUnlocked = false;
  bool _commentSubmitting = false;
  String? _commentStatusText;
  bool _commentStatusError = false;
  bool _showAllComments = false;
  String? _shareCardCacheKey;
  Future<Uint8List?>? _shareCardBytesFuture;
  bool _shareBusy = false;
  final TextEditingController _commentNameCtrl = TextEditingController();
  final TextEditingController _commentTextCtrl = TextEditingController();
  final AsbFootnotePopoverController _footnotePopover =
      AsbFootnotePopoverController();

  Future<Uint8List?> _ensureShareCardPrepared({
    required String title,
    required String author,
    required String translator,
    required bool isMagazine,
    required String coverUrl,
  }) {
    final key = '$title|$author|$translator|$isMagazine|$coverUrl';
    if (_shareCardCacheKey == key && _shareCardBytesFuture != null) {
      return _shareCardBytesFuture!;
    }
    _shareCardCacheKey = key;
    final future = WorkShareCardService.generateForWork(
      title: title,
      author: author,
      translator: translator,
      isMagazine: isMagazine,
      coverUrl: coverUrl,
    );
    _shareCardBytesFuture = future;
    return future;
  }

  Future<void> _handleShareTap({
    required String title,
    required String author,
    required String translator,
    required bool isMagazine,
    required bool isPremium,
    required String coverUrl,
    required String shareUrl,
  }) async {
    final bytesFuture = _ensureShareCardPrepared(
      title: title,
      author: author,
      translator: translator,
      isMagazine: isMagazine,
      coverUrl: coverUrl,
    );
    final isMobileNative = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    if (!isMobileNative) {
      if (!mounted) return;
      await _openShareModal(
        context,
        slug: widget.slug,
        title: title,
        url: shareUrl,
        isPremium: isPremium,
        bytesFuture: bytesFuture,
      );
      return;
    }

    if (_shareBusy) return;
    setState(() => _shareBusy = true);
    try {
      final bytes = await bytesFuture;
      if (!mounted) return;
      if (bytes != null && bytes.isNotEmpty) {
        final file = await WorkShareCardService.writeShareCardPng(
          slug: widget.slug,
          bytes: bytes,
        );
        final caption = buildWorkShareCaption(
          title: title,
          isPremium: isPremium,
          canonicalUrl: shareUrl,
        );
        await WorkShareCardService.shareWorkCardNative(
          pngFile: file,
          caption: caption,
        );
        return;
      }
    } catch (_) {
      // Fallback to share modal below when direct native share fails.
    } finally {
      if (mounted) setState(() => _shareBusy = false);
    }

    if (!mounted) return;
    await _openShareModal(
      context,
      slug: widget.slug,
      title: title,
      url: shareUrl,
      isPremium: isPremium,
      bytesFuture: bytesFuture,
    );
  }

  @override
  void initState() {
    super.initState();
    _detail = widget.initialDetailOverride;
    final auth = ref.read(authProvider);
    if (auth.displayName.isNotEmpty) {
      _commentNameCtrl.text = auth.displayName;
    }
    if (widget.initialDetailOverride == null) {
      Future.microtask(_loadAll);
    }
  }

  @override
  void didUpdateWidget(covariant WorkDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug) {
      _footnotePopover.dismiss();
      setState(() {
        _detail = widget.initialDetailOverride;
        _ownership = const OwnershipStatus();
        _stats = const WorkEngagementStats();
        _comments = const [];
        _unlockedInlineHtml = null;
        _commentFormOpen = false;
        _commentStatusText = null;
        _showAllComments = false;
        _shareCardCacheKey = null;
        _shareCardBytesFuture = null;
      });
      if (widget.initialDetailOverride == null) {
        Future.microtask(_loadAll);
      }
    }
  }

  @override
  void dispose() {
    _footnotePopover.dismiss();
    _commentNameCtrl.dispose();
    _commentTextCtrl.dispose();
    super.dispose();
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
      final savedWorks = prefs.getStringList(_savedWorksPrefsKey) ?? const [];
      if (mounted) {
        setState(() {
          if (savedStatus != null) _readingStatus = savedStatus;
          _isSavedInLibrary = savedWorks.contains(widget.slug);
        });
      }
    } catch (_) {}

    try {
      final detail = await api.fetchWorkDetail(widget.slug);
      if (mounted) setState(() => _detail = detail);
    } catch (_) {
      // Offline fallback: decode saved metadataJson from OfflineWorks or
      // synthesize a WorkDetail from cached catalog entry so offline works
      // open smoothly without network.
      try {
        final offline =
            await ref.read(appDatabaseProvider).getOfflineWork(widget.slug);
        WorkDetail? fallbackDetail;
        if (offline != null && offline.metadataJson.isNotEmpty) {
          final decoded = jsonDecode(offline.metadataJson);
          if (decoded is Map<String, dynamic> && decoded.isNotEmpty) {
            fallbackDetail = WorkDetail.fromJson(decoded);
          }
        }
        if (fallbackDetail == null && summary != null) {
          fallbackDetail = WorkDetail.fromSummaryFallback(
            summary,
            contentHtml: offline?.contentHtml ?? '',
          );
        }
        if (fallbackDetail != null && mounted) {
          setState(() {
            _detail = fallbackDetail;
            if (offline != null) {
              _ownership =
                  const OwnershipStatus(owned: true, accessType: 'offline');
            }
          });
        }
      } catch (_) {}
    }

    final workKey = _detail?.key.isNotEmpty == true
        ? _detail!.key
        : (summary?.key ?? '/${widget.slug}');

    if (ref.read(authProvider).isLoggedIn) {
      try {
        final owned =
            await ref.read(paymentServiceProvider).checkOwnership(widget.slug);
        if (mounted) setState(() => _ownership = owned);
        final cat = _detail?.category ?? summary?.category ?? '';
        final noReader =
            isAsbNoReaderCategory(cat) || (_detail?.isReaderEnabled == false);
        if (owned.owned &&
            noReader &&
            (_detail?.contentHtml.isEmpty ?? true)) {
          final loaded =
              await ref.read(readerSyncServiceProvider).loadWorkHtml(widget.slug);
          if (mounted && loaded.html.isNotEmpty) {
            setState(() => _unlockedInlineHtml = loaded.html);
          }
        }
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
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
      await _loadAll();
    }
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

  Future<void> _toggleSavedInLibrary() async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
      await _loadAll();
    }
    final next = !_isSavedInLibrary;
    setState(() => _isSavedInLibrary = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(
        prefs.getStringList(_savedWorksPrefsKey) ?? const [],
      );
      if (next && !list.contains(widget.slug)) {
        list.add(widget.slug);
      } else if (!next) {
        list.remove(widget.slug);
      }
      await prefs.setStringList(_savedWorksPrefsKey, list);
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          next ? 'به کتابخانه‌ی شما افزوده شد.' : 'از کتابخانه‌ی شما برداشته شد.',
          style: const TextStyle(fontFamily: AsbFonts.ui),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _toggleCommentLike(String workKey, WorkComment comment) async {
    final already = _likedCommentIds.contains(comment.id);
    setState(() {
      if (already) {
        _likedCommentIds.remove(comment.id);
      } else {
        _likedCommentIds.add(comment.id);
      }
    });
    try {
      final updatedLikes = await ref
          .read(engagementServiceProvider)
          .likeComment(
            workKey: workKey,
            commentId: comment.id,
            unlike: already,
          );
      if (updatedLikes != null && mounted) {
        setState(() {
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: updatedLikes) else c,
          ];
        });
      }
    } catch (_) {}
  }

  Future<void> _submitInlineComment(String workKey) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    final text = _commentTextCtrl.text.trim();
    if (text.isEmpty) {
      setState(() {
        _commentStatusText = 'لطفاً دیدگاه خود را بنویسید.';
        _commentStatusError = true;
      });
      return;
    }
    setState(() {
      _commentSubmitting = true;
      _commentStatusText = null;
      _commentStatusError = false;
    });
    try {
      await ref.read(engagementServiceProvider).addComment(
            workKey: workKey,
            text: text,
            name: _commentNameCtrl.text.trim(),
          );
      if (!mounted) return;
      _commentTextCtrl.clear();
      setState(() {
        _commentSubmitting = false;
        _commentStatusText =
            'دیدگاه شما ثبت شد و پس از بررسی نمایش داده می‌شود.';
        _commentStatusError = false;
      });
      await _reloadComments(workKey);
    } catch (_) {
      if (mounted) {
        setState(() {
          _commentSubmitting = false;
          _commentStatusText = 'ثبت دیدگاه ناموفق بود. دوباره تلاش کنید.';
          _commentStatusError = true;
        });
      }
    }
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

  Future<void> _openComments(
    String workKey,
    String title, {
    String? rootCommentId,
    bool autoFocusReply = false,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CommentsSheet(
        workKey: workKey,
        workTitle: title,
        rootCommentId: rootCommentId,
        autoFocusReply: autoFocusReply,
      ),
    );
    await _reloadComments(workKey);
  }

  Future<void> _openShelfPicker() async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
      await _loadAll();
    }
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
                            ref.invalidate(librarySnapshotProvider);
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

  Future<void> _openCheckout({
    required String title,
    required int price,
    required int specialPrice,
    required bool hasPaypal,
    double? paypalPrice,
  }) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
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
          _loadAll();
        },
      ),
    );
  }

  Future<void> _openGiftCheckout({
    required String title,
    required int price,
    required String author,
    required String translator,
  }) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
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

  Future<void> _openTip(String creatorName, {int? initialAmount}) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => TipSheet(
        slug: widget.slug,
        creatorName: creatorName,
        initialAmount: initialAmount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final auth = ref.watch(authProvider);
    final summary = _resolveSummary();
    final detail = _detail;

    final title = detail?.title.isNotEmpty == true
        ? detail!.title
        : (summary?.title ?? 'اثر');
    final author = detail?.authorsPlain.isNotEmpty == true
        ? detail!.authorsPlain
        : (detail?.author.isNotEmpty == true
            ? detail!.author
            : (summary?.author ?? ''));
    final translator = detail?.translator.isNotEmpty == true
        ? detail!.translator
        : (summary?.translator ?? '');
    final category = detail?.category.isNotEmpty == true
        ? detail!.category
        : (summary?.category ?? '');
    final coverUrl = detail?.fullCoverUrl.isNotEmpty == true
        ? detail!.fullCoverUrl
        : (summary?.fullCoverUrl ?? '');
    final heroImageUrl = (detail != null && detail.image.isNotEmpty)
        ? AppConfig.resolveSiteUrl(detail.image)
        : coverUrl;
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
    final isMagazine = category.toLowerCase().startsWith('magazine') ||
        category == 'article' ||
        category == 'مجله' ||
        category == 'مجله‌ی اسب';
    final effectiveReaderEnabled = !isAsbNoReaderCategory(category) &&
        (detail?.isReaderEnabled ?? summary?.isReaderEnabled ?? true);
    final shareCoverUrl = isMagazine ? heroImageUrl : coverUrl;
    final desiredShareKey =
        '$title|$author|$translator|$isMagazine|$shareCoverUrl';
    if (_shareCardCacheKey != desiredShareKey && title.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureShareCardPrepared(
          title: title,
          author: author,
          translator: translator,
          isMagazine: isMagazine,
          coverUrl: shareCoverUrl,
        );
      });
    }
    final inlineHtmlSource = _unlockedInlineHtml ??
        ((detail?.contentHtml.isNotEmpty == true)
            ? detail!.contentHtml
            : ((detail?.teaserHtml.isNotEmpty == true)
                ? detail!.teaserHtml
                : (detail?.introHtml ?? '')));
    final parsedInlineDoc = !effectiveReaderEnabled && inlineHtmlSource.isNotEmpty
        ? ReaderHtmlParser.parse(inlineHtmlSource)
        : null;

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

    // Compute chronological Prev / Next neighbors (`catalog.books` is newest-first).
    final primaryPrefix = category.split('/').first;
    final peers = catalog.books
        .where((b) =>
            b.category == primaryPrefix ||
            b.category.startsWith('$primaryPrefix/'))
        .toList(growable: false);
    final myIdx = peers.indexWhere((b) => b.slug == widget.slug);
    final prevWork =
        (myIdx >= 0 && myIdx + 1 < peers.length) ? peers[myIdx + 1] : null;
    final nextWork = myIdx > 0 ? peers[myIdx - 1] : null;

    final List<WorkExcerpt> excerptItems;
    if (detail != null && detail.excerptItems.isNotEmpty) {
      excerptItems = detail.excerptItems;
    } else if (detail != null && detail.excerpts.isNotEmpty) {
      excerptItems = detail.excerpts
          .map((t) => WorkExcerpt(text: t))
          .toList(growable: false);
    } else if (detail != null && detail.quotes.isNotEmpty) {
      excerptItems = detail.quotes
          .map((t) => WorkExcerpt(text: t))
          .toList(growable: false);
    } else {
      excerptItems = const <WorkExcerpt>[];
    }

    final topLevelComments = _comments
        .where((c) => c.parentId == null || c.parentId!.isEmpty)
        .toList(growable: false);

    final isWideIdentity = MediaQuery.sizeOf(context).width >= 560;
    final coverArtWidget = GestureDetector(
      onTap: coverUrl.isNotEmpty
          ? () => _showCoverLightbox(context, coverUrl, title)
          : null,
      child: Container(
        width: isWideIdentity ? 176 : 165,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: palette.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: AsbSpacing.bookCoverAspectRatio,
          child: coverUrl.isNotEmpty
              ? CachedNetworkImage(
                  cacheManager: AsbImageCacheManager.instance,
                  imageUrl: coverUrl,
                  fit: BoxFit.cover,
                )
              : ColoredBox(color: palette.surfaceAlt),
        ),
      ),
    );
    final actionCircleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CircleActionIcon(
          svgIcon: AsbIcons.libraryBooks,
          tooltip: _isSavedInLibrary ? 'در کتابخانه' : 'افزودن به کتابخانه',
          savedActive: _isSavedInLibrary,
          onTap: _toggleSavedInLibrary,
        ),
        const SizedBox(width: 8),
        _CircleActionIcon(
          svgIcon: AsbIcons.share,
          customChild: _shareBusy
              ? SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.textSecondary,
                  ),
                )
              : null,
          tooltip: 'اشتراک‌گذاری',
          onTap: () => _handleShareTap(
            title: title,
            author: author,
            translator: translator,
            isMagazine: isMagazine,
            isPremium: isPremium,
            coverUrl: shareCoverUrl,
            shareUrl: shareUrl,
          ),
          onLongPress: () => _openShareModal(
            context,
            slug: widget.slug,
            title: title,
            url: shareUrl,
            isPremium: isPremium,
            bytesFuture: _ensureShareCardPrepared(
              title: title,
              author: author,
              translator: translator,
              isMagazine: isMagazine,
              coverUrl: shareCoverUrl,
            ),
          ),
        ),
        if (isPremium) ...[
          const SizedBox(width: 8),
          _CircleActionIcon(
            customChild: const AsbWigglingGiftIcon(
              size: 18,
              color: AsbColors.ochre,
            ),
            tooltip: 'هدیه دادن این اثر',
            ochreBorder: true,
            onTap: () => _openGiftCheckout(
              title: title,
              price: price,
              author: author,
              translator: translator,
            ),
          ),
        ],
      ],
    );

    return Scaffold(
      appBar: const AsbWordmarkHeader(showBack: true),
      body: AsbPullToRefresh(
        onRefresh: () async {
          ref.invalidate(ownedSlugsProvider);
          await _loadAll();
        },
        child: NotificationListener<ScrollStartNotification>(
          onNotification: (_) {
            if (_footnotePopover.isOpen) _footnotePopover.dismiss();
            return false;
          },
          child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
                if (isMagazine) ...[
                  // Magazine Article Header (`templates/magazine_template.html:144-266`, `34-content-pages.css:178-257`)
                  Builder(
                    builder: (context) {
                      final screenWidth = MediaQuery.sizeOf(context).width;
                      final isCompact = screenWidth <= 600;
                      final heroHeight =
                          (screenWidth * 0.34).clamp(220.0, 320.0);
                      final glassOverlap = isCompact ? 44.0 : 56.0;
                      final sectionLabel = detail?.section ?? '';
                      final issueLabel = detail?.issue ?? '';

                      final glassCard = ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: isCompact ? 18 : 22,
                              vertical: isCompact ? 16 : 18,
                            ),
                            decoration: BoxDecoration(
                              color: palette.glassBg,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: palette.glassBorder),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (sectionLabel.isNotEmpty ||
                                    issueLabel.isNotEmpty) ...[
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (sectionLabel.isNotEmpty)
                                        Text(
                                          sectionLabel,
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: palette.accentHover,
                                          ),
                                        ),
                                      if (sectionLabel.isNotEmpty &&
                                          issueLabel.isNotEmpty)
                                        Container(
                                          width: 1,
                                          height: 11,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          color: palette.border,
                                        ),
                                      if (issueLabel.isNotEmpty)
                                        Text(
                                          'شماره‌ی $issueLabel',
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                ],
                                Text(
                                  title,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.display,
                                    fontSize: (screenWidth * 0.042)
                                        .clamp(20.0, 25.6),
                                    fontWeight: FontWeight.w700,
                                    color: palette.textPrimary,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 14),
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
                                    onTap: detail?.translatorSlug.isNotEmpty ==
                                            true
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
                                if (detail != null &&
                                    detail.designer.isNotEmpty)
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
                        ),
                      );

                      final metaPills = <Widget>[
                        if (detail != null && detail.formattedDate.isNotEmpty)
                          _MetaPill(
                            svgIcon: AsbIcons.calendar,
                            label: detail.formattedDate,
                            surfaceBackground: true,
                          ),
                        if (detail != null &&
                            detail.formattedReadingTime.isNotEmpty)
                          _MetaPill(
                            svgIcon: AsbIcons.clock,
                            label: detail.formattedReadingTime,
                            surfaceBackground: true,
                          ),
                        _MetaPill(
                          svgIcon: AsbIcons.eye,
                          label: PersianUtils.toPersianDigits(_stats.views),
                          surfaceBackground: true,
                        ),
                        InkWell(
                          onTap: () => _toggleLike(workKey),
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            height: 36,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _stats.isLiked
                                    ? palette.accentHover
                                        .withValues(alpha: 0.45)
                                    : palette.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: _stats.isLiked ? 1.12 : 1.0,
                                  duration: const Duration(milliseconds: 180),
                                  child: AsbSvgIcon(
                                    _stats.isLiked
                                        ? AsbIcons.likeHeartFilled
                                        : AsbIcons.likeHeart,
                                    size: 15,
                                    color: _stats.isLiked
                                        ? palette.accentHover
                                        : palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  PersianUtils.toPersianDigits(_stats.likes),
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 12.48,
                                    color: _stats.isLiked
                                        ? palette.accentHover
                                        : palette.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ];

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (heroImageUrl.isNotEmpty)
                            Stack(
                              children: [
                                GestureDetector(
                                  onTap: () => _showCoverLightbox(
                                    context,
                                    heroImageUrl,
                                    title,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(18),
                                    child: CachedNetworkImage(
                                      cacheManager: AsbImageCacheManager.instance,
                                      imageUrl: heroImageUrl,
                                      width: double.infinity,
                                      height: heroHeight,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    isCompact ? 8 : 12,
                                    heroHeight - glassOverlap,
                                    isCompact ? 8 : 12,
                                    0,
                                  ),
                                  child: glassCard,
                                ),
                              ],
                            )
                          else
                            glassCard,
                          if (detail != null &&
                              detail.coverCaption.isNotEmpty) ...[
                            const SizedBox(height: 11),
                            Text(
                              detail.coverCaption,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.16,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          if (isCompact) ...[
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: metaPills,
                            ),
                            const SizedBox(height: 12),
                            Center(child: actionCircleRow),
                          ] else
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 10,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: metaPills,
                                ),
                                actionCircleRow,
                              ],
                            ),
                        ],
                      );
                    },
                  ),
                ] else ...[
                  // Story Identity Card (`.content-card`, `34-content-pages.css:30-173 & 686-700`, `step_2.png`)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: palette.border),
                    ),
                    child: isWideIdentity
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              coverArtWidget,
                              const SizedBox(width: 22),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      PersianUtils.categoryLabel(category),
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: palette.accentHover,
                                      ),
                                    ),
                                    if (detail != null &&
                                        detail.series.isNotEmpty &&
                                        detail.seriesSlug.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      GestureDetector(
                                        onTap: () => context.push(
                                          '/series/${detail.seriesSlug}',
                                        ),
                                        child: Text(
                                          detail.seriesOrder != null
                                              ? '${detail.series} · شماره‌ی ${PersianUtils.toPersianDigits(detail.seriesOrder!)}'
                                              : detail.series,
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 12,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    Text(
                                      title,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.display,
                                        fontSize: (MediaQuery.sizeOf(context)
                                                    .width *
                                                0.043)
                                            .clamp(19.2, 23.2),
                                        fontWeight: FontWeight.w700,
                                        color: palette.textPrimary,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (author.isNotEmpty)
                                      _CreditLine(
                                        label: 'نویسنده',
                                        value: author,
                                        onTap:
                                            detail?.authorSlug.isNotEmpty == true
                                                ? () => context.push(
                                                      '/creators/${detail!.authorSlug}',
                                                    )
                                                : null,
                                      ),
                                    if (translator.isNotEmpty)
                                      _CreditLine(
                                        label: 'مترجم',
                                        value: translator,
                                        onTap: detail?.translatorSlug
                                                    .isNotEmpty ==
                                                true
                                            ? () => context.push(
                                                  '/creators/${detail!.translatorSlug}',
                                                )
                                            : null,
                                      ),
                                    if (detail != null &&
                                        detail.editor.isNotEmpty)
                                      _CreditLine(
                                        label: 'ویراستار',
                                        value: detail.editor,
                                        onTap: detail.editorSlug.isNotEmpty
                                            ? () => context.push(
                                                  '/creators/${detail.editorSlug}',
                                                )
                                            : null,
                                      ),
                                    if (detail != null &&
                                        detail.designer.isNotEmpty)
                                      _CreditLine(
                                        label: 'طراح جلد',
                                        value: detail.designer,
                                        onTap: detail.designerSlug.isNotEmpty
                                            ? () => context.push(
                                                  '/creators/${detail.designerSlug}',
                                                )
                                            : null,
                                      ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        if (detail != null &&
                                            detail.formattedDate.isNotEmpty) ...[
                                          _MetaPill(
                                            svgIcon: AsbIcons.calendar,
                                            label: detail.formattedDate,
                                          ),
                                          const SizedBox(width: 8),
                                        ],
                                        if (detail != null &&
                                            detail.formattedReadingTime.isNotEmpty)
                                          _MetaPill(
                                            svgIcon: AsbIcons.clock,
                                            label: detail.formattedReadingTime,
                                          ),
                                        const Spacer(),
                                        actionCircleRow,
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              coverArtWidget,
                              const SizedBox(height: 20),
                              Text(
                                PersianUtils.categoryLabel(category),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: palette.accentHover,
                                ),
                              ),
                              if (detail != null &&
                                  detail.series.isNotEmpty &&
                                  detail.seriesSlug.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                GestureDetector(
                                  onTap: () => context.push(
                                    '/series/${detail.seriesSlug}',
                                  ),
                                  child: Text(
                                    detail.seriesOrder != null
                                        ? '${detail.series} · شماره‌ی ${PersianUtils.toPersianDigits(detail.seriesOrder!)}'
                                        : detail.series,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: (MediaQuery.sizeOf(context).width *
                                          0.043)
                                      .clamp(19.2, 23.2),
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (author.isNotEmpty)
                                _CreditLine(
                                  label: 'نویسنده',
                                  value: author,
                                  centered: true,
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
                                  centered: true,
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
                                  centered: true,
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
                                  centered: true,
                                  onTap: detail.designerSlug.isNotEmpty
                                      ? () => context.push(
                                            '/creators/${detail.designerSlug}',
                                          )
                                      : null,
                                ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                alignment: WrapAlignment.center,
                                children: [
                                  if (detail != null &&
                                      detail.formattedDate.isNotEmpty)
                                    _MetaPill(
                                      svgIcon: AsbIcons.calendar,
                                      label: detail.formattedDate,
                                    ),
                                  if (detail != null &&
                                      detail.formattedReadingTime.isNotEmpty)
                                    _MetaPill(
                                      svgIcon: AsbIcons.clock,
                                      label: detail.formattedReadingTime,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Center(child: actionCircleRow),
                            ],
                          ),
                  ),
                ],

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
                    const AsbSvgIcon(
                      AsbIcons.checkCircle,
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
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.8,
                      fontWeight: FontWeight.w600,
                      height: 1.8,
                      letterSpacing: 0.3,
                      color: palette.accentHover,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    detail.summary,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize:
                          MediaQuery.sizeOf(context).width <= 768 ? 14.08 : 15.2,
                      color: palette.textSecondary,
                      height: 2.0,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Card 3: Stacked Paper-Deck «برش‌هایی از ...» (`AsbExcerptDeck`, template.html:261-338)
          if (effectiveReaderEnabled && excerptItems.isNotEmpty) ...[
            const SizedBox(height: 18),
            AsbExcerptDeck(
              workTitle: title,
              items: excerptItems,
            ),
          ],

          // Card 4: Engagement Card (`.engagement-card`, `34-content-pages.css:1389-1618`, `step_6_shot_3.png`)
          if (!isMagazine) ...[
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  SizedBox(
                    height: 46,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AsbSvgIcon(
                          AsbIcons.eye,
                          size: 19,
                          color: palette.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          PersianUtils.toPersianDigits(_stats.views),
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 32),
                        InkWell(
                          onTap: () => _toggleLike(workKey),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Row(
                              children: [
                                AnimatedScale(
                                  scale: _stats.isLiked ? 1.12 : 1.0,
                                  duration: const Duration(milliseconds: 180),
                                  child: AsbSvgIcon(
                                    _stats.isLiked
                                        ? AsbIcons.likeHeartFilled
                                        : AsbIcons.likeHeart,
                                    size: 19,
                                    color: _stats.isLiked
                                        ? palette.accentHover
                                        : palette.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  PersianUtils.toPersianDigits(_stats.likes),
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: _stats.isLiked
                                        ? palette.accentHover
                                        : palette.textSecondary,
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
                          flex: 10,
                          svgIcon: AsbIcons.checkCircle,
                          label: _readingStatus == 'read'
                              ? 'مطالعه کرده‌ام'
                              : 'مطالعه کرده‌اید؟',
                          active: _readingStatus == 'read',
                          onTap: () => _setReadingStatus('read'),
                        ),
                        VerticalDivider(width: 1, color: palette.border),
                        _StatusBarCell(
                          flex: 13,
                          svgIcon: AsbIcons.bookmarkPlus,
                          label: 'می‌خواهم مطالعه کنم',
                          active: _readingStatus == 'want',
                          onTap: () => _setReadingStatus('want'),
                        ),
                        VerticalDivider(width: 1, color: palette.border),
                        _StatusBarCell(
                          flex: 10,
                          svgIcon: AsbIcons.shelfBooks,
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
          ] else if (auth.isLoggedIn) ...[
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    _StatusBarCell(
                      flex: 10,
                      svgIcon: AsbIcons.checkCircle,
                      label: _readingStatus == 'read'
                          ? 'مطالعه کرده‌ام'
                          : 'مطالعه کرده‌اید؟',
                      active: _readingStatus == 'read',
                      onTap: () => _setReadingStatus('read'),
                    ),
                    VerticalDivider(width: 1, color: palette.border),
                    _StatusBarCell(
                      flex: 13,
                      svgIcon: AsbIcons.bookmarkPlus,
                      label: 'می‌خواهم مطالعه کنم',
                      active: _readingStatus == 'want',
                      onTap: () => _setReadingStatus('want'),
                    ),
                    VerticalDivider(width: 1, color: palette.border),
                    _StatusBarCell(
                      flex: 10,
                      svgIcon: AsbIcons.shelfBooks,
                      label: 'افزودن به قفسه',
                      active: false,
                      onTap: _openShelfPicker,
                    ),
                  ],
                ),
              ),
            ),
          ],

          // Reader CTAs (`template.html:407-446`, `34-content-pages.css:1571-1618`)
          const SizedBox(height: 14),
          if (effectiveReaderEnabled) ...[
            if (isUpcoming && isPremium)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: () => _openCheckout(
                    title: title,
                    price: price,
                    specialPrice: specialPrice,
                    hasPaypal: detail?.paypal ?? false,
                    paypalPrice: detail?.paypalPrice,
                  ),
                  icon: const AsbSvgIcon(
                    AsbIcons.clock,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'پیش‌خرید اثر',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              )
            else if (!auth.isLoggedIn)
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: () async {
                    final ok = await showAsbAuthModal(context);
                    if (ok && mounted) {
                      await _loadAll();
                    }
                  },
                  icon: const AsbSvgIcon(
                    AsbIcons.glasses,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(
                    isPremium
                        ? 'برای مطالعه‌ی نمونه و خرید وارد شوید یا ثبت‌نام کنید'
                        : 'برای مطالعه‌ی رایگان وارد شوید یا ثبت‌نام کنید',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              )
            else if (isPremium && !_ownership.owned) ...[
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: () => _openCheckout(
                    title: title,
                    price: price,
                    specialPrice: specialPrice,
                    hasPaypal: detail?.paypal ?? false,
                    paypalPrice: detail?.paypalPrice,
                  ),
                  icon: const AsbSvgIcon(
                    AsbIcons.unlock,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'خرید نسخه‌ی کامل',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () =>
                      context.push('/reader/${widget.slug}', extra: summary),
                  icon: AsbSvgIcon(
                    AsbIcons.glasses,
                    size: 18,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AsbColors.badgePaidDark
                        : palette.accentHover,
                  ),
                  label: const Text(
                    'مطالعه‌ی نمونه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        Theme.of(context).brightness == Brightness.dark
                            ? AsbColors.badgePaidDark
                            : palette.accentHover,
                    side: const BorderSide(
                      color: AsbColors.ochre,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ] else
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: () =>
                      context.push('/reader/${widget.slug}', extra: summary),
                  icon: const AsbSvgIcon(
                    AsbIcons.glasses,
                    size: 18,
                    color: Colors.white,
                  ),
                  label: Text(
                    isPremium ? 'مطالعه' : 'مطالعه‌ی رایگان',
                    style: const TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
          ] else ...[
            // Inline reading view for `flash-fiction/single` & `magazine` (`build.py:225`)
            if (parsedInlineDoc != null && parsedInlineDoc.blocks.isNotEmpty)
              if (isMagazine)
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _InlineWorkProseBody(
                            doc: parsedInlineDoc,
                            isMagazine: true,
                            popoverController: _footnotePopover,
                            onImageTap: (url, alt) => _showCoverLightbox(
                              context,
                              url,
                              alt.isNotEmpty ? alt : title,
                            ),
                          ),
                          if (!isPremium || _ownership.owned) ...[
                            const SizedBox(height: 18),
                            const _StoryEndMark(),
                          ],
                          if (!isPremium) ...[
                            const SizedBox(height: 22),
                            _InlineSupportBox(
                              title: title,
                              onSubmitAmount: (amount) => _openTip(
                                translator.isNotEmpty ? translator : author,
                                initialAmount: amount,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: palette.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _InlineWorkProseBody(
                        doc: parsedInlineDoc,
                        popoverController: _footnotePopover,
                        onImageTap: (url, alt) => _showCoverLightbox(
                          context,
                          url,
                          alt.isNotEmpty ? alt : title,
                        ),
                      ),
                      if (!isPremium || _ownership.owned) ...[
                        const SizedBox(height: 22),
                        const Text(
                          'پایان',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: AsbColors.ochre,
                          ),
                        ),
                      ],
                    ],
                  ),
                )
            else if (detail == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: AsbColors.ochre),
                ),
              ),
            if (isPremium && !_ownership.owned && !isUpcoming) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AsbColors.ochre.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  children: [
                    const AsbSvgIcon(
                      AsbIcons.lock,
                      size: 38,
                      color: AsbColors.ochre,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'پایان بخش رایگان',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isMagazine
                          ? 'نشر اسب هیچ حامی مالی یا سرمایه‌گذاری ندارد؛ دارایی ما وقت و دل‌بستگی چند نفر است و البته خوانندگانی که برای ادبیات مستقل ارزش قائل‌اند: انتخاب میان ده‌ها اثر، متنی که سطربه‌سطر سنجیده و بارها ویرایش شده، و جلدی که اختصاصاً برای همان اثر طراحی شده‌است.'
                          : 'برای خواندن ادامه‌ی این مطلب نسخه‌ی کامل را تهیه کنید.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14,
                        color: palette.textSecondary,
                        height: 1.85,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (isMagazine && detail?.isOnSale == true) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            PersianUtils.formatToman(detail!.price),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              decoration: TextDecoration.lineThrough,
                              color: palette.textSecondary,
                            ),
                          ),
                          Text(
                            PersianUtils.formatToman(price),
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AsbColors.ochre,
                            ),
                          ),
                          if (detail.salePercent > 0)
                            Text(
                              '${PersianUtils.toPersianDigits(detail.salePercent)}٪ تخفیف${detail.formattedSaleUntil.isNotEmpty ? ' تا ${detail.formattedSaleUntil}' : ''}',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                color: palette.textSecondary,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ] else if (isMagazine && specialPrice > 0) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: palette.body,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: palette.border),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'قیمت پایه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    PersianUtils.formatToman(price),
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: palette.badgePaidBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: AsbColors.ochre.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'حمایت ویژه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: palette.accentHover,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    PersianUtils.formatToman(specialPrice),
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: palette.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '«حمایت ویژه» یعنی سهم بیش‌تری از این مبلغ مستقیماً به دست پدیدآورنده‌ی اثر می‌رسد.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12,
                          color: palette.textSecondary,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ] else if (isMagazine && price > 0) ...[
                      Text(
                        PersianUtils.formatToman(price),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        onPressed: () => _openCheckout(
                          title: title,
                          price: price,
                          specialPrice: specialPrice,
                          hasPaypal: detail?.paypal ?? false,
                          paypalPrice: detail?.paypalPrice,
                        ),
                        icon: const AsbSvgIcon(
                          AsbIcons.unlock,
                          size: 18,
                          color: Colors.white,
                        ),
                        label: Text(
                          isMagazine
                              ? 'پرداخت'
                              : 'خرید نسخه‌ی کامل — ${PersianUtils.formatToman(price)}',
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
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],

          // Free-work creator tip link (non-magazine inline works; magazine uses `_InlineSupportBox`)
          if (!isMagazine && !isPremium && (translator.isNotEmpty || author.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    _openTip(translator.isNotEmpty ? translator : author),
                icon: const AsbSvgIcon(
                  AsbIcons.heart,
                  size: 17,
                  color: AsbColors.ochre,
                ),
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

          // Tags (tappable pill chips)
          if (detail != null && detail.tags.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in detail.tags)
                  InkWell(
                    onTap: () => showAsbTagWorksSheet(
                      context,
                      ref,
                      tag: tag,
                      allBooks: catalog.books,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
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
                          fontSize: 12.5,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],

          // Prev / Next Work Navigation (`15-overlays.css:262-403`, `step_6_shot_3.png`, `step_18_shot_2.png`)
          if (prevWork != null || nextWork != null) ...[
            const SizedBox(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: prevWork != null
                      ? _NeighborWorkCard(
                          label: isMagazine ? 'مطلب قبلی' : 'اثر قبلی',
                          isPrev: true,
                          isMagazine: isMagazine,
                          work: prevWork,
                          onTap: () => context.push(
                            '/work/${prevWork.slug}',
                            extra: prevWork,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: nextWork != null
                      ? _NeighborWorkCard(
                          label: isMagazine ? 'مطلب بعدی' : 'اثر بعدی',
                          isPrev: false,
                          isMagazine: isMagazine,
                          work: nextWork,
                          onTap: () => context.push(
                            '/work/${nextWork.slug}',
                            extra: nextWork,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],

          // Inline «دیدگاه خوانندگان» Card (`template.html:700-744`, `12-comments.css:1-437`, `step_6_shot_4.png`)
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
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
                    const AsbSvgIcon(
                      AsbIcons.commentBubble,
                      color: AsbColors.ochre,
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'دیدگاه خوانندگان',
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                ),
                              ),
                              if (_comments.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '(${PersianUtils.toPersianDigits(_comments.length)})',
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13.5,
                                    color: palette.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () async {
                        if (!auth.isLoggedIn) {
                          final ok = await showAsbAuthModal(context);
                          if (!ok || !mounted) return;
                        }
                        if (mounted) {
                          setState(() {
                            _commentFormOpen = !_commentFormOpen;
                            if (_commentNameCtrl.text.trim().isEmpty &&
                                ref.read(authProvider).displayName.isNotEmpty) {
                              _commentNameCtrl.text =
                                  ref.read(authProvider).displayName;
                            }
                          });
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Text(
                          _commentFormOpen ? 'بستن' : 'نوشتن دیدگاه',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: palette.foldForeground,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_commentFormOpen) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: palette.body,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'نام شما',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _commentNameCtrl,
                          readOnly: !_commentNameUnlocked &&
                              _commentNameCtrl.text.trim().isNotEmpty,
                          maxLength: 50,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14,
                            color: palette.textPrimary,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            filled: true,
                            fillColor: palette.surface,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: AsbColors.ochre),
                            ),
                            suffixIcon: IconButton(
                              tooltip: 'تغییر نام',
                              onPressed: () => setState(
                                () => _commentNameUnlocked =
                                    !_commentNameUnlocked,
                              ),
                              icon: AsbSvgIcon(
                                AsbIcons.pencil,
                                size: 16,
                                color: palette.foldForeground,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'دیدگاه شما',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _commentTextCtrl,
                          maxLines: 4,
                          minLines: 3,
                          maxLength: 3000,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14,
                            color: palette.textPrimary,
                            height: 1.75,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'لطفاً دیدگاه خود را بنویسید…',
                            hintStyle: TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 13.5,
                              color: palette.textMuted,
                            ),
                            filled: true,
                            fillColor: palette.surface,
                            contentPadding: const EdgeInsets.all(12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: palette.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide:
                                  const BorderSide(color: AsbColors.ochre),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 46,
                          child: FilledButton(
                            onPressed: _commentSubmitting
                                ? null
                                : () => _submitInlineComment(workKey),
                            style: FilledButton.styleFrom(
                              backgroundColor: AsbColors.ochre,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: _commentSubmitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'ثبت دیدگاه',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        if (_commentStatusText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            _commentStatusText!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _commentStatusError
                                  ? AsbColors.highlightRed
                                  : AsbColors.badgeFreeLight,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (topLevelComments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'هنوز دیدگاهی ثبت نشده است. اولین دیدگاه را بنویسید!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 14,
                        color: palette.textSecondary,
                      ),
                    ),
                  )
                else ...[
                  for (var i = 0;
                      i <
                          (_showAllComments
                              ? topLevelComments.length
                              : topLevelComments.take(3).length);
                      i++) ...[
                    _InlineCommentCard(
                      comment: topLevelComments[i],
                      liked: _likedCommentIds.contains(topLevelComments[i].id),
                      replyCount: _comments
                          .where((c) => c.parentId == topLevelComments[i].id)
                          .length,
                      onTapCard: () => _openComments(
                        workKey,
                        title,
                        rootCommentId: topLevelComments[i].id,
                      ),
                      onLikeTap: () =>
                          _toggleCommentLike(workKey, topLevelComments[i]),
                      onReplyTap: () => _openComments(
                        workKey,
                        title,
                        rootCommentId: topLevelComments[i].id,
                        autoFocusReply: true,
                      ),
                    ),
                    if (i <
                        (_showAllComments
                                ? topLevelComments.length
                                : topLevelComments.take(3).length) -
                            1)
                      const SizedBox(height: 12),
                  ],
                  if (topLevelComments.length > 3) ...[
                    const SizedBox(height: 14),
                    Center(
                      child: InkWell(
                        onTap: () => setState(
                          () => _showAllComments = !_showAllComments,
                        ),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AsbColors.ochre.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _showAllComments
                                    ? 'نمایش دیدگاه‌های کمتر'
                                    : 'مشاهده‌ی همه‌ی دیدگاه‌ها',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: palette.foldForeground,
                                ),
                              ),
                              const SizedBox(width: 6),
                              AsbSvgIcon(
                                _showAllComments
                                    ? AsbIcons.chevronUp
                                    : AsbIcons.chevronDown,
                                size: 15,
                                color: palette.foldForeground,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
        ),
        ),
      ),
    );
  }
}

class _CreditLine extends StatelessWidget {
  const _CreditLine({
    required this.label,
    required this.value,
    this.centered = false,
    this.onTap,
  });

  final String label;
  final String value;
  final bool centered;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Text.rich(
          textAlign: centered ? TextAlign.center : TextAlign.start,
          TextSpan(
            children: [
              TextSpan(
                text: '$label ',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.96,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              TextSpan(
                text: value,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12.96,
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
  const _MetaPill({
    required this.svgIcon,
    required this.label,
    this.surfaceBackground = false,
  });

  final String svgIcon;
  final String label;
  final bool surfaceBackground;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      height: 36,
      padding: EdgeInsets.symmetric(horizontal: surfaceBackground ? 14 : 12),
      decoration: BoxDecoration(
        color: surfaceBackground ? palette.surface : palette.body,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AsbSvgIcon(svgIcon, size: 14, color: palette.accentHover),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              fontSize: 12,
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
    this.svgIcon,
    this.customChild,
    required this.tooltip,
    required this.onTap,
    this.onLongPress,
    this.ochreBorder = false,
    this.savedActive = false,
  });

  final String? svgIcon;
  final Widget? customChild;
  final String tooltip;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool ochreBorder;
  final bool savedActive;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final fg = savedActive
        ? palette.surface
        : (ochreBorder ? AsbColors.ochre : palette.textSecondary);
    final bg = savedActive ? AsbColors.ochre : Colors.transparent;
    final borderColor = savedActive
        ? AsbColors.ochre
        : (ochreBorder
            ? AsbColors.ochre.withValues(alpha: 0.34)
            : palette.border);

    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor),
          ),
          alignment: Alignment.center,
          child: customChild ?? AsbSvgIcon(svgIcon!, size: 18, color: fg),
        ),
      ),
    );
  }
}

class _StatusBarCell extends StatelessWidget {
  const _StatusBarCell({
    required this.svgIcon,
    required this.label,
    required this.active,
    required this.onTap,
    this.flex = 1,
  });

  final String svgIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final int flex;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = active
        ? (isDark ? AsbColors.badgePaidDark : palette.accentHover)
        : palette.textSecondary;
    return Expanded(
      flex: flex,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          color: active ? palette.badgePaidBg : Colors.transparent,
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AsbSvgIcon(svgIcon, size: 21, color: fg),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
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
    this.isMagazine = false,
    required this.work,
    required this.onTap,
  });

  final String label;
  final bool isPrev;
  final bool isMagazine;
  final WorkSummary work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final arrowBtn = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: AsbColors.ochre.withValues(alpha: 0.45),
        ),
      ),
      alignment: Alignment.center,
      child: AsbSvgIcon(
        isPrev ? AsbIcons.chevronRight : AsbIcons.chevronLeft,
        size: 16,
        color: palette.accentHover,
      ),
    );
    final labelText = Text(
      label,
      style: TextStyle(
        fontFamily: AsbFonts.ui,
        fontSize: 12,
        color: palette.textSecondary,
      ),
    );

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 11, 11, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: palette.border),
          ),
          child: Column(
            children: [
              Row(
                children: isPrev
                    ? [arrowBtn, const Spacer(), labelText]
                    : [labelText, const Spacer(), arrowBtn],
              ),
              const SizedBox(height: 11),
              if (isMagazine)
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: work.fullCoverUrl.isNotEmpty
                        ? CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: work.fullCoverUrl,
                            fit: BoxFit.cover,
                          )
                        : ColoredBox(color: palette.surfaceAlt),
                  ),
                )
              else
                Container(
                  width: 72,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: palette.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: work.fullCoverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: work.fullCoverUrl,
                          fit: BoxFit.cover,
                        )
                      : ColoredBox(color: palette.surfaceAlt),
                ),
              const SizedBox(height: 11),
              Text(
                work.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14,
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
                    fontSize: 12,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineCommentCard extends StatelessWidget {
  const _InlineCommentCard({
    required this.comment,
    required this.liked,
    required this.replyCount,
    required this.onTapCard,
    required this.onLikeTap,
    required this.onReplyTap,
  });

  final WorkComment comment;
  final bool liked;
  final int replyCount;
  final VoidCallback onTapCard;
  final VoidCallback onLikeTap;
  final VoidCallback onReplyTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTapCard,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          comment.name,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          width: 32,
                          height: 2,
                          decoration: BoxDecoration(
                            color: AsbColors.ochre.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    comment.date,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                comment.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14.5,
                  color: palette.textPrimary,
                  height: 1.8,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  InkWell(
                    onTap: onLikeTap,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AsbSvgIcon(
                            liked
                                ? AsbIcons.likeHeartFilled
                                : AsbIcons.likeHeart,
                            size: 16,
                            color: liked
                                ? AsbColors.highlightRed
                                : palette.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            PersianUtils.toPersianDigits(comment.likes),
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: liked
                                  ? AsbColors.highlightRed
                                  : palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (replyCount > 0)
                    InkWell(
                      onTap: onTapCard,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AsbColors.ochre.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${PersianUtils.toPersianDigits(replyCount)} پاسخ',
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: palette.foldForeground,
                          ),
                        ),
                      ),
                    )
                  else
                    InkWell(
                      onTap: onReplyTap,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AsbSvgIcon(
                              AsbIcons.replyArrow,
                              size: 15,
                              color: palette.foldForeground,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'پاسخ',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: palette.foldForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showCoverLightbox(BuildContext context, String imageUrl, String title) {
  showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'بستن',
    barrierColor: const Color(0xD90F0F11),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dlgCtx, _, _) {
      final size = MediaQuery.sizeOf(dlgCtx);
      final mediaPad = MediaQuery.paddingOf(dlgCtx);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(dlgCtx).pop(),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Material(
            type: MaterialType.transparency,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: () {},
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: size.width * 0.90,
                        maxHeight: size.height * 0.90,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x80000000),
                              blurRadius: 40,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: InteractiveViewer(
                            minScale: 1.0,
                            maxScale: 3.5,
                            child: CachedNetworkImage(
                              cacheManager: AsbImageCacheManager.instance,
                              imageUrl: imageUrl,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: math.max(14.0, mediaPad.top + 8),
                  left: math.max(14.0, mediaPad.left),
                  child: Semantics(
                    button: true,
                    label: 'بستن بزرگ‌نمایی جلد',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey<String>('lightbox_close_btn'),
                        onTap: () => Navigator.of(dlgCtx).pop(),
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0x59F5F5F5),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const AsbSvgIcon(
                            AsbIcons.close,
                            size: 16,
                            color: Color(0xE6F5F5F5),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> _openShareModal(
  BuildContext context, {
  required String slug,
  required String title,
  required String url,
  required bool isPremium,
  required Future<Uint8List?> bytesFuture,
}) {
  final sentenceText = buildWorkShareSentence(
    title: title,
    isPremium: isPremium,
  );
  final caption = buildWorkShareCaption(
    title: title,
    isPremium: isPremium,
    canonicalUrl: url,
  );
  final encodedUrl = Uri.encodeComponent(url);
  final encodedSentence = Uri.encodeComponent(sentenceText);
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x9E18140E),
    builder: (dlgCtx) {
      final palette = dlgCtx.asb;
      final previewMaxH =
          (MediaQuery.sizeOf(dlgCtx).height * 0.42).clamp(180.0, 290.0);
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: palette.border),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'اشتراک‌گذاری',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: () => Navigator.of(dlgCtx).pop(),
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: AsbSvgIcon(
                            AsbIcons.close,
                            size: 18,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  FutureBuilder<Uint8List?>(
                    future: bytesFuture,
                    builder: (context, snapshot) {
                      final cardBytes = snapshot.data;
                      if (snapshot.connectionState != ConnectionState.done) {
                        return Container(
                          height: previewMaxH,
                          decoration: BoxDecoration(
                            color: const Color(0xFF151515),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: palette.border),
                          ),
                          alignment: Alignment.center,
                          child: const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AsbColors.ochre,
                            ),
                          ),
                        );
                      }
                      if (cardBytes == null || cardBytes.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              constraints: BoxConstraints(
                                maxHeight: previewMaxH,
                                maxWidth: previewMaxH,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: palette.border),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: Image.memory(
                                  cardBytes,
                                  fit: BoxFit.contain,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  final file =
                                      await WorkShareCardService.writeShareCardPng(
                                    slug: slug,
                                    bytes: cardBytes,
                                  );
                                  if (dlgCtx.mounted) {
                                    Navigator.of(dlgCtx).pop();
                                  }
                                  await WorkShareCardService.shareWorkCardNative(
                                    pngFile: file,
                                    caption: caption,
                                  );
                                } catch (_) {
                                  if (!dlgCtx.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'اشتراک‌گذاری تصویر انجام نشد.',
                                        style: TextStyle(fontFamily: AsbFonts.ui),
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: AsbSvgIcon(
                                AsbIcons.share,
                                size: 16,
                                color: palette.textPrimary,
                              ),
                              label: Text(
                                'اشتراک‌گذاری تصویر کارت',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textPrimary,
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(color: palette.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      );
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ShareSocialCircle(
                        svgIcon: AsbIcons.xTwitter,
                        tooltip: 'ارسال به ایکس',
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://twitter.com/intent/tweet?text=$encodedSentence&url=$encodedUrl',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _ShareSocialCircle(
                        svgIcon: AsbIcons.telegram,
                        tooltip: 'ارسال به تلگرام',
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://t.me/share/url?url=$encodedUrl&text=$encodedSentence',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _ShareSocialCircle(
                        svgIcon: AsbIcons.instagram,
                        tooltip: 'کپی پیوند برای اینستاگرام',
                        onTap: () async {
                          await Clipboard.setData(ClipboardData(text: url));
                          if (!dlgCtx.mounted) return;
                          Navigator.of(dlgCtx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'پیوند برای اینستاگرام کپی شد.',
                                style: TextStyle(fontFamily: AsbFonts.ui),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 12),
                      _ShareSocialCircle(
                        svgIcon: AsbIcons.linkedin,
                        tooltip: 'ارسال به لینکدین',
                        onTap: () => launchUrl(
                          Uri.parse(
                            'https://www.linkedin.com/sharing/share-offsite/?url=$encodedUrl',
                          ),
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 44,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: url));
                        if (!dlgCtx.mounted) return;
                        Navigator.of(dlgCtx).pop();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'پیوند کپی شد.',
                              style: TextStyle(fontFamily: AsbFonts.ui),
                            ),
                          ),
                        );
                      },
                      icon: AsbSvgIcon(
                        AsbIcons.linkChain,
                        size: 16,
                        color: palette.textPrimary,
                      ),
                      label: Text(
                        'کپی پیوند',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: palette.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _ShareSocialCircle extends StatelessWidget {
  const _ShareSocialCircle({
    required this.svgIcon,
    required this.tooltip,
    required this.onTap,
  });

  final String svgIcon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: palette.body,
            shape: BoxShape.circle,
            border: Border.all(color: palette.border),
          ),
          alignment: Alignment.center,
          child: AsbSvgIcon(svgIcon, size: 18, color: palette.textPrimary),
        ),
      ),
    );
  }
}

class _StoryEndMark extends StatelessWidget {
  const _StoryEndMark();

  Widget _gradientLine() => Container(
        width: 46,
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AsbColors.ochre.withValues(alpha: 0.0),
              const Color(0xA6E2B02A),
              AsbColors.ochre.withValues(alpha: 0.0),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          _gradientLine(),
          const SizedBox(height: 14),
          const Text(
            'پایان',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 15.2,
              fontWeight: FontWeight.w700,
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 14),
          _gradientLine(),
        ],
      ),
    );
  }
}

class _InlineSupportBox extends StatefulWidget {
  const _InlineSupportBox({
    required this.title,
    required this.onSubmitAmount,
  });

  final String title;
  final ValueChanged<int> onSubmitAmount;

  @override
  State<_InlineSupportBox> createState() => _InlineSupportBoxState();
}

class _InlineSupportBoxState extends State<_InlineSupportBox> {
  static const _quickAmounts = [
    (40000, '۴۰ هزار تومان'),
    (80000, '۸۰ هزار تومان'),
    (120000, '۱۲۰ هزار تومان'),
  ];

  int _amount = 80000;
  final TextEditingController _amountCtrl = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  void _selectPreset(int amount) {
    setState(() {
      _amount = amount;
      _amountCtrl.clear();
      _errorText = null;
    });
  }

  void _submit() {
    final raw = PersianUtils.toLatinDigits(_amountCtrl.text)
        .replaceAll(RegExp(r'[^0-9]'), '');
    final chosen = raw.isNotEmpty ? (int.tryParse(raw) ?? 0) : _amount;
    if (chosen < 20000) {
      setState(() {
        _errorText =
            'حداقل مبلغ برای حمایت ${PersianUtils.toPersianDigits(20000)} تومان است.';
      });
      return;
    }
    setState(() => _errorText = null);
    widget.onSubmitAmount(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AsbColors.ochre.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'از خواندن «${widget.title}» لذت بردید؟',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 18.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'با حمایت شما چابک‌تر پیش می‌رویم.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 14,
              color: palette.textSecondary,
              height: 1.8,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < _quickAmounts.length; i++) ...[
                Expanded(
                  child: InkWell(
                    onTap: () => _selectPreset(_quickAmounts[i].$1),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: (_amount == _quickAmounts[i].$1 &&
                                _amountCtrl.text.trim().isEmpty)
                            ? AsbColors.ochre.withValues(alpha: 0.12)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (_amount == _quickAmounts[i].$1 &&
                                  _amountCtrl.text.trim().isEmpty)
                              ? AsbColors.ochre
                              : palette.border,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _quickAmounts[i].$2,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: (_amount == _quickAmounts[i].$1 &&
                                    _amountCtrl.text.trim().isEmpty)
                                ? AsbColors.ochre
                                : palette.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (i < _quickAmounts.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.right,
            onChanged: (_) {
              if (_errorText != null) setState(() => _errorText = null);
            },
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: 14,
              color: palette.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'مبلغ ویژه‌تر',
              hintStyle: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13,
                color: palette.textMuted,
              ),
              suffixIcon: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'تومان',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              filled: true,
              fillColor: palette.body,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: palette.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AsbColors.ochre),
              ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorText!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 12.5,
                color: AsbColors.highlightRed,
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            height: 46,
            child: FilledButton.icon(
              onPressed: _submit,
              icon: const AsbSvgIcon(
                AsbIcons.heart,
                size: 18,
                color: Colors.white,
              ),
              label: const Text(
                'حمایت از پدیدآورنده',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineWorkProseBody extends StatefulWidget {
  const _InlineWorkProseBody({
    required this.doc,
    this.isMagazine = false,
    this.popoverController,
    this.onImageTap,
  });

  final ParsedReaderDocument doc;
  final bool isMagazine;
  final AsbFootnotePopoverController? popoverController;
  final void Function(String url, String alt)? onImageTap;

  @override
  State<_InlineWorkProseBody> createState() => _InlineWorkProseBodyState();
}

class _InlineWorkProseBodyState extends State<_InlineWorkProseBody> {
  final List<TapGestureRecognizer> _recognizers = [];
  final GlobalKey _footnotesSectionKey = GlobalKey();
  AsbFootnotePopoverController? _fallbackPopover;

  AsbFootnotePopoverController get _popover =>
      widget.popoverController ??
      (_fallbackPopover ??= AsbFootnotePopoverController());

  @override
  void dispose() {
    _fallbackPopover?.dismiss();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _scrollToFootnotes() {
    final targetCtx = _footnotesSectionKey.currentContext;
    if (targetCtx == null) return;
    Scrollable.ensureVisible(
      targetCtx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.1,
    );
  }

  Future<void> _openHref(String href) async {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri != null) {
      final path = uri.path;
      final isInternalSite =
          uri.host.isEmpty || uri.host.contains('asbpub.ir');
      if (isInternalSite && path.isNotEmpty) {
        final segs = path.split('/').where((s) => s.isNotEmpty).toList();
        if (segs.length >= 4 && segs.first == 'main') {
          final slug = segs.last.replaceAll('.html', '');
          if (slug.isNotEmpty && mounted) {
            context.push('/work/$slug');
            return;
          }
        }
      }
      await launchUrl(
        uri.hasScheme ? uri : Uri.parse(AppConfig.resolveSiteUrl(trimmed)),
        mode: LaunchMode.externalApplication,
      );
    }
  }

  List<InlineSpan> _buildBlockSpans(
    BuildContext context,
    ReaderBlock block,
    TextStyle baseStyle, {
    bool allowDropCap = false,
  }) {
    final fnByNum = {for (final f in widget.doc.footnotes) f.number: f};
    final fnById = {for (final f in widget.doc.footnotes) f.id: f};
    final baseFontSize = baseStyle.fontSize ?? 16.5;
    final text = block.plainText;
    final fnAtOffset = <int, List<ReaderFootnoteRef>>{};
    for (final fn in block.footnoteRefs) {
      final pos = fn.offset.clamp(0, text.length);
      fnAtOffset.putIfAbsent(pos, () => []).add(fn);
    }

    final spans = <InlineSpan>[];
    if (block.indentFirstLine && block.type == ReaderBlockType.paragraph) {
      spans.add(const WidgetSpan(child: SizedBox(width: 24)));
    }

    final breaks = <int>{0, text.length};
    for (final s in block.inlineSpans) {
      breaks.add(s.start.clamp(0, text.length));
      breaks.add(s.end.clamp(0, text.length));
    }
    breaks.addAll(fnAtOffset.keys);
    final sorted = breaks.toList()..sort();

    // Stand-in drop cap: opening `**word**` of first prose paragraph is ochre at 1.08em (`28-story-refinements.css:27`)
    int? dropCapEnd;
    if (allowDropCap && block.isFirstProseParagraph) {
      for (final s in block.inlineSpans) {
        if (s.start == 0 && s.bold && s.end > 0) {
          dropCapEnd = s.end;
          break;
        }
      }
    }

    for (var i = 0; i < sorted.length; i++) {
      final pos = sorted[i];
      final notesHere = fnAtOffset[pos];
      if (notesHere != null) {
        for (final ref in notesHere) {
          final fn = fnById[ref.id] ?? fnByNum[ref.number];
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.aboveBaseline,
              baseline: TextBaseline.alphabetic,
              child: Builder(
                builder: (anchorCtx) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: fn == null
                      ? null
                      : () => _popover.toggle(
                            context: context,
                            anchorContext: anchorCtx,
                            note: fn,
                            totalCount: widget.doc.footnotes.length,
                            onOpenIndex: _scrollToFootnotes,
                            onOpenHref: _openHref,
                          ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      4,
                      2,
                      4,
                      (baseFontSize * 0.36).clamp(4.0, 8.0),
                    ),
                    child: Text(
                      PersianUtils.toPersianDigits(ref.number),
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: (baseFontSize * 0.72).clamp(10.0, 13.5),
                        fontWeight: FontWeight.w500,
                        color: AsbColors.ochre,
                        height: 1.0,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      }
      if (i + 1 >= sorted.length) break;
      final end = sorted[i + 1];
      if (end <= pos) continue;

      var bold = false;
      var italic = false;
      String? href;
      for (final s in block.inlineSpans) {
        if (s.start <= pos && s.end >= end) {
          if (s.bold) bold = true;
          if (s.italic) italic = true;
          if (s.href != null && s.href!.isNotEmpty) href = s.href;
        }
      }

      final isDropCap = dropCapEnd != null && pos == 0 && end <= dropCapEnd;
      TapGestureRecognizer? recognizer;
      if (href != null) {
        final linkTarget = href;
        recognizer = TapGestureRecognizer()..onTap = () => _openHref(linkTarget);
        _recognizers.add(recognizer);
      }

      spans.add(
        TextSpan(
          text: text.substring(pos, end),
          recognizer: recognizer,
          style: baseStyle.copyWith(
            fontWeight: bold ? FontWeight.w700 : baseStyle.fontWeight,
            fontStyle: italic ? FontStyle.italic : baseStyle.fontStyle,
            fontSize: isDropCap && baseStyle.fontSize != null
                ? baseStyle.fontSize! * 1.08
                : baseStyle.fontSize,
            color: isDropCap || href != null
                ? AsbColors.ochre
                : baseStyle.color,
            decoration: href != null ? TextDecoration.underline : null,
            decorationColor:
                href != null ? AsbColors.ochre.withValues(alpha: 0.55) : null,
          ),
        ),
      );
    }
    return spans;
  }

  Widget _goldHairline() => Container(
        height: 1,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AsbColors.ochre.withValues(alpha: 0.0),
              const Color(0x8CE2B02A),
              AsbColors.ochre.withValues(alpha: 0.0),
            ],
          ),
        ),
      );

  Widget _buildFootnotesSection(AsbPalette palette) {
    final notes = widget.doc.footnotes;
    final heading = notes.length == 1 ? 'پانویس' : 'پانویس‌ها';
    return Container(
      key: _footnotesSectionKey,
      margin: const EdgeInsets.only(top: 28, bottom: 20),
      padding: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            heading,
            style: const TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 17.6,
              fontWeight: FontWeight.w700,
              color: AsbColors.ochre,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < notes.length; i++) ...[
            Builder(
              builder: (context) {
                final note = notes[i];
                final isRtl = isAsbRtlText(note.text);
                final marker = isRtl
                    ? '${PersianUtils.toPersianDigits(note.number)}.'
                    : '${note.number}.';
                return Directionality(
                  textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i < notes.length - 1 ? 10 : 0,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          marker,
                          style: const TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 14.4,
                            fontWeight: FontWeight.w700,
                            color: AsbColors.ochre,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: buildAsbFootnoteSpans(
                                note: note,
                                baseStyle: TextStyle(
                                  fontFamily: isRtl
                                      ? AsbFonts.primary
                                      : null,
                                  fontSize: 14.4,
                                  height: 1.85,
                                  color: palette.textSecondary,
                                ),
                                recognizers: _recognizers,
                                onOpenHref: _openHref,
                              ),
                            ),
                            textAlign: isRtl ? TextAlign.start : TextAlign.left,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();

    final palette = context.asb;
    final widgets = <Widget>[];
    const sourcesWords = [
      'سرچشمه‌ها',
      'سرچشمه',
      'کتابنامه',
      'کتاب‌نامه',
      'منابع',
    ];
    bool footnotesInserted = false;

    for (var i = 0; i < widget.doc.blocks.length; i++) {
      final block = widget.doc.blocks[i];
      if (!footnotesInserted &&
          widget.doc.footnotes.isNotEmpty &&
          block.isHeading &&
          sourcesWords.any((w) => block.plainText.contains(w))) {
        widgets.add(_buildFootnotesSection(palette));
        footnotesInserted = true;
      }
      switch (block.type) {
        case ReaderBlockType.heading2:
        case ReaderBlockType.heading3:
        case ReaderBlockType.heading4:
          final size = switch (block.type) {
            ReaderBlockType.heading2 => 20.0,
            ReaderBlockType.heading3 => 17.5,
            _ => 15.5,
          };
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 10),
              child: Text(
                block.plainText,
                style: TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  color: widget.isMagazine
                      ? AsbColors.ochre
                      : palette.textPrimary,
                  height: 1.5,
                ),
              ),
            ),
          );
        case ReaderBlockType.divider:
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Container(
                  width: 90,
                  height: 1,
                  color: AsbColors.ochre.withValues(alpha: 0.45),
                ),
              ),
            ),
          );
        case ReaderBlockType.figure:
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (block.imageUrl.isNotEmpty)
                    GestureDetector(
                      onTap: widget.onImageTap == null
                          ? null
                          : () => widget.onImageTap!(
                                block.imageUrl,
                                block.imageAlt.isNotEmpty
                                    ? block.imageAlt
                                    : block.plainText,
                              ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AsbSpacing.radiusMd),
                        child: CachedNetworkImage(
                          cacheManager: AsbImageCacheManager.instance,
                          imageUrl: block.imageUrl,
                          width: double.infinity,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  if (block.plainText.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        width: 42,
                        height: 1,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              AsbColors.ochre.withValues(alpha: 0.0),
                              const Color(0xA6E2B02A),
                              AsbColors.ochre.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text.rich(
                        TextSpan(
                          children: _buildBlockSpans(
                            context,
                            block,
                            TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 12.5,
                              height: 1.9,
                              color: palette.textSecondary,
                            ),
                          ),
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        case ReaderBlockType.pullquote:
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  _goldHairline(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text.rich(
                      TextSpan(
                        children: _buildBlockSpans(
                          context,
                          block,
                          TextStyle(
                            fontFamily: AsbFonts.display,
                            fontSize: 18.4,
                            fontWeight: FontWeight.w700,
                            height: 1.8,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  _goldHairline(),
                ],
              ),
            ),
          );
        case ReaderBlockType.poem:
          widgets.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 22),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: Text.rich(
                TextSpan(
                  children: _buildBlockSpans(
                    context,
                    block,
                    TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 17.0,
                      fontWeight: FontWeight.w500,
                      fontStyle: FontStyle.italic,
                      height: 2.2,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          );
        case ReaderBlockType.listItem:
          widgets.add(
            Directionality(
              textDirection:
                  block.isLtr ? TextDirection.ltr : TextDirection.rtl,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      block.listMarker,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: block.isLtr ? 13.8 : 15.5,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: _buildBlockSpans(
                            context,
                            block,
                            TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: block.isLtr ? 13.8 : 15.5,
                              height: 1.85,
                              color: palette.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        case ReaderBlockType.blockquote:
          final style = TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: 15.5,
            height: 1.9,
            fontStyle: FontStyle.italic,
            color: palette.textSecondary,
          );
          widgets.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              decoration: BoxDecoration(
                color: palette.body.withValues(alpha: 0.65),
                border: const Border(
                  right: BorderSide(color: AsbColors.ochre, width: 3),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text.rich(
                TextSpan(children: _buildBlockSpans(context, block, style)),
                textAlign: TextAlign.justify,
              ),
            ),
          );
        case ReaderBlockType.paragraph:
          final style = TextStyle(
            fontFamily: block.isColophon ? AsbFonts.ui : AsbFonts.primary,
            fontSize: block.isColophon
                ? 13.0
                : (widget.isMagazine ? 16.8 : 16.5),
            height: block.isColophon
                ? 1.75
                : (widget.isMagazine ? 2.05 : 2.0),
            color: block.isColophon
                ? palette.textSecondary
                : palette.textPrimary,
          );
          widgets.add(
            Padding(
              padding: EdgeInsets.only(bottom: block.isColophon ? 6 : 14),
              child: Text.rich(
                TextSpan(
                  children: _buildBlockSpans(
                    context,
                    block,
                    style,
                    allowDropCap: widget.isMagazine,
                  ),
                ),
                textAlign: block.textAlign ?? TextAlign.justify,
              ),
            ),
          );
      }
    }

    if (!footnotesInserted && widget.doc.footnotes.isNotEmpty) {
      widgets.add(_buildFootnotesSection(palette));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widgets,
    );
  }
}
