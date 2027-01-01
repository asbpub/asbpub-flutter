import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../shell/desktop_top_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/models/landing_model.dart';
import '../../core/models/work_detail.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/network/asb_paid_content_cache.dart';
import '../../core/network/asb_work_detail_cache.dart';
import '../../core/providers/catalog_providers.dart';
import '../../core/providers/core_providers.dart';
import '../../core/services/reading_time_tracker.dart';
import '../../core/services/spotlight_service.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/utils/asb_gallery_saver.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/screen_security.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_confirm_dialog.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_footnote_popover.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_landing_blocks_view.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_desktop_share_helper.dart';
import '../../shared/widgets/asb_toast.dart';
import '../../shared/widgets/asb_pull_to_refresh.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_support_animations.dart';
import '../../shared/widgets/asb_support_box.dart';
import '../../shared/widgets/asb_tag_works_sheet.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../comments/comments_model.dart';
import '../comments/comments_service.dart';
import '../comments/comments_sheet.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/payment_celebrations.dart';
import '../commerce/payment_service.dart';
import '../commerce/paywall_tier_picker.dart';
import '../commerce/tip_sheet.dart';
import '../gift/gift_checkout_sheet.dart';
import '../home/widgets/free_week_widgets.dart';
import '../library/library_service.dart';
import '../reader/quote_card_sheet.dart';
import '../reader/video_quote_sheet.dart';
import '../reader/reader_html_parser.dart';
import '../reader/reader_models.dart';
import '../reader/reader_overlays.dart';
import '../reader/reader_selectable_paragraph.dart';
import '../reader/reader_sync_service.dart';
import '../reader/reader_touch_selection.dart';
import 'custom_landing_screen.dart';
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
    this.scrollToComments = false,
    this.bypassCustomLanding = false,
  });

  final String slug;
  final WorkSummary? initialWork;
  final WorkDetail? initialDetailOverride;
  final bool scrollToComments;
  final bool bypassCustomLanding;

  @override
  ConsumerState<WorkDetailScreen> createState() => _WorkDetailScreenState();
}

const _savedWorksPrefsKey = 'asb_saved_works_v1';

class _WorkDetailScreenState extends ConsumerState<WorkDetailScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final FocusNode _inlineFocusNode =
      FocusNode(debugLabel: 'InlineReaderFocus');
  Ticker? _inlineKeyScrollTicker;
  int _inlineHeldKeyDir = 0;
  double _inlineKeyTargetOffset = 0.0;
  double _inlineKeyLastDrivenPixels = 0.0;
  bool _inlineKeySmoothing = false;
  Duration? _inlineKeyLastElapsed;
  DateTime? _inlineKeyHeldSince;
  WorkDetail? _detail;
  OwnershipStatus _ownership = const OwnershipStatus();
  WorkEngagementStats _stats = const WorkEngagementStats();
  List<WorkComment> _comments = const [];
  final Set<String> _likedCommentIds = <String>{};
  final Set<String> _pendingCommentLikes = <String>{};
  bool _likeInFlight = false;
  bool _didScrollToComments = false;
  bool _isCompleted = false;
  bool _inWant = false;
  bool _inNamedShelf = false;
  bool _readBusy = false;
  bool _wantBusy = false;
  bool _isSavedInLibrary = false;
  bool _paywallSpecialTier = false;
  bool _paywallEuroLane = false;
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
  ReadingTimeTracker? _inlineTimeTracker;
  final AsbKeepAwakeGuard _inlineKeepAwake = AsbKeepAwakeGuard();
  final Object _screenSecurityToken = Object();
  bool _disposing = false;
  bool _inlineReadableActive = false;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _commentsSectionKey = GlobalKey();
  final GlobalKey _inlineFootnotesSectionKey = GlobalKey();
  final TextEditingController _commentNameCtrl = TextEditingController();
  final TextEditingController _commentTextCtrl = TextEditingController();
  final AsbFootnotePopoverController _footnotePopover =
      AsbFootnotePopoverController();

  // Inline reading annotations, touch/mouse selection, and quote-card state
  // mirroring website `inlineMode` (`14-e-reader-engine.js:49-61`).
  final GlobalKey _inlineStackKey = GlobalKey();
  final Map<int, GlobalKey> _inlineProseKeys = {};
  List<ReaderHighlightItem> _inlineHighlights = const [];
  List<ReaderNoteItem> _inlineNotes = const [];
  List<ReaderBookmarkItem> _inlineBookmarks = const [];
  final Set<String> _leavingInlineBookmarkIds = {};
  ReaderSelectionRange? _inlineSelection;
  String? _inlineDraggingHandle;
  Offset _inlineHandleDragOffset = const Offset(0, -14);
  Offset? _inlineLastDragGlobalPos;
  Timer? _inlineAutoScrollTimer;
  double _inlineAutoScrollVelocity = 0.0;
  bool _inlineSelectionClearCooldown = false;
  Timer? _inlineSelectionCooldownTimer;
  ReaderNoteItem? _activeInlineNote;
  String? _activeInlineFootnoteId;
  int? _mouseDragPointer;
  Offset? _mouseDownGlobal;
  bool _mouseDragActive = false;
  int? _mouseAnchorBlock;
  int? _mouseAnchorOffset;
  DateTime? _suppressInlineTapUntil;
  DateTime? _lastMouseDownAt;
  Offset? _lastMouseDownPos;
  ParsedReaderDocument? _activeInlineDoc;
  bool _activeInlineIsPremium = false;
  bool _activeInlineCanAnnotate = false;
  String? _pendingOrderCode;
  bool _checkingPendingOrder = false;
  String? _pendingOrderNote;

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
        author: author,
        translator: translator,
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
          author: author,
          translator: translator,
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
      author: author,
      translator: translator,
      bytesFuture: bytesFuture,
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _detail =
        widget.initialDetailOverride ?? AsbWorkDetailCache.getSync(widget.slug);
    final auth = ref.read(authProvider);
    if (auth.isLoggedIn && auth.user != null) {
      final normSlug = normalizeWorkSlug(widget.slug);
      final cachedSlugs = ref.read(ownedSlugsProvider).valueOrNull;
      if (AsbRoleCache.isKnownAdmin(auth.user!.id)) {
        _ownership = const OwnershipStatus(owned: true, accessType: 'admin');
      } else if (cachedSlugs != null && cachedSlugs.contains(normSlug)) {
        _ownership = const OwnershipStatus(owned: true, accessType: 'cached');
      }
    }
    if (auth.displayName.isNotEmpty) {
      _commentNameCtrl.text = auth.displayName;
    }
    _scrollController.addListener(_onInlineScrollChanged);
    _inlineKeyScrollTicker = createTicker(_onInlineKeyScrollTick);
    asbWorkOwnershipTickNotifier.addListener(_onExternalOwnershipTick);
    asbPendingPaymentTickNotifier.addListener(_loadPendingOrderCode);
    unawaited(_loadPendingOrderCode());
    if (widget.initialDetailOverride == null) {
      Future.microtask(_loadAll);
    } else {
      Future.microtask(_loadInlineAnnotations);
    }
  }

  void _onInlineScrollChanged() {
    if (!mounted) return;
    if (_inlineSelection != null && _inlineDraggingHandle == null) {
      setState(() {});
    }
  }

  void _stopInlineKeyScroll() {
    if (_inlineKeyScrollTicker?.isActive == true) {
      _inlineKeyScrollTicker!.stop();
    }
    _inlineKeySmoothing = false;
    _inlineKeyLastElapsed = null;
  }

  void _onInlineKeyScrollTick(Duration elapsed) {
    if (!_scrollController.hasClients) {
      _stopInlineKeyScroll();
      return;
    }
    final pos = _scrollController.position;
    if ((pos.pixels - _inlineKeyLastDrivenPixels).abs() > 14.0) {
      _stopInlineKeyScroll();
      return;
    }
    final prev = _inlineKeyLastElapsed;
    _inlineKeyLastElapsed = elapsed;
    final dtSec = prev == null
        ? (1.0 / 60.0)
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.004, 0.05);

    if (_inlineHeldKeyDir != 0 && _inlineKeyHeldSince != null) {
      if (DateTime.now().difference(_inlineKeyHeldSince!).inMilliseconds >
          140) {
        _inlineKeyTargetOffset =
            (_inlineKeyTargetOffset + _inlineHeldKeyDir * 720.0 * dtSec)
                .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      }
    }

    final clampedTarget =
        _inlineKeyTargetOffset.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    final diff = clampedTarget - pos.pixels;
    if (diff.abs() < 0.5 && _inlineHeldKeyDir == 0) {
      if ((pos.pixels - clampedTarget).abs() > 0.05) {
        _scrollController.jumpTo(clampedTarget);
      }
      _inlineKeyLastDrivenPixels = clampedTarget;
      _stopInlineKeyScroll();
      return;
    }

    final factor = 1.0 - math.exp(-15.0 * dtSec);
    final next = (pos.pixels + diff * factor)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _inlineKeyLastDrivenPixels = next;
    _scrollController.jumpTo(next);
  }

  void _nudgeInlineKeyScroll(double delta) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= pos.minScrollExtent) return;
    final base = _inlineKeySmoothing ? _inlineKeyTargetOffset : pos.pixels;
    _inlineKeyTargetOffset =
        (base + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _inlineKeyLastDrivenPixels = pos.pixels;
    _inlineKeySmoothing = true;
    if (_inlineKeyScrollTicker?.isActive != true) {
      _inlineKeyLastElapsed = null;
      _inlineKeyScrollTicker?.start();
    }
  }

  KeyEventResult _handleInlineKeyEvent(FocusNode node, KeyEvent event) {
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      if ((key == LogicalKeyboardKey.arrowDown && _inlineHeldKeyDir == 1) ||
          (key == LogicalKeyboardKey.arrowUp && _inlineHeldKeyDir == -1)) {
        _inlineHeldKeyDir = 0;
        _inlineKeyHeldSince = null;
      }
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_scrollController.hasClients) return KeyEventResult.ignored;
    final viewportH = _scrollController.position.viewportDimension;

    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final dir = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      if (event is KeyDownEvent) {
        _inlineHeldKeyDir = dir;
        _inlineKeyHeldSince = DateTime.now();
        _nudgeInlineKeyScroll(dir * 96.0);
      } else {
        _inlineHeldKeyDir = dir;
        _inlineKeyHeldSince ??= DateTime.now();
        if (_inlineKeyScrollTicker?.isActive != true) {
          _nudgeInlineKeyScroll(dir * 48.0);
        }
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageDown) {
      _nudgeInlineKeyScroll(viewportH * 0.85);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      _nudgeInlineKeyScroll(-viewportH * 0.85);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _stopInlineKeyScroll();
      _inlineHeldKeyDir = 0;
      _inlineKeyHeldSince = null;
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _stopInlineKeyScroll();
      _inlineHeldKeyDir = 0;
      _inlineKeyHeldSince = null;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void didUpdateWidget(covariant WorkDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slug != widget.slug) {
      _inlineTimeTracker?.dispose();
      _inlineTimeTracker = null;
      _inlineReadableActive = false;
      _inlineKeepAwake.pause();
      _footnotePopover.dismiss();
      _inlineAutoScrollTimer?.cancel();
      _inlineAutoScrollTimer = null;
      _inlineSelectionCooldownTimer?.cancel();
      _inlineSelectionClearCooldown = false;
      _inlineProseKeys.clear();
      setState(() {
        _detail = widget.initialDetailOverride ??
            AsbWorkDetailCache.getSync(widget.slug);
        _ownership = const OwnershipStatus();
        _stats = const WorkEngagementStats();
        _comments = const [];
        _pendingCommentLikes.clear();
        _didScrollToComments = false;
        _unlockedInlineHtml = null;
        _commentFormOpen = false;
        _commentStatusText = null;
        _showAllComments = false;
        _shareCardCacheKey = null;
        _shareCardBytesFuture = null;
        _inlineHighlights = const [];
        _inlineNotes = const [];
        _inlineBookmarks = const [];
        _inlineSelection = null;
        _inlineDraggingHandle = null;
        _activeInlineNote = null;
        _activeInlineFootnoteId = null;
      });
      if (widget.initialDetailOverride == null) {
        Future.microtask(_loadAll);
      } else {
        Future.microtask(_loadInlineAnnotations);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _inlineReadableActive) {
      _inlineKeepAwake.touch();
    } else if (state != AppLifecycleState.resumed) {
      _inlineKeepAwake.pause();
    }
  }

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
    _inlineTimeTracker?.dispose();
    _inlineTimeTracker = null;
    _inlineKeepAwake.dispose();
    _footnotePopover.dismiss();
    _inlineAutoScrollTimer?.cancel();
    _inlineSelectionCooldownTimer?.cancel();
    _inlineKeyScrollTicker?.dispose();
    _inlineKeyScrollTicker = null;
    _inlineFocusNode.dispose();
    _scrollController.removeListener(_onInlineScrollChanged);
    _scrollController.dispose();
    asbWorkOwnershipTickNotifier.removeListener(_onExternalOwnershipTick);
    asbPendingPaymentTickNotifier.removeListener(_loadPendingOrderCode);
    _commentNameCtrl.dispose();
    _commentTextCtrl.dispose();
    super.dispose();
  }

  void _syncScreenSecurity() {
    if (_disposing) return;
    if (widget.initialDetailOverride != null) {
      unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
      return;
    }
    final summary = _resolveSummary();
    final isPremium = _detail?.isPremium ?? summary?.isPremium ?? false;
    final cat = _detail?.category.isNotEmpty == true
        ? _detail!.category
        : (summary?.category ?? '');
    final noReader =
        isAsbNoReaderCategory(cat) || (_detail?.isReaderEnabled == false);
    final hasUnlockedPaidInline = isPremium &&
        noReader &&
        (_ownership.owned ||
            (_unlockedInlineHtml?.trim().isNotEmpty ?? false));
    if (!hasUnlockedPaidInline) {
      unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
      return;
    }
    final uid = ref.read(authProvider).user?.id;
    if (_ownership.accessType == 'admin' || AsbRoleCache.isKnownAdmin(uid)) {
      unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
      return;
    }
    unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, true));
    unawaited(
      AsbScreenSecurity.isAdminExempt(
        uid,
        knownAccessType: _ownership.accessType,
      ).then((exempt) {
        if (mounted && !_disposing && exempt) {
          unawaited(
            AsbScreenSecurity.setProtected(_screenSecurityToken, false),
          );
        }
      }),
    );
  }

  WorkSummary? _resolveSummary() {
    if (widget.initialWork != null) return widget.initialWork;
    final books = ref.read(catalogProvider).books;
    for (final b in books) {
      if (b.slug == widget.slug) return b;
    }
    return null;
  }

  Future<void> _hydrateLocalOwnership(String normSlug) async {
    final auth = ref.read(authProvider);
    final uid = auth.user?.id ?? '';
    if (auth.isLoggedIn && uid.isNotEmpty) {
      if (AsbRoleCache.isKnownAdmin(uid)) {
        if (mounted && !_ownership.owned) {
          setState(
            () => _ownership =
                const OwnershipStatus(owned: true, accessType: 'admin'),
          );
        }
        return;
      }
      final cachedSlugs = ref.read(ownedSlugsProvider).valueOrNull;
      if (cachedSlugs != null && cachedSlugs.contains(normSlug)) {
        if (mounted && !_ownership.owned) {
          setState(
            () => _ownership =
                const OwnershipStatus(owned: true, accessType: 'cached'),
          );
        }
        return;
      }
      try {
        final prefs = await SharedPreferences.getInstance();
        final isAdmin = prefs.getBool('asb_is_admin_v1_$uid') ?? false;
        if (isAdmin) {
          AsbRoleCache.setKnownAdmin(uid, true);
          if (mounted && !_ownership.owned) {
            setState(
              () => _ownership =
                  const OwnershipStatus(owned: true, accessType: 'admin'),
            );
          }
          return;
        }
        final list =
            prefs.getStringList('asb_owned_slugs_v1_$uid') ?? const <String>[];
        if (list.any((s) => normalizeWorkSlug(s) == normSlug)) {
          if (mounted && !_ownership.owned) {
            setState(
              () => _ownership =
                  const OwnershipStatus(owned: true, accessType: 'cached'),
            );
          }
          return;
        }
      } catch (_) {}

      try {
        final paidHtml = await AsbPaidContentCache.get(uid, widget.slug);
        if (paidHtml != null && paidHtml.isNotEmpty) {
          if (mounted && !_ownership.owned) {
            setState(
              () => _ownership =
                  const OwnershipStatus(owned: true, accessType: 'cached'),
            );
          }
          return;
        }
      } catch (_) {}
    }

    try {
      final offline =
          await ref.read(appDatabaseProvider).getOfflineWork(widget.slug);
      if (offline != null && mounted && !_ownership.owned) {
        setState(
          () => _ownership =
              const OwnershipStatus(owned: true, accessType: 'offline'),
        );
      }
    } catch (_) {}
  }

  Future<OwnershipStatus?> _fetchOwnershipWithRetry() async {
    final paymentSvc = ref.read(paymentServiceProvider);
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await paymentSvc.checkOwnership(widget.slug);
      } catch (_) {
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        }
      }
    }
    return null;
  }

  Future<void> _persistConfirmedOwnership(
    String uid,
    String normSlug,
    OwnershipStatus owned,
  ) async {
    if (uid.isEmpty || !owned.owned) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (owned.accessType == 'admin') {
        AsbRoleCache.setKnownAdmin(uid, true);
        await prefs.setBool('asb_is_admin_v1_$uid', true);
      }
      final existing =
          prefs.getStringList('asb_owned_slugs_v1_$uid') ?? const <String>[];
      if (!existing.any((s) => normalizeWorkSlug(s) == normSlug)) {
        await prefs.setStringList(
          'asb_owned_slugs_v1_$uid',
          [...existing, normSlug],
        );
      }
    } catch (_) {}
  }

  Future<void> _loadAll() async {
    final summary = _resolveSummary();
    final api = ref.read(apiClientProvider);

    final normSlug = normalizeWorkSlug(widget.slug);
    final statusFuture = _syncWorkStatus();
    await _hydrateLocalOwnership(normSlug);
    final Future<OwnershipStatus?> ownershipFuture = ref.read(authProvider).isLoggedIn
        ? _fetchOwnershipWithRetry()
        : Future<OwnershipStatus?>.value(null);

    // Hydrate from local disk cache immediately before waiting on network.
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedWorks = prefs.getStringList(_savedWorksPrefsKey) ?? const [];
      if (mounted) {
        setState(() {
          _isSavedInLibrary =
              savedWorks.contains(widget.slug) || savedWorks.contains(normSlug);
        });
      }
    } catch (_) {}

    if (_detail == null) {
      final cachedDetail = await AsbWorkDetailCache.get(widget.slug);
      if (cachedDetail != null && mounted) {
        setState(() => _detail = cachedDetail);
      }
    }

    try {
      final detail = await api.fetchWorkDetail(widget.slug);
      unawaited(AsbWorkDetailCache.put(widget.slug, detail));
      final detailCover = AppConfig.resolveSiteUrl(detail.cover);
      if (detailCover.isNotEmpty) {
        unawaited(AsbImageCacheManager.cacheSingleUrl(detailCover));
      }
      if (mounted) setState(() => _detail = detail);
    } catch (_) {
      // Offline fallback: decode saved metadataJson from OfflineWorks, then
      // AsbWorkDetailCache, then synthesize from cached catalog summary so
      // offline stories open smoothly without network.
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
        fallbackDetail ??= await AsbWorkDetailCache.get(widget.slug);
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

    await statusFuture;

    final workKey = _detail?.key.isNotEmpty == true
        ? _detail!.key
        : (summary?.key ?? '/${widget.slug}');

    if (ref.read(authProvider).isLoggedIn) {
      try {
        final owned = await ownershipFuture;
        if (owned != null) {
          if (mounted) setState(() => _ownership = owned);
          if (mounted) _syncScreenSecurity();
          if (owned.owned) {
            final uid = ref.read(authProvider).user?.id ?? '';
            unawaited(_persistConfirmedOwnership(uid, normSlug, owned));
            final cat = _detail?.category ?? summary?.category ?? '';
            final noReader = isAsbNoReaderCategory(cat) ||
                (_detail?.isReaderEnabled == false);
            final isPremiumWork =
                _detail?.isPremium ?? summary?.isPremium ?? false;
            if (isPremiumWork && !noReader) {
              unawaited(
                ref.read(readerSyncServiceProvider).prewarmPaidWork(widget.slug),
              );
            }
            if (noReader) {
              if (_detail?.contentHtml.isEmpty ?? true) {
                final loaded = await ref
                    .read(readerSyncServiceProvider)
                    .loadWorkHtml(widget.slug);
                if (mounted && loaded.html.isNotEmpty) {
                  setState(() => _unlockedInlineHtml = loaded.html);
                  _syncScreenSecurity();
                  unawaited(_autoSaveInlineOffline(loaded.html));
                }
              } else {
                unawaited(_autoSaveInlineOffline(_detail!.contentHtml));
              }
            }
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
    await _loadInlineAnnotations();
    if (mounted) _syncScreenSecurity();
    if (mounted) _syncInlineTimeTracker();
    _maybeAutoSaveFreeInlineOffline();
    _maybeScrollToComments();
  }

  Future<void> _loadInlineAnnotations() async {
    final targetSlug = widget.slug;
    try {
      final sync = ref.read(readerSyncServiceProvider);
      final local = await sync.loadLocalAnnotations(targetSlug);
      if (mounted && widget.slug == targetSlug) {
        setState(() {
          _inlineHighlights = local.highlights;
          _inlineNotes = local.notes;
          _inlineBookmarks = local.bookmarks;
        });
      }
      unawaited(() async {
        try {
          final merged = await sync.pullRemoteAnnotations(targetSlug);
          if (merged != null && mounted && widget.slug == targetSlug) {
            setState(() {
              _inlineHighlights = merged.highlights;
              _inlineNotes = merged.notes;
              _inlineBookmarks = merged.bookmarks;
            });
          }
        } catch (_) {
          // Non-blocking cloud sync for inline pages.
        }
      }());
    } catch (_) {
      // Safe fallback when SQLite/Supabase is unavailable (e.g., isolated tests).
    }
  }

  GlobalKey _inlineRichTextKeyFor(int blockIdx) =>
      _inlineProseKeys.putIfAbsent(blockIdx, () => GlobalKey());

  ReaderThemeKind get _inlineReaderTheme =>
      Theme.of(context).brightness == Brightness.dark
          ? ReaderThemeKind.dark
          : ReaderThemeKind.light;

  void _clearInlineSelection({bool cooldown = true}) {
    _inlineAutoScrollTimer?.cancel();
    _inlineAutoScrollTimer = null;
    _inlineAutoScrollVelocity = 0.0;
    _inlineLastDragGlobalPos = null;
    _inlineSelectionCooldownTimer?.cancel();
    if (cooldown) {
      _inlineSelectionClearCooldown = true;
      _inlineSelectionCooldownTimer = Timer(
        const Duration(milliseconds: 280),
        () => _inlineSelectionClearCooldown = false,
      );
    } else {
      _inlineSelectionClearCooldown = false;
    }
    if (mounted) {
      setState(() {
        _inlineSelection = null;
        _inlineDraggingHandle = null;
      });
    }
  }

  void _handleInlineProseTap() {
    final suppressUntil = _suppressInlineTapUntil;
    if (suppressUntil != null && DateTime.now().isBefore(suppressUntil)) {
      return;
    }
    if (_inlineSelection != null) {
      _clearInlineSelection();
      return;
    }
    if (_inlineSelectionClearCooldown) return;
    if (_footnotePopover.isOpen) {
      _footnotePopover.dismiss();
      setState(() => _activeInlineFootnoteId = null);
      return;
    }
    if (_activeInlineNote != null) {
      setState(() => _activeInlineNote = null);
    }
  }

  void _beginInlineSelectionAt(int blockIdx, Offset globalPosition) {
    final doc = _activeInlineDoc;
    if (!_activeInlineCanAnnotate ||
        doc == null ||
        blockIdx < 0 ||
        blockIdx >= doc.blocks.length) {
      return;
    }
    final rp = _inlineProseKeys[blockIdx]?.currentContext?.findRenderObject();
    if (rp is! RenderParagraph || !rp.hasSize) return;
    final block = doc.blocks[blockIdx];
    final local = rp.globalToLocal(globalPosition);
    final pos = rp.getPositionForOffset(local);
    final plainPos = spanOffsetToPlainOffset(block, pos.offset);
    final word = findPersianWordRange(block.plainText, plainPos);
    if (word == null) return;

    HapticFeedback.selectionClick();
    _footnotePopover.dismiss();
    setState(() {
      _inlineSelection = ReaderSelectionRange(
        startBlockIndex: blockIdx,
        startOffset: word.start,
        endBlockIndex: blockIdx,
        endOffset: word.end,
      );
      _inlineDraggingHandle = null;
      _activeInlineNote = null;
      _activeInlineFootnoteId = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _stopInlineHandleDrag() {
    _inlineAutoScrollTimer?.cancel();
    _inlineAutoScrollTimer = null;
    _inlineAutoScrollVelocity = 0.0;
    _inlineLastDragGlobalPos = null;
    if (mounted) {
      setState(() => _inlineDraggingHandle = null);
    }
  }

  void _beginInlineHandleDrag(
    String handle,
    Offset pointerGlobal,
    Offset anchorGlobal,
  ) {
    final dyDiff = (anchorGlobal.dy - pointerGlobal.dy).clamp(-30.0, 6.0);
    final dxDiff = (anchorGlobal.dx - pointerGlobal.dx).clamp(-16.0, 16.0);
    _inlineHandleDragOffset = Offset(dxDiff, dyDiff);
    _inlineLastDragGlobalPos = pointerGlobal;
    setState(() => _inlineDraggingHandle = handle);
  }

  void _updateInlineSelectionAutoScroll(Offset pointerGlobal) {
    _inlineLastDragGlobalPos = pointerGlobal;
    final stackRo = _inlineStackKey.currentContext?.findRenderObject();
    if (stackRo is! RenderBox || !stackRo.attached || !stackRo.hasSize) {
      _inlineAutoScrollVelocity = 0.0;
      return;
    }
    final localY = stackRo.globalToLocal(pointerGlobal).dy;
    final h = stackRo.size.height;
    const zone = 64.0;
    var velocity = 0.0;
    if (localY < zone) {
      velocity = -((zone - localY) / zone).clamp(0.15, 1.0) * 10.0;
    } else if (localY > h - zone) {
      velocity = ((localY - (h - zone)) / zone).clamp(0.15, 1.0) * 10.0;
    }
    _inlineAutoScrollVelocity = velocity;
    if (velocity == 0.0) {
      _inlineAutoScrollTimer?.cancel();
      _inlineAutoScrollTimer = null;
      return;
    }
    _inlineAutoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        if (!mounted ||
            _inlineDraggingHandle == null ||
            _inlineAutoScrollVelocity == 0.0 ||
            !_scrollController.hasClients) {
          _inlineAutoScrollTimer?.cancel();
          _inlineAutoScrollTimer = null;
          return;
        }
        final pos = _scrollController.position;
        final next = (_scrollController.offset + _inlineAutoScrollVelocity)
            .clamp(0.0, pos.maxScrollExtent);
        if ((next - _scrollController.offset).abs() < 0.2) return;
        _scrollController.jumpTo(next);
        final last = _inlineLastDragGlobalPos;
        if (last != null) {
          _updateInlineSelectionHandle(last, fromAutoScroll: true);
        }
      },
    );
  }

  void _updateInlineSelectionHandle(
    Offset globalPosition, {
    bool fromAutoScroll = false,
  }) {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    final activeHandle = _inlineDraggingHandle;
    if (doc == null || sel == null || activeHandle == null) return;

    if (!fromAutoScroll) {
      _updateInlineSelectionAutoScroll(globalPosition);
    }

    final target = globalPosition + _inlineHandleDragOffset;
    int? hitIdx;
    RenderParagraph? hitRp;
    var bestDist = double.infinity;

    for (final entry in _inlineProseKeys.entries) {
      final ro = entry.value.currentContext?.findRenderObject();
      if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) continue;
      final topLeft = ro.localToGlobal(Offset.zero);
      final bottom = topLeft.dy + ro.size.height;
      final dist = target.dy < topLeft.dy
          ? topLeft.dy - target.dy
          : (target.dy > bottom ? target.dy - bottom : 0.0);
      if (dist < bestDist) {
        bestDist = dist;
        hitIdx = entry.key;
        hitRp = ro;
        if (dist == 0.0) break;
      }
    }

    if (hitIdx == null || hitRp == null || hitIdx >= doc.blocks.length) return;
    final block = doc.blocks[hitIdx];
    final local = hitRp.globalToLocal(target);
    final pos = hitRp.getPositionForOffset(local);
    final plainOff = spanOffsetToPlainOffset(block, pos.offset);

    var sBlock = sel.startBlockIndex;
    var sOff = sel.startOffset;
    var eBlock = sel.endBlockIndex;
    var eOff = sel.endOffset;
    var nextDragging = activeHandle;

    if (activeHandle == 'start') {
      if (hitIdx > eBlock || (hitIdx == eBlock && plainOff > eOff)) {
        sBlock = eBlock;
        sOff = eOff;
        eBlock = hitIdx;
        eOff = plainOff;
        nextDragging = 'end';
      } else {
        sBlock = hitIdx;
        sOff = plainOff;
      }
    } else {
      if (hitIdx < sBlock || (hitIdx == sBlock && plainOff < sOff)) {
        eBlock = sBlock;
        eOff = sOff;
        sBlock = hitIdx;
        sOff = plainOff;
        nextDragging = 'start';
      } else {
        eBlock = hitIdx;
        eOff = plainOff;
      }
    }

    if (sBlock == eBlock && sOff == eOff) return;
    setState(() {
      _inlineSelection = ReaderSelectionRange(
        startBlockIndex: sBlock,
        startOffset: sOff,
        endBlockIndex: eBlock,
        endOffset: eOff,
      );
      _inlineDraggingHandle = nextDragging;
    });
  }

  ({int blockIdx, int plainOffset})? _hitTestInlineProseOffset(
    Offset globalPos,
  ) {
    final doc = _activeInlineDoc;
    if (!_activeInlineCanAnnotate || doc == null) return null;
    for (final entry in _inlineProseKeys.entries) {
      final ro = entry.value.currentContext?.findRenderObject();
      if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) continue;
      final topLeft = ro.localToGlobal(Offset.zero);
      final rect = Rect.fromLTWH(
        topLeft.dx,
        topLeft.dy,
        ro.size.width,
        ro.size.height,
      );
      if (!rect.contains(globalPos)) continue;
      final blockIdx = entry.key;
      if (blockIdx < 0 || blockIdx >= doc.blocks.length) continue;
      final block = doc.blocks[blockIdx];
      final local = ro.globalToLocal(globalPos);
      final pos = ro.getPositionForOffset(local);
      final plainOff = spanOffsetToPlainOffset(block, pos.offset);
      return (blockIdx: blockIdx, plainOffset: plainOff);
    }
    return null;
  }

  void _handleInlineMouseDown(PointerDownEvent event) {
    final isSelectDevice = event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad;
    if (!isSelectDevice || (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    final hit = _hitTestInlineProseOffset(event.position);
    if (hit == null) return;
    final now = DateTime.now();
    if (_lastMouseDownAt != null &&
        _lastMouseDownPos != null &&
        now.difference(_lastMouseDownAt!) < const Duration(milliseconds: 360) &&
        (event.position - _lastMouseDownPos!).distance < 10.0) {
      _lastMouseDownAt = null;
      _lastMouseDownPos = null;
      _mouseDragPointer = null;
      _mouseDownGlobal = null;
      _mouseDragActive = false;
      _suppressInlineTapUntil = now.add(const Duration(milliseconds: 220));
      _beginInlineSelectionAt(hit.blockIdx, event.position);
      return;
    }
    _lastMouseDownAt = now;
    _lastMouseDownPos = event.position;
    _mouseDragPointer = event.pointer;
    _mouseDownGlobal = event.position;
    _mouseAnchorBlock = hit.blockIdx;
    _mouseAnchorOffset = hit.plainOffset;
    _mouseDragActive = false;
  }

  void _handleInlineMouseMove(PointerMoveEvent event) {
    if (_mouseDragPointer != event.pointer || _mouseDownGlobal == null) return;
    if (!_mouseDragActive) {
      if ((event.position - _mouseDownGlobal!).distance < 6.0) return;
      final anchorBlock = _mouseAnchorBlock;
      final anchorOff = _mouseAnchorOffset;
      if (anchorBlock == null || anchorOff == null) return;
      _mouseDragActive = true;
      _inlineHandleDragOffset = Offset.zero;
      _footnotePopover.dismiss();
      setState(() {
        _inlineSelection = ReaderSelectionRange(
          startBlockIndex: anchorBlock,
          startOffset: anchorOff,
          endBlockIndex: anchorBlock,
          endOffset: anchorOff,
        );
        _inlineDraggingHandle = 'end';
        _activeInlineNote = null;
      });
    }
    _updateInlineSelectionHandle(event.position);
  }

  void _handleInlineMouseEnd(PointerEvent event) {
    if (_mouseDragPointer != event.pointer) return;
    _mouseDragPointer = null;
    _mouseDownGlobal = null;
    _mouseAnchorBlock = null;
    _mouseAnchorOffset = null;
    if (!_mouseDragActive) return;
    _mouseDragActive = false;
    _suppressInlineTapUntil = DateTime.now().add(const Duration(milliseconds: 180));
    _stopInlineHandleDrag();
    final sel = _inlineSelection;
    if (sel != null && sel.isEmpty) {
      setState(() => _inlineSelection = null);
    }
  }

  String _extractInlineSelectionText(
    ReaderSelectionRange sel,
    ParsedReaderDocument doc,
  ) {
    final parts = <String>[];
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final block = doc.blocks[i];
      if (!isSelectableReaderBlock(block)) continue;
      final slice = sel.sliceForBlock(i, block.plainText.length);
      if (slice == null) continue;
      final chunk = block.plainText.substring(slice.start, slice.end).trim();
      if (chunk.isNotEmpty) parts.add(chunk);
    }
    return parts.join('\n').trim();
  }

  bool _hasInlineAnnotationOverlap(
    String paragraphId,
    int start,
    int end, {
    String? excludeNoteId,
  }) {
    final hitsHighlight = _inlineHighlights.any(
      (h) =>
          h.paragraphId == paragraphId &&
          start < h.endOffset &&
          end > h.startOffset,
    );
    if (hitsHighlight) return true;
    return _inlineNotes.any(
      (n) =>
          n.id != excludeNoteId &&
          n.paragraphId == paragraphId &&
          ((n.startOffset == null || n.endOffset == null) ||
              (start < n.endOffset! && end > n.startOffset!)),
    );
  }

  String _inlineOverlapErrorMessage(
    String paragraphId,
    int start,
    int end, {
    required bool forNote,
    String? excludeNoteId,
  }) {
    final hitsNote = _inlineNotes.any(
      (n) =>
          n.id != excludeNoteId &&
          n.paragraphId == paragraphId &&
          ((n.startOffset == null || n.endOffset == null) ||
              (start < n.endOffset! && end > n.startOffset!)),
    );
    if (hitsNote) {
      return 'این بخش دارای یادداشت است؛ برای تغییر، روی آن بزنید.';
    }
    return forNote
        ? 'این بخش برجسته شده‌است و نمی‌توان هم‌زمان روی آن یادداشت گذاشت.'
        : 'این بخش قبلاً برجسته شده‌است.';
  }

  Future<void> _highlightInlineSelection(String color) async {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    if (doc == null || sel == null || sel.isEmpty) return;
    final slices = <({ReaderBlock block, int start, int end, String text})>[];
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final block = doc.blocks[i];
      if (!isSelectableReaderBlock(block)) continue;
      final slice = sel.sliceForBlock(i, block.plainText.length);
      if (slice == null) continue;
      final picked = block.plainText.substring(slice.start, slice.end).trim();
      if (picked.isNotEmpty) {
        slices.add((block: block, start: slice.start, end: slice.end, text: picked));
      }
    }
    _clearInlineSelection(cooldown: false);
    if (slices.isEmpty) return;
    final overlappingSlice = slices
        .where((s) => _hasInlineAnnotationOverlap(s.block.id, s.start, s.end))
        .firstOrNull;
    if (overlappingSlice != null) {
      showAsbToast(
        context,
        _inlineOverlapErrorMessage(
          overlappingSlice.block.id,
          overlappingSlice.start,
          overlappingSlice.end,
          forNote: false,
        ),
        duration: const Duration(milliseconds: 2200),
      );
      return;
    }
    final created = <ReaderHighlightItem>[];
    for (final s in slices) {
      final uuid = ReaderSyncService.generateUuid();
      created.add(
        ReaderHighlightItem(
          id: uuid,
          remoteId: uuid,
          contentSlug: widget.slug,
          paragraphId: s.block.id,
          startOffset: s.start,
          endOffset: s.end,
          selectedText: s.text,
          color: color,
          updatedAt: DateTime.now(),
        ),
      );
    }
    setState(() => _inlineHighlights = [..._inlineHighlights, ...created]);
    showAsbToast(context, 'متن برجسته شد.', duration: const Duration(milliseconds: 1500));
    for (final item in created) {
      unawaited(
        ref.read(readerSyncServiceProvider).saveHighlight(item).then((_) {
          ref.invalidate(librarySnapshotProvider);
        }).catchError((_) {}),
      );
    }
  }

  Future<void> _removeInlineHighlight(ReaderHighlightItem item) async {
    setState(() {
      _inlineHighlights =
          _inlineHighlights.where((h) => h.id != item.id).toList();
      _activeInlineNote = null;
    });
    showAsbToast(context, 'برجسته‌سازی برداشته شد.', duration: const Duration(milliseconds: 1500));
    unawaited(
      ref.read(readerSyncServiceProvider).deleteHighlight(item).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }).catchError((_) {}),
    );
  }

  Future<void> _noteInlineSelection() async {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    if (doc == null || sel == null || sel.isEmpty) return;
    if (sel.startBlockIndex < 0 || sel.startBlockIndex >= doc.blocks.length) {
      _clearInlineSelection();
      return;
    }
    final firstBlock = doc.blocks[sel.startBlockIndex];
    final firstSlice = sel.sliceForBlock(
      sel.startBlockIndex,
      firstBlock.plainText.length,
    );
    final selectedText = _extractInlineSelectionText(sel, doc);
    String? overlapMessage;
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final blk = doc.blocks[i];
      final sl = sel.sliceForBlock(i, blk.plainText.length);
      if (sl != null && _hasInlineAnnotationOverlap(blk.id, sl.start, sl.end)) {
        overlapMessage = _inlineOverlapErrorMessage(
          blk.id,
          sl.start,
          sl.end,
          forNote: true,
        );
        break;
      }
    }
    _clearInlineSelection(cooldown: false);
    if (firstSlice == null || selectedText.isEmpty) return;
    if (overlapMessage != null) {
      showAsbToast(context, overlapMessage, duration: const Duration(milliseconds: 2200));
      return;
    }
    await _openInlineNoteEditor(
      paragraphId: firstBlock.id,
      startOffset: firstSlice.start,
      endOffset: firstSlice.end,
      selectedText: selectedText,
    );
  }

  Future<void> _openInlineNoteEditor({
    ReaderNoteItem? existing,
    String? paragraphId,
    int? startOffset,
    int? endOffset,
    String selectedText = '',
  }) async {
    final pId = existing?.paragraphId ?? paragraphId;
    if (pId == null) return;
    if (existing == null &&
        startOffset != null &&
        endOffset != null &&
        _hasInlineAnnotationOverlap(pId, startOffset, endOffset)) {
      showAsbToast(
        context,
        _inlineOverlapErrorMessage(pId, startOffset, endOffset, forNote: true),
        duration: const Duration(milliseconds: 2200),
      );
      return;
    }
    if (_activeInlineNote != null) {
      setState(() => _activeInlineNote = null);
    }
    _inlineSelectionCooldownTimer?.cancel();
    _inlineSelectionClearCooldown = false;
    final theme = _inlineReaderTheme;
    final savedText = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => ReaderNoteEditorDialog(
        theme: theme,
        isEditing: existing != null,
        initialText: existing?.noteText ?? '',
        selectedText: existing != null ? existing.selectedText : selectedText,
      ),
    );
    if (!mounted || savedText == null || savedText.isEmpty) return;
    if (existing == null &&
        startOffset != null &&
        endOffset != null &&
        _hasInlineAnnotationOverlap(pId, startOffset, endOffset)) {
      showAsbToast(
        context,
        _inlineOverlapErrorMessage(pId, startOffset, endOffset, forNote: true),
        duration: const Duration(milliseconds: 2200),
      );
      return;
    }

    final uuid = ReaderSyncService.generateUuid();
    final note = ReaderNoteItem(
      id: existing?.id ?? uuid,
      remoteId: existing?.remoteId ??
          (ReaderSyncService.isValidUuid(existing?.id) ? existing!.id : uuid),
      contentSlug: widget.slug,
      paragraphId: pId,
      startOffset: existing?.startOffset ?? startOffset,
      endOffset: existing?.endOffset ?? endOffset,
      selectedText: existing != null ? existing.selectedText : selectedText,
      noteText: savedText,
      updatedAt: DateTime.now(),
    );

    setState(() {
      _inlineNotes = [..._inlineNotes.where((n) => n.id != note.id), note];
      _activeInlineNote = null;
    });
    showAsbToast(
      context,
      existing != null ? 'یادداشت به‌روز شد.' : 'یادداشتتان روی متن نشست.',
      duration: const Duration(milliseconds: 2000),
    );
    unawaited(
      ref.read(readerSyncServiceProvider).saveNote(note).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }).catchError((_) {}),
    );
  }

  Future<void> _confirmAndDeleteInlineNote(ReaderNoteItem note) async {
    final t = _inlineReaderTheme;
    final confirmed = await showAsbConfirmDialog(
      context,
      message: 'آیا از حذف این یادداشت اطمینان دارید؟',
      surfaceColor: t.cardSurface,
      borderColor: t.sheetBorder,
      textColor: t.textPrimary,
      secondaryTextColor: t.textSecondary,
      cancelBgColor: t.border,
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _inlineNotes = _inlineNotes.where((n) => n.id != note.id).toList();
      if (_activeInlineNote?.id == note.id) _activeInlineNote = null;
    });
    showAsbToast(context, 'یادداشت حذف شد.', duration: const Duration(milliseconds: 1500));
    unawaited(
      ref.read(readerSyncServiceProvider).deleteNote(note).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }).catchError((_) {}),
    );
  }

  Future<void> _removeInlineBookmark(String paragraphId) async {
    ReaderBookmarkItem? existing;
    for (final b in _inlineBookmarks) {
      if (b.paragraphId == paragraphId) {
        existing = b;
        break;
      }
    }
    if (existing == null || _leavingInlineBookmarkIds.contains(paragraphId)) {
      return;
    }
    showAsbToast(context, 'نشان برداشته شد.', duration: const Duration(milliseconds: 1500));
    unawaited(
      ref
          .read(readerSyncServiceProvider)
          .toggleBookmark(
            contentSlug: widget.slug,
            paragraphId: paragraphId,
            snippet: existing.snippet,
            existing: existing,
          )
          .then((_) {
        ref.invalidate(librarySnapshotProvider);
      }).catchError((_) {}),
    );
    setState(() => _leavingInlineBookmarkIds.add(paragraphId));
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    setState(() {
      _leavingInlineBookmarkIds.remove(paragraphId);
      _inlineBookmarks =
          _inlineBookmarks.where((b) => b.paragraphId != paragraphId).toList();
    });
  }

  Future<void> _bookmarkInlineSelection() async {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    if (doc == null || sel == null || sel.isEmpty) return;
    if (sel.startBlockIndex < 0 || sel.startBlockIndex >= doc.blocks.length) {
      _clearInlineSelection();
      return;
    }
    final firstBlock = doc.blocks[sel.startBlockIndex];
    final snippet = _extractInlineSelectionText(sel, doc);
    _clearInlineSelection(cooldown: false);
    if (!isSelectableReaderBlock(firstBlock)) return;

    ReaderBookmarkItem? existing;
    for (final b in _inlineBookmarks) {
      if (b.paragraphId == firstBlock.id) {
        existing = b;
        break;
      }
    }
    if (existing != null) {
      showAsbToast(
        context,
        'این بخش از قبل نشان دارد.',
        duration: const Duration(milliseconds: 2000),
      );
      return;
    }
    setState(() {
      _inlineBookmarks = [
        ..._inlineBookmarks,
        ReaderBookmarkItem(
          id: 'bm_${widget.slug}_${firstBlock.id}',
          contentSlug: widget.slug,
          paragraphId: firstBlock.id,
          snippet: snippet,
          updatedAt: DateTime.now(),
        ),
      ];
    });
    showAsbToast(context, 'نشان‌دار شد.', duration: const Duration(milliseconds: 1500));
    unawaited(
      ref
          .read(readerSyncServiceProvider)
          .toggleBookmark(
            contentSlug: widget.slug,
            paragraphId: firstBlock.id,
            snippet: snippet,
            existing: null,
          )
          .then((_) {
        ref.invalidate(librarySnapshotProvider);
      }).catchError((_) {}),
    );
  }

  void _shareInlineSelection({
    required String title,
    required String author,
    required String translator,
    required String editor,
    required String canonicalUrl,
    required bool isPremium,
    required bool isUpcoming,
    required int readingTimeMinutes,
    required String readingTimeText,
  }) {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    if (doc == null || sel == null || sel.isEmpty) return;
    final quote = _extractInlineSelectionText(sel, doc);
    final styledParagraphs = extractQuoteStyledParagraphs(sel, doc);
    var paragraphIndex = 0;
    for (var i = 0; i <= sel.startBlockIndex && i < doc.blocks.length; i++) {
      final type = doc.blocks[i].type;
      if (type == ReaderBlockType.paragraph ||
          type == ReaderBlockType.blockquote ||
          type == ReaderBlockType.listItem ||
          type == ReaderBlockType.poem ||
          type == ReaderBlockType.pullquote) {
        paragraphIndex++;
      }
    }
    _clearInlineSelection(cooldown: false);
    if (quote.isEmpty) return;
    if (quote.length > 900) {
      showAsbToast(context, 'لطفاً متن کوتاه‌تری انتخاب کنید.', duration: const Duration(milliseconds: 3000));
      return;
    }
    final detail = _detail;
    final summary = _resolveSummary();
    final coverPath = detail?.cover.isNotEmpty == true
        ? detail!.cover
        : (summary?.cover ?? '');
    final coverUrl =
        coverPath.isNotEmpty ? AppConfig.resolveSiteUrl(coverPath) : '';
    final theme = _inlineReaderTheme;
    final sheet = QuoteCardSheet(
      quote: quote,
      styledParagraphs: styledParagraphs,
      bookTitle: title,
      author: author,
      translator: translator,
      editor: editor,
      canonicalUrl: canonicalUrl,
      isPremium: isPremium,
      isUpcoming: isUpcoming,
      readingTimeMinutes: readingTimeMinutes,
      readingTimeText: readingTimeText,
      fontFamily: AsbFonts.primary,
      initialThemeId: theme.name,
    );
    unawaited(
      showAsbQuoteShareChooser(
        context,
        imageSheet: sheet,
        quote: quote,
        bookTitle: title,
        author: author,
        translator: translator,
        editor: editor,
        canonicalUrl: canonicalUrl,
        workKey: widget.slug,
        paragraphIndex: paragraphIndex,
        coverUrl: coverUrl,
        isPremium: isPremium,
        isUpcoming: isUpcoming,
        readingTimeMinutes: readingTimeMinutes,
        readingTimeText: readingTimeText,
        initialThemeId: theme.name,
      ),
    );
  }

  ({
    Offset topLeft,
    Offset globalAnchor,
    double lineHeight,
  })? _inlineCaretAnchorInStack(
    RenderBox stackRo,
    ReaderBlock block,
    int blockIdx,
    int plainOffset, {
    required bool isEnd,
  }) {
    final ro = _inlineProseKeys[blockIdx]?.currentContext?.findRenderObject();
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) return null;
    final spanOff = plainOffsetToSpanOffset(block, plainOffset);
    final totalSpanLen = ro.text.toPlainText().length;
    final clampedSpanOff = spanOff.clamp(0, totalSpanLen);
    final caretPos = TextPosition(offset: clampedSpanOff);
    var caret = ro.getOffsetForCaret(caretPos, Rect.zero);
    var lineH = ro.getFullHeightForCaret(caretPos);
    if (caret == Offset.zero && clampedSpanOff > 0) {
      final boxes = ro.getBoxesForSelection(
        TextSelection(
          baseOffset: (clampedSpanOff - 1).clamp(0, totalSpanLen),
          extentOffset: clampedSpanOff,
        ),
      );
      if (boxes.isNotEmpty) {
        final b = boxes.last;
        final x = isEnd
            ? (b.direction == TextDirection.rtl ? b.left : b.right)
            : (b.direction == TextDirection.rtl ? b.right : b.left);
        caret = Offset(x, b.top);
        lineH = (b.bottom - b.top).abs();
      }
    }
    final safeH = lineH.clamp(16.0, 52.0);
    final globalTop = ro.localToGlobal(caret);
    final localTop = stackRo.globalToLocal(globalTop);
    return (
      topLeft: localTop,
      globalAnchor: globalTop + Offset(0, safeH * 0.5),
      lineHeight: safeH,
    );
  }

  List<Widget> _buildInlineSelectionOverlay({
    required double topInset,
    required String title,
    required String author,
    required String translator,
    required String editor,
    required String canonicalUrl,
    required bool isPremium,
    required bool isUpcoming,
    required int readingTimeMinutes,
    required String readingTimeText,
  }) {
    final doc = _activeInlineDoc;
    final sel = _inlineSelection;
    if (!_activeInlineCanAnnotate || doc == null || sel == null || sel.isEmpty) {
      return const [];
    }
    final stackRo = _inlineStackKey.currentContext?.findRenderObject();
    if (stackRo is! RenderBox || !stackRo.attached || !stackRo.hasSize) {
      return const [];
    }
    if (sel.startBlockIndex < 0 ||
        sel.startBlockIndex >= doc.blocks.length ||
        sel.endBlockIndex < 0 ||
        sel.endBlockIndex >= doc.blocks.length) {
      return const [];
    }
    final startBlock = doc.blocks[sel.startBlockIndex];
    final endBlock = doc.blocks[sel.endBlockIndex];
    final startSlice = sel.sliceForBlock(
      sel.startBlockIndex,
      startBlock.plainText.length,
    );
    final endSlice = sel.sliceForBlock(
      sel.endBlockIndex,
      endBlock.plainText.length,
    );
    if (startSlice == null || endSlice == null) return const [];

    final startAnchor = _inlineCaretAnchorInStack(
      stackRo,
      startBlock,
      sel.startBlockIndex,
      startSlice.start,
      isEnd: false,
    );
    final endAnchor = _inlineCaretAnchorInStack(
      stackRo,
      endBlock,
      sel.endBlockIndex,
      endSlice.end,
      isEnd: true,
    );
    if (startAnchor == null && endAnchor == null) return const [];

    final stackW = stackRo.size.width;
    final clampedStartX = startAnchor != null
        ? startAnchor.topLeft.dx.clamp(10.0, stackW - 10.0)
        : 0.0;
    final clampedEndX = endAnchor != null
        ? endAnchor.topLeft.dx.clamp(10.0, stackW - 10.0)
        : 0.0;
    final sameLine = startAnchor != null &&
        endAnchor != null &&
        sel.startBlockIndex == sel.endBlockIndex &&
        (startAnchor.topLeft.dy - endAnchor.topLeft.dy).abs() < 4.0;
    final tooClose = sameLine && (clampedStartX - clampedEndX).abs() < 34.0;
    final startBookmarked =
        _inlineBookmarks.any((b) => b.paragraphId == startBlock.id);
    final primaryAnchor = startAnchor ?? endAnchor!;
    final secondaryAnchor = endAnchor ?? startAnchor!;
    final anchorX = (startAnchor != null && endAnchor != null)
        ? (sameLine ? (clampedStartX + clampedEndX) / 2 : clampedStartX)
        : primaryAnchor.topLeft.dx.clamp(10.0, stackW - 10.0);
    final pillFirstTop = startAnchor?.topLeft.dy ?? primaryAnchor.topLeft.dy;
    final pillLastBottom =
        secondaryAnchor.topLeft.dy + secondaryAnchor.lineHeight;

    return [
      if (startAnchor != null)
        Positioned(
          key: const ValueKey('inline-sel-handle-start'),
          left: clampedStartX - AsbSelectionHandle.touchWidth / 2,
          top: startAnchor.topLeft.dy - 6.0,
          child: AsbSelectionHandle(
            lineHeight: startAnchor.lineHeight,
            liftBead: tooClose,
            onDragStart: (gp) =>
                _beginInlineHandleDrag('start', gp, startAnchor.globalAnchor),
            onDragUpdate: (gp) => _updateInlineSelectionHandle(gp),
            onDragEnd: _stopInlineHandleDrag,
          ),
        ),
      if (endAnchor != null)
        Positioned(
          key: const ValueKey('inline-sel-handle-end'),
          left: clampedEndX - AsbSelectionHandle.touchWidth / 2,
          top: endAnchor.topLeft.dy - 6.0,
          child: AsbSelectionHandle(
            lineHeight: endAnchor.lineHeight,
            liftBead: false,
            onDragStart: (gp) =>
                _beginInlineHandleDrag('end', gp, endAnchor.globalAnchor),
            onDragUpdate: (gp) => _updateInlineSelectionHandle(gp),
            onDragEnd: _stopInlineHandleDrag,
          ),
        ),
      if (_inlineDraggingHandle == null &&
          pillLastBottom >= 8.0 &&
          pillFirstTop <= stackRo.size.height - 8.0)
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: FloatingSelectionPillDelegate(
              anchorX: anchorX,
              firstTop: pillFirstTop,
              lastBottom: pillLastBottom,
              safeTop: math.max(topInset, 8.0),
              screenSize: stackRo.size,
            ),
            child: ReaderSelectionPill(
              theme: _inlineReaderTheme,
              isBookmarked: startBookmarked,
              onHighlight: _highlightInlineSelection,
              onAddNote: _noteInlineSelection,
              onToggleBookmark: _bookmarkInlineSelection,
              onShareQuote: () => _shareInlineSelection(
                title: title,
                author: author,
                translator: translator,
                editor: editor,
                canonicalUrl: canonicalUrl,
                isPremium: isPremium,
                isUpcoming: isUpcoming,
                readingTimeMinutes: readingTimeMinutes,
                readingTimeText: readingTimeText,
              ),
            ),
          ),
        ),
    ];
  }

  void _maybeAutoSaveFreeInlineOffline() {
    if (widget.initialDetailOverride != null) return;
    final detail = _detail;
    final summary = _resolveSummary();
    if (detail == null) return;
    final cat = detail.category.isNotEmpty ? detail.category : (summary?.category ?? '');
    final noReader = isAsbNoReaderCategory(cat) || !detail.isReaderEnabled;
    if (!noReader || detail.isPremium || detail.contentHtml.trim().isEmpty) {
      return;
    }
    if (detail.hasSoftPaywall && !ref.read(authProvider).isLoggedIn) return;
    unawaited(_autoSaveInlineOffline(detail.contentHtml));
  }

  Future<void> _autoSaveInlineOffline(String html) async {
    if (widget.initialDetailOverride != null || html.trim().isEmpty) return;
    try {
      final db = ref.read(appDatabaseProvider);
      final existing = await db.getOfflineWork(widget.slug);
      if (existing != null && existing.contentHtml.trim().isNotEmpty) return;
      final sync = ref.read(readerSyncServiceProvider);
      if (await sync.isOfflineAutoOptedOut(widget.slug)) return;
      final detail = _detail;
      final summary = _resolveSummary();
      await sync.saveForOffline(
            slug: widget.slug,
            title: detail?.title ?? summary?.title ?? widget.slug,
            author: detail?.authorsPlain.isNotEmpty == true
                ? detail!.authorsPlain
                : (detail?.author ?? summary?.author ?? ''),
            translator: detail?.translator ?? summary?.translator ?? '',
            cover: detail?.cover ?? summary?.cover ?? '',
            category: detail?.category ?? summary?.category ?? '',
            isPremium: detail?.isPremium ?? summary?.isPremium ?? false,
            html: html,
            detail: detail,
          );
      ref.invalidate(librarySnapshotProvider);
    } catch (_) {}
  }

  void _maybeScrollToComments() {
    if (!widget.scrollToComments || _didScrollToComments || !mounted) return;
    _didScrollToComments = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _commentsSectionKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.08,
      );
    });
  }

  void _syncInlineTimeTracker() {
    if (widget.initialDetailOverride != null) {
      _inlineTimeTracker?.dispose();
      _inlineTimeTracker = null;
      return;
    }
    final detail = _detail;
    final summary = _resolveSummary();
    final cat = detail?.category ?? summary?.category ?? '';
    final effectiveReaderEnabled = !isAsbNoReaderCategory(cat) &&
        (detail?.isReaderEnabled ?? summary?.isReaderEnabled ?? true);
    final isPremium = detail?.isPremium ?? summary?.isPremium ?? false;
    final isFlashSingle = cat.toLowerCase().trim() == 'flash-fiction/single';
    final loggedIn = ref.read(authProvider).isLoggedIn;
    final isSoftPaywalled = detail != null &&
        detail.hasSoftPaywall &&
        !isPremium &&
        !loggedIn &&
        !isFlashSingle;
    final unlocked = !isPremium || _ownership.owned;
    final inlineBody = _unlockedInlineHtml ??
        ((detail?.contentHtml.isNotEmpty == true)
            ? detail!.contentHtml
            : ((detail?.teaserHtml.isNotEmpty == true)
                ? detail!.teaserHtml
                : (detail?.introHtml ?? '')));
    final shouldKeepAwake = !effectiveReaderEnabled &&
        unlocked &&
        !isSoftPaywalled &&
        inlineBody.trim().isNotEmpty;
    _inlineReadableActive = shouldKeepAwake;
    if (shouldKeepAwake) {
      _inlineKeepAwake.touch();
    } else {
      _inlineKeepAwake.pause();
    }
    final shouldTrack = shouldKeepAwake && loggedIn;
    if (shouldTrack) {
      _inlineTimeTracker ??= ReadingTimeTracker(
        slug: widget.slug,
        onFlushed: () {
          if (mounted) ref.invalidate(librarySnapshotProvider);
        },
      )..start();
    } else {
      _inlineTimeTracker?.dispose();
      _inlineTimeTracker = null;
    }
  }

  Future<void> _reloadComments(String workKey) async {
    try {
      final svc = ref.read(engagementServiceProvider);
      final results = await Future.wait<Object?>([
        svc.fetchComments(workKey),
        svc.loadLikedComments(),
      ]);
      final comments = results[0] as List<WorkComment>;
      final likedIds = results[1] as Set<String>;
      if (mounted) {
        setState(() {
          _comments = comments;
          _likedCommentIds
            ..clear()
            ..addAll(likedIds);
        });
      }
    } catch (_) {}
  }

  Future<void> _syncWorkStatus() async {
    try {
      final status =
          await ref.read(libraryServiceProvider).getWorkStatus(widget.slug);
      if (!mounted) return;
      setState(() {
        _isCompleted = status.isCompleted;
        _inWant = status.inWant;
        _inNamedShelf = status.inCustomShelf;
      });
    } catch (_) {}
  }

  Future<void> _openReader(WorkSummary? summary) async {
    await context.push('/reader/${widget.slug}', extra: summary);
    if (!mounted) return;
    ref.invalidate(librarySnapshotProvider);
    ref.invalidate(continueReadingProvider);
    await _syncWorkStatus();
  }

  Future<void> _toggleReadCompleted() async {
    if (_readBusy) return;
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
      await _loadAll();
    }
    if (!mounted) return;
    final isPremium =
        _detail?.isPremium ?? widget.initialWork?.isPremium ?? false;
    final prevDone = _isCompleted;
    final prevWant = _inWant;
    final nextDone = !prevDone;
    if (isPremium && !_ownership.owned && nextDone) {
      showAsbToast(
        context,
        'ابتدا نسخه‌ی کامل این اثر را تهیه کنید.',
        duration: const Duration(seconds: 2),
      );
      return;
    }
    setState(() {
      _readBusy = true;
      _isCompleted = nextDone;
      if (nextDone) {
        _inWant = false;
        _isSavedInLibrary = true;
      }
    });
    try {
      await ref
          .read(libraryServiceProvider)
          .toggleWorkFinished(slug: widget.slug, finished: nextDone);
      if (nextDone && _inlineTimeTracker != null) {
        unawaited(_inlineTimeTracker!.markFinished());
      }
      ref.invalidate(librarySnapshotProvider);
      ref.invalidate(continueReadingProvider);
      if (mounted) {
        showAsbToast(
          context,
          nextDone ? 'در مطالعه‌شده‌ها ثبت شد.' : 'از مطالعه‌شده‌ها حذف شد.',
          duration: const Duration(seconds: 2),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCompleted = prevDone;
          _inWant = prevWant;
        });
        showAsbToast(context, 'انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _readBusy = false);
    }
  }

  Future<void> _toggleWantToRead() async {
    if (_wantBusy) return;
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
      await _loadAll();
    }
    if (!mounted) return;
    final prevWant = _inWant;
    final prevDone = _isCompleted;
    final nextWant = !prevWant;
    setState(() {
      _wantBusy = true;
      _inWant = nextWant;
      if (nextWant && _isCompleted) {
        _isCompleted = false;
      }
      if (nextWant) {
        _isSavedInLibrary = true;
      }
    });
    try {
      final lib = ref.read(libraryServiceProvider);
      if (nextWant) {
        if (prevDone) {
          await lib.toggleWorkFinished(slug: widget.slug, finished: false);
        }
        await lib.ensureWorkSavedInLibrary(widget.slug);
      }
      await lib.toggleWorkInShelf(shelfId: kWantShelfId, slug: widget.slug);
      ref.invalidate(librarySnapshotProvider);
      ref.invalidate(continueReadingProvider);
    } catch (_) {
      if (mounted) {
        setState(() {
          _inWant = prevWant;
          _isCompleted = prevDone;
        });
        showAsbToast(context, 'انجام نشد. دوباره تلاش کنید.');
      }
    } finally {
      if (mounted) setState(() => _wantBusy = false);
    }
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
      final lib = ref.read(libraryServiceProvider);
      if (next) {
        await lib.ensureWorkSavedInLibrary(widget.slug);
      } else {
        await lib.removeSavedWorkFromLibrary(widget.slug);
      }
      if (mounted) ref.invalidate(librarySnapshotProvider);
    } catch (_) {}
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
    showAsbToast(
      context,
      next ? 'به کتاب‌خانه‌ی شما افزوده شد.' : 'از کتاب‌خانه‌ی شما برداشته شد.',
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _toggleCommentLike(String workKey, WorkComment comment) async {
    if (_pendingCommentLikes.contains(comment.id)) return;
    _pendingCommentLikes.add(comment.id);
    final svc = ref.read(engagementServiceProvider);
    final already = _likedCommentIds.contains(comment.id);
    final nextLiked = !already;
    final previousLikes = comment.likes;
    final optimisticLikes =
        (previousLikes + (nextLiked ? 1 : -1)).clamp(0, 999999);
    setState(() {
      if (already) {
        _likedCommentIds.remove(comment.id);
      } else {
        _likedCommentIds.add(comment.id);
      }
      _comments = [
        for (final c in _comments)
          if (c.id == comment.id) c.copyWith(likes: optimisticLikes) else c,
      ];
    });
    try {
      final updatedLikes = await svc.likeComment(
        workKey: workKey,
        commentId: comment.id,
        unlike: already,
      );
      if (updatedLikes != null) {
        await svc.setCommentLikedLocally(comment.id, nextLiked);
        if (mounted) {
          setState(() {
            _comments = [
              for (final c in _comments)
                if (c.id == comment.id) c.copyWith(likes: updatedLikes) else c,
            ];
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          if (already) {
            _likedCommentIds.add(comment.id);
          } else {
            _likedCommentIds.remove(comment.id);
          }
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: previousLikes) else c,
          ];
        });
        showAsbToast(
          context,
          'ثبت پسند با خطا روبه‌رو شد. دوباره تلاش کنید.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (already) {
            _likedCommentIds.add(comment.id);
          } else {
            _likedCommentIds.remove(comment.id);
          }
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: previousLikes) else c,
          ];
        });
        showAsbToast(
          context,
          'ثبت پسند با خطا روبه‌رو شد. دوباره تلاش کنید.',
        );
      }
    } finally {
      _pendingCommentLikes.remove(comment.id);
    }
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
    if (_likeInFlight) return;
    _likeInFlight = true;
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
    } finally {
      _likeInFlight = false;
    }
  }

  Future<void> _openComments(
    String workKey,
    String title, {
    String? rootCommentId,
    bool autoFocusReply = false,
  }) async {
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      desktopMaxWidth: 560.0,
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
    final shelves = await lib.loadShelves();
    if (!mounted) return;
    final normSlug = normalizeWorkSlug(widget.slug);
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      desktopMaxWidth: 480.0,
      builder: (ctx) => _StoryShelfPickerSheet(
        slug: normSlug,
        initialShelves: shelves,
        libraryService: lib,
        onShelvesUpdated: (updated) {
          ref.invalidate(librarySnapshotProvider);
          if (!mounted) return;
          setState(() {
            _inNamedShelf = updated.any((s) => s.bookSlugs.contains(normSlug));
            if (_inNamedShelf) _isSavedInLibrary = true;
          });
        },
        onShowToast: (msg) {
          if (!mounted) return;
          showAsbToast(
            context,
            msg,
            duration: const Duration(seconds: 2),
          );
        },
      ),
    );
    await _syncWorkStatus();
  }

  String _canonicalWorkPath() {
    final u = _detail?.url.isNotEmpty == true
        ? _detail!.url
        : (_resolveSummary()?.url ?? '');
    if (u.isEmpty) return '/';
    return u.startsWith('/') ? u : '/$u';
  }

  void _onExternalOwnershipTick() {
    if (!mounted) return;
    ref.invalidate(ownedAccessTypesProvider);
    ref.invalidate(ownedSlugsProvider);
    unawaited(_loadAll());
  }

  Future<void> _loadPendingOrderCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(pendingPaymentCodeKey(widget.slug))?.trim() ?? '';
      final atMs = prefs.getInt(pendingPaymentAtKey(widget.slug)) ?? 0;
      if (code.isEmpty) {
        if (mounted && _pendingOrderCode != null) {
          setState(() {
            _pendingOrderCode = null;
            _pendingOrderNote = null;
          });
        }
        return;
      }
      final ageMs = atMs > 0
          ? (DateTime.now().millisecondsSinceEpoch - atMs)
          : 0;
      if (ageMs > 30 * 60 * 1000) {
        await prefs.remove(pendingPaymentCodeKey(widget.slug));
        await prefs.remove(pendingPaymentAtKey(widget.slug));
        if (mounted && _pendingOrderCode != null) {
          setState(() {
            _pendingOrderCode = null;
            _pendingOrderNote = null;
          });
        }
        return;
      }
      if (mounted && _pendingOrderCode != code) {
        setState(() {
          _pendingOrderCode = code;
          _pendingOrderNote = null;
        });
      }
    } catch (_) {}
  }

  Future<void> _clearPendingOrderReminder() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(kPendingPaymentLastSlugKey) == widget.slug) {
        await prefs.remove(kPendingPaymentLastSlugKey);
      }
      await prefs.remove(pendingPaymentCodeKey(widget.slug));
      await prefs.remove(pendingPaymentAtKey(widget.slug));
    } catch (_) {}
    if (mounted) {
      setState(() {
        _pendingOrderCode = null;
        _pendingOrderNote = null;
      });
    }
  }

  Future<void> _checkPendingOrderInline() async {
    final code = _pendingOrderCode;
    if (code == null || code.isEmpty || _checkingPendingOrder) return;
    setState(() {
      _checkingPendingOrder = true;
      _pendingOrderNote = null;
    });
    final payment = ref.read(paymentServiceProvider);
    var unlocked = false;
    var orderClosed = false;
    String? note;
    try {
      try {
        final res = await payment.verifyPayment(code);
        final status = (res['orderStatus'] ?? '').toString();
        orderClosed = status == 'cancelled' ||
            status == 'failed' ||
            status == 'expired';
        if (res['success'] == true || res['status'] == 'approved') {
          unlocked = true;
        } else {
          note = (res['error'] ??
                  'پرداخت هنوز تأیید نشده است. چند لحظه بعد دوباره بررسی کنید.')
              .toString();
        }
      } catch (_) {
        note = 'بررسی وضعیت پرداخت انجام نشد. اتصال اینترنت را بررسی کنید.';
      }
      if (!unlocked && !orderClosed) {
        try {
          final own = await payment.checkOwnership(widget.slug);
          if (own.owned) unlocked = true;
        } catch (_) {}
      }
      if (unlocked) {
        await _clearPendingOrderReminder();
        ref.invalidate(ownedAccessTypesProvider);
        ref.invalidate(ownedSlugsProvider);
        if (mounted) {
          setState(() {
            _ownership = const OwnershipStatus(owned: true, accessType: 'paid');
          });
          unawaited(_loadAll());
          unawaited(showAsbPurchaseThanksDialog(context));
        }
        return;
      }
      if (orderClosed) {
        await _clearPendingOrderReminder();
        if (mounted) {
          showAsbToast(
            context,
            note ?? 'این پرداخت کامل نشده است.',
            isError: true,
          );
        }
        return;
      }
      if (mounted) {
        setState(() => _pendingOrderNote = note);
      }
    } finally {
      if (mounted) {
        setState(() => _checkingPendingOrder = false);
      }
    }
  }

  Future<void> _openPendingBillingTelegram(String trackingCode) async {
    final user = ref.read(authProvider).user;
    final email = user?.email ?? '';
    final phone = user?.phone ?? '';
    final contactLine = (email.isEmpty && phone.isNotEmpty)
        ? 'شماره‌ی من: $phone'
        : 'ایمیل من: ${email.isNotEmpty ? email : 'نامشخص'}';
    final msg = [
      'سلام. وقت به‌خیر.',
      'پرداخت من با کد پیگیری $trackingCode انجام شده، اما قفل اثر هنوز باز نشده است.',
      contactLine,
      'کد پیگیری من: $trackingCode',
      'لطفاً بررسی بفرمایید.',
      'با تشکر.',
    ].join('\n');
    final uri = Uri.https('t.me', '/asb_pub_billing', {'text': msg});
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openCheckout({
    required String title,
    required int price,
    required int specialPrice,
    required bool hasPaypal,
    double? paypalPrice,
    double? specialPaypalPrice,
    bool? preselectedSpecialTier,
    bool? preselectedEuroLane,
  }) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    showAsbAdaptiveSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => CheckoutSheet(
        slug: widget.slug,
        title: title,
        price: price,
        specialPrice: specialPrice,
        hasPaypal: hasPaypal,
        paypalPrice: paypalPrice,
        specialPaypalPrice: specialPaypalPrice,
        preselectedSpecialTier: preselectedSpecialTier,
        preselectedEuroLane: preselectedEuroLane,
        returnTo: _canonicalWorkPath(),
        onUnlocked: () {
          ref.invalidate(ownedAccessTypesProvider);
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
    String cover = '',
  }) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    final sum = _resolveSummary();
    showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => GiftCheckoutSheet(
        slug: widget.slug,
        title: title,
        price: price,
        specialPrice: _detail?.specialPrice ?? 0,
        author: author,
        translator: translator,
        cover: cover,
        hasPaypal: _detail?.paypal ?? sum?.paypal ?? false,
        paypalPrice: _detail?.paypalPrice ?? sum?.paypalPrice,
        specialPaypalPrice: _detail?.specialPaypalPrice,
        returnTo: _canonicalWorkPath(),
      ),
    );
  }

  Future<void> _openTip(
    String creatorName, {
    String workTitle = '',
    bool? isTranslator,
    int? initialAmount,
  }) async {
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(
        context,
        description:
            'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => TipSheet(
        slug: widget.slug,
        creatorName: creatorName,
        workTitle: workTitle,
        isTranslator: isTranslator,
        initialAmount: initialAmount,
        returnTo: _canonicalWorkPath(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final catalog = ref.watch(catalogProvider);
    final auth = ref.watch(authProvider);
    final normSlug = normalizeWorkSlug(widget.slug);
    ref.listen<AsbAuthState>(authProvider, (prev, next) {
      final userChanged = prev?.user?.id != next.user?.id;
      final signedOut = !next.isLoggedIn && prev?.isLoggedIn == true;
      if (userChanged || signedOut) {
        if (mounted) {
          setState(() {
            _ownership = const OwnershipStatus();
            _unlockedInlineHtml = null;
            _isSavedInLibrary = false;
          });
          _syncScreenSecurity();
        }
      }
      if (userChanged ||
          (prev?.isLoggedIn != next.isLoggedIn && next.isLoggedIn)) {
        if (widget.initialDetailOverride == null) {
          unawaited(_loadAll());
        }
      }
    });
    ref.listen<AsyncValue<Set<String>>>(ownedSlugsProvider, (_, next) {
      final slugs = next.valueOrNull;
      if (auth.isLoggedIn &&
          slugs != null &&
          slugs.contains(normSlug) &&
          !_ownership.owned &&
          mounted) {
        final isAdmin = AsbRoleCache.isKnownAdmin(auth.user?.id);
        setState(() {
          _ownership = OwnershipStatus(
            owned: true,
            accessType: isAdmin ? 'admin' : 'cached',
          );
        });
        _syncScreenSecurity();
      }
    });
    final ownedSlugs = ref.watch(ownedSlugsProvider).valueOrNull;
    if (auth.isLoggedIn &&
        ownedSlugs != null &&
        ownedSlugs.contains(normSlug) &&
        !_ownership.owned) {
      _ownership = OwnershipStatus(
        owned: true,
        accessType:
            AsbRoleCache.isKnownAdmin(auth.user?.id) ? 'admin' : 'cached',
      );
    }
    final summary = _resolveSummary();
    final detail = _detail;

    final title = detail?.title.isNotEmpty == true
        ? detail!.title
        : (summary?.title ?? 'اثر');
    final author = detail?.authorsPlain.isNotEmpty == true
        ? detail!.authorsPlain
        : (detail?.author.isNotEmpty == true
            ? detail!.author
            : (summary?.authorsPlain.isNotEmpty == true
                ? summary!.authorsPlain
                : (summary?.author ?? '')));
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
    final creatorSlugByName = <String, String>{
      for (final c in catalog.creators)
        if (c.name.trim().isNotEmpty && c.slug.trim().isNotEmpty)
          c.name.trim(): c.slug.trim(),
    };
    final coAuthorNames = (detail?.authorList.length ?? 0) > 1
        ? detail!.authorList
        : ((summary?.authorList.length ?? 0) > 1
            ? summary!.authorList
            : const <String>[]);
    final authorLinks = [
      for (final name in coAuthorNames)
        (name: name, slug: creatorSlugByName[name.trim()]),
    ];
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
    final customLandingUrl = detail?.customLandingUrl.isNotEmpty == true
        ? detail!.customLandingUrl
        : (summary?.customLandingUrl ?? '');
    if (!widget.bypassCustomLanding &&
        !widget.scrollToComments &&
        AsbLandingUrlPolicy.isTrustedUrl(customLandingUrl)) {
      return CustomLandingScreen(
        args: AsbCustomLandingArgs(
          url: customLandingUrl,
          title: title,
          fallbackRoute: '/work/${Uri.encodeComponent(widget.slug)}',
          slug: widget.slug,
          price: price,
          specialPrice: specialPrice,
          hasPaypal: detail?.paypal ?? summary?.paypal ?? false,
          paypalPrice: detail?.paypalPrice ?? summary?.paypalPrice,
          specialPaypalPrice: detail?.specialPaypalPrice,
          isPreorder: isUpcoming,
          releaseIso: detail?.releaseIso ?? summary?.releaseIso ?? '',
        ),
        onShowStandardView: () => context.pushReplacement(
          '/work/${Uri.encodeComponent(widget.slug)}?standard=1',
        ),
      );
    }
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
    final isFlashSingle =
        category.toLowerCase().trim() == 'flash-fiction/single';
    final isSoftPaywalled = detail != null &&
        detail.hasSoftPaywall &&
        !isPremium &&
        !auth.isLoggedIn &&
        !isFlashSingle;
    final parsedInlineDoc = !effectiveReaderEnabled && inlineHtmlSource.isNotEmpty
        ? ReaderHtmlParser.parse(
            inlineHtmlSource,
            isSampleLocked: isPremium && !_ownership.owned,
            stopAtSoftPaywall: isSoftPaywalled,
          )
        : null;
    final canAnnotateInline = !effectiveReaderEnabled &&
        parsedInlineDoc != null &&
        parsedInlineDoc.blocks.isNotEmpty;
    _activeInlineDoc = parsedInlineDoc;
    _activeInlineIsPremium = isPremium;
    _activeInlineCanAnnotate = canAnnotateInline;
    final inlineReaderTheme = Theme.of(context).brightness == Brightness.dark
        ? ReaderThemeKind.dark
        : ReaderThemeKind.light;
    final inlineTopInset = MediaQuery.paddingOf(context).top;
    final inlineBottomInset = MediaQuery.paddingOf(context).bottom;

    if (summary == null && detail == null) {
      return Scaffold(
        appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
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
    final coverArtWidget = _HoverableCoverTap(
      onTap: coverUrl.isNotEmpty
          ? () => _showCoverLightbox(context, coverUrl, title)
          : null,
      radius: 6,
      child: SizedBox(
        width: isWideIdentity ? 176 : 165,
        child: AsbRoundedFrame(
          radius: 6,
          border: Border.all(color: palette.border),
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
      ),
    );
    final actionCircleRow = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CircleActionIcon(
          svgIcon: AsbIcons.libraryBooks,
          tooltip: _isSavedInLibrary ? 'در کتاب‌خانه' : 'افزودن به کتاب‌خانه',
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
            author: author,
            translator: translator,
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
              cover: coverUrl,
            ),
          ),
        ],
      ],
    );

    return Scaffold(
      appBar: asbAdaptiveWordmarkHeader(context, showBack: true),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_inlineSelection != null) {
              _clearInlineSelection();
            } else if (_activeInlineNote != null) {
              setState(() => _activeInlineNote = null);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyC, control: true): () {
            final doc = _activeInlineDoc;
            final sel = _inlineSelection;
            if (doc != null &&
                sel != null &&
                !sel.isEmpty &&
                !_activeInlineIsPremium) {
              final text = _extractInlineSelectionText(sel, doc);
              if (text.isNotEmpty) {
                Clipboard.setData(ClipboardData(text: text));
                showAsbToast(context, 'متن کپی شد.', duration: const Duration(milliseconds: 1400));
              }
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () {
            final doc = _activeInlineDoc;
            final sel = _inlineSelection;
            if (doc != null &&
                sel != null &&
                !sel.isEmpty &&
                !_activeInlineIsPremium) {
              final text = _extractInlineSelectionText(sel, doc);
              if (text.isNotEmpty) {
                Clipboard.setData(ClipboardData(text: text));
                showAsbToast(context, 'متن کپی شد.', duration: const Duration(milliseconds: 1400));
              }
            }
          },
        },
        child: Focus(
          focusNode: _inlineFocusNode,
          autofocus: isDesktopNative,
          onKeyEvent: _handleInlineKeyEvent,
          child: Stack(
            key: _inlineStackKey,
            children: [
              AsbPullToRefresh(
        onRefresh: () async {
          ref.invalidate(ownedAccessTypesProvider);
          ref.invalidate(ownedSlugsProvider);
          await _loadAll();
        },
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            if (_inlineReadableActive) _inlineKeepAwake.touch();
            _handleInlineMouseDown(event);
          },
          onPointerMove: _handleInlineMouseMove,
          onPointerUp: _handleInlineMouseEnd,
          onPointerCancel: _handleInlineMouseEnd,
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              if (_footnotePopover.isOpen) _footnotePopover.dismiss();
              _inlineTimeTracker?.touch();
              if (_inlineReadableActive) _inlineKeepAwake.touch();
              return false;
            },
            child: SingleChildScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                asbCenteredHorizontalPadding(
                  MediaQuery.sizeOf(context).width,
                  maxWidth: isMagazine ? 760 : 640,
                ),
                asbPageTopPadding(context, mobile: 16, desktop: 36),
                asbCenteredHorizontalPadding(
                  MediaQuery.sizeOf(context).width,
                  maxWidth: isMagazine ? 760 : 640,
                ),
                AsbSpacing.screenBottomClearance,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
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

                      final glassInner = Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 18 : 22,
                          vertical: isCompact ? 16 : 18,
                        ),
                        decoration: BoxDecoration(
                          color: isDesktopNative
                              ? palette.surface.withValues(alpha: 0.94)
                              : palette.glassBg,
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
                                AsbTitleWithNote(
                                  title: title,
                                  titleNote: !effectiveReaderEnabled
                                      ? (detail?.titleNote ?? '')
                                      : '',
                                  isActive:
                                      _activeInlineFootnoteId == 'fn-title',
                                  activeColor: palette.textPrimary,
                                  onTapNote: !effectiveReaderEnabled
                                      ? (starCtx) => _openTitleNotePopover(
                                            starCtx,
                                            detail?.titleNote ?? '',
                                            parsedInlineDoc,
                                            readerTheme: inlineReaderTheme,
                                          )
                                      : null,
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
                                    multiLinks: authorLinks,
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
                          );
                      final glassCard = RepaintBoundary(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: isDesktopNative
                              ? glassInner
                              : BackdropFilter(
                                  filter:
                                      ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                                  child: glassInner,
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
                        Material(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => _toggleLike(workKey),
                            borderRadius: BorderRadius.circular(999),
                            hoverColor: palette.accentHover
                                .withValues(alpha: 0.08),
                            child: Container(
                              height: 36,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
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
                        ),
                      ];

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (heroImageUrl.isNotEmpty)
                            Stack(
                              children: [
                                _HoverableCoverTap(
                                  onTap: () => _showCoverLightbox(
                                    context,
                                    heroImageUrl,
                                    title,
                                  ),
                                  radius: 18,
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
                                      _HoverTextLink(
                                        text: detail.seriesOrder != null
                                            ? '${detail.series} · شماره‌ی ${PersianUtils.toPersianDigits(detail.seriesOrder!)}'
                                            : detail.series,
                                        baseStyle: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 12,
                                          color: palette.textSecondary,
                                        ),
                                        onTap: () => context.push(
                                          '/series/${detail.seriesSlug}',
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 6),
                                    AsbTitleWithNote(
                                      title: title,
                                      titleNote: !effectiveReaderEnabled
                                          ? (detail?.titleNote ?? '')
                                          : '',
                                      isActive:
                                          _activeInlineFootnoteId == 'fn-title',
                                      activeColor: palette.textPrimary,
                                      onTapNote: !effectiveReaderEnabled
                                          ? (starCtx) => _openTitleNotePopover(
                                                starCtx,
                                                detail?.titleNote ?? '',
                                                parsedInlineDoc,
                                                readerTheme: inlineReaderTheme,
                                              )
                                          : null,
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
                                        multiLinks: authorLinks,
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
                                _HoverTextLink(
                                  text: detail.seriesOrder != null
                                      ? '${detail.series} · شماره‌ی ${PersianUtils.toPersianDigits(detail.seriesOrder!)}'
                                      : detail.series,
                                  textAlign: TextAlign.center,
                                  baseStyle: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 12,
                                    color: palette.textSecondary,
                                  ),
                                  onTap: () => context.push(
                                    '/series/${detail.seriesSlug}',
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                              AsbTitleWithNote(
                                title: title,
                                titleNote: !effectiveReaderEnabled
                                    ? (detail?.titleNote ?? '')
                                    : '',
                                textAlign: TextAlign.center,
                                isActive: _activeInlineFootnoteId == 'fn-title',
                                activeColor: palette.textPrimary,
                                onTapNote: !effectiveReaderEnabled
                                    ? (starCtx) => _openTitleNotePopover(
                                          starCtx,
                                          detail?.titleNote ?? '',
                                          parsedInlineDoc,
                                          readerTheme: inlineReaderTheme,
                                        )
                                    : null,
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
                                  multiLinks: authorLinks,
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
                    : 'پیش‌فروش ویژه · به زودی منتشر می‌شود',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: AsbColors.ochre,
                  fontWeight: FontWeight.w600,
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

          if (detail != null && detail.landingBlocks.isNotEmpty) ...[
            const SizedBox(height: 18),
            AsbLandingBlocksView(
              blocks: detail.landingBlocks,
              workTitle: title,
              defaultReleaseIso: detail.releaseIso,
              onAction: (action) {
                switch (action.action) {
                  case 'buy':
                  case 'preorder':
                    _openCheckout(
                      title: title,
                      price: price,
                      specialPrice: specialPrice,
                      hasPaypal: detail.paypal,
                      paypalPrice: detail.paypalPrice,
                      specialPaypalPrice: detail.specialPaypalPrice,
                    );
                    break;
                  case 'read':
                    final s =
                        action.slug.isNotEmpty ? action.slug : widget.slug;
                    context.push('/reader/${Uri.encodeComponent(s)}');
                    break;
                  case 'open_work':
                    if (action.slug.isNotEmpty) {
                      context.push(
                        '/work/${Uri.encodeComponent(action.slug)}',
                      );
                    }
                    break;
                  case 'open_series':
                    if (action.slug.isNotEmpty) {
                      context.push(
                        '/series/${Uri.encodeComponent(action.slug)}',
                      );
                    }
                    break;
                  case 'open_url':
                    final uri = Uri.tryParse(action.url);
                    if (uri != null &&
                        (uri.scheme == 'https' || uri.scheme == 'http')) {
                      unawaited(
                        launchUrl(uri, mode: LaunchMode.externalApplication),
                      );
                    }
                    break;
                }
              },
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
                          mouseCursor: SystemMouseCursors.click,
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
                          svgIcon: AsbIcons.libTileRead,
                          label: _isCompleted
                              ? 'مطالعه کرده‌ام'
                              : 'مطالعه کرده‌اید؟',
                          active: _isCompleted,
                          onTap: _toggleReadCompleted,
                        ),
                        VerticalDivider(width: 1, color: palette.border),
                        _StatusBarCell(
                          flex: 13,
                          svgIcon: AsbIcons.bookmarkPlus,
                          label: 'می‌خواهم مطالعه کنم',
                          active: _inWant,
                          onTap: _toggleWantToRead,
                        ),
                        VerticalDivider(width: 1, color: palette.border),
                        _StatusBarCell(
                          flex: 10,
                          svgIcon: AsbIcons.shelfBooks,
                          label: _inNamedShelf
                              ? 'در قفسه‌های من'
                              : 'افزودن به قفسه',
                          active: _inNamedShelf,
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
                      svgIcon: AsbIcons.libTileRead,
                      label: _isCompleted
                          ? 'مطالعه کرده‌ام'
                          : 'مطالعه کرده‌اید؟',
                      active: _isCompleted,
                      onTap: _toggleReadCompleted,
                    ),
                    VerticalDivider(width: 1, color: palette.border),
                    _StatusBarCell(
                      flex: 13,
                      svgIcon: AsbIcons.bookmarkPlus,
                      label: 'می‌خواهم مطالعه کنم',
                      active: _inWant,
                      onTap: _toggleWantToRead,
                    ),
                    VerticalDivider(width: 1, color: palette.border),
                    _StatusBarCell(
                      flex: 10,
                      svgIcon: AsbIcons.shelfBooks,
                      label: _inNamedShelf
                          ? 'در قفسه‌های من'
                          : 'افزودن به قفسه',
                      active: _inNamedShelf,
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
                    specialPaypalPrice: detail?.specialPaypalPrice,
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
            else if (isPremium &&
                !_ownership.owned &&
                ref.watch(homeSpotlightProvider).valueOrNull?.freeWeek != null &&
                ref.watch(homeSpotlightProvider).valueOrNull!.freeWeek!.slug ==
                    normalizeWorkSlug(widget.slug) &&
                !ref
                    .watch(homeSpotlightProvider)
                    .valueOrNull!
                    .freeWeek!
                    .isExpiredAt(DateTime.now())) ...[
              _buildFreeWeekClaimBox(
                palette,
                ref.watch(homeSpotlightProvider).valueOrNull!.freeWeek!,
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => _openReader(summary),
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
              if (_pendingOrderCode != null && _pendingOrderCode!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AsbColors.ochre.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'پرداخت در انتظار بررسی',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'بستن یادآوری',
                            onPressed: _clearPendingOrderReminder,
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            icon: AsbSvgIcon(
                              AsbIcons.close,
                              size: 14,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          _pendingOrderCode!,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.4,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      if (_pendingOrderNote != null &&
                          _pendingOrderNote!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          _pendingOrderNote!,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            height: 1.6,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: _checkingPendingOrder
                                ? null
                                : _checkPendingOrderInline,
                            style: FilledButton.styleFrom(
                              backgroundColor: AsbColors.ochre,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: _checkingPendingOrder
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'بررسی پرداخت',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                          if (_pendingOrderNote != null)
                            TextButton(
                              onPressed: () => _openPendingBillingTelegram(
                                _pendingOrderCode!,
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'پشتیبانی تلگرام',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AsbColors.ochre,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ] else if (!auth.isLoggedIn)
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
                        ? 'برای مطالعه‌ی نمونه و خرید وارد شوید یا ثبت‌نام کنید.'
                        : 'برای مطالعه‌ی رایگان وارد شوید یا ثبت‌نام کنید.',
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
                    specialPaypalPrice: detail?.specialPaypalPrice,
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
                  onPressed: () => _openReader(summary),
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
              if (_pendingOrderCode != null && _pendingOrderCode!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AsbColors.ochre.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'پرداخت در انتظار بررسی',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12.6,
                                fontWeight: FontWeight.w600,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'بستن یادآوری',
                            onPressed: _clearPendingOrderReminder,
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 26,
                              minHeight: 26,
                            ),
                            icon: AsbSvgIcon(
                              AsbIcons.close,
                              size: 14,
                              color: palette.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          _pendingOrderCode!,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.4,
                            color: palette.textSecondary,
                          ),
                        ),
                      ),
                      if (_pendingOrderNote != null &&
                          _pendingOrderNote!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          _pendingOrderNote!,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 11.8,
                            height: 1.6,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton(
                            onPressed: _checkingPendingOrder
                                ? null
                                : _checkPendingOrderInline,
                            style: FilledButton.styleFrom(
                              backgroundColor: AsbColors.ochre,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: _checkingPendingOrder
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'بررسی پرداخت',
                                    style: TextStyle(
                                      fontFamily: AsbFonts.ui,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                          if (_pendingOrderNote != null)
                            TextButton(
                              onPressed: () => _openPendingBillingTelegram(
                                _pendingOrderCode!,
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'پشتیبانی تلگرام',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AsbColors.ochre,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ] else
              SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton.icon(
                  onPressed: () => _openReader(summary),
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
                Builder(
                  builder: (context) {
                    final isCompactInline =
                        MediaQuery.sizeOf(context).width <= 600;
                    final inlinePaywallCard = (isPremium &&
                            !_ownership.owned &&
                            !isUpcoming)
                        ? Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: _buildInlinePaywallCard(
                              palette: palette,
                              isMagazine: isMagazine,
                              detail: detail,
                              price: price,
                              specialPrice: specialPrice,
                              title: title,
                              auth: auth,
                            ),
                          )
                        : null;
                    return Container(
                      width: double.infinity,
                      padding: isCompactInline
                          ? const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 20,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 26,
                            ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius:
                            BorderRadius.circular(AsbSpacing.radiusLg),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _InlineWorkProseBody(
                                    doc: parsedInlineDoc,
                                    isMagazine: true,
                                    widgetBeforeFootnotes: inlinePaywallCard,
                                    popoverController: _footnotePopover,
                                    footnotesSectionKey:
                                        _inlineFootnotesSectionKey,
                                    readerTheme: inlineReaderTheme,
                                    canAnnotate: canAnnotateInline,
                                    highlights: _inlineHighlights,
                                    notes: _inlineNotes,
                                    bookmarks: _inlineBookmarks,
                                    leavingBookmarkIds:
                                        _leavingInlineBookmarkIds,
                                    selection: _inlineSelection,
                                    activeFootnoteId: _activeInlineFootnoteId,
                                    richTextKeyFor: _inlineRichTextKeyFor,
                                    onTapProse: _handleInlineProseTap,
                                    onLongPressAt: _beginInlineSelectionAt,
                                    onTapHighlight: (h) {
                                      if (_inlineSelectionClearCooldown) return;
                                      unawaited(_removeInlineHighlight(h));
                                    },
                                    onTapNote: (note) {
                                      if (_inlineSelectionClearCooldown) return;
                                      _footnotePopover.dismiss();
                                      setState(() {
                                        _activeInlineFootnoteId = null;
                                        _activeInlineNote = note;
                                      });
                                    },
                                    onTapBookmarkRibbon: (pid) =>
                                        unawaited(_removeInlineBookmark(pid)),
                                    onImageTap: (url, alt) =>
                                        _showCoverLightbox(
                                      context,
                                      url,
                                      alt.isNotEmpty ? alt : title,
                                    ),
                                  ),
                                  if (isSoftPaywalled) ...[
                                    _buildSoftPaywallBox(palette),
                                  ] else if (!isPremium || _ownership.owned) ...[
                                    const SizedBox(height: 18),
                                    const _StoryEndMark(),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (!isSoftPaywalled && !isPremium) ...[
                            const SizedBox(height: 22),
                            AsbSupportBox(
                              title: title,
                              creatorName:
                                  translator.isNotEmpty ? translator : author,
                              onOpenTip: (amount) => _openTip(
                                translator.isNotEmpty ? translator : author,
                                workTitle: title,
                                isTranslator: translator.isNotEmpty,
                                initialAmount: amount,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                )
              else
                Builder(
                  builder: (context) {
                    final isCompactInline =
                        MediaQuery.sizeOf(context).width <= 600;
                    return Container(
                      width: double.infinity,
                      padding: isCompactInline
                          ? const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 20,
                            )
                          : const EdgeInsets.symmetric(
                              horizontal: 28,
                              vertical: 26,
                            ),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius:
                            BorderRadius.circular(AsbSpacing.radiusLg),
                        border: Border.all(color: palette.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 680),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _InlineWorkProseBody(
                                    doc: parsedInlineDoc,
                                    widgetBeforeFootnotes: (isPremium &&
                                            !_ownership.owned &&
                                            !isUpcoming)
                                        ? Padding(
                                            padding:
                                                const EdgeInsets.only(top: 24),
                                            child: _buildInlinePaywallCard(
                                              palette: palette,
                                              isMagazine: isMagazine,
                                              detail: detail,
                                              price: price,
                                              specialPrice: specialPrice,
                                              title: title,
                                              auth: auth,
                                            ),
                                          )
                                        : null,
                                    popoverController: _footnotePopover,
                                    footnotesSectionKey:
                                        _inlineFootnotesSectionKey,
                                    readerTheme: inlineReaderTheme,
                                    canAnnotate: canAnnotateInline,
                                    highlights: _inlineHighlights,
                                    notes: _inlineNotes,
                                    bookmarks: _inlineBookmarks,
                                    leavingBookmarkIds:
                                        _leavingInlineBookmarkIds,
                                    selection: _inlineSelection,
                                    activeFootnoteId: _activeInlineFootnoteId,
                                    richTextKeyFor: _inlineRichTextKeyFor,
                                    onTapProse: _handleInlineProseTap,
                                    onLongPressAt: _beginInlineSelectionAt,
                                    onTapHighlight: (h) {
                                      if (_inlineSelectionClearCooldown) return;
                                      unawaited(_removeInlineHighlight(h));
                                    },
                                    onTapNote: (note) {
                                      if (_inlineSelectionClearCooldown) return;
                                      _footnotePopover.dismiss();
                                      setState(() {
                                        _activeInlineFootnoteId = null;
                                        _activeInlineNote = note;
                                      });
                                    },
                                    onTapBookmarkRibbon: (pid) =>
                                        unawaited(_removeInlineBookmark(pid)),
                                    onImageTap: (url, alt) =>
                                        _showCoverLightbox(
                                      context,
                                      url,
                                      alt.isNotEmpty ? alt : title,
                                    ),
                                  ),
                                  if (isSoftPaywalled) ...[
                                    _buildSoftPaywallBox(palette),
                                  ] else if (!isPremium || _ownership.owned) ...[
                                    const SizedBox(height: 18),
                                    const _StoryEndMark(),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (!isSoftPaywalled && !isPremium) ...[
                            const SizedBox(height: 22),
                            AsbSupportBox(
                              title: title,
                              creatorName:
                                  translator.isNotEmpty ? translator : author,
                              onOpenTip: (amount) => _openTip(
                                translator.isNotEmpty ? translator : author,
                                workTitle: title,
                                isTranslator: translator.isNotEmpty,
                                initialAmount: amount,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                )
            else if (detail == null)
              _InlineLoadingPlaceholder(palette: palette),
            if (parsedInlineDoc == null &&
                isPremium &&
                !_ownership.owned &&
                !isUpcoming) ...[
              const SizedBox(height: 24),
              _buildInlinePaywallCard(
                palette: palette,
                isMagazine: isMagazine,
                detail: detail,
                price: price,
                specialPrice: specialPrice,
                title: title,
                auth: auth,
              ),
            ],
          ],

          // Tags (tappable pill chips)
          if (detail != null && detail.tags.isNotEmpty) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in detail.tags)
                  Material(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      mouseCursor: SystemMouseCursors.click,
                      onTap: () => showAsbTagWorksSheet(
                        context,
                        ref,
                        tag: tag,
                        allBooks: catalog.books,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      hoverColor: AsbColors.ochre.withValues(alpha: 0.09),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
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
            key: _commentsSectionKey,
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
                      mouseCursor: SystemMouseCursors.click,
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
                          contextMenuBuilder: buildAsbTextContextMenu,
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
                          contextMenuBuilder: buildAsbTextContextMenu,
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
                      'هنوز دیدگاهی برای این اثر ثبت نشده‌است. اولین دیدگاه را بنویسید!',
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
                    Builder(
                      builder: (_) {
                        final rootId = topLevelComments[i].id;
                        final descendants = <WorkComment>[];
                        final visited = <String>{rootId};
                        var frontier = <String>{rootId};
                        while (frontier.isNotEmpty) {
                          final next = <String>{};
                          for (final c in _comments) {
                            if (c.parentId != null &&
                                frontier.contains(c.parentId) &&
                                visited.add(c.id)) {
                              descendants.add(c);
                              next.add(c.id);
                            }
                          }
                          frontier = next;
                        }
                        final official = descendants
                            .map((c) => c.roleCopy?.chipLabel)
                            .whereType<String>()
                            .firstOrNull;
                        return _InlineCommentCard(
                          comment: topLevelComments[i],
                          liked: _likedCommentIds.contains(rootId),
                          replyCount: descendants.length,
                          officialChipLabel: official,
                          onTapCard: () => _openComments(
                            workKey,
                            title,
                            rootCommentId: rootId,
                          ),
                          onLikeTap: () =>
                              _toggleCommentLike(workKey, topLevelComments[i]),
                          onReplyTap: () => _openComments(
                            workKey,
                            title,
                            rootCommentId: rootId,
                            autoFocusReply: true,
                          ),
                        );
                      },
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
                        mouseCursor: SystemMouseCursors.click,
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
        ),
      ),
              ..._buildInlineSelectionOverlay(
                topInset: inlineTopInset,
                title: title,
                author: author,
                translator: translator,
                editor: detail?.editor ?? '',
                canonicalUrl: shareUrl,
                isPremium: isPremium,
                isUpcoming: detail?.isUpcoming ?? false,
                readingTimeMinutes: detail?.readingTime ?? 0,
                readingTimeText: detail?.readingTimeText ?? '',
              ),
              if (_activeInlineNote != null)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: inlineBottomInset + 20,
                  child: Center(
                    child: ReaderNoteFloatingCard(
                      note: _activeInlineNote!,
                      theme: inlineReaderTheme,
                      onEdit: () => unawaited(
                        _openInlineNoteEditor(existing: _activeInlineNote!),
                      ),
                      onDelete: () => unawaited(
                        _confirmAndDeleteInlineNote(_activeInlineNote!),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFreeWeekClaimBox(AsbPalette palette, FreeWeekOffer fw) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final green = isDark ? AsbColors.badgeFreeDark : AsbColors.badgeFreeLight;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: green.withValues(alpha: 0.30)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (fw.price > 0) ...[
                Text(
                  PersianUtils.formatToman(fw.price),
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    color: palette.textSecondary,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Text(
                'رایگان (هدیه‌ی این هفته)',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: green,
                ),
              ),
            ],
          ),
          if (fw.expiresAt != null) ...[
            const SizedBox(height: 8),
            AsbFreeWeekCountdownPill(expiresAt: fw.expiresAt),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: () async {
                final ok = await claimFreeWeekWithAuth(context, ref, fw.slug);
                if (ok && mounted) {
                  await _loadAll();
                }
              },
              icon: const AsbSvgIcon(
                AsbIcons.gift,
                size: 18,
                color: Colors.white,
              ),
              label: const Text(
                'دریافت رایگان',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.badgeFreeLight,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openTitleNotePopover(
    BuildContext anchorCtx,
    String titleNote,
    ParsedReaderDocument? doc, {
    required ReaderThemeKind readerTheme,
  }) {
    final trimmed = titleNote.trim();
    if (trimmed.isEmpty) return;
    ReaderFootnote? existing;
    if (doc != null) {
      for (final f in doc.footnotes) {
        if (f.isTitleNote) {
          existing = f;
          break;
        }
      }
    }
    final note = existing ?? ReaderHtmlParser.parseTitleNote(trimmed);
    final totalCount =
        (doc != null && doc.footnotes.isNotEmpty) ? doc.footnotes.length : 1;
    final numberedCount =
        doc?.footnotes.where((f) => !f.isTitleNote).length ?? 0;
    final canOpenIndex = doc != null && doc.footnotes.length >= 2;
    setState(() {
      _activeInlineNote = null;
      _activeInlineFootnoteId =
          _activeInlineFootnoteId == note.id && _footnotePopover.isOpen
              ? null
              : note.id;
    });
    _footnotePopover.toggle(
      context: context,
      anchorContext: anchorCtx,
      note: note,
      totalCount: totalCount,
      numberedCount: numberedCount,
      readerTheme: readerTheme,
      onOpenIndex: canOpenIndex
          ? () {
              final targetCtx = _inlineFootnotesSectionKey.currentContext;
              if (targetCtx == null) return;
              Scrollable.ensureVisible(
                targetCtx,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                alignment: 0.1,
              );
            }
          : null,
      onDismissed: () {
        if (mounted &&
            !_disposing &&
            _activeInlineFootnoteId == note.id) {
          setState(() => _activeInlineFootnoteId = null);
        }
      },
    );
  }

  Widget _buildInlinePaywallCard({
    required AsbPalette palette,
    required bool isMagazine,
    required WorkDetail? detail,
    required int price,
    required int specialPrice,
    required String title,
    required AsbAuthState auth,
  }) {
    return Container(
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
          if (!isMagazine) ...[
            const SizedBox(height: 10),
            Text(
              'برای خواندن ادامه‌ی این مطلب نسخه‌ی کامل را تهیه کنید.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: 14,
                color: palette.textSecondary,
                height: 1.85,
              ),
            ),
          ],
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
          ] else if (isMagazine &&
              (specialPrice > price ||
                  ((detail?.paypal ?? false) &&
                      (detail?.paypalPrice ?? 0) > 0))) ...[
            AsbPaywallTierPicker(
              price: price,
              specialPrice: specialPrice,
              hasPaypal: detail?.paypal ?? false,
              paypalPrice: detail?.paypalPrice,
              specialPaypalPrice: detail?.specialPaypalPrice,
              selectedSpecial: _paywallSpecialTier,
              selectedEuro: _paywallEuroLane,
              onChanged: ({required special, required euro}) {
                setState(() {
                  _paywallSpecialTier = special;
                  _paywallEuroLane = euro;
                });
              },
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
          if (!auth.isLoggedIn)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final ok = await showAsbAuthModal(context);
                  if (ok && mounted) {
                    await _loadAll();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'برای پرداخت و مطالعه‌ی متن کامل اثر وارد شوید یا ثبت‌نام کنید.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ),
            )
          else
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
                  specialPaypalPrice: detail?.specialPaypalPrice,
                  preselectedSpecialTier:
                      (isMagazine && specialPrice > price)
                          ? _paywallSpecialTier
                          : null,
                  preselectedEuroLane:
                      (isMagazine && (detail?.paypal ?? false))
                          ? _paywallEuroLane
                          : null,
                ),
                icon: const AsbSvgIcon(
                  AsbIcons.unlock,
                  size: 18,
                  color: Colors.white,
                ),
                label: Text(
                  isMagazine
                      ? 'پرداخت'
                      : 'خرید نسخه‌ی کامل (${PersianUtils.formatToman(price)})',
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
    );
  }

  Widget _buildSoftPaywallBox(AsbPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AsbColors.ochre.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AsbColors.ochre.withValues(alpha: 0.12),
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  size: 26,
                  color: AsbColors.ochre,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'برای ادامه‌ی مطالعه لطفاً وارد شوید یا ثبت‌نام کنید.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                height: 1.8,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: () async {
                  final ok = await showAsbAuthModal(context);
                  if (ok && mounted) {
                    await _loadAll();
                  }
                },
                style: FilledButton.styleFrom(
                  backgroundColor: AsbColors.ochre,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'ورود | ثبت‌نام',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HoverTextLink extends StatefulWidget {
  const _HoverTextLink({
    required this.text,
    required this.onTap,
    this.baseStyle,
    this.textAlign,
    this.prefix,
    this.prefixStyle,
  });

  final String text;
  final VoidCallback? onTap;
  final TextStyle? baseStyle;
  final TextAlign? textAlign;
  final String? prefix;
  final TextStyle? prefixStyle;

  @override
  State<_HoverTextLink> createState() => _HoverTextLinkState();
}

class _HoverTextLinkState extends State<_HoverTextLink> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isClickable = widget.onTap != null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hoverColor = isDark ? AsbColors.ochre : AsbColors.ochreHover;
    final effectiveStyle = (widget.baseStyle ?? const TextStyle()).copyWith(
      color: (_hovered && isClickable) ? hoverColor : widget.baseStyle?.color,
      decoration: (_hovered && isClickable) ? TextDecoration.underline : null,
      decorationColor: hoverColor,
    );

    final textWidget = widget.prefix != null
        ? Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: widget.prefix,
                  style: widget.prefixStyle,
                ),
                TextSpan(
                  text: widget.text,
                  style: effectiveStyle,
                ),
              ],
            ),
            textAlign: widget.textAlign,
          )
        : Text(
            widget.text,
            textAlign: widget.textAlign,
            style: effectiveStyle,
          );

    if (!isClickable) return textWidget;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: textWidget,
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
    this.multiLinks = const [],
  });

  final String label;
  final String value;
  final bool centered;
  final VoidCallback? onTap;
  final List<({String name, String? slug})> multiLinks;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final labelStyle = TextStyle(
      fontFamily: AsbFonts.ui,
      fontSize: 12.96,
      fontWeight: FontWeight.w600,
      color: palette.textPrimary,
    );
    final valueStyle = TextStyle(
      fontFamily: AsbFonts.ui,
      fontSize: 12.96,
      color: palette.textSecondary,
    );
    if (multiLinks.length > 1) {
      final children = <Widget>[
        Text('$label ', style: labelStyle),
      ];
      for (var i = 0; i < multiLinks.length; i++) {
        final item = multiLinks[i];
        final slug = item.slug;
        children.add(
          _HoverTextLink(
            text: item.name,
            baseStyle: valueStyle,
            onTap: (slug != null && slug.isNotEmpty)
                ? () => context.push('/creators/$slug')
                : null,
          ),
        );
        if (i < multiLinks.length - 1) {
          children.add(
            Text(
              i == multiLinks.length - 2 ? ' و ' : '، ',
              style: valueStyle,
            ),
          );
        }
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: _HoverTextLink(
        prefix: '$label ',
        prefixStyle: labelStyle,
        text: value,
        baseStyle: valueStyle,
        textAlign: centered ? TextAlign.center : TextAlign.start,
        onTap: onTap,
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
      child: Material(
        color: bg,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          onLongPress: onLongPress,
          customBorder: const CircleBorder(),
          hoverColor: savedActive
              ? Colors.black.withValues(alpha: 0.12)
              : AsbColors.ochre.withValues(alpha: 0.12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: borderColor),
            ),
            alignment: Alignment.center,
            child: customChild ?? AsbSvgIcon(svgIcon!, size: 18, color: fg),
          ),
        ),
      ),
    );
  }
}

class _StatusBarCell extends StatefulWidget {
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
  State<_StatusBarCell> createState() => _StatusBarCellState();
}

class _StatusBarCellState extends State<_StatusBarCell> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = widget.active
        ? (isDark ? AsbColors.badgePaidDark : palette.accentHover)
        : palette.textSecondary;
    return Expanded(
      flex: widget.flex,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            color: widget.active ? palette.badgePaidBg : Colors.transparent,
            alignment: Alignment.center,
            child: AnimatedScale(
              scale: _pressed ? 0.94 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: fg),
                duration: const Duration(milliseconds: 200),
                builder: (context, animatedFg, _) {
                  final effectiveFg = animatedFg ?? fg;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AsbSvgIcon(
                        widget.svgIcon,
                        size: 21,
                        color: effectiveFg,
                      ),
                      const SizedBox(height: 6),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 190),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween<double>(begin: 0.94, end: 1.0)
                                .animate(anim),
                            child: child,
                          ),
                        ),
                        child: Text(
                          widget.label,
                          key: ValueKey<String>(widget.label),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 12,
                            fontWeight: widget.active
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: effectiveFg,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 1:1 Story page `#shelf-sheet-overlay` bottom sheet (`templates/template.html:1454-1491`,
/// `33-read-state.js:199-413`) supporting inline `+ قفسه‌ی جدید` creation.
class _StoryShelfPickerSheet extends StatefulWidget {
  const _StoryShelfPickerSheet({
    required this.slug,
    required this.initialShelves,
    required this.libraryService,
    required this.onShelvesUpdated,
    required this.onShowToast,
  });

  final String slug;
  final List<ReadingShelf> initialShelves;
  final LibraryService libraryService;
  final ValueChanged<List<ReadingShelf>> onShelvesUpdated;
  final ValueChanged<String> onShowToast;

  @override
  State<_StoryShelfPickerSheet> createState() => _StoryShelfPickerSheetState();
}

class _StoryShelfPickerSheetState extends State<_StoryShelfPickerSheet> {
  late List<ReadingShelf> _shelves;
  final TextEditingController _newCtrl = TextEditingController();
  bool _creatingMode = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _shelves = widget.initialShelves;
    _newCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _newCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleShelf(ReadingShelf shelf) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final hasWork = shelf.bookSlugs.contains(widget.slug);
      final nextSlugs = List<String>.from(shelf.bookSlugs);
      if (hasWork) {
        nextSlugs.remove(widget.slug);
      } else {
        nextSlugs.add(widget.slug);
      }
      final next = [
        for (final s in _shelves)
          if (s.id == shelf.id) s.copyWith(bookSlugs: nextSlugs) else s,
      ];
      setState(() => _shelves = next);
      await widget.libraryService.saveShelves(next);
      if (!hasWork) {
        await widget.libraryService.ensureWorkSavedInLibrary(widget.slug);
      }
      widget.onShelvesUpdated(next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createShelf() async {
    final name = _newCtrl.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final next = await widget.libraryService.createShelfWithWork(
        name,
        widget.slug,
      );
      if (!mounted) return;
      _newCtrl.clear();
      setState(() {
        _shelves = next;
        _creatingMode = false;
      });
      widget.onShelvesUpdated(next);
      widget.onShowToast('قفسه ساخته شد و اثر در آن گذاشته شد.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPad = MediaQuery.paddingOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: palette.border),
          ),
        ),
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          bottomInset + math.max(bottomPad, 20),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'افزودن به قفسه',
                      style: TextStyle(
                        fontFamily: AsbFonts.display,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                  InkWell(
                    mouseCursor: SystemMouseCursors.click,
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(9),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Center(
                        child: AsbSvgIcon(
                          AsbIcons.close,
                          size: 20,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!_creatingMode) ...[
                Text(
                  'قفسه‌های من',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                if (_shelves.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 20,
                    ),
                    decoration: BoxDecoration(
                      color: palette.body,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: palette.border),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'چه نامی روی اولین قفسه‌تان می‌گذارید؟',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.ui,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: palette.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'با قفسه می‌توانید کتاب‌هایتان را تمیز بچینید.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 13,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _shelves.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (ctx, idx) {
                        final shelf = _shelves[idx];
                        final isOn = shelf.bookSlugs.contains(widget.slug);
                        return Material(
                          color: palette.body,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            mouseCursor: SystemMouseCursors.click,
                            onTap: () => _toggleShelf(shelf),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isOn
                                      ? AsbColors.ochre
                                      : palette.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: AnimatedOpacity(
                                      opacity: isOn ? 1.0 : 0.0,
                                      duration:
                                          const Duration(milliseconds: 160),
                                      child: const AsbSvgIcon(
                                        AsbIcons.check,
                                        size: 16,
                                        color: AsbColors.ochre,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      shelf.name,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.primary,
                                        fontSize: 14.5,
                                        color: isOn
                                            ? AsbColors.ochre
                                            : palette.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () {
                    _newCtrl.clear();
                    setState(() => _creatingMode = true);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    side: BorderSide(color: palette.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text(
                    'قفسه‌ی جدید',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  'برای قفسه یک عنوان انتخاب کنید.',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 13.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _newCtrl,
                  contextMenuBuilder: buildAsbTextContextMenu,
                  autofocus: true,
                  maxLength: 60,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _createShelf(),
                  buildCounter: (
                    ctx, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) =>
                      Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${PersianUtils.toPersianDigits(currentLength)} از ${PersianUtils.toPersianDigits(maxLength ?? 60)}',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 11.5,
                        color: palette.textMuted,
                      ),
                    ),
                  ),
                  decoration: InputDecoration(
                    hintText: 'نام قفسه',
                    hintStyle: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 14,
                      color: palette.textMuted.withValues(alpha: 0.48),
                    ),
                    filled: true,
                    fillColor: palette.body,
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
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _newCtrl.text.trim().isEmpty || _busy
                      ? null
                      : _createShelf,
                  style: FilledButton.styleFrom(
                    backgroundColor: AsbColors.ochre,
                    disabledBackgroundColor: palette.border,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: palette.textSecondary,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'ایجاد قفسه',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _creatingMode = false),
                  child: Text(
                    'بازگشت به فهرست قفسه‌ها',
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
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

class _NeighborWorkCard extends StatefulWidget {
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
  State<_NeighborWorkCard> createState() => _NeighborWorkCardState();
}

class _NeighborWorkCardState extends State<_NeighborWorkCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final arrowBtn = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: _hovered ? AsbColors.ochre : palette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _hovered
              ? AsbColors.ochre
              : AsbColors.ochre.withValues(alpha: 0.45),
        ),
      ),
      alignment: Alignment.center,
      child: AsbSvgIcon(
        widget.isPrev ? AsbIcons.chevronRight : AsbIcons.chevronLeft,
        size: 16,
        color: _hovered ? const Color(0xFF1A1408) : palette.accentHover,
      ),
    );
    final labelText = Text(
      widget.label,
      style: TextStyle(
        fontFamily: AsbFonts.ui,
        fontSize: 12,
        color: palette.textSecondary,
      ),
    );

    final bgColor = _hovered
        ? Color.alphaBlend(
            AsbColors.ochre.withValues(alpha: 0.05),
            palette.surface,
          )
        : palette.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hovered ? -2.0 : 0.0, 0),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered ? AsbColors.ochre : palette.border,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            hoverColor: Colors.transparent,
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 11, 11, 14),
              child: Column(
                children: [
                  Row(
                    children: widget.isPrev
                        ? [arrowBtn, const Spacer(), labelText]
                        : [labelText, const Spacer(), arrowBtn],
                  ),
                  const SizedBox(height: 11),
                  if (widget.isMagazine)
                    SizedBox(
                      width: double.infinity,
                      child: AsbRoundedFrame(
                        radius: 6,
                        border: Border.all(color: palette.border),
                        child: AspectRatio(
                          aspectRatio: 4 / 3,
                          child: widget.work.fullCoverUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  cacheManager: AsbImageCacheManager.instance,
                                  imageUrl: widget.work.fullCoverUrl,
                                  fit: BoxFit.cover,
                                )
                              : ColoredBox(color: palette.surfaceAlt),
                        ),
                      ),
                    )
                  else
                    AsbRoundedFrame(
                      width: 72,
                      height: 96,
                      radius: 6,
                      border: Border.all(color: palette.border),
                      child: widget.work.fullCoverUrl.isNotEmpty
                          ? CachedNetworkImage(
                              cacheManager: AsbImageCacheManager.instance,
                              imageUrl: widget.work.fullCoverUrl,
                              fit: BoxFit.cover,
                            )
                          : ColoredBox(color: palette.surfaceAlt),
                    ),
                  const SizedBox(height: 11),
                  Text(
                    widget.work.title,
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
                  if (widget.work.author.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.work.author,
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
    this.officialChipLabel,
    required this.onTapCard,
    required this.onLikeTap,
    required this.onReplyTap,
  });

  final WorkComment comment;
  final bool liked;
  final int replyCount;
  final String? officialChipLabel;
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
        mouseCursor: SystemMouseCursors.click,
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
                          comment.displayAuthorLabel,
                          style: TextStyle(
                            fontFamily: AsbFonts.primary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: comment.isCreatorReply
                                ? palette.foldForeground
                                : palette.textPrimary,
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
                    mouseCursor: SystemMouseCursors.click,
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
                      mouseCursor: SystemMouseCursors.click,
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
                          officialChipLabel != null
                              ? '${PersianUtils.toPersianDigits(replyCount)} پاسخ · $officialChipLabel'
                              : '${PersianUtils.toPersianDigits(replyCount)} پاسخ',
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
                      mouseCursor: SystemMouseCursors.click,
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
      final lightboxContent = Material(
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
                        mouseCursor: SystemMouseCursors.click,
                        key: const ValueKey<String>('lightbox_close_btn'),
                        onTap: () => Navigator.of(dlgCtx).pop(),
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Center(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Transform.translate(
                                  offset: const Offset(0, 1),
                                  child: const AsbSvgIcon(
                                    AsbIcons.close,
                                    size: 20,
                                    color: Color(0x99000000),
                                  ),
                                ),
                                const AsbSvgIcon(
                                  AsbIcons.close,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(dlgCtx).pop(),
        child: isDesktopNative
            ? lightboxContent
            : BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: lightboxContent,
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
  String author = '',
  String translator = '',
  required Future<Uint8List?> bytesFuture,
}) {
  final cleanUrl = cleanShareCanonicalUrl(url);
  final sentenceText = buildWorkShareLinkText(
    title: title,
    isPremium: isPremium,
    author: author,
    translator: translator,
  );
  final caption = buildWorkShareCaption(
    title: title,
    isPremium: isPremium,
    canonicalUrl: cleanUrl,
    author: author,
    translator: translator,
  );
  final encodedUrl = Uri.encodeComponent(cleanUrl);
  final encodedSentence = Uri.encodeComponent(sentenceText);
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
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
                        mouseCursor: SystemMouseCursors.click,
                        onTap: () => Navigator.of(dlgCtx).pop(),
                        borderRadius: BorderRadius.circular(999),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: AsbSvgIcon(
                            AsbIcons.close,
                            size: 20,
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
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: previewMaxH,
                                maxWidth: previewMaxH,
                              ),
                              child: AsbRoundedFrame(
                                radius: 12,
                                border: Border.all(color: palette.border),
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
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  if (isDesktopNative) {
                                    final file = await saveBytesToDownloads(
                                      cardBytes,
                                      workShareFilename(slug),
                                    );
                                    if (dlgCtx.mounted) {
                                      Navigator.of(dlgCtx).pop();
                                    }
                                    if (context.mounted) {
                                      showAsbToast(
                                        context,
                                        'تصویر کارت در پوشه‌ی بارگیری‌ها ذخیره شد.',
                                      );
                                    }
                                    await revealFileInExplorer(file.path);
                                    return;
                                  }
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
                                  showAsbToast(
                                    context,
                                    'اشتراک‌گذاری تصویر انجام نشد.',
                                  );
                                }
                              },
                              icon: isDesktopNative
                                  ? Icon(
                                      Icons.download_rounded,
                                      size: 17,
                                      color: palette.textPrimary,
                                    )
                                  : AsbSvgIcon(
                                      AsbIcons.share,
                                      size: 16,
                                      color: palette.textPrimary,
                                    ),
                              label: Text(
                                isDesktopNative
                                    ? 'ذخیره‌ی تصویر کارت'
                                    : 'اشتراک‌گذاری تصویر کارت',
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
                          if (!isDesktopNative) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final saved = await AsbGallerySaver.savePng(
                                    cardBytes,
                                    filename: workShareFilename(slug),
                                  );
                                  if (!dlgCtx.mounted) return;
                                  showAsbToast(
                                    context,
                                    saved
                                        ? 'تصویر کارت در گالری ذخیره شد.'
                                        : 'ذخیره‌ی تصویر انجام نشد.',
                                  );
                                },
                                icon: Icon(
                                  Icons.download_outlined,
                                  size: 17,
                                  color: palette.textPrimary,
                                ),
                                label: Text(
                                  'بارگیری تصویر کارت',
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
                          await Clipboard.setData(ClipboardData(text: cleanUrl));
                          if (!dlgCtx.mounted) return;
                          Navigator.of(dlgCtx).pop();
                          showAsbToast(
                            context,
                            'پیوند برای اینستاگرام کپی شد.',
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
                        await Clipboard.setData(ClipboardData(text: cleanUrl));
                        if (!dlgCtx.mounted) return;
                        Navigator.of(dlgCtx).pop();
                        showAsbToast(context, 'پیوند کپی شد.');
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
        mouseCursor: SystemMouseCursors.click,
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

class _InlineWorkProseBody extends StatefulWidget {
  const _InlineWorkProseBody({
    required this.doc,
    this.isMagazine = false,
    this.widgetBeforeFootnotes,
    this.footnotesSectionKey,
    this.popoverController,
    this.readerTheme,
    this.canAnnotate = false,
    this.highlights = const [],
    this.notes = const [],
    this.bookmarks = const [],
    this.leavingBookmarkIds = const {},
    this.selection,
    this.activeFootnoteId,
    this.richTextKeyFor,
    this.onTapProse,
    this.onLongPressAt,
    this.onTapHighlight,
    this.onTapNote,
    this.onTapBookmarkRibbon,
    this.onImageTap,
  });

  final ParsedReaderDocument doc;
  final bool isMagazine;
  final Widget? widgetBeforeFootnotes;
  final GlobalKey? footnotesSectionKey;
  final AsbFootnotePopoverController? popoverController;
  final ReaderThemeKind? readerTheme;
  final bool canAnnotate;
  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final List<ReaderBookmarkItem> bookmarks;
  final Set<String> leavingBookmarkIds;
  final ReaderSelectionRange? selection;
  final String? activeFootnoteId;
  final GlobalKey Function(int blockIdx)? richTextKeyFor;
  final VoidCallback? onTapProse;
  final void Function(int blockIdx, Offset globalPos)? onLongPressAt;
  final ValueChanged<ReaderHighlightItem>? onTapHighlight;
  final ValueChanged<ReaderNoteItem>? onTapNote;
  final ValueChanged<String>? onTapBookmarkRibbon;
  final void Function(String url, String alt)? onImageTap;

  @override
  State<_InlineWorkProseBody> createState() => _InlineWorkProseBodyState();
}

class _InlineFootnoteSpanRange {
  const _InlineFootnoteSpanRange({
    required this.ref,
    required this.start,
    required this.end,
  });

  final ReaderFootnoteRef ref;
  final int start;
  final int end;
}

class _InlineWorkProseBodyState extends State<_InlineWorkProseBody> {
  final List<TapGestureRecognizer> _recognizers = [];
  final GlobalKey _footnotesSectionKey = GlobalKey();
  GlobalKey get _effectiveFootnotesSectionKey =>
      widget.footnotesSectionKey ?? _footnotesSectionKey;
  final Map<String, GlobalKey> _footnoteRefKeys = {};
  final Map<int, GlobalKey> _blockKeys = {};
  String? _flashedFootnoteKey;
  Timer? _flashTimer;
  AsbFootnotePopoverController? _fallbackPopover;

  AsbFootnotePopoverController get _popover =>
      widget.popoverController ??
      (_fallbackPopover ??= AsbFootnotePopoverController());

  @override
  void dispose() {
    _flashTimer?.cancel();
    _fallbackPopover?.dismiss();
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  String _footnoteMapKey(String id, int number) {
    final trimmed = id.trim();
    return trimmed.isNotEmpty ? trimmed : 'num:$number';
  }

  GlobalKey _blockKeyForIndex(int index) =>
      _blockKeys.putIfAbsent(index, () => GlobalKey());

  void _registerFootnoteBlockKey(ReaderFootnoteRef ref, GlobalKey blockKey) {
    _footnoteRefKeys['num:${ref.number}'] = blockKey;
    final trimmedId = ref.id.trim();
    if (trimmedId.isNotEmpty) {
      _footnoteRefKeys[trimmedId] = blockKey;
    }
  }

  void _scrollToFootnotes() {
    final targetCtx = _effectiveFootnotesSectionKey.currentContext;
    if (targetCtx == null) return;
    Scrollable.ensureVisible(
      targetCtx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.1,
    );
  }

  RenderParagraph? _findParagraphInSubtree(BuildContext ctx) {
    RenderParagraph? found;
    void visit(Element el) {
      if (found != null) return;
      final ro = el.renderObject;
      if (ro is RenderParagraph) {
        found = ro;
        return;
      }
      el.visitChildren(visit);
    }

    if (ctx is Element) visit(ctx);
    return found;
  }

  TextRange? _findFootnoteSpanRange(InlineSpan root, int number) {
    final persianNum = PersianUtils.toPersianDigits(number);
    final asciiNum = '$number';
    var offset = 0;
    TextRange? foundRange;
    void scan(InlineSpan span) {
      if (foundRange != null) return;
      if (span is TextSpan) {
        final t = span.text;
        if (t != null && t.isNotEmpty) {
          final trimmed = t.trim();
          if (span.recognizer != null &&
              (trimmed == persianNum || trimmed == asciiNum)) {
            foundRange = TextRange(start: offset, end: offset + t.length);
            return;
          }
          offset += t.length;
        }
        final children = span.children;
        if (children != null) {
          for (final child in children) {
            scan(child);
            if (foundRange != null) return;
          }
        }
      } else if (span is PlaceholderSpan) {
        offset += 1;
      }
    }

    scan(root);
    return foundRange;
  }

  void _scrollToFootnoteRef(ReaderFootnote note) {
    _popover.dismiss();
    final primaryKey = _footnoteMapKey(note.id, note.number);
    final refKey =
        _footnoteRefKeys[primaryKey] ?? _footnoteRefKeys['num:${note.number}'];
    final targetCtx = refKey?.currentContext;
    if (targetCtx == null) return;
    bool didLineScroll = false;
    final rp = _findParagraphInSubtree(targetCtx);
    final scrollable = Scrollable.maybeOf(targetCtx);
    final scrollableBox =
        scrollable?.context.findRenderObject() as RenderBox?;
    if (rp != null && scrollable != null && scrollableBox != null) {
      final range = _findFootnoteSpanRange(rp.text, note.number);
      if (range != null) {
        final boxes = rp.getBoxesForSelection(
          TextSelection(baseOffset: range.start, extentOffset: range.end),
        );
        if (boxes.isNotEmpty) {
          final boxGlobalY =
              rp.localToGlobal(Offset(0, boxes.first.top)).dy;
          final viewportTop = scrollableBox.localToGlobal(Offset.zero).dy;
          final viewportH = scrollableBox.size.height;
          final desiredY = viewportTop + viewportH * 0.35;
          final pos = scrollable.position;
          final targetPixels = (pos.pixels + (boxGlobalY - desiredY))
              .clamp(pos.minScrollExtent, pos.maxScrollExtent);
          pos.animateTo(
            targetPixels,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
          didLineScroll = true;
        }
      }
    }
    if (!didLineScroll) {
      Scrollable.ensureVisible(
        targetCtx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.35,
      );
    }
    _flashTimer?.cancel();
    setState(() => _flashedFootnoteKey = 'num:${note.number}');
    _flashTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _flashedFootnoteKey = null);
      }
    });
  }

  Future<void> _openHref(String href) async {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed);
    if (uri != null) {
      final path = uri.path;
      final isInternalSite =
          uri.host.isEmpty || uri.host.contains('asbpub.org') || uri.host.contains('asbpub.ir');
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
      final scheme = uri.scheme.toLowerCase();
      if (uri.hasScheme && !const {'http', 'https', 'mailto'}.contains(scheme)) {
        return;
      }
      final resolved = uri.hasScheme
          ? uri
          : Uri.tryParse(AppConfig.resolveSiteUrl(trimmed));
      if (resolved == null ||
          !const {'http', 'https', 'mailto'}
              .contains(resolved.scheme.toLowerCase())) {
        return;
      }
      await launchUrl(
        resolved,
        mode: LaunchMode.externalApplication,
      );
    }
  }

  Widget _buildInlineRichText(
    BuildContext context, {
    required int blockIndex,
    required ReaderBlock block,
    required TextStyle style,
    TextAlign? textAlign,
    bool allowDropCap = false,
  }) {
    final baseFontSize = style.fontSize ?? 16.5;
    final ranges = <_InlineFootnoteSpanRange>[];
    final spans = _buildBlockSpans(
      context,
      block,
      style,
      allowDropCap: allowDropCap,
      blockKey: _blockKeyForIndex(blockIndex),
      outFootnoteRanges: ranges,
    );
    return _InlineFootnoteText(
      blockKey: _blockKeyForIndex(blockIndex),
      spans: spans,
      ranges: ranges,
      baseFontSize: baseFontSize,
      textAlign: textAlign ?? TextAlign.start,
      textDirection: block.isLtr ? TextDirection.ltr : TextDirection.rtl,
      flashedFootnoteKey: _flashedFootnoteKey,
    );
  }

  List<InlineSpan> _buildBlockSpans(
    BuildContext context,
    ReaderBlock block,
    TextStyle baseStyle, {
    bool allowDropCap = false,
    GlobalKey? blockKey,
    List<_InlineFootnoteSpanRange>? outFootnoteRanges,
  }) {
    final fnByNum = {for (final f in widget.doc.footnotes) f.number: f};
    final fnById = {for (final f in widget.doc.footnotes) f.id: f};
    final baseFontSize = baseStyle.fontSize ?? 16.5;
    final supSize = (baseFontSize * 0.65).clamp(9.5, 13.0);
    final text = block.plainText;
    final fnAtOffset = <int, List<ReaderFootnoteRef>>{};
    for (final fn in block.footnoteRefs) {
      final pos = fn.offset.clamp(0, text.length);
      fnAtOffset.putIfAbsent(pos, () => []).add(fn);
    }

    final spans = <InlineSpan>[];
    var spanCursor = 0;
    if (block.indentFirstLine && block.type == ReaderBlockType.paragraph) {
      spans.add(
        const WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: SizedBox(width: 24, height: 1),
        ),
      );
      // RenderParagraph reserves 1 U+FFFC placeholder code unit per WidgetSpan.
      spanCursor += 1;
    }

    final breaks = <int>{0, text.length};
    for (final s in block.inlineSpans) {
      breaks.add(s.start.clamp(0, text.length));
      breaks.add(s.end.clamp(0, text.length));
    }
    breaks.addAll(fnAtOffset.keys);
    final sorted = breaks.toList()..sort();

    // Stand-in drop cap: opening `**word**` of story start or scene-change paragraph is ochre at 1.08em (`28-story-refinements.css`)
    ({int start, int end})? leadRange;
    if (allowDropCap &&
        (block.isFirstProseParagraph || block.isSceneStartParagraph)) {
      leadRange = findAsbOpeningLeadRange(block);
    }

    for (var i = 0; i < sorted.length; i++) {
      final pos = sorted[i];
      final notesHere = fnAtOffset[pos];
      if (notesHere != null) {
        for (final ref in notesHere) {
          final fn = fnById[ref.id] ?? fnByNum[ref.number];
          if (blockKey != null) {
            _registerFootnoteBlockKey(ref, blockKey);
          }
          // Word Joiner + FSI + Persian digits + PDI prevents orphan wrapping & gap stretch.
          final markerText = footnoteSpanText(ref.number);
          final start = spanCursor;
          final end = start + markerText.length;
          final digitStart = start + 2;
          final digitEnd = end - 1;
          outFootnoteRanges?.add(
            _InlineFootnoteSpanRange(ref: ref, start: digitStart, end: digitEnd),
          );

          TapGestureRecognizer? tapRec;
          if (fn != null) {
            tapRec = TapGestureRecognizer()
              ..onTap = () {
                Rect? anchorRect;
                final ro = blockKey?.currentContext
                    ?.findAncestorRenderObjectOfType<RenderParagraph>();
                // Prefer exact RenderParagraph glyph box from our keyed stack's descendant if available.
                final stackCtx = blockKey?.currentContext;
                RenderParagraph? paragraph;
                if (stackCtx != null) {
                  void visit(Element el) {
                    if (paragraph != null) return;
                    if (el.widget is RichText && el.renderObject is RenderParagraph) {
                      paragraph = el.renderObject as RenderParagraph;
                      return;
                    }
                    el.visitChildren(visit);
                  }
                  (stackCtx as Element).visitChildren(visit);
                }
                final targetRo = paragraph ?? ro;
                if (targetRo != null && targetRo.attached && targetRo.hasSize) {
                  var boxes = targetRo.getBoxesForSelection(
                    TextSelection(baseOffset: digitStart, extentOffset: digitEnd),
                  );
                  if (boxes.isEmpty) {
                    boxes = targetRo.getBoxesForSelection(
                      TextSelection(baseOffset: start, extentOffset: end),
                    );
                  }
                  if (boxes.isNotEmpty) {
                    var box = boxes.first.toRect();
                    for (final b in boxes.skip(1)) {
                      box = box.expandToInclude(b.toRect());
                    }
                    anchorRect = targetRo.localToGlobal(box.topLeft) & box.size;
                  }
                }
                if (anchorRect != null) {
                  _popover.toggle(
                    context: context,
                    anchorRect: anchorRect,
                    note: fn,
                    totalCount: widget.doc.footnotes.length,
                    numberedCount:
                        widget.doc.footnotes.where((f) => !f.isTitleNote).length,
                    onOpenIndex: _scrollToFootnotes,
                    onOpenHref: _openHref,
                  );
                } else if (stackCtx != null) {
                  _popover.toggle(
                    context: context,
                    anchorContext: stackCtx,
                    note: fn,
                    totalCount: widget.doc.footnotes.length,
                    numberedCount:
                        widget.doc.footnotes.where((f) => !f.isTitleNote).length,
                    onOpenIndex: _scrollToFootnotes,
                    onOpenHref: _openHref,
                  );
                }
              };
            _recognizers.add(tapRec);
          }

          spans.add(
            TextSpan(
              text: markerText,
              recognizer: tapRec,
              mouseCursor: tapRec != null ? SystemMouseCursors.click : null,
              style: TextStyle(
                fontFamily: AsbFonts.primary,
                fontSize: supSize,
                fontWeight: FontWeight.w600,
                color: Colors.transparent,
                height: 1.0,
                decoration: TextDecoration.none,
              ),
            ),
          );
          spanCursor = end;
        }
      }
      if (i + 1 >= sorted.length) break;
      final end = sorted[i + 1];
      if (end <= pos) continue;

      var bold = false;
      var italic = false;
      var mark = false;
      var strike = false;
      var sub = false;
      var inlineDropCap = false;
      var inlineSceneStart = false;
      String? colorCls;
      String? href;
      for (final s in block.inlineSpans) {
        if (s.start <= pos && s.end >= end) {
          if (s.bold) bold = true;
          if (s.italic) italic = true;
          if (s.isMark) mark = true;
          if (s.isStrike) strike = true;
          if (s.isSub) sub = true;
          if (s.isDropCap) inlineDropCap = true;
          if (s.isSceneStart) inlineSceneStart = true;
          if (s.colorClass != null) colorCls = s.colorClass;
          if (s.href != null && s.href!.isNotEmpty) href = s.href;
        }
      }

      final isDropCap = inlineDropCap ||
          inlineSceneStart ||
          (leadRange != null &&
              pos >= leadRange.start &&
              end <= leadRange.end);
      final modColor = switch (colorCls) {
        'ochre' => AsbColors.ochre,
        'blue' => AsbColors.highlightBlue,
        'red' => AsbColors.highlightRed,
        'white' => Colors.white,
        'gray' => context.asb.textSecondary,
        _ => null,
      };
      TapGestureRecognizer? recognizer;
      if (href != null) {
        final linkTarget = href;
        recognizer = TapGestureRecognizer()..onTap = () => _openHref(linkTarget);
        _recognizers.add(recognizer);
      }

      final segment = text.substring(pos, end);
      final dropFactor = inlineDropCap ? 1.5 : 1.08;
      spans.add(
        TextSpan(
          text: segment,
          recognizer: recognizer,
          mouseCursor: recognizer != null ? SystemMouseCursors.click : null,
          style: baseStyle.copyWith(
            fontWeight: bold || isDropCap ? FontWeight.w700 : baseStyle.fontWeight,
            fontStyle: italic ? FontStyle.italic : baseStyle.fontStyle,
            fontSize: isDropCap && baseStyle.fontSize != null
                ? baseStyle.fontSize! * dropFactor
                : (sub && baseStyle.fontSize != null
                    ? baseStyle.fontSize! * 0.78
                    : baseStyle.fontSize),
            color: (isDropCap || href != null)
                ? AsbColors.ochre
                : (modColor ?? baseStyle.color),
            backgroundColor: mark
                ? AsbColors.ochre.withValues(alpha: 0.22)
                : baseStyle.backgroundColor,
            decoration: href != null
                ? TextDecoration.underline
                : (strike ? TextDecoration.lineThrough : baseStyle.decoration),
            decorationColor:
                href != null ? AsbColors.ochre.withValues(alpha: 0.55) : null,
          ),
        ),
      );
      spanCursor += segment.length;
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
      key: _effectiveFootnotesSectionKey,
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
                final marker = note.isTitleNote
                    ? '*'
                    : (isRtl
                        ? '${PersianUtils.toPersianDigits(note.number)}.'
                        : '${note.number}.');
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
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: note.isTitleNote ? 12 : 0,
                          ),
                          child: Text(
                            marker,
                            textAlign:
                                note.isTitleNote ? TextAlign.center : null,
                            style: const TextStyle(
                              fontFamily: AsbFonts.primary,
                              fontSize: 14.4,
                              fontWeight: FontWeight.w700,
                              color: AsbColors.ochre,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                ...buildAsbFootnoteSpans(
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
                                if (!note.isTitleNote)
                                  WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: MouseRegion(
                                    cursor: SystemMouseCursors.click,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _scrollToFootnoteRef(note),
                                      child: Padding(
                                        padding:
                                            const EdgeInsetsDirectional.fromSTEB(
                                          6,
                                          4,
                                          6,
                                          4,
                                        ),
                                        child: isRtl
                                            ? Transform.flip(
                                                flipX: true,
                                                child: const AsbSvgIcon(
                                                  AsbIcons.footnoteBackref,
                                                  size: 15,
                                                  color: AsbColors.ochre,
                                                ),
                                              )
                                            : const AsbSvgIcon(
                                                AsbIcons.footnoteBackref,
                                                size: 15,
                                                color: AsbColors.ochre,
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
    final resolvedTheme = widget.readerTheme ??
        (Theme.of(context).brightness == Brightness.dark
            ? ReaderThemeKind.dark
            : ReaderThemeKind.light);

    Widget buildSelectableBlock(
      int blockIdx,
      ReaderBlock block, {
      required TextStyle style,
      TextAlign? textAlignOverride,
      EdgeInsetsGeometry? marginOverride,
      double gutterWidth = 16.0,
      bool allowDropCap = false,
      Color? blockquoteBackgroundColor,
      BorderRadius? blockquoteBorderRadius,
    }) {
      final blockHighlights = widget.highlights
          .where((h) => h.paragraphId == block.id)
          .toList(growable: false);
      final blockNotes = widget.notes
          .where((n) => n.paragraphId == block.id)
          .toList(growable: false);
      final hasBookmark = widget.bookmarks.any((b) => b.paragraphId == block.id);
      final isLeavingBookmark = widget.leavingBookmarkIds.contains(block.id);
      final richKey = widget.richTextKeyFor?.call(blockIdx) ??
          _blockKeyForIndex(blockIdx);

      return ReaderSelectableParagraph(
        block: block,
        richTextKey: richKey,
        selectionSlice:
            widget.selection?.sliceForBlock(blockIdx, block.plainText.length),
        hasActiveSelection: widget.selection != null,
        gutterWidth: gutterWidth,
        indentWidth: 24.0,
        baseStyle: style,
        theme: resolvedTheme,
        highlights: blockHighlights,
        notes: blockNotes,
        hasBookmark: hasBookmark,
        isLeavingBookmark: isLeavingBookmark,
        activeFootnoteId: widget.activeFootnoteId,
        enableSelection: widget.canAnnotate,
        allowDropCap: allowDropCap,
        textAlignOverride: textAlignOverride,
        marginOverride: marginOverride,
        blockquoteBackgroundColor:
            blockquoteBackgroundColor ?? palette.body.withValues(alpha: 0.65),
        blockquoteBorderRadius:
            blockquoteBorderRadius ?? BorderRadius.circular(8),
        onTapProse: widget.onTapProse ?? () {},
        onLongPressAt: (gp) => widget.onLongPressAt?.call(blockIdx, gp),
        onTapHighlight: (h) => widget.onTapHighlight?.call(h),
        onTapNote: (n) => widget.onTapNote?.call(n),
        onTapBookmarkRibbon: () => widget.onTapBookmarkRibbon?.call(block.id),
        onTapFootnoteRef: (anchorRect, refItem) {
          ReaderFootnote? fn;
          for (final item in widget.doc.footnotes) {
            if (item.id == refItem.id || item.number == refItem.number) {
              fn = item;
              break;
            }
          }
          if (fn == null) return;
          _registerFootnoteBlockKey(refItem, richKey);
          _popover.toggle(
            context: context,
            anchorRect: anchorRect,
            note: fn,
            totalCount: widget.doc.footnotes.length,
            numberedCount:
                widget.doc.footnotes.where((f) => !f.isTitleNote).length,
            readerTheme: resolvedTheme,
            onOpenIndex: _scrollToFootnotes,
            onOpenHref: _openHref,
          );
        },
      );
    }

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
          widget.widgetBeforeFootnotes == null &&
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
                  color: AsbColors.ochre,
                  height: 1.5,
                ),
              ),
            ),
          );
        case ReaderBlockType.divider:
          widgets.add(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: AsbThreeDotRule(width: 90),
              ),
            ),
          );
        case ReaderBlockType.horizontalRule:
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Divider(height: 1, thickness: 1, color: palette.border),
            ),
          );
        case ReaderBlockType.editorialNote:
          widgets.add(
            buildSelectableBlock(
              i,
              block,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                height: 1.9,
                fontStyle: FontStyle.italic,
                color: palette.textSecondary,
              ),
              textAlignOverride: TextAlign.start,
              marginOverride: const EdgeInsets.only(top: 0, bottom: 10),
            ),
          );
        case ReaderBlockType.admonition:
        case ReaderBlockType.details:
          final toneColor = switch (block.boxTone) {
            'blue' => AsbColors.highlightBlue,
            'red' => AsbColors.highlightRed,
            _ => AsbColors.ochre,
          };
          widgets.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 14),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: toneColor.withValues(alpha: 0.06),
                border: Border.all(color: palette.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Container(
                padding: const EdgeInsetsDirectional.only(start: 10),
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(color: toneColor, width: 3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (block.boxTitle != null && block.boxTitle!.isNotEmpty) ...[
                      Text(
                        block.boxTitle!,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: toneColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      block.plainText,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: 15.0,
                        height: 1.9,
                        color: palette.textPrimary,
                      ),
                    ),
                  ],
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
                    _HoverableCoverTap(
                      onTap: widget.onImageTap == null
                          ? null
                          : () => widget.onImageTap!(
                                block.imageUrl,
                                block.imageAlt.isNotEmpty
                                    ? block.imageAlt
                                    : block.plainText,
                              ),
                      radius: AsbSpacing.radiusMd,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 480),
                        child: ClipRRect(
                          borderRadius:
                              BorderRadius.circular(AsbSpacing.radiusMd),
                          child: CachedNetworkImage(
                            cacheManager: AsbImageCacheManager.instance,
                            imageUrl: block.imageUrl,
                            width: double.infinity,
                            fit: BoxFit.contain,
                          ),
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
                      child: _buildInlineRichText(
                        context,
                        blockIndex: i,
                        block: block,
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          height: 1.9,
                          color: palette.textSecondary,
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
          final isCompactPull = MediaQuery.sizeOf(context).width <= 600;
          widgets.add(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: isCompactPull ? 270 : 340,
                  ),
                  child: Column(
                    children: [
                      _goldHairline(),
                      buildSelectableBlock(
                        i,
                        block,
                        style: TextStyle(
                          fontFamily: AsbFonts.display,
                          fontSize: isCompactPull ? 18.4 : 23.2,
                          fontWeight: FontWeight.w700,
                          height: 1.8,
                          color: palette.textPrimary,
                        ),
                        textAlignOverride: TextAlign.center,
                        gutterWidth: 0,
                        marginOverride:
                            const EdgeInsets.symmetric(vertical: 20),
                      ),
                      _goldHairline(),
                    ],
                  ),
                ),
              ),
            ),
          );
        case ReaderBlockType.poem:
          widgets.add(
            Container(
              margin: const EdgeInsets.symmetric(vertical: 22),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: buildSelectableBlock(
                i,
                block,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 17.0,
                  fontWeight: FontWeight.w500,
                  fontStyle: FontStyle.italic,
                  height: 2.2,
                  color: palette.textPrimary,
                ),
                textAlignOverride: TextAlign.center,
                marginOverride: EdgeInsets.zero,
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
                      child: buildSelectableBlock(
                        i,
                        block,
                        style: TextStyle(
                          fontFamily: AsbFonts.primary,
                          fontSize: block.isLtr ? 13.8 : 15.5,
                          height: 1.85,
                          color: palette.textPrimary,
                        ),
                        gutterWidth: 0,
                        marginOverride: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        case ReaderBlockType.blockquote:
          final blockColor = switch (block.colorClass) {
            'ochre' => AsbColors.ochre,
            'blue' => AsbColors.highlightBlue,
            'red' => AsbColors.highlightRed,
            'white' => Colors.white,
            'gray' => palette.textSecondary,
            _ => palette.textSecondary,
          };
          final style = TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: 15.5,
            height: 1.9,
            fontStyle: FontStyle.italic,
            color: blockColor,
          );
          final isDarkBlock = Theme.of(context).brightness == Brightness.dark;
          widgets.add(
            buildSelectableBlock(
              i,
              block,
              style: style,
              textAlignOverride: TextAlign.justify,
              marginOverride: EdgeInsets.zero,
              blockquoteBackgroundColor:
                  AsbColors.ochre.withValues(alpha: isDarkBlock ? 0.08 : 0.06),
              blockquoteBorderRadius: const BorderRadiusDirectional.only(
                topEnd: Radius.circular(8),
                bottomEnd: Radius.circular(8),
              ).resolve(Directionality.of(context)),
            ),
          );
        case ReaderBlockType.paragraph:
          final blockColor = switch (block.colorClass) {
            'ochre' => AsbColors.ochre,
            'blue' => AsbColors.highlightBlue,
            'red' => AsbColors.highlightRed,
            'white' => Colors.white,
            'gray' => palette.textSecondary,
            _ => block.isColophon ? palette.textSecondary : palette.textPrimary,
          };
          final style = TextStyle(
            fontFamily: block.isColophon ? AsbFonts.ui : AsbFonts.primary,
            fontSize: block.isColophon
                ? 13.0
                : (widget.isMagazine ? 16.8 : 16.5),
            height: block.isColophon
                ? 1.75
                : (widget.isMagazine ? 2.05 : 2.0),
            color: blockColor,
          );
          final topPad = block.isColophon
              ? (block.tightTop ? 2.0 : 20.0)
              : (block.afterColophon ? 22.0 : 0.0);
          widgets.add(
            buildSelectableBlock(
              i,
              block,
              style: style,
              allowDropCap: true,
              textAlignOverride: block.textAlign ?? TextAlign.justify,
              marginOverride: EdgeInsets.only(
                top: topPad,
                bottom: block.isColophon ? 2 : 14,
              ),
            ),
          );
      }
    }

    if (widget.widgetBeforeFootnotes != null) {
      widgets.add(widget.widgetBeforeFootnotes!);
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

class _InlineFootnoteText extends StatefulWidget {
  const _InlineFootnoteText({
    required this.blockKey,
    required this.spans,
    required this.ranges,
    required this.baseFontSize,
    required this.textAlign,
    required this.textDirection,
    this.flashedFootnoteKey,
  });

  final GlobalKey blockKey;
  final List<InlineSpan> spans;
  final List<_InlineFootnoteSpanRange> ranges;
  final double baseFontSize;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final String? flashedFootnoteKey;

  @override
  State<_InlineFootnoteText> createState() => _InlineFootnoteTextState();
}

class _InlineFootnoteTextState extends State<_InlineFootnoteText> {
  final GlobalKey _richTextKey = GlobalKey();
  final ValueNotifier<int> _paintTick = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _scheduleOverlayPaint();
  }

  @override
  void didUpdateWidget(covariant _InlineFootnoteText oldWidget) {
    super.didUpdateWidget(oldWidget);
    _scheduleOverlayPaint();
  }

  void _scheduleOverlayPaint() {
    if (widget.ranges.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _paintTick.value += 1;
      }
    });
  }

  @override
  void dispose() {
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: widget.blockKey,
      width: double.infinity,
      child: CustomPaint(
        foregroundPainter: widget.ranges.isEmpty
            ? null
            : _InlineFootnoteOverlayPainter(
                richTextKey: _richTextKey,
                ranges: widget.ranges,
                baseFontSize: widget.baseFontSize,
                textScaler: MediaQuery.textScalerOf(context),
                flashedFootnoteKey: widget.flashedFootnoteKey,
                repaint: _paintTick,
              ),
        child: Text.rich(
          TextSpan(children: widget.spans),
          key: _richTextKey,
          textAlign: widget.textAlign,
          textDirection: widget.textDirection,
        ),
      ),
    );
  }
}

class _InlineFootnoteOverlayPainter extends CustomPainter {
  _InlineFootnoteOverlayPainter({
    required this.richTextKey,
    required this.ranges,
    required this.baseFontSize,
    required this.textScaler,
    this.flashedFootnoteKey,
    super.repaint,
  });

  final GlobalKey richTextKey;
  final List<_InlineFootnoteSpanRange> ranges;
  final double baseFontSize;
  final TextScaler textScaler;
  final String? flashedFootnoteKey;

  @override
  void paint(Canvas canvas, Size size) {
    RenderParagraph? found;
    final ctx = richTextKey.currentContext;
    if (ctx != null) {
      final direct = ctx.findRenderObject();
      if (direct is RenderParagraph) {
        found = direct;
      } else {
        void visit(Element el) {
          if (found != null) return;
          if (el.renderObject is RenderParagraph) {
            found = el.renderObject as RenderParagraph;
            return;
          }
          el.visitChildren(visit);
        }
        (ctx as Element).visitChildren(visit);
      }
    }
    if (found == null || !found!.attached || !found!.hasSize) return;
    final ro = found!;

    final supSize = (baseFontSize * 0.65).clamp(9.5, 13.0);
    final lift = baseFontSize * 0.22;

    for (final item in ranges) {
      var boxes = ro.getBoxesForSelection(
        TextSelection(baseOffset: item.start, extentOffset: item.end),
      );
      if (boxes.isEmpty && item.start >= 2) {
        boxes = ro.getBoxesForSelection(
          TextSelection(
            baseOffset: item.start - 2,
            extentOffset: item.end + 1,
          ),
        );
      }
      if (boxes.isEmpty) continue;
      var box = boxes.first.toRect();
      for (final b in boxes.skip(1)) {
        box = box.expandToInclude(b.toRect());
      }

      final trimmedId = item.ref.id.trim();
      final isFlashed = flashedFootnoteKey != null &&
          (flashedFootnoteKey == 'num:${item.ref.number}' ||
              (trimmedId.isNotEmpty && flashedFootnoteKey == trimmedId));

      final tp = TextPainter(
        text: TextSpan(
          text: PersianUtils.toPersianDigits(item.ref.number),
          style: TextStyle(
            fontFamily: AsbFonts.primary,
            fontSize: supSize,
            fontWeight: isFlashed ? FontWeight.w700 : FontWeight.w600,
            color: AsbColors.ochre,
            height: 1.0,
            decoration: TextDecoration.none,
          ),
        ),
        textDirection: TextDirection.rtl,
        textScaler: textScaler,
      )..layout();

      final dx = box.left + (box.width - tp.width) / 2;
      final dy = box.top - lift;

      if (isFlashed) {
        final bgRect = RRect.fromRectAndRadius(
          Rect.fromLTWH(dx - 2.5, dy - 1.5, tp.width + 5.0, tp.height + 3.0),
          const Radius.circular(4),
        );
        canvas.drawRRect(
          bgRect,
          Paint()..color = AsbColors.ochre.withValues(alpha: 0.28),
        );
      }

      tp.paint(canvas, Offset(dx, dy));
    }
  }

  @override
  bool shouldRepaint(covariant _InlineFootnoteOverlayPainter oldDelegate) {
    return oldDelegate.ranges != ranges ||
        oldDelegate.baseFontSize != baseFontSize ||
        oldDelegate.textScaler != textScaler ||
        oldDelegate.flashedFootnoteKey != flashedFootnoteKey;
  }
}

class _InlineLoadingPlaceholder extends StatelessWidget {
  const _InlineLoadingPlaceholder({required this.palette});

  final AsbPalette palette;

  @override
  Widget build(BuildContext context) {
    final barColor = palette.border.withValues(alpha: 0.45);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 12,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 12,
            margin: const EdgeInsetsDirectional.only(end: 42),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 12,
            margin: const EdgeInsetsDirectional.only(end: 96),
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }
}

class _HoverableCoverTap extends StatefulWidget {
  const _HoverableCoverTap({
    required this.onTap,
    required this.radius,
    required this.child,
  });

  final VoidCallback? onTap;
  final double radius;
  final Widget child;

  @override
  State<_HoverableCoverTap> createState() => _HoverableCoverTapState();
}

class _HoverableCoverTapState extends State<_HoverableCoverTap> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: interactive ? (_) => setState(() => _hovered = true) : null,
      onExit: interactive ? (_) => setState(() => _hovered = false) : null,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: interactive && _hovered ? 1.015 : 1.0,
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              boxShadow: interactive && _hovered
                  ? [
                      BoxShadow(
                        color: AsbColors.ochre.withValues(alpha: 0.22),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ]
                  : null,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
