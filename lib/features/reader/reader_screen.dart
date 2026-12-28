import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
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
import '../../core/theme/theme_controller.dart';
import '../../core/utils/desktop_window_controls.dart';
import '../../core/utils/orientation_helper.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../core/utils/reader_brightness.dart';
import '../../core/utils/screen_security.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_confirm_dialog.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_footnote_popover.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_rounded_frame.dart';
import '../../shared/widgets/asb_support_box.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import '../commerce/checkout_sheet.dart';
import '../commerce/paywall_tier_picker.dart';
import '../commerce/tip_sheet.dart';
import '../home/widgets/free_week_widgets.dart';
import '../library/library_service.dart';
import '../shell/desktop_top_bar.dart';
import 'quote_card_sheet.dart';
import 'reader_html_parser.dart';
import 'reader_horizontal_view.dart';
import 'reader_models.dart';
import 'reader_overlays.dart';
import 'reader_paginator.dart';
import 'reader_selectable_paragraph.dart';
import 'reader_settings_provider.dart';
import 'reader_sync_service.dart';
import 'reader_touch_selection.dart';

export 'reader_selectable_paragraph.dart' show extractQuoteStyledParagraphs;

class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({
    super.key,
    required this.slug,
    this.initialWork,
    this.initialHtmlOverride,
  });

  final String slug;
  final WorkSummary? initialWork;
  final String? initialHtmlOverride;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _scrollController = ScrollController();
  final FocusNode _readerFocusNode =
      FocusNode(debugLabel: 'ReaderKeyboardFocus');
  Ticker? _keyScrollTicker;
  int _heldKeyDir = 0;
  double _keyTargetOffset = 0.0;
  double _keyLastDrivenPixels = 0.0;
  bool _keySmoothing = false;
  Duration? _keyLastElapsed;
  DateTime? _keyHeldSince;
  DateTime _lastScrollComputeAt = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _scrollSettleTimer;
  final _readerStackKey = GlobalKey();
  final _footnotesSectionKey = GlobalKey();
  final _paywallSectionKey = GlobalKey();
  final _footnotePopover = AsbFootnotePopoverController();
  final AsbKeepAwakeGuard _keepAwake = AsbKeepAwakeGuard();
  final Map<int, GlobalKey> _blockKeys = {};
  final Map<int, GlobalKey> _proseRichTextKeys = {};
  final Map<String, ({int blockIdx, int startChar, int endChar, ReaderBlock sliceBlock, GlobalKey key})> _activeSlices = {};
  final Set<String> _leavingBookmarkIds = {};
  List<double> _cumWeights = const [];
  int _seekGeneration = 0;

  // Horizontal pagination state
  PageController? _pageController;
  List<ReaderPageData> _pages = const [];
  String _paginationCacheKey = '';
  int _currentPageIndex = 0;
  int _currentSpread = 0;
  int? _lastBlockIndex;
  int _lastCharOffset = 0;
  ReaderNavigationMode? _lastAppliedNavMode;
  bool _lastDoubleSpread = false;
  String _lastBrightnessKey = '';
  double? _initialSystemBrightness;

  // Download progress state (percentage + brief completion check)
  double _loadProgress = 0.0;
  bool _loadDoneTick = false;
  Timer? _loadProgressTimer;

  ReaderSelectionRange? _selection;
  String? _draggingHandle;
  Offset _handleDragOffset = const Offset(0, -14);
  Offset? _lastDragGlobalPos;
  Timer? _selectionAutoScrollTimer;
  double _selectionAutoScrollVelocity = 0.0;
  bool _selectionClearCooldown = false;
  Timer? _selectionCooldownTimer;

  // Desktop mouse drag-to-select state (routes into the custom Asb selection pill).
  int? _mouseDragPointer;
  Offset? _mouseDownGlobal;
  bool _mouseDragActive = false;
  int? _mouseAnchorBlock;
  int? _mouseAnchorOffset;
  DateTime? _suppressProseTapUntil;
  DateTime? _lastMouseDownAt;
  Offset? _lastMouseDownPos;

  Timer? _progressDebounce;
  Timer? _flashTimer;
  Timer? _toastHideTimer;
  Timer? _toastClearTimer;
  OverlayEntry? _toastEntry;

  String? _toastMessage;
  bool _toastVisible = false;
  String? _activeFootnoteId;

  ParsedReaderDocument? _doc;
  LoadedReaderContent? _loaded;
  bool _loading = true;
  String? _error;

  // Starts hidden (`controls-hidden`) matching website 1:1; tapping prose toggles.
  bool _chromeVisible = false;
  bool _sheetOpen = false;
  double _scrollPercent = 0.0;
  String _lastParagraphId = '';
  String _activeTocId = '';
  ReaderJumpFlashState? _jumpFlash;
  bool _isOfflineSaved = false;
  ReaderImmersiveNotifier? _immersiveNotifier;
  final Object _screenSecurityToken = Object();
  bool _disposing = false;
  bool _isRestoringScroll = false;
  bool _awaitingInitialRestore = false;
  bool _blockProgressSaveUntilScroll = false;
  bool _hasAutoCompletedThisSession = false;
  bool _hasUserScrolled = false;
  DateTime? _localProgressUpdatedAt;
  ReadingTimeTracker? _timeTracker;
  ProviderContainer? _container;
  ReaderSyncService? _syncService;
  LibraryService? _libraryService;

  bool get _isSampleLocked =>
      (_loaded?.isPaywallLocked ?? false) ||
      (_loaded?.lockedHeadings.isNotEmpty ?? false);

  List<ReaderHighlightItem> _highlights = const [];
  List<ReaderNoteItem> _notes = const [];
  List<ReaderBookmarkItem> _bookmarks = const [];

  ReaderNoteItem? _activeNote;
  bool _isDesktopFullscreen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keyScrollTicker = createTicker(_onKeyScrollTick);
    _keepAwake.touch();
    _scrollController.addListener(_onScroll);
    unawaited(AsbOrientation.allowAll());
    if (isAndroidNative) {
      unawaited(ReaderBrightness.getSystemBrightness().then((val) {
        if (mounted && val != null) _initialSystemBrightness = val;
      }));
    }
    if (isDesktopNative) {
      unawaited(DesktopWindowControls.isFullscreen().then((fs) {
        if (mounted && fs != _isDesktopFullscreen) {
          setState(() => _isDesktopFullscreen = fs);
        }
      }));
    }
    if (widget.initialHtmlOverride == null) {
      final memDetail = AsbWorkDetailCache.getSync(widget.slug);
      String? hydratedHtml;
      if (memDetail != null &&
          !memDetail.isPremium &&
          memDetail.contentHtml.trim().isNotEmpty) {
        hydratedHtml = memDetail.contentHtml;
      } else if (memDetail != null && memDetail.isPremium) {
        final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id ?? '';
        if (uid.isNotEmpty) {
          final memPaid = AsbPaidContentCache.getSync(uid, widget.slug);
          if (memPaid != null && memPaid.trim().isNotEmpty) {
            hydratedHtml = memPaid;
          }
        }
      }
      if (hydratedHtml != null && memDetail != null) {
        final cacheKey = ReaderHtmlParser.buildCacheKey(
          slug: widget.slug,
          html: hydratedHtml,
          isSampleLocked: false,
          stopAtSoftPaywall: false,
        );
        final parsed = ReaderHtmlParser.getCached(cacheKey) ??
            (hydratedHtml.length <= 24000
                ? ReaderHtmlParser.parse(hydratedHtml)
                : null);
        if (parsed != null && parsed.blocks.isNotEmpty) {
          _loaded = LoadedReaderContent(
            html: hydratedHtml,
            isOfflineSaved: false,
            detail: memDetail,
          );
          _doc = parsed;
          _cumWeights = buildCumulativeBlockWeights(parsed.blocks);
          _loading = false;
          _awaitingInitialRestore = true;
          if (parsed.toc.isNotEmpty) {
            _activeTocId = resolveActiveReaderTocId(
              parsed.toc,
              0,
              footnotesVisible: false,
              sourcesStartBlockIndex: parsed.sourcesStartBlockIndex,
            );
          }
          _syncTimeTracker();
        }
      }
    }
    _syncScreenSecurity();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _immersiveNotifier = ref.read(readerImmersiveProvider.notifier);
      _immersiveNotifier?.setImmersive(true);
      unawaited(AsbTheme.setImmersive(true));
    });
    Future.microtask(() => _load(showSpinner: _doc == null));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
    _syncService = ref.read(readerSyncServiceProvider);
    _libraryService = ref.read(libraryServiceProvider);
  }

  void _syncScreenSecurity() {
    if (_disposing) return;
    final isPremium = _loaded?.detail?.isPremium ??
        widget.initialWork?.isPremium ??
        AsbWorkDetailCache.getSync(widget.slug)?.isPremium ??
        false;
    if (!isPremium || _isSampleLocked || widget.initialHtmlOverride != null) {
      unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
      return;
    }
    final uid = ref.read(supabaseClientProvider)?.auth.currentUser?.id;
    if (AsbRoleCache.isKnownAdmin(uid)) {
      unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
      return;
    }
    unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, true));
    unawaited(
      AsbScreenSecurity.isAdminExempt(uid).then((exempt) {
        if (mounted && !_disposing && exempt) {
          unawaited(
            AsbScreenSecurity.setProtected(_screenSecurityToken, false),
          );
        }
      }),
    );
  }

  void _syncTimeTracker() {
    if (widget.initialHtmlOverride != null || _doc == null || _isSampleLocked) {
      _timeTracker?.dispose();
      _timeTracker = null;
      return;
    }
    _timeTracker ??= ReadingTimeTracker(
      slug: widget.slug,
      onFlushed: () {
        try {
          (_container ??
                  (mounted
                      ? ProviderScope.containerOf(context, listen: false)
                      : null))
              ?.invalidate(librarySnapshotProvider);
        } catch (_) {}
      },
    )..start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_disposing) {
      _keepAwake.touch();
    } else if (state != AppLifecycleState.resumed) {
      _keepAwake.pause();
    }
  }

  @override
  void dispose() {
    _disposing = true;
    WidgetsBinding.instance.removeObserver(this);
    _keepAwake.dispose();
    _progressDebounce?.cancel();
    _flashTimer?.cancel();
    _toastHideTimer?.cancel();
    _toastClearTimer?.cancel();
    _selectionCooldownTimer?.cancel();
    _selectionAutoScrollTimer?.cancel();
    _scrollSettleTimer?.cancel();
    _loadProgressTimer?.cancel();
    _keyScrollTicker?.dispose();
    _keyScrollTicker = null;
    _readerFocusNode.dispose();
    _timeTracker?.dispose();
    _timeTracker = null;
    _removeToastEntry();
    _footnotePopover.dismiss();
    _persistProgressNow();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _pageController?.dispose();
    _pageController = null;
    final immersive = _immersiveNotifier;
    if (immersive != null) {
      Future.microtask(() => immersive.setImmersive(false));
    }
    unawaited(AsbTheme.setImmersive(false));
    unawaited(AsbOrientation.applyAppDefault());
    unawaited(ReaderBrightness.reset());
    unawaited(AsbScreenSecurity.setProtected(_screenSecurityToken, false));
    if (isDesktopNative && _isDesktopFullscreen) {
      unawaited(
        DesktopWindowControls.isFullscreen().then((fs) {
          if (fs) unawaited(DesktopWindowControls.toggleFullscreen());
        }),
      );
    }
    super.dispose();
  }

  void _startLoadProgressTicker() {
    _loadProgressTimer?.cancel();
    _loadProgress = 0.08;
    _loadDoneTick = false;
    _loadProgressTimer = Timer.periodic(
      const Duration(milliseconds: 110),
      (timer) {
        if (!mounted || !_loading || _loadDoneTick) {
          timer.cancel();
          return;
        }
        final remaining = 0.88 - _loadProgress;
        if (remaining <= 0.01) {
          timer.cancel();
          return;
        }
        setState(() {
          _loadProgress = (_loadProgress + remaining * 0.22).clamp(0.0, 0.88);
        });
      },
    );
  }

  Future<void> _finishLoadProgressTicker() async {
    _loadProgressTimer?.cancel();
    _loadProgressTimer = null;
    if (!mounted || widget.initialHtmlOverride != null || !_loading) return;
    setState(() {
      _loadProgress = 1.0;
      _loadDoneTick = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (mounted) {
      setState(() => _loadDoneTick = false);
    }
  }

  Future<void> _load({bool showSpinner = true}) async {
    _hasAutoCompletedThisSession = false;
    _hasUserScrolled = false;
    setState(() {
      if (showSpinner) _loading = true;
      _error = null;
    });
    if (showSpinner && widget.initialHtmlOverride == null) {
      _startLoadProgressTicker();
    }
    try {
      final sync = ref.read(readerSyncServiceProvider);

      if (widget.initialHtmlOverride != null) {
        final parsed = ReaderHtmlParser.parse(widget.initialHtmlOverride!);
        if (mounted) {
          setState(() {
            _doc = parsed;
            _cumWeights = buildCumulativeBlockWeights(parsed.blocks);
            _loading = false;
          });
        }
        return;
      }

      final loaded = await sync.loadWorkHtml(widget.slug);
      final cacheKey = ReaderHtmlParser.buildCacheKey(
        slug: widget.slug,
        html: loaded.html,
        isSampleLocked: loaded.isPaywallLocked,
        stopAtSoftPaywall: false,
        lockedHeadingsCount: loaded.lockedHeadings.length,
      );
      final parsed = await ReaderHtmlParser.parseAsync(
        loaded.html,
        cacheKey: cacheKey,
        lockedHeadings: loaded.lockedHeadings,
        isSampleLocked: loaded.isPaywallLocked,
      );
      if (parsed.blocks.isEmpty && !loaded.isPaywallLocked) {
        _loadProgressTimer?.cancel();
        if (mounted) {
          setState(() {
            _loaded = loaded;
            _loading = false;
            _loadDoneTick = false;
            _awaitingInitialRestore = false;
            _chromeVisible = true;
            _error =
                'متن این اثر به طور کامل بارگیری نشد. اتصال اینترنت را بررسی کنید و دوباره تلاش کنید.';
          });
        }
        return;
      }
      final annotations = await sync.loadLocalAnnotations(widget.slug);
      final needsRestore = annotations.lastParagraphId.isNotEmpty ||
          annotations.scrollPercent > 1.0;

      if (showSpinner && !loaded.isOfflineSaved) {
        await _finishLoadProgressTicker();
      } else {
        _loadProgressTimer?.cancel();
      }

      if (mounted) {
        setState(() {
          _loaded = loaded;
          _doc = parsed;
          _cumWeights = buildCumulativeBlockWeights(parsed.blocks);
          _isOfflineSaved = loaded.isOfflineSaved;
          _highlights = annotations.highlights;
          _notes = annotations.notes;
          _bookmarks = annotations.bookmarks;
          _scrollPercent = annotations.scrollPercent;
          _lastParagraphId = annotations.lastParagraphId;
          _localProgressUpdatedAt = annotations.lastProgressUpdatedAt;
          if (parsed.toc.isNotEmpty) {
            _activeTocId = resolveActiveReaderTocId(
              parsed.toc,
              0,
              footnotesVisible: false,
              sourcesStartBlockIndex: parsed.sourcesStartBlockIndex,
            );
          }
          _awaitingInitialRestore = needsRestore;
          _loading = false;
          _loadDoneTick = false;
        });
        _syncScreenSecurity();
        _syncTimeTracker();

        if (!loaded.isOfflineSaved &&
            !loaded.isPaywallLocked &&
            !loaded.isIncomplete &&
            loaded.html.trim().isNotEmpty &&
            parsed.blocks.isNotEmpty) {
          unawaited(_autoSaveOfflineIfEligible(sync, loaded));
        }

        if (loaded.isIncomplete) {
          _showToast(
            'بارگیری بخشی از متن کامل نشد؛ برای خواندن کامل، اتصال اینترنت را بررسی کنید.',
            durationMs: 3200,
          );
        }

        unawaited(
          _pullRemoteAnnotations(
            sync,
            initialLocalParagraphId: annotations.lastParagraphId,
            initialLocalPercent: annotations.scrollPercent,
            initialLocalUpdatedAt: annotations.lastProgressUpdatedAt,
          ),
        );

        if (needsRestore) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            unawaited(
              _scrollToParagraphId(
                annotations.lastParagraphId,
                fallbackPercent: annotations.scrollPercent,
                instant: true,
              ),
            );
          });
        }
      }
    } catch (e) {
      if (mounted) {
        final msg = e is OfflineWorkNotDownloadedException
            ? e.message
            : 'با اتصال به اینترنت این اثر خودکار در دستگاه شما ذخیره می‌شود و می‌توانید آفلاین هم مطالعه‌اش کنید.';
        setState(() {
          _loading = false;
          _awaitingInitialRestore = false;
          _chromeVisible = true;
          _error = msg;
        });
      }
    }
  }

  void _handleProseTap() {
    final suppressUntil = _suppressProseTapUntil;
    if (suppressUntil != null && DateTime.now().isBefore(suppressUntil)) {
      return;
    }
    if (_selection != null) {
      _clearSelection();
      return;
    }
    if (_selectionClearCooldown) {
      return;
    }
    if (_footnotePopover.isOpen) {
      _footnotePopover.dismiss();
      setState(() => _activeFootnoteId = null);
      return;
    }
    if (_activeNote != null) {
      setState(() => _activeNote = null);
      return;
    }
    if (isDesktopNative && !_readerFocusNode.hasFocus) {
      _readerFocusNode.requestFocus();
    }
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _stopKeyScroll() {
    if (_keyScrollTicker?.isActive == true) {
      _keyScrollTicker!.stop();
    }
    _keySmoothing = false;
    _keyLastElapsed = null;
  }

  void _onKeyScrollTick(Duration elapsed) {
    if (!_scrollController.hasClients) {
      _stopKeyScroll();
      return;
    }
    final pos = _scrollController.position;
    if ((pos.pixels - _keyLastDrivenPixels).abs() > 14.0) {
      _stopKeyScroll();
      return;
    }
    final prev = _keyLastElapsed;
    _keyLastElapsed = elapsed;
    final dtSec = prev == null
        ? (1.0 / 60.0)
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.004, 0.05);

    if (_heldKeyDir != 0 && _keyHeldSince != null) {
      if (DateTime.now().difference(_keyHeldSince!).inMilliseconds > 140) {
        _keyTargetOffset = (_keyTargetOffset + _heldKeyDir * 720.0 * dtSec)
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      }
    }

    final clampedTarget =
        _keyTargetOffset.clamp(pos.minScrollExtent, pos.maxScrollExtent);
    final diff = clampedTarget - pos.pixels;
    if (diff.abs() < 0.5 && _heldKeyDir == 0) {
      if ((pos.pixels - clampedTarget).abs() > 0.05) {
        _scrollController.jumpTo(clampedTarget);
      }
      _keyLastDrivenPixels = clampedTarget;
      _stopKeyScroll();
      return;
    }

    final factor = 1.0 - math.exp(-15.0 * dtSec);
    final next = (pos.pixels + diff * factor)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _keyLastDrivenPixels = next;
    _scrollController.jumpTo(next);
  }

  void _nudgeKeyScroll(double delta) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= pos.minScrollExtent) return;
    final base = _keySmoothing ? _keyTargetOffset : pos.pixels;
    _keyTargetOffset = (base + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    _keyLastDrivenPixels = pos.pixels;
    _keySmoothing = true;
    if (_keyScrollTicker?.isActive != true) {
      _keyLastElapsed = null;
      _keyScrollTicker?.start();
    }
  }

  void _animateScrollAbsolute(double target) {
    if (!_scrollController.hasClients) return;
    _stopKeyScroll();
    _heldKeyDir = 0;
    _keyHeldSince = null;
    final clamped = target.clamp(
      _scrollController.position.minScrollExtent,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      clamped,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _applyReaderFontZoom(Future<void> op) async {
    await op;
    if (!mounted) return;
    final sz = ref.read(readerSettingsProvider).fontSize.round();
    _showToast(
      'اندازه‌ی قلم: ${PersianUtils.toPersianDigits(sz)}',
      durationMs: 1200,
    );
  }

  void _handleReaderCtrlWheel(PointerSignalEvent event) {
    if (!isDesktopNative || event is! PointerScrollEvent) return;
    final ctrl = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (!ctrl) return;
    final dy = event.scrollDelta.dy;
    if (dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final notifier = ref.read(readerSettingsProvider.notifier);
      if (dy < 0) {
        unawaited(_applyReaderFontZoom(notifier.increaseFontSize()));
      } else {
        unawaited(_applyReaderFontZoom(notifier.decreaseFontSize()));
      }
    });
  }

  KeyEventResult _handleReaderKeyEvent(FocusNode node, KeyEvent event) {
    final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusedWidget is EditableText) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      if ((key == LogicalKeyboardKey.arrowDown && _heldKeyDir == 1) ||
          (key == LogicalKeyboardKey.arrowUp && _heldKeyDir == -1)) {
        _heldKeyDir = 0;
        _keyHeldSince = null;
      }
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final ctrlOrMeta = HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (isDesktopNative && ctrlOrMeta) {
      final fontNotifier = ref.read(readerSettingsProvider.notifier);
      if (key == LogicalKeyboardKey.equal ||
          key == LogicalKeyboardKey.numpadAdd ||
          key == LogicalKeyboardKey.add) {
        unawaited(_applyReaderFontZoom(fontNotifier.increaseFontSize()));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus ||
          key == LogicalKeyboardKey.numpadSubtract) {
        unawaited(_applyReaderFontZoom(fontNotifier.decreaseFontSize()));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0) {
        unawaited(_applyReaderFontZoom(fontNotifier.resetFontSize()));
        return KeyEventResult.handled;
      }
    }

    if (isDesktopNative &&
        key == LogicalKeyboardKey.f11 &&
        event is KeyDownEvent) {
      unawaited(_toggleDesktopFullscreen());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.escape) {
      if (isDesktopNative && _isDesktopFullscreen) {
        unawaited(_exitDesktopFullscreenIfActive());
      } else if (_selection != null) {
        _clearSelection();
      } else if (mounted) {
        setState(() => _chromeVisible = !_chromeVisible);
      }
      return KeyEventResult.handled;
    }

    if (isDesktopNative &&
        key == LogicalKeyboardKey.backspace &&
        event is KeyDownEvent &&
        !ctrlOrMeta &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !_sheetOpen &&
        !isAsbTextInputFocused() &&
        (ModalRoute.of(context)?.isCurrent ?? true)) {
      _exitReader();
      return KeyEventResult.handled;
    }

    final isHorizMode =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (isHorizMode && _pages.isNotEmpty && _pageController?.hasClients == true) {
      final totalSpreads = spreadCountForPages(
        _pages.length,
        isDoubleSpread: _lastDoubleSpread,
        hasStandaloneEnd: hasStandaloneEndPage(_pages),
      );
      final curSpread =
          (_pageController!.page?.round() ?? _pageController!.initialPage)
              .clamp(0, math.max(0, totalSpreads - 1))
              .toInt();
      void moveSpread(int next) {
        final clamped = next.clamp(0, math.max(0, totalSpreads - 1)).toInt();
        if (clamped == curSpread) return;
        if (ref.read(readerSettingsProvider).pageTurnAnimation) {
          unawaited(
            _pageController!.animateToPage(
              clamped,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            ),
          );
        } else {
          _pageController!.jumpToPage(clamped);
        }
      }

      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.pageDown ||
          (key == LogicalKeyboardKey.space &&
              !ctrlOrMeta &&
              !HardwareKeyboard.instance.isShiftPressed)) {
        moveSpread(curSpread + 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight ||
          key == LogicalKeyboardKey.pageUp ||
          (key == LogicalKeyboardKey.space &&
              !ctrlOrMeta &&
              HardwareKeyboard.instance.isShiftPressed)) {
        moveSpread(curSpread - 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.home) {
        moveSpread(0);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.end) {
        moveSpread(totalSpreads - 1);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (!_scrollController.hasClients) return KeyEventResult.ignored;
    final viewportH = _scrollController.position.viewportDimension;

    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final dir = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      if (event is KeyDownEvent) {
        _heldKeyDir = dir;
        _keyHeldSince = DateTime.now();
        _nudgeKeyScroll(dir * 96.0);
      } else {
        _heldKeyDir = dir;
        _keyHeldSince ??= DateTime.now();
        if (_keyScrollTicker?.isActive != true) {
          _nudgeKeyScroll(dir * 48.0);
        }
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.pageDown) {
      _nudgeKeyScroll(viewportH * 0.85);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.pageUp) {
      _nudgeKeyScroll(-viewportH * 0.85);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space && !ctrlOrMeta) {
      final shift = HardwareKeyboard.instance.isShiftPressed;
      _nudgeKeyScroll((shift ? -1 : 1) * viewportH * 0.85);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      _animateScrollAbsolute(0.0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      _animateScrollAbsolute(_scrollController.position.maxScrollExtent);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      // RTL reading: ArrowLeft advances forward.
      _nudgeKeyScroll(viewportH * 0.72);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      // RTL reading: ArrowRight steps backward.
      _nudgeKeyScroll(-viewportH * 0.72);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _clearSelection({bool cooldown = true}) {
    _selectionAutoScrollTimer?.cancel();
    _selectionAutoScrollTimer = null;
    _selectionAutoScrollVelocity = 0.0;
    _lastDragGlobalPos = null;
    _selectionCooldownTimer?.cancel();
    if (cooldown) {
      _selectionClearCooldown = true;
      _selectionCooldownTimer = Timer(
        const Duration(milliseconds: 280),
        () => _selectionClearCooldown = false,
      );
    } else {
      _selectionClearCooldown = false;
    }
    setState(() {
      _selection = null;
      _draggingHandle = null;
    });
  }

  GlobalKey _richTextKeyFor(int blockIdx) =>
      _proseRichTextKeys.putIfAbsent(blockIdx, () => GlobalKey());

  GlobalKey _registerSliceKey(ReaderPageEntry entry) {
    final blockIdx = entry.blockIndex!;
    final k = '$blockIdx:${entry.startChar}:${entry.endChar}';
    final existing = _activeSlices[k];
    if (existing != null) {
      _activeSlices[k] = (
        blockIdx: blockIdx,
        startChar: entry.startChar,
        endChar: entry.endChar,
        sliceBlock: entry.block!,
        key: existing.key,
      );
      return existing.key;
    }
    final key = GlobalKey();
    _activeSlices[k] = (
      blockIdx: blockIdx,
      startChar: entry.startChar,
      endChar: entry.endChar,
      sliceBlock: entry.block!,
      key: key,
    );
    return key;
  }

  void _applyBrightnessSetting(ReaderSettings settings) {
    if (!isAndroidNative) return;
    final key =
        '${settings.followDeviceBrightness}:${settings.readerBrightness.toStringAsFixed(3)}';
    if (key == _lastBrightnessKey) return;
    _lastBrightnessKey = key;
    if (settings.followDeviceBrightness) {
      unawaited(ReaderBrightness.reset());
    } else {
      unawaited(
        ReaderBrightness.set(
          ReaderBrightness.sliderToLinear(settings.readerBrightness),
        ),
      );
    }
  }

  void _ensureHorizontalPagination({
    required ParsedReaderDocument doc,
    required ReaderSettings settings,
    required double pageWidth,
    required double pageHeight,
    required bool isMobile,
    required bool isDoubleSpread,
    required bool isPaywallLocked,
    required TextScaler textScaler,
  }) {
    final key = [
      doc.blocks.length,
      doc.footnotes.length,
      isPaywallLocked ? 1 : 0,
      pageWidth.round(),
      pageHeight.round(),
      settings.font.name,
      settings.fontSize.toStringAsFixed(1),
      settings.lineHeight.toStringAsFixed(2),
      settings.widthKind.name,
      settings.desktopSpread.name,
      isMobile ? 1 : 0,
      isDoubleSpread ? 1 : 0,
      textScaler.scale(10).round(),
    ].join('|');
    if (key == _paginationCacheKey && _pages.isNotEmpty) return;

    final nextPages = ReaderPaginator.paginate(
      doc: doc,
      pageWidth: pageWidth,
      pageHeight: pageHeight,
      settings: settings,
      isMobile: isMobile,
      theme: settings.theme,
      isPaywallLocked: isPaywallLocked,
      hasFootnotes: doc.footnotes.isNotEmpty,
      textScaler: textScaler,
    );
    // Lock onto exact (blockIndex, charOffset) so font/leading tweaks keep the
    // exact first visible line anchored at the top of the screen!
    final anchorPage = findPageForAnchor(
      nextPages,
      paragraphId: _lastParagraphId,
      blockIndex: _lastBlockIndex,
      charOffset: _lastCharOffset,
      percent: _scrollPercent,
    );
    final targetSpread = spreadIndexForPage(
      anchorPage,
      isDoubleSpread: isDoubleSpread,
      hasStandaloneEnd: hasStandaloneEndPage(nextPages),
      totalPages: nextPages.length,
    );
    _paginationCacheKey = key;
    _activeSlices.clear();
    _pages = nextPages;
    _currentPageIndex = anchorPage;
    _currentSpread = targetSpread;
    _lastDoubleSpread = isDoubleSpread;

    if (_pageController == null) {
      _pageController = PageController(initialPage: targetSpread);
    } else {
      final ctrl = _pageController!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || ctrl != _pageController) return;
        if (ctrl.hasClients) {
          final maxSpread = math.max(
            0,
            spreadCountForPages(
                  _pages.length,
                  isDoubleSpread: _lastDoubleSpread,
                  hasStandaloneEnd: hasStandaloneEndPage(_pages),
                ) -
                1,
          );
          ctrl.jumpToPage(targetSpread.clamp(0, maxSpread).toInt());
        }
      });
    }
  }

  void _onHorizontalSpreadChanged(int spread) {
    final doc = _doc;
    if (doc == null || _pages.isEmpty) return;
    final standaloneEnd = hasStandaloneEndPage(_pages);
    final pageIdx = primaryPageForSpread(
      spread,
      isDoubleSpread: _lastDoubleSpread,
      totalPages: _pages.length,
      hasStandaloneEnd: standaloneEnd,
    );
    final page = _pages[pageIdx];
    final totalSpreads = spreadCountForPages(
      _pages.length,
      isDoubleSpread: _lastDoubleSpread,
      hasStandaloneEnd: standaloneEnd,
    );
    final spreadPct = totalSpreads <= 1
        ? 0.0
        : (spread / (totalSpreads - 1) * 100.0).clamp(0.0, 100.0);
    final pId = page.primaryParagraphId;
    final anchor = page.firstProseAnchor;
    final isEndReached = !_isSampleLocked &&
        (spread >= totalSpreads - 1 ||
            page.entries.any((e) => e.kind == ReaderPageEntryKind.endSection) ||
            pageIdx >= _pages.length - 1);
    final topBlockIdx = page.firstBlockIndex ??
        (isEndReached ? math.max(0, doc.blocks.length - 1) : 0);
    final nextTocId = resolveActiveReaderTocId(
      doc.toc,
      topBlockIdx,
      footnotesVisible: page.hasFootnotesEntry,
      sourcesStartBlockIndex: doc.sourcesStartBlockIndex,
    );

    if (mounted) {
      setState(() {
        _currentSpread = spread;
        _currentPageIndex = pageIdx;
        _scrollPercent = isEndReached ? 100.0 : spreadPct;
        if (pId.isNotEmpty) _lastParagraphId = pId;
        if (anchor != null) {
          _lastBlockIndex = anchor.blockIndex;
          _lastCharOffset = anchor.charOffset;
        } else if (page.isCover) {
          _lastBlockIndex = null;
          _lastCharOffset = 0;
        }
        _activeTocId = nextTocId;
      });
    }

    if (_isRestoringScroll) return;
    _blockProgressSaveUntilScroll = false;
    if (pageIdx > 0) _hasUserScrolled = true;
    _timeTracker?.touch();

    if (widget.initialHtmlOverride == null) {
      if (isEndReached && !_hasAutoCompletedThisSession) {
        _hasAutoCompletedThisSession = true;
        _progressDebounce?.cancel();
        _persistProgressNow(forceCompleted: true);
      } else {
        _progressDebounce?.cancel();
        _progressDebounce = Timer(
          const Duration(milliseconds: 900),
          _persistProgressNow,
        );
      }
    }
  }

  void _jumpToHorizontalPage(
    int pageIndex, {
    bool instant = false,
  }) {
    if (_pages.isEmpty) return;
    final clampedPage = pageIndex.clamp(0, _pages.length - 1);
    final targetSpread = spreadIndexForPage(
      clampedPage,
      isDoubleSpread: _lastDoubleSpread,
      hasStandaloneEnd: hasStandaloneEndPage(_pages),
      totalPages: _pages.length,
    );
    final ctrl = _pageController;
    if (ctrl != null && ctrl.hasClients) {
      if (instant || !ref.read(readerSettingsProvider).pageTurnAnimation) {
        ctrl.jumpToPage(targetSpread);
      } else {
        unawaited(
          ctrl.animateToPage(
            targetSpread,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          ),
        );
      }
    }
    _onHorizontalSpreadChanged(targetSpread);
  }

  ({int blockIdx, int plainOffset})? _hitTestProseOffset(Offset globalPos) {
    final doc = _doc;
    if (doc == null) return null;
    final isHoriz = ref.read(readerSettingsProvider).navigationMode ==
        ReaderNavigationMode.horizontal;
    if (isHoriz) {
      for (final meta in _activeSlices.values) {
        final ro = meta.key.currentContext?.findRenderObject();
        if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) continue;
        final topLeft = ro.localToGlobal(Offset.zero);
        final rect = Rect.fromLTWH(
          topLeft.dx,
          topLeft.dy,
          ro.size.width,
          ro.size.height,
        );
        if (!rect.contains(globalPos)) continue;
        if (meta.blockIdx < 0 || meta.blockIdx >= doc.blocks.length) continue;
        final local = ro.globalToLocal(globalPos);
        final pos = ro.getPositionForOffset(local);
        final localPlain = spanOffsetToPlainOffset(meta.sliceBlock, pos.offset);
        final fullPlain = (meta.startChar + localPlain)
            .clamp(0, doc.blocks[meta.blockIdx].plainText.length);
        return (blockIdx: meta.blockIdx, plainOffset: fullPlain);
      }
      return null;
    }
    for (final entry in _proseRichTextKeys.entries) {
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

  void _handleMousePointerDown(PointerDownEvent event) {
    final isSelectDevice = event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad;
    if (!isSelectDevice || (event.buttons & kPrimaryMouseButton) == 0) {
      return;
    }
    final hit = _hitTestProseOffset(event.position);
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
      _suppressProseTapUntil = now.add(const Duration(milliseconds: 220));
      _beginSelectionAt(hit.blockIdx, event.position);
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

  void _handleMousePointerMove(PointerMoveEvent event) {
    if (_mouseDragPointer != event.pointer || _mouseDownGlobal == null) return;
    if (!_mouseDragActive) {
      if ((event.position - _mouseDownGlobal!).distance < 6.0) return;
      final anchorBlock = _mouseAnchorBlock;
      final anchorOff = _mouseAnchorOffset;
      if (anchorBlock == null || anchorOff == null) return;
      _mouseDragActive = true;
      _handleDragOffset = Offset.zero;
      setState(() {
        _selection = ReaderSelectionRange(
          startBlockIndex: anchorBlock,
          startOffset: anchorOff,
          endBlockIndex: anchorBlock,
          endOffset: anchorOff,
        );
        _draggingHandle = 'end';
        _chromeVisible = false;
        _activeNote = null;
      });
      _footnotePopover.dismiss();
    }
    _updateSelectionHandle(event.position);
  }

  void _handleMousePointerEnd(PointerEvent event) {
    if (_mouseDragPointer != event.pointer) return;
    _mouseDragPointer = null;
    _mouseDownGlobal = null;
    _mouseAnchorBlock = null;
    _mouseAnchorOffset = null;
    if (!_mouseDragActive) return;
    _mouseDragActive = false;
    _suppressProseTapUntil = DateTime.now().add(const Duration(milliseconds: 180));
    _stopHandleDrag();
    final sel = _selection;
    if (sel != null &&
        sel.startBlockIndex == sel.endBlockIndex &&
        sel.startOffset == sel.endOffset) {
      setState(() => _selection = null);
    }
  }

  ({
    int startChar,
    ReaderBlock sliceBlock,
    RenderParagraph ro,
  })? _mountedParagraphForBlock(
    int blockIdx, {
    int? plainOffsetHint,
  }) {
    final isHoriz = ref.read(readerSettingsProvider).navigationMode ==
        ReaderNavigationMode.horizontal;
    if (isHoriz) {
      ({int startChar, ReaderBlock sliceBlock, RenderParagraph ro})? fallback;
      for (final meta in _activeSlices.values) {
        if (meta.blockIdx != blockIdx) continue;
        final ro = meta.key.currentContext?.findRenderObject();
        if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) continue;
        final candidate = (
          startChar: meta.startChar,
          sliceBlock: meta.sliceBlock,
          ro: ro,
        );
        if (plainOffsetHint != null &&
            plainOffsetHint >= meta.startChar &&
            plainOffsetHint <= meta.endChar) {
          return candidate;
        }
        fallback ??= candidate;
      }
      return fallback;
    }
    final ro = _proseRichTextKeys[blockIdx]?.currentContext?.findRenderObject();
    if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) return null;
    final doc = _doc;
    if (doc == null || blockIdx < 0 || blockIdx >= doc.blocks.length) {
      return null;
    }
    return (startChar: 0, sliceBlock: doc.blocks[blockIdx], ro: ro);
  }

  void _beginSelectionAt(
    int blockIdx,
    Offset globalPosition, {
    ReaderPageEntry? sliceEntry,
  }) {
    final doc = _doc;
    if (doc == null || blockIdx < 0 || blockIdx >= doc.blocks.length) return;
    final mountedPara = _mountedParagraphForBlock(
      blockIdx,
      plainOffsetHint: sliceEntry?.startChar,
    );
    if (mountedPara == null) return;
    final rp = mountedPara.ro;
    final local = rp.globalToLocal(globalPosition);
    final pos = rp.getPositionForOffset(local);
    final localPlainPos = spanOffsetToPlainOffset(mountedPara.sliceBlock, pos.offset);
    final plainPos = (mountedPara.startChar + localPlainPos)
        .clamp(0, doc.blocks[blockIdx].plainText.length);
    final word = findPersianWordRange(doc.blocks[blockIdx].plainText, plainPos);
    if (word == null) return;

    HapticFeedback.selectionClick();
    setState(() {
      _selection = ReaderSelectionRange(
        startBlockIndex: blockIdx,
        startOffset: word.start,
        endBlockIndex: blockIdx,
        endOffset: word.end,
      );
      _draggingHandle = null;
      _chromeVisible = false;
      _activeNote = null;
    });
    _footnotePopover.dismiss();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _stopHandleDrag() {
    _selectionAutoScrollTimer?.cancel();
    _selectionAutoScrollTimer = null;
    _selectionAutoScrollVelocity = 0.0;
    _lastDragGlobalPos = null;
    if (mounted) {
      setState(() => _draggingHandle = null);
    }
  }

  void _beginHandleDrag(
    String handle,
    Offset pointerGlobal,
    Offset anchorGlobal,
  ) {
    final dyDiff = (anchorGlobal.dy - pointerGlobal.dy).clamp(-30.0, 6.0);
    final dxDiff = (anchorGlobal.dx - pointerGlobal.dx).clamp(-16.0, 16.0);
    _handleDragOffset = Offset(dxDiff, dyDiff);
    _lastDragGlobalPos = pointerGlobal;
    setState(() => _draggingHandle = handle);
  }

  void _updateSelectionAutoScroll(Offset pointerGlobal) {
    _lastDragGlobalPos = pointerGlobal;
    final stackRo = _readerStackKey.currentContext?.findRenderObject();
    if (stackRo is! RenderBox || !stackRo.attached || !stackRo.hasSize) {
      _selectionAutoScrollVelocity = 0.0;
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
    _selectionAutoScrollVelocity = velocity;
    if (velocity == 0.0) {
      _selectionAutoScrollTimer?.cancel();
      _selectionAutoScrollTimer = null;
      return;
    }
    _selectionAutoScrollTimer ??= Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        if (!mounted ||
            _draggingHandle == null ||
            _selectionAutoScrollVelocity == 0.0 ||
            !_scrollController.hasClients) {
          _selectionAutoScrollTimer?.cancel();
          _selectionAutoScrollTimer = null;
          return;
        }
        final pos = _scrollController.position;
        final next = (_scrollController.offset + _selectionAutoScrollVelocity)
            .clamp(0.0, pos.maxScrollExtent);
        if ((next - _scrollController.offset).abs() < 0.2) return;
        _scrollController.jumpTo(next);
        final last = _lastDragGlobalPos;
        if (last != null) {
          _updateSelectionHandle(last, fromAutoScroll: true);
        }
      },
    );
  }

  void _updateSelectionHandle(
    Offset globalPosition, {
    bool fromAutoScroll = false,
  }) {
    final doc = _doc;
    final sel = _selection;
    final activeHandle = _draggingHandle;
    if (doc == null || sel == null || activeHandle == null) return;

    if (!fromAutoScroll) {
      _updateSelectionAutoScroll(globalPosition);
    }

    final target = globalPosition + _handleDragOffset;
    int? hitIdx;
    int hitStartChar = 0;
    ReaderBlock? hitSliceBlock;
    RenderParagraph? hitRp;
    var bestDist = double.infinity;

    final isHoriz = ref.read(readerSettingsProvider).navigationMode ==
        ReaderNavigationMode.horizontal;
    if (isHoriz) {
      for (final meta in _activeSlices.values) {
        final ro = meta.key.currentContext?.findRenderObject();
        if (ro is! RenderParagraph || !ro.attached || !ro.hasSize) continue;
        final topLeft = ro.localToGlobal(Offset.zero);
        final bottom = topLeft.dy + ro.size.height;
        final dist = target.dy < topLeft.dy
            ? topLeft.dy - target.dy
            : (target.dy > bottom ? target.dy - bottom : 0.0);
        if (dist < bestDist) {
          bestDist = dist;
          hitIdx = meta.blockIdx;
          hitStartChar = meta.startChar;
          hitSliceBlock = meta.sliceBlock;
          hitRp = ro;
          if (dist == 0.0) break;
        }
      }
    } else {
      for (final entry in _proseRichTextKeys.entries) {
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
          hitStartChar = 0;
          hitSliceBlock =
              entry.key < doc.blocks.length ? doc.blocks[entry.key] : null;
          hitRp = ro;
          if (dist == 0.0) break;
        }
      }
    }

    if (hitIdx == null ||
        hitRp == null ||
        hitSliceBlock == null ||
        hitIdx >= doc.blocks.length) {
      return;
    }
    final local = hitRp.globalToLocal(target);
    final pos = hitRp.getPositionForOffset(local);
    final plainOff = (hitStartChar +
            spanOffsetToPlainOffset(hitSliceBlock, pos.offset))
        .clamp(0, doc.blocks[hitIdx].plainText.length);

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
      _selection = ReaderSelectionRange(
        startBlockIndex: sBlock,
        startOffset: sOff,
        endBlockIndex: eBlock,
        endOffset: eOff,
      );
      _draggingHandle = nextDragging;
    });
  }

  String _extractSelectionText(ReaderSelectionRange sel, ParsedReaderDocument doc) {
    final parts = <String>[];
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final block = doc.blocks[i];
      if (block.type != ReaderBlockType.paragraph &&
          block.type != ReaderBlockType.blockquote) {
        continue;
      }
      final slice = sel.sliceForBlock(i, block.plainText.length);
      if (slice == null) continue;
      final chunk = block.plainText.substring(slice.start, slice.end).trim();
      if (chunk.isNotEmpty) parts.add(chunk);
    }
    return parts.join('\n').trim();
  }

  List<List<QuoteStyledRun>> _extractSelectionStyledParagraphs(
    ReaderSelectionRange sel,
    ParsedReaderDocument doc,
  ) =>
      extractQuoteStyledParagraphs(sel, doc);

  bool _hasAnnotationOverlap(
    String paragraphId,
    int start,
    int end, {
    String? excludeNoteId,
  }) {
    final hitsHighlight = _highlights.any(
      (h) =>
          h.paragraphId == paragraphId &&
          start < h.endOffset &&
          end > h.startOffset,
    );
    if (hitsHighlight) return true;
    return _notes.any(
      (n) =>
          n.id != excludeNoteId &&
          n.paragraphId == paragraphId &&
          n.startOffset != null &&
          n.endOffset != null &&
          start < n.endOffset! &&
          end > n.startOffset!,
    );
  }

  String _overlapErrorMessage(
    String paragraphId,
    int start,
    int end, {
    required bool forNote,
  }) {
    final hitsNote = _notes.any(
      (n) =>
          n.paragraphId == paragraphId &&
          n.startOffset != null &&
          n.endOffset != null &&
          start < n.endOffset! &&
          end > n.startOffset!,
    );
    if (hitsNote) {
      return 'این بخش دارای یادداشت است؛ برای تغییر، روی آن بزنید.';
    }
    return forNote
        ? 'این بخش برجسته شده‌است و نمی‌توان هم‌زمان روی آن یادداشت گذاشت.'
        : 'این بخش قبلاً برجسته شده‌است.';
  }

  bool _wasJustClearingSelection() => _selectionClearCooldown;

  Future<void> _highlightCurrentSelection(String color) async {
    final doc = _doc;
    final sel = _selection;
    if (doc == null || sel == null || sel.isEmpty) return;
    final slices = <({ReaderBlock block, int start, int end, String text})>[];
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final block = doc.blocks[i];
      if (block.type != ReaderBlockType.paragraph &&
          block.type != ReaderBlockType.blockquote) {
        continue;
      }
      final slice = sel.sliceForBlock(i, block.plainText.length);
      if (slice == null) continue;
      final picked = block.plainText.substring(slice.start, slice.end).trim();
      if (picked.isNotEmpty) {
        slices.add((block: block, start: slice.start, end: slice.end, text: picked));
      }
    }
    _clearSelection(cooldown: false);
    if (slices.isEmpty) return;
    final overlappingSlice = slices
        .where((s) => _hasAnnotationOverlap(s.block.id, s.start, s.end))
        .firstOrNull;
    if (overlappingSlice != null) {
      _showToast(
        _overlapErrorMessage(
          overlappingSlice.block.id,
          overlappingSlice.start,
          overlappingSlice.end,
          forNote: false,
        ),
        durationMs: 2200,
      );
      return;
    }
    var appliedAny = false;
    for (final s in slices) {
      final ok = await _applyHighlight(
        paragraphId: s.block.id,
        startOffset: s.start,
        endOffset: s.end,
        selectedText: s.text,
        color: color,
      );
      if (ok) appliedAny = true;
    }
    if (appliedAny) {
      _showToast('متن برجسته شد.', durationMs: 1500);
    }
  }

  Future<void> _noteCurrentSelection() async {
    final doc = _doc;
    final sel = _selection;
    if (doc == null || sel == null || sel.isEmpty) return;
    if (sel.startBlockIndex < 0 || sel.startBlockIndex >= doc.blocks.length) {
      _clearSelection();
      return;
    }
    final firstBlock = doc.blocks[sel.startBlockIndex];
    final firstSlice = sel.sliceForBlock(
      sel.startBlockIndex,
      firstBlock.plainText.length,
    );
    final selectedText = _extractSelectionText(sel, doc);
    String? overlapMessage;
    for (var i = sel.startBlockIndex; i <= sel.endBlockIndex; i++) {
      if (i < 0 || i >= doc.blocks.length) continue;
      final blk = doc.blocks[i];
      final sl = sel.sliceForBlock(i, blk.plainText.length);
      if (sl != null && _hasAnnotationOverlap(blk.id, sl.start, sl.end)) {
        overlapMessage = _overlapErrorMessage(
          blk.id,
          sl.start,
          sl.end,
          forNote: true,
        );
        break;
      }
    }
    _clearSelection(cooldown: false);
    if (firstSlice == null || selectedText.isEmpty) return;
    if (overlapMessage != null) {
      _showToast(overlapMessage, durationMs: 2200);
      return;
    }
    await _openNoteEditor(
      paragraphId: firstBlock.id,
      startOffset: firstSlice.start,
      endOffset: firstSlice.end,
      selectedText: selectedText,
    );
  }

  Future<void> _pullRemoteAnnotations(
    ReaderSyncService sync, {
    String initialLocalParagraphId = '',
    double initialLocalPercent = 0.0,
    DateTime? initialLocalUpdatedAt,
  }) async {
    final merged = await sync.pullRemoteAnnotations(widget.slug);
    if (!mounted || merged == null) return;
    setState(() {
      _highlights = merged.highlights;
      _notes = merged.notes;
      _bookmarks = merged.bookmarks;
    });
    await _handleCrossDeviceSync(
      sync,
      merged,
      localParagraphId: _lastParagraphId.isNotEmpty
          ? _lastParagraphId
          : initialLocalParagraphId,
      localPercent: _scrollPercent > 0 ? _scrollPercent : initialLocalPercent,
      localUpdatedAt: _localProgressUpdatedAt ?? initialLocalUpdatedAt,
    );
  }

  Future<void> _handleCrossDeviceSync(
    ReaderSyncService sync,
    ReaderAnnotationsBundle merged, {
    required String localParagraphId,
    required double localPercent,
    required DateTime? localUpdatedAt,
  }) async {
    final plan = ReaderSyncService.planCrossDeviceRestore(
      localParagraphId: localParagraphId,
      localScrollPercent: localPercent,
      localUpdatedAt: localUpdatedAt,
      remote: merged.remoteProgress,
    );

    if (plan.action == CrossDeviceRestoreAction.silentCloud) {
      await _scrollToParagraphId(
        plan.targetParagraphId ?? '',
        fallbackPercent: plan.targetPercentage,
      );
      if (plan.targetParagraphId != null &&
          plan.targetParagraphId!.isNotEmpty) {
        final stamp = await sync.saveLocalProgressOnly(
          contentSlug: widget.slug,
          paragraphId: plan.targetParagraphId!,
          scrollPercent: (plan.remote?.isCompleted ?? false)
              ? 100.0
              : (plan.targetPercentage ?? 0.0),
          updatedAtOverride: plan.remote?.updatedAt,
          synced: true,
        );
        if (mounted) _localProgressUpdatedAt = stamp;
      }
      return;
    }

    if (plan.action == CrossDeviceRestoreAction.pushLocal) {
      if (localParagraphId.startsWith('p-') &&
          !localParagraphId.startsWith('p-auto-')) {
        final stamp = await sync.saveProgress(
          contentSlug: widget.slug,
          paragraphId: localParagraphId,
          scrollPercent: localPercent,
          isSampleLocked: _isSampleLocked,
          updatedAtOverride: localUpdatedAt,
        );
        if (mounted) _localProgressUpdatedAt = stamp;
      }
      return;
    }

    if (plan.action != CrossDeviceRestoreAction.promptUser) return;
    if (!mounted || _disposing) return;

    final settings = ref.read(readerSettingsProvider);
    final choice = await showDialog<CrossDeviceSyncChoice>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (_) => ReaderCrossDeviceSyncDialog(theme: settings.theme),
    );
    if (!mounted || _disposing) return;

    if (choice == CrossDeviceSyncChoice.useCloud) {
      _blockProgressSaveUntilScroll = false;
      await _scrollToParagraphId(
        plan.targetParagraphId ?? '',
        fallbackPercent: plan.targetPercentage,
      );
      if (plan.targetParagraphId != null &&
          plan.targetParagraphId!.isNotEmpty) {
        final stamp = await sync.saveLocalProgressOnly(
          contentSlug: widget.slug,
          paragraphId: plan.targetParagraphId!,
          scrollPercent: (plan.remote?.isCompleted ?? false)
              ? 100.0
              : (plan.targetPercentage ?? 0.0),
          updatedAtOverride: plan.remote?.updatedAt,
          synced: true,
        );
        if (mounted) _localProgressUpdatedAt = stamp;
      }
    } else if (choice == CrossDeviceSyncChoice.useLocal) {
      _blockProgressSaveUntilScroll = false;
      final pushId = localParagraphId.startsWith('p-')
          ? localParagraphId
          : _resolveFirstRealParagraphId();
      if (pushId.isNotEmpty) {
        final stamp = await sync.saveProgress(
          contentSlug: widget.slug,
          paragraphId: pushId,
          scrollPercent: localPercent,
          isSampleLocked: _isSampleLocked,
        );
        if (mounted) _localProgressUpdatedAt = stamp;
      }
    } else {
      _blockProgressSaveUntilScroll = true;
    }
  }

  String _resolveFirstRealParagraphId() {
    final doc = _doc;
    if (doc == null) return '';
    for (final b in doc.blocks) {
      if (b.id.startsWith('p-') && !b.id.startsWith('p-auto-')) return b.id;
    }
    for (final b in doc.blocks) {
      if (b.id.startsWith('p-')) return b.id;
    }
    return '';
  }

  String _resolveVisibleParagraphId(ParsedReaderDocument doc, int approxIdx) {
    final topEdge = mounted
        ? math.max(MediaQuery.paddingOf(context).top, 16.0) + 24.0
        : 40.0;
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      if (!b.id.startsWith('p-') || b.id.startsWith('p-auto-')) continue;
      final ctx = _blockKeys[i]?.currentContext;
      if (ctx == null || !ctx.mounted) continue;
      final ro = ctx.findRenderObject();
      if (ro is RenderBox && ro.attached && ro.hasSize) {
        final topY = ro.localToGlobal(Offset.zero).dy;
        final bottomY = topY + ro.size.height;
        if (bottomY > topEdge && topY < MediaQuery.sizeOf(context).height) {
          return b.id;
        }
      }
    }
    for (var d = 0; d < doc.blocks.length; d++) {
      for (final idx in [approxIdx + d, approxIdx - d]) {
        if (idx >= 0 && idx < doc.blocks.length) {
          final id = doc.blocks[idx].id;
          if (id.startsWith('p-') && !id.startsWith('p-auto-')) return id;
        }
      }
    }
    return '';
  }

  Future<void> _scrollToParagraphId(
    String paragraphId, {
    double? fallbackPercent,
    bool instant = false,
  }) async {
    final doc = _doc;
    final isHoriz =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (doc != null && isHoriz && _pages.isNotEmpty) {
      final target = findPageForAnchor(
        _pages,
        paragraphId: paragraphId,
        percent: fallbackPercent,
      );
      _isRestoringScroll = true;
      try {
        _jumpToHorizontalPage(target, instant: true);
      } finally {
        _isRestoringScroll = false;
        if (mounted && _awaitingInitialRestore) {
          setState(() => _awaitingInitialRestore = false);
        }
      }
      return;
    }
    if (doc == null || !_scrollController.hasClients) {
      if (mounted && _awaitingInitialRestore) {
        setState(() => _awaitingInitialRestore = false);
      }
      return;
    }
    _isRestoringScroll = true;
    try {
      var jumped = false;
      if (paragraphId.isNotEmpty) {
        final idx = doc.blocks.indexWhere((b) => b.id == paragraphId);
        if (idx >= 0) {
          await _jumpToTarget(idx, flash: false, instant: instant);
          jumped = true;
        }
      }
      if (!jumped &&
          (fallbackPercent ?? 0.0) > 1.0 &&
          _scrollController.hasClients) {
        final maxExtent = _scrollController.position.maxScrollExtent;
        if (maxExtent > 0) {
          _scrollController.jumpTo(
            (((fallbackPercent ?? 0.0) / 100.0) * maxExtent)
                .clamp(0.0, maxExtent),
          );
        }
      }
      if (mounted && _scrollController.hasClients) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || !_scrollController.hasClients) return;
        final weighted = _computeWeightedReadingState(doc);
        final pct = !_isSampleLocked && _hasReachedStoryEnd(doc)
            ? 100.0
            : (weighted.pct > 0.0 ? weighted.pct : (fallbackPercent ?? 0.0));
        setState(() {
          _scrollPercent = pct;
          if (paragraphId.startsWith('p-')) {
            _lastParagraphId = paragraphId;
          }
          _awaitingInitialRestore = false;
        });
      }
    } finally {
      _isRestoringScroll = false;
      if (mounted && _awaitingInitialRestore) {
        setState(() => _awaitingInitialRestore = false);
      }
    }
  }

  Future<void> _bookmarkCurrentSelection() async {
    final doc = _doc;
    final sel = _selection;
    if (doc == null || sel == null || sel.isEmpty) return;
    if (sel.startBlockIndex < 0 || sel.startBlockIndex >= doc.blocks.length) {
      _clearSelection();
      return;
    }
    final firstBlock = doc.blocks[sel.startBlockIndex];
    final snippet = _extractSelectionText(sel, doc);
    _clearSelection(cooldown: false);
    if (firstBlock.type != ReaderBlockType.paragraph &&
        firstBlock.type != ReaderBlockType.blockquote) {
      _showToast('نشان فقط روی بندهای متن می‌نشیند.', durationMs: 2000);
      return;
    }
    if (_bookmarks.any((b) => b.paragraphId == firstBlock.id)) {
      _showToast('این بخش از قبل نشان دارد.', durationMs: 2000);
      return;
    }
    await _toggleBookmark(
      paragraphId: firstBlock.id,
      snippet: snippet.isNotEmpty ? snippet : firstBlock.plainText,
    );
  }

  void _shareCurrentSelection(ReaderSettings settings) {
    final doc = _doc;
    final sel = _selection;
    if (doc == null || sel == null || sel.isEmpty) return;
    final quote = _extractSelectionText(sel, doc);
    final styledParagraphs = _extractSelectionStyledParagraphs(sel, doc);
    _clearSelection(cooldown: false);
    if (quote.isEmpty) return;
    if (quote.length > 900) {
      _showToast('لطفاً متن کوتاه‌تری انتخاب کنید.', durationMs: 3000);
      return;
    }
    _openQuoteCard(
      quote,
      settings,
      styledParagraphs: styledParagraphs,
    );
  }

  bool _hasReachedStoryEnd(ParsedReaderDocument doc) {
    if (_isSampleLocked) return false;
    final viewportH = MediaQuery.sizeOf(context).height;
    int? lastProseIdx;
    for (var i = doc.blocks.length - 1; i >= 0; i--) {
      final type = doc.blocks[i].type;
      if (type == ReaderBlockType.paragraph ||
          type == ReaderBlockType.blockquote ||
          type == ReaderBlockType.listItem ||
          type == ReaderBlockType.poem ||
          type == ReaderBlockType.pullquote) {
        lastProseIdx = i;
        break;
      }
    }
    if (lastProseIdx == null) return false;
    final ro = _blockKeys[lastProseIdx]?.currentContext?.findRenderObject();
    if (ro is RenderBox && ro.attached && ro.hasSize) {
      final bottomY = ro.localToGlobal(Offset(0, ro.size.height)).dy;
      return bottomY <= viewportH + 40.0;
    }
    final fnRo = _footnotesSectionKey.currentContext?.findRenderObject();
    if (fnRo is RenderBox && fnRo.attached && fnRo.hasSize) {
      final topY = fnRo.localToGlobal(Offset.zero).dy;
      if (topY < viewportH) return true;
    }
    return false;
  }

  ({double pct, int topBlockIdx}) _computeWeightedReadingState(
    ParsedReaderDocument doc,
  ) {
    if (doc.blocks.isEmpty) return (pct: 0.0, topBlockIdx: 0);
    if (_cumWeights.length != doc.blocks.length + 1) {
      _cumWeights = buildCumulativeBlockWeights(doc.blocks);
    }
    if (_scrollController.hasClients && _scrollController.offset <= 2.0) {
      return (pct: 0.0, topBlockIdx: 0);
    }

    final media = MediaQuery.of(context);
    final topLine = math.max(media.padding.top, 16.0) + 24.0;
    final botLine =
        math.max(topLine + 40.0, media.size.height - media.padding.bottom);

    int? topIdx;
    double topIntra = 0.0;
    int? botIdx;
    double botIntra = 0.0;
    int? firstMountedIdx;
    double firstMountedTopY = 0.0;
    int? maxMountedIdx;

    for (final entry in _blockKeys.entries) {
      final idx = entry.key;
      if (idx < 0 || idx >= doc.blocks.length) continue;
      final ro = entry.value.currentContext?.findRenderObject();
      if (ro is! RenderBox || !ro.attached || !ro.hasSize) continue;
      final topY = ro.localToGlobal(Offset.zero).dy;
      final h = math.max(1.0, ro.size.height);
      final bottomY = topY + h;

      if (firstMountedIdx == null || idx < firstMountedIdx) {
        firstMountedIdx = idx;
        firstMountedTopY = topY;
      }
      if (maxMountedIdx == null || idx > maxMountedIdx) {
        maxMountedIdx = idx;
      }

      if (bottomY > topLine && (topIdx == null || idx < topIdx)) {
        topIdx = idx;
        topIntra = ((topLine - topY) / h).clamp(0.0, 1.0);
      }
      if (topY < botLine && (botIdx == null || idx > botIdx)) {
        botIdx = idx;
        botIntra = ((botLine - topY) / h).clamp(0.0, 1.0);
      }
    }

    if (topIdx == null || botIdx == null) {
      final fnRo = _footnotesSectionKey.currentContext?.findRenderObject();
      if (fnRo is RenderBox && fnRo.attached && fnRo.hasSize) {
        return (pct: 100.0, topBlockIdx: doc.blocks.length - 1);
      }
      final fallbackIdx = (maxMountedIdx ?? 0).clamp(0, doc.blocks.length - 1);
      final max = _scrollController.hasClients
          ? _scrollController.position.maxScrollExtent
          : 0.0;
      final fallbackPct = max > 0
          ? (_scrollController.offset / max * 100.0).clamp(0.0, 99.9)
          : _scrollPercent;
      return (pct: fallbackPct, topBlockIdx: fallbackIdx);
    }

    const headerWeight = 320.0;
    final total = _cumWeights.last + headerWeight;
    if (total <= 0) return (pct: 0.0, topBlockIdx: topIdx);

    var headerOffset = headerWeight;
    if (firstMountedIdx == 0 && firstMountedTopY > topLine && topIdx == 0 && topIntra <= 0.0) {
      final scOff = _scrollController.hasClients ? _scrollController.offset : 0.0;
      final headerSpan = math.max(1.0, scOff + firstMountedTopY - topLine);
      headerOffset = headerWeight * (scOff / headerSpan).clamp(0.0, 1.0);
    }

    final wTop = _cumWeights[topIdx + 1] - _cumWeights[topIdx];
    final wBot = _cumWeights[botIdx + 1] - _cumWeights[botIdx];
    final topFrac =
        ((headerOffset + _cumWeights[topIdx] + topIntra.clamp(0.0, 1.0) * wTop) /
                total)
            .clamp(0.0, 1.0);
    final botFrac =
        ((headerWeight + _cumWeights[botIdx] + botIntra.clamp(0.0, 1.0) * wBot) /
                total)
            .clamp(topFrac, 1.0);
    final viewportFrac = (botFrac - topFrac).clamp(0.0, 0.99);
    final denom = math.max(0.01, 1.0 - viewportFrac);
    final pct = ((topFrac / denom) * 100.0).clamp(0.0, 99.9);
    return (pct: pct, topBlockIdx: topIdx);
  }

  String _computeActiveTocId(ParsedReaderDocument doc, int topBlockIdx) {
    var footnotesVisible = false;
    final fnRo = _footnotesSectionKey.currentContext?.findRenderObject();
    if (fnRo is RenderBox && fnRo.attached && fnRo.hasSize) {
      final topAnchor = MediaQuery.paddingOf(context).top + 88.0;
      final fnTop = fnRo.localToGlobal(Offset.zero).dy;
      if (fnTop <= topAnchor + 140.0) {
        footnotesVisible = true;
      }
    }
    if (!footnotesVisible &&
        doc.footnotes.isNotEmpty &&
        _scrollController.hasClients &&
        _scrollController.position.maxScrollExtent > 0 &&
        _scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 120.0) {
      footnotesVisible = true;
    }
    return resolveActiveReaderTocId(
      doc.toc,
      topBlockIdx,
      footnotesVisible: footnotesVisible,
      sourcesStartBlockIndex: doc.sourcesStartBlockIndex,
    );
  }

  void _onScroll() {
    _keepAwake.touch();
    if (_footnotePopover.isOpen) {
      _footnotePopover.dismiss();
      if (_activeFootnoteId != null && mounted) {
        setState(() => _activeFootnoteId = null);
      }
    }
    if (_selection != null && mounted) {
      setState(() {});
    }
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.maxScrollExtent <= 0) return;

    final now = DateTime.now();
    if (now.difference(_lastScrollComputeAt) >=
        const Duration(milliseconds: 120)) {
      _lastScrollComputeAt = now;
      _syncScrollProgressNow();
    }
    _scrollSettleTimer?.cancel();
    _scrollSettleTimer = Timer(
      const Duration(milliseconds: 140),
      () {
        if (!mounted || _disposing) return;
        _lastScrollComputeAt = DateTime.now();
        _syncScrollProgressNow();
      },
    );
  }

  Future<void> _restoreVerticalAfterModeSwitch({
    required String anchorId,
    required int? anchorBlockIndex,
    required double fallbackPercent,
  }) async {
    try {
      for (var attempt = 0; attempt < 6; attempt++) {
        if (!mounted || _disposing) return;
        if (_scrollController.hasClients &&
            _scrollController.position.maxScrollExtent > 0) {
          break;
        }
        await WidgetsBinding.instance.endOfFrame;
      }
      if (!mounted || _disposing) return;
      final doc = _doc;
      if (doc != null &&
          anchorBlockIndex != null &&
          anchorBlockIndex >= 0 &&
          anchorBlockIndex < doc.blocks.length &&
          _scrollController.hasClients) {
        await _jumpToTarget(anchorBlockIndex, flash: false, instant: true);
        if (mounted && _scrollController.hasClients) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || !_scrollController.hasClients) return;
          final weighted = _computeWeightedReadingState(doc);
          setState(() {
            _scrollPercent = !_isSampleLocked && _hasReachedStoryEnd(doc)
                ? 100.0
                : (weighted.pct > 0.0 ? weighted.pct : fallbackPercent);
            _lastBlockIndex = anchorBlockIndex;
            _lastCharOffset = 0;
            if (anchorId.startsWith('p-')) _lastParagraphId = anchorId;
          });
        }
        return;
      }
      await _scrollToParagraphId(
        anchorId,
        fallbackPercent: fallbackPercent,
        instant: true,
      );
    } finally {
      _isRestoringScroll = false;
    }
  }

  void _syncScrollProgressNow() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;

    final doc = _doc;
    var reachedEndNow = false;
    if (doc != null && doc.blocks.isNotEmpty) {
      final weighted = _computeWeightedReadingState(doc);
      var pct = weighted.pct;
      if (!_isRestoringScroll &&
          !_hasAutoCompletedThisSession &&
          _hasReachedStoryEnd(doc)) {
        reachedEndNow = true;
        _hasAutoCompletedThisSession = true;
        pct = 100.0;
      }
      final topBlockIdx = weighted.topBlockIdx;
      if (!_isRestoringScroll) {
        _lastBlockIndex = topBlockIdx;
        _lastCharOffset = 0;
        final blockId = _resolveVisibleParagraphId(doc, topBlockIdx);
        if (blockId.isNotEmpty) {
          _lastParagraphId = blockId;
        }
      }
      final nextTocId = _computeActiveTocId(doc, topBlockIdx);
      if (reachedEndNow ||
          (pct - _scrollPercent).abs() >= 0.4 ||
          nextTocId != _activeTocId) {
        setState(() {
          _scrollPercent = pct;
          _activeTocId = nextTocId;
        });
      }
    } else {
      final pct = (_scrollController.offset / max * 100.0).clamp(0.0, 100.0);
      if ((pct - _scrollPercent).abs() >= 0.8) {
        setState(() => _scrollPercent = pct);
      }
    }

    if (_isRestoringScroll) return;
    _blockProgressSaveUntilScroll = false;
    if (reachedEndNow || _scrollController.offset > 0) {
      _hasUserScrolled = true;
    }
    _timeTracker?.touch();

    if (widget.initialHtmlOverride == null) {
      if (reachedEndNow) {
        _progressDebounce?.cancel();
        _persistProgressNow(forceCompleted: true);
      } else {
        _progressDebounce?.cancel();
        _progressDebounce = Timer(
          const Duration(milliseconds: 900),
          _persistProgressNow,
        );
      }
    }
  }

  void _persistProgressNow({bool forceCompleted = false}) {
    if (!forceCompleted && (!_hasUserScrolled || _scrollPercent <= 0.0)) {
      return;
    }
    if (widget.initialHtmlOverride != null ||
        _doc == null ||
        _isSampleLocked ||
        _isRestoringScroll ||
        _blockProgressSaveUntilScroll) {
      return;
    }
    final pId = (_lastParagraphId.startsWith('p-') &&
            !_lastParagraphId.startsWith('p-auto-'))
        ? _lastParagraphId
        : _resolveFirstRealParagraphId();
    if (pId.isEmpty) return;
    final now = DateTime.now();
    _localProgressUpdatedAt = now;
    final completed = forceCompleted || (!_isSampleLocked && _scrollPercent >= 99.0);
    final container = _container ??
        (mounted ? ProviderScope.containerOf(context, listen: false) : null);
    final sync = _syncService ??
        (mounted ? ref.read(readerSyncServiceProvider) : null);
    if (sync == null) return;
    final lib = _libraryService ??
        (mounted ? ref.read(libraryServiceProvider) : null);
    final timeTracker = _timeTracker;
    void invalidateReadingLists() {
      try {
        container?.invalidate(librarySnapshotProvider);
        container?.invalidate(continueReadingProvider);
      } catch (_) {}
    }

    unawaited(() async {
      await sync.saveProgress(
        contentSlug: widget.slug,
        paragraphId: pId,
        scrollPercent: completed ? 100.0 : _scrollPercent,
        isSampleLocked: _isSampleLocked,
        forceCompleted: completed,
        updatedAtOverride: now,
        onLocalSaved: invalidateReadingLists,
      );
      if (completed && lib != null) {
        unawaited(timeTracker?.markFinished());
        final want = await lib.loadWantSlugs();
        if (want.contains(normalizeWorkSlug(widget.slug))) {
          await lib.toggleWorkInShelf(shelfId: kWantShelfId, slug: widget.slug);
        }
      }
      invalidateReadingLists();
    }());
  }

  void _seekToPercent(double pct) {
    final clampedPct = pct.clamp(0.0, 100.0);
    if (clampedPct > 0) _hasUserScrolled = true;
    final isHoriz =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (isHoriz && _pages.isNotEmpty) {
      final targetPage = findPageForAnchor(_pages, percent: clampedPct);
      _jumpToHorizontalPage(targetPage, instant: true);
      return;
    }
    if (!_scrollController.hasClients) return;
    final gen = ++_seekGeneration;
    setState(() => _scrollPercent = clampedPct);

    final doc = _doc;
    if (doc == null || doc.blocks.isEmpty) {
      final max = _scrollController.position.maxScrollExtent;
      _scrollController.jumpTo(((clampedPct / 100.0) * max).clamp(0.0, max));
      return;
    }

    if (clampedPct >= 99.8 && !_isSampleLocked && doc.footnotes.isNotEmpty) {
      unawaited(_scrollToFootnotes());
      return;
    }

    if (_cumWeights.length != doc.blocks.length + 1) {
      _cumWeights = buildCumulativeBlockWeights(doc.blocks);
    }
    final targetIdx = blockIndexForProgressPercent(_cumWeights, clampedPct);
    unawaited(_convergeSeekTarget(targetIdx, clampedPct, gen));
  }

  Future<void> _convergeSeekTarget(
    int targetIdx,
    double requestedPct,
    int gen,
  ) async {
    final doc = _doc;
    if (doc == null || !mounted || !_scrollController.hasClients) return;
    await _jumpToTarget(
      targetIdx,
      flash: false,
      instant: true,
      shouldContinue: () => mounted && _seekGeneration == gen,
    );
    if (!mounted || _seekGeneration != gen || !_scrollController.hasClients) {
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _seekGeneration != gen || !_scrollController.hasClients) {
      return;
    }
    final settledState = _computeWeightedReadingState(doc);
    final settled = settledState.pct;
    final nextTocId = _computeActiveTocId(doc, settledState.topBlockIdx);
    if ((settled - _scrollPercent).abs() >= 0.4 ||
        (_scrollPercent - requestedPct).abs() > 2.0 ||
        nextTocId != _activeTocId) {
      setState(() {
        _scrollPercent = settled;
        _activeTocId = nextTocId;
      });
    }
  }

  Future<void> _jumpToTarget(
    int index, {
    int? startOffset,
    int? endOffset,
    String? footnoteId,
    int? footnoteNumber,
    bool isBookmark = false,
    bool isHeading = false,
    bool flash = true,
    bool instant = false,
    bool Function()? shouldContinue,
  }) async {
    final doc = _doc;
    if (doc == null || index < 0 || index >= doc.blocks.length) return;
    bool alive() =>
        mounted && (shouldContinue == null || shouldContinue());

    final isHoriz =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (isHoriz && _pages.isNotEmpty) {
      int? targetOffset = startOffset;
      if (targetOffset == null &&
          (footnoteId != null || footnoteNumber != null)) {
        for (final r in doc.blocks[index].footnoteRefs) {
          if ((footnoteId != null && r.id == footnoteId) ||
              (footnoteNumber != null && r.number == footnoteNumber)) {
            targetOffset = r.offset;
            break;
          }
        }
      }
      final targetPage = findPageForAnchor(
        _pages,
        blockIndex: index,
        charOffset: targetOffset,
      );
      _jumpToHorizontalPage(targetPage, instant: instant);
      if (!mounted || !flash) return;
      _flashTimer?.cancel();
      setState(() {
        _jumpFlash = ReaderJumpFlashState(
          blockIndex: index,
          startOffset: startOffset,
          endOffset: endOffset,
          footnoteId: footnoteId,
          footnoteNumber: footnoteNumber,
          isBookmark: isBookmark,
          isHeading: isHeading,
        );
      });
      _flashTimer = Timer(const Duration(milliseconds: 2200), () {
        if (mounted) setState(() => _jumpFlash = null);
      });
      return;
    }

    // 1. Bring off-screen block into ListView's viewport using precomputed
    // cumulative weights + multi-pass convergence (up to 24 frames).
    if (_blockKeys[index]?.currentContext == null &&
        _scrollController.hasClients) {
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (maxExtent > 0) {
        if (_cumWeights.length != doc.blocks.length + 1) {
          _cumWeights = buildCumulativeBlockWeights(doc.blocks);
        }
        const coverWeight = 420.0;
        final totalWeight = coverWeight + _cumWeights.last;
        final targetWeight = coverWeight + _cumWeights[index];
        final est =
            ((targetWeight / totalWeight) * maxExtent).clamp(0.0, maxExtent);
        _scrollController.jumpTo(est);
        await WidgetsBinding.instance.endOfFrame;

        for (var pass = 0; pass < 48; pass++) {
          if (!alive() || _blockKeys[index]?.currentContext != null) break;
          final curMax = _scrollController.position.maxScrollExtent;
          final cur = _scrollController.offset;
          final viewportH = _scrollController.position.viewportDimension;
          if (index == 0) {
            if (cur > 0) {
              _scrollController.jumpTo(0.0);
              await WidgetsBinding.instance.endOfFrame;
              continue;
            }
            break;
          }
          int? minMounted;
          int? maxMounted;
          for (final entry in _blockKeys.entries) {
            if (entry.value.currentContext != null) {
              if (minMounted == null || entry.key < minMounted) {
                minMounted = entry.key;
              }
              if (maxMounted == null || entry.key > maxMounted) {
                maxMounted = entry.key;
              }
            }
          }
          if (minMounted == null || maxMounted == null) {
            // Viewer may be standing in _ReaderEndSection beyond the last block;
            // step upward one viewport to re-mount block items.
            if (cur <= 0.5) break;
            final stepUp = (cur - viewportH * 1.4).clamp(0.0, curMax);
            if ((stepUp - cur).abs() < 1.0) break;
            _scrollController.jumpTo(stepUp);
            await WidgetsBinding.instance.endOfFrame;
            continue;
          }
          final spanBlocks = math.max(1, maxMounted - minMounted);
          final pxPerBlock = viewportH / spanBlocks;
          final double delta;
          if (index < minMounted) {
            delta = -math.max(180.0, (minMounted - index) * pxPerBlock * 0.85);
          } else if (index > maxMounted) {
            delta = math.max(180.0, (index - maxMounted) * pxPerBlock * 0.85);
          } else {
            break;
          }
          final nextOff = (cur + delta).clamp(0.0, curMax);
          if ((nextOff - cur).abs() < 2.0) break;
          _scrollController.jumpTo(nextOff);
          await WidgetsBinding.instance.endOfFrame;
        }
      }
    }

    if (!alive()) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!alive()) return;

    // 2. Align the exact matched phrase, footnote line, or block smoothly.
    final ctx = _blockKeys[index]?.currentContext;
    if (ctx != null && _scrollController.hasClients) {
      final block = doc.blocks[index];

      ({double y, bool isInlineLine})? measureTargetY(BuildContext bCtx) {
        final rp = _proseRichTextKeys[index]?.currentContext?.findRenderObject();
        if (rp is RenderParagraph && rp.attached && rp.hasSize) {
          if (startOffset != null &&
              endOffset != null &&
              endOffset > startOffset) {
            final s = plainOffsetToSpanOffset(block, startOffset);
            final e = plainOffsetToSpanOffset(block, endOffset);
            final boxes = rp.getBoxesForSelection(
              TextSelection(baseOffset: s, extentOffset: e),
            );
            if (boxes.isNotEmpty) {
              return (
                y: rp.localToGlobal(Offset(0, boxes.first.top)).dy,
                isInlineLine: true,
              );
            }
          } else if (footnoteId != null || footnoteNumber != null) {
            ReaderFootnoteRef? fnRef;
            for (final f in block.footnoteRefs) {
              if ((footnoteId != null && f.id == footnoteId) ||
                  (footnoteNumber != null && f.number == footnoteNumber)) {
                fnRef = f;
                break;
              }
            }
            if (fnRef != null) {
              final range = footnoteSpanRange(block, fnRef);
              final digitStart = (range.start + 2).clamp(0, range.end);
              final digitEnd = (range.end - 1).clamp(digitStart, range.end);
              var boxes = digitEnd > digitStart
                  ? rp.getBoxesForSelection(
                      TextSelection(baseOffset: digitStart, extentOffset: digitEnd),
                    )
                  : const <TextBox>[];
              if (boxes.isEmpty) {
                boxes = rp.getBoxesForSelection(
                  TextSelection(baseOffset: range.start, extentOffset: range.end),
                );
              }
              if (boxes.isNotEmpty) {
                return (
                  y: rp.localToGlobal(Offset(0, boxes.first.top)).dy,
                  isInlineLine: true,
                );
              }
            }
          }
        }
        final ro = bCtx.mounted ? bCtx.findRenderObject() : null;
        if (ro is RenderBox && ro.attached) {
          return (
            y: ro.localToGlobal(Offset.zero).dy,
            isInlineLine: false,
          );
        }
        return null;
      }

      if (!mounted || !ctx.mounted) return;
      final mediaH = MediaQuery.sizeOf(context).height;
      final topSafe = math.max(MediaQuery.paddingOf(context).top, 16.0);
      final measured = measureTargetY(ctx);
      if (measured != null) {
        final desiredScreenY = (!measured.isInlineLine && isHeading)
            ? (topSafe + 48.0)
            : (mediaH / 3.0);
        final curMax = _scrollController.position.maxScrollExtent;
        final targetScroll =
            (_scrollController.offset + (measured.y - desiredScreenY))
                .clamp(0.0, curMax);
        if (instant) {
          _scrollController.jumpTo(targetScroll);
        } else {
          await _scrollController.animateTo(
            targetScroll,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
        // Variable-height blocks entering the viewport can shift extent; re-check twice.
        for (var adj = 0; adj < 2; adj++) {
          if (!alive() || !_scrollController.hasClients) break;
          await WidgetsBinding.instance.endOfFrame;
          if (!alive() || !_scrollController.hasClients) break;
          final bCtx = _blockKeys[index]?.currentContext;
          if (bCtx == null || !bCtx.mounted) break;
          final re = measureTargetY(bCtx);
          if (re == null) break;
          final delta = re.y - desiredScreenY;
          if (delta.abs() <= 24.0) break;
          final adjMax = _scrollController.position.maxScrollExtent;
          final nextOff =
              (_scrollController.offset + delta).clamp(0.0, adjMax);
          if ((nextOff - _scrollController.offset).abs() < 2.0) break;
          if (instant) {
            _scrollController.jumpTo(nextOff);
          } else {
            await _scrollController.animateTo(
              nextOff,
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
            );
          }
        }
      } else if (ctx.mounted) {
        await Scrollable.ensureVisible(
          ctx,
          duration:
              instant ? Duration.zero : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: 0.25,
        );
      }
    }

    if (!mounted || !flash) return;
    _flashTimer?.cancel();
    setState(() {
      _jumpFlash = ReaderJumpFlashState(
        blockIndex: index,
        startOffset: startOffset,
        endOffset: endOffset,
        footnoteId: footnoteId,
        footnoteNumber: footnoteNumber,
        isBookmark: isBookmark,
        isHeading: isHeading,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    _flashTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _jumpFlash = null);
    });
  }

  void _jumpToFootnote(ReaderFootnote note) {
    final doc = _doc;
    if (doc == null) return;
    if (note.isTitleNote) {
      final isHoriz =
          ref.read(readerSettingsProvider).navigationMode ==
              ReaderNavigationMode.horizontal;
      if (isHoriz && _pages.isNotEmpty) {
        _jumpToHorizontalPage(0);
        return;
      }
      if (_scrollController.hasClients) {
        unawaited(
          _scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          ),
        );
      }
      return;
    }
    final idx = doc.blocks.indexWhere(
      (b) => b.footnoteRefs.any(
        (r) => r.id == note.id || r.number == note.number,
      ),
    );
    if (idx >= 0) {
      unawaited(
        _jumpToTarget(
          idx,
          footnoteId: note.id,
          footnoteNumber: note.number,
        ),
      );
    }
  }

  void _removeToastEntry() {
    _toastEntry?.remove();
    _toastEntry = null;
  }

  void _showToast(String message, {int durationMs = 2000}) {
    if (!mounted) return;
    _toastHideTimer?.cancel();
    _toastClearTimer?.cancel();
    _toastMessage = message;
    _toastVisible = true;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      if (_toastEntry == null) {
        _toastEntry = OverlayEntry(
          builder: (overlayCtx) {
            final msg = _toastMessage;
            if (msg == null) return const SizedBox.shrink();
            return Positioned(
              top: MediaQuery.sizeOf(overlayCtx).height * 0.15,
              left: 16,
              right: 16,
              child: IgnorePointer(
                child: Material(
                  type: MaterialType.transparency,
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Center(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 200),
                        opacity: _toastVisible ? 1.0 : 0.0,
                        child: AnimatedSlide(
                          duration: const Duration(milliseconds: 200),
                          offset: _toastVisible
                              ? const Offset(0, 0.2)
                              : Offset.zero,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12.8,
                              ),
                              decoration: BoxDecoration(
                                color: AsbColors.ochre,
                                borderRadius: BorderRadius.circular(30),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x66D49A00),
                                    blurRadius: 20,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Text(
                                msg,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  color: Colors.white,
                                  fontSize: 15.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
        overlay.insert(_toastEntry!);
      } else {
        _toastEntry!.markNeedsBuild();
      }
    }
    _toastHideTimer = Timer(Duration(milliseconds: durationMs), () {
      if (!mounted) return;
      _toastVisible = false;
      _toastEntry?.markNeedsBuild();
      _toastClearTimer = Timer(const Duration(milliseconds: 240), () {
        if (mounted && !_toastVisible) {
          _toastMessage = null;
          _removeToastEntry();
        }
      });
    });
  }

  Future<void> _autoSaveOfflineIfEligible(
    ReaderSyncService sync,
    LoadedReaderContent loaded,
  ) async {
    if (widget.initialHtmlOverride != null) return;
    if (await sync.isOfflineAutoOptedOut(widget.slug)) return;
    final detail = loaded.detail ?? _loaded?.detail;
    final summary = widget.initialWork;
    final catalog = _resolveCatalogWork();
    final effectiveTitle = detail?.title.isNotEmpty == true
        ? detail!.title
        : (summary?.title.isNotEmpty == true
            ? summary!.title
            : (catalog?.title ?? widget.slug));
    final effectiveAuthor = detail?.authorsPlain.isNotEmpty == true
        ? detail!.authorsPlain
        : (detail?.author.isNotEmpty == true
            ? detail!.author
            : (summary?.author ?? catalog?.author ?? ''));
    final effectiveTranslator = detail?.translator.isNotEmpty == true
        ? detail!.translator
        : (summary?.translator ?? catalog?.translator ?? '');
    final effectiveCover = detail?.cover.isNotEmpty == true
        ? detail!.cover
        : (summary?.cover ?? catalog?.cover ?? '');
    final effectiveCategory = detail?.category.isNotEmpty == true
        ? detail!.category
        : (summary?.category ?? catalog?.category ?? '');
    final isPremium =
        detail?.isPremium ?? summary?.isPremium ?? catalog?.isPremium ?? false;
    try {
      await sync.saveForOffline(
        slug: widget.slug,
        title: effectiveTitle,
        author: effectiveAuthor,
        translator: effectiveTranslator,
        cover: effectiveCover,
        category: effectiveCategory,
        isPremium: isPremium,
        html: loaded.html,
        detail: detail,
      );
      ref.invalidate(librarySnapshotProvider);
      if (mounted) {
        setState(() => _isOfflineSaved = true);
      }
    } catch (_) {}
  }

  Future<void> _scrollToFootnotes() async {
    final isHoriz =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (isHoriz && _pages.isNotEmpty) {
      final fnPage = findFootnotesPageIndex(_pages);
      if (fnPage != null) _jumpToHorizontalPage(fnPage);
      return;
    }
    final srcIdx = _doc?.sourcesStartBlockIndex;
    if (srcIdx != null) {
      await _jumpToTarget(srcIdx, isHeading: true);
      if (!mounted) return;
      final fnCtx = _footnotesSectionKey.currentContext;
      if (fnCtx != null && fnCtx.mounted) {
        await Scrollable.ensureVisible(
          fnCtx,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
        );
      }
      final doc = _doc;
      if (doc != null && mounted) {
        final nextTocId = resolveActiveReaderTocId(
          doc.toc,
          _computeWeightedReadingState(doc).topBlockIdx,
          footnotesVisible: doc.footnotes.isNotEmpty,
          sourcesStartBlockIndex: doc.sourcesStartBlockIndex,
        );
        if (nextTocId != _activeTocId) {
          setState(() => _activeTocId = nextTocId);
        }
      }
      return;
    }
    await _scrollToEndKey(_footnotesSectionKey);
    final doc = _doc;
    if (doc != null && mounted) {
      final nextTocId = resolveActiveReaderTocId(
        doc.toc,
        _computeWeightedReadingState(doc).topBlockIdx,
        footnotesVisible: doc.footnotes.isNotEmpty,
        sourcesStartBlockIndex: doc.sourcesStartBlockIndex,
      );
      if (nextTocId != _activeTocId) {
        setState(() => _activeTocId = nextTocId);
      }
    }
  }

  Future<void> _scrollToEndKey(GlobalKey key) async {
    final isHoriz =
        ref.read(readerSettingsProvider).navigationMode ==
            ReaderNavigationMode.horizontal;
    if (isHoriz && _pages.isNotEmpty) {
      final target = key == _paywallSectionKey
          ? (findPaywallPageIndex(_pages) ?? _pages.length - 1)
          : (findFootnotesPageIndex(_pages) ?? _pages.length - 1);
      _jumpToHorizontalPage(target);
      return;
    }
    if (!_scrollController.hasClients) return;
    var stalePasses = 0;
    for (var pass = 0; pass < 180; pass++) {
      if (!mounted || !_scrollController.hasClients) return;
      if (key.currentContext != null) break;
      final prevMax = _scrollController.position.maxScrollExtent;
      final prevOff = _scrollController.offset;
      if (prevMax > 0) {
        _scrollController.jumpTo(prevMax);
      }
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scrollController.hasClients) return;
      final nextMax = _scrollController.position.maxScrollExtent;
      final nextOff = _scrollController.offset;
      if ((nextMax - prevMax).abs() < 2.0 && (nextOff - prevOff).abs() < 2.0) {
        stalePasses += 1;
        if (pass >= 3 && stalePasses >= 3) break;
      } else {
        stalePasses = 0;
      }
    }
    final ctx = key.currentContext;
    if (!mounted || ctx == null || !ctx.mounted) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      alignment: 0.08,
    );
  }

  WorkSummary? _resolveCatalogWork() {
    final targetSlug = normalizeWorkSlug(widget.slug);
    final books = ref.read(catalogProvider).books;
    for (final b in books) {
      if (normalizeWorkSlug(b.slug) == targetSlug || b.slug == widget.slug) {
        return b;
      }
    }
    return null;
  }

  Future<void> _toggleDesktopFullscreen() async {
    if (!isDesktopNative) return;
    final next = await DesktopWindowControls.toggleFullscreen();
    if (!mounted) return;
    setState(() => _isDesktopFullscreen = next);
    _showToast(
      next
          ? 'نمای تمام‌صفحه فعال شد؛ برای خروج کلید \u2066Esc\u2069 یا \u2066F11\u2069 را بزنید.'
          : 'از نمای تمام‌صفحه خارج شدید.',
      durationMs: 2200,
    );
  }

  Future<void> _exitDesktopFullscreenIfActive() async {
    if (!isDesktopNative || !_isDesktopFullscreen) return;
    final isFs = await DesktopWindowControls.isFullscreen();
    if (!isFs) {
      if (mounted) setState(() => _isDesktopFullscreen = false);
      return;
    }
    final next = await DesktopWindowControls.toggleFullscreen();
    if (mounted) setState(() => _isDesktopFullscreen = next);
  }

  void _exitReader() {
    _keepAwake.pause();
    if (isDesktopNative && _isDesktopFullscreen) {
      _isDesktopFullscreen = false;
      unawaited(
        DesktopWindowControls.isFullscreen().then((fs) {
          if (fs) unawaited(DesktopWindowControls.toggleFullscreen());
        }),
      );
    }
    unawaited(AsbTheme.setImmersive(false));
    unawaited(AsbOrientation.applyAppDefault());
    unawaited(ReaderBrightness.reset());
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/');
      }
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _toggleOffline() async {
    final sync = ref.read(readerSyncServiceProvider);
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    final catalog = _resolveCatalogWork();
    final effectiveTitle = (detail?.title.isNotEmpty == true)
        ? detail!.title
        : (summary?.title.isNotEmpty == true)
            ? summary!.title
            : (catalog?.title.isNotEmpty == true ? catalog!.title : widget.slug);
    final effectiveAuthor = (detail?.author.isNotEmpty == true)
        ? detail!.author
        : (summary?.author.isNotEmpty == true)
            ? summary!.author
            : (catalog?.author ?? '');
    final effectiveTranslator = (detail?.translator.isNotEmpty == true)
        ? detail!.translator
        : (summary?.translator.isNotEmpty == true)
            ? summary!.translator
            : (catalog?.translator ?? '');
    final effectiveCover = (detail?.cover.isNotEmpty == true)
        ? detail!.cover
        : (summary?.cover.isNotEmpty == true)
            ? summary!.cover
            : (catalog?.cover ?? '');
    final effectiveCategory = (detail?.category.isNotEmpty == true)
        ? detail!.category
        : (summary?.category.isNotEmpty == true)
            ? summary!.category
            : (catalog?.category ?? '');

    if (_isOfflineSaved) {
      await sync.removeOffline(widget.slug);
      ref.invalidate(librarySnapshotProvider);
      if (mounted) {
        setState(() => _isOfflineSaved = false);
        _showToast('نسخه‌ی آفلاین این اثر از دستگاه حذف شد.', durationMs: 2000);
      }
      return;
    }

    if (_isSampleLocked) {
      final isLoggedIn = ref.read(authProvider).isLoggedIn;
      _showToast(
        isLoggedIn
            ? 'قفل این اثر هنوز برای شما باز نشده‌است.'
            : 'ابتدا وارد حساب کاربری خود شوید.',
        durationMs: 2400,
      );
      return;
    }

    if (_loaded == null ||
        _loaded!.html.trim().isEmpty ||
        _loaded!.isIncomplete ||
        (_doc?.blocks.isEmpty ?? true)) {
      _showToast(
        'متن اثر کامل بارگیری نشده‌است. پس از اتصال پایدار دوباره تلاش کنید.',
        durationMs: 2600,
      );
      return;
    }

    await sync.saveForOffline(
      slug: widget.slug,
      title: effectiveTitle,
      author: effectiveAuthor,
      translator: effectiveTranslator,
      cover: effectiveCover,
      category: effectiveCategory,
      isPremium: detail?.isPremium ?? summary?.isPremium ?? catalog?.isPremium ?? false,
      html: _loaded!.html,
      detail: detail,
      explicitUserAction: true,
    );
    ref.invalidate(librarySnapshotProvider);
    if (mounted) {
      setState(() => _isOfflineSaved = true);
      _showToast('این اثر برای مطالعه‌ی آفلاین ذخیره شد.', durationMs: 2000);
    }
  }

  Future<bool> _applyHighlight({
    required String paragraphId,
    required int startOffset,
    required int endOffset,
    required String selectedText,
    required String color,
  }) async {
    if (selectedText.trim().isEmpty || endOffset <= startOffset) return false;
    if (_hasAnnotationOverlap(paragraphId, startOffset, endOffset)) {
      _showToast(
        _overlapErrorMessage(
          paragraphId,
          startOffset,
          endOffset,
          forNote: false,
        ),
        durationMs: 2200,
      );
      return false;
    }
    final uuid = ReaderSyncService.generateUuid();
    final item = ReaderHighlightItem(
      id: uuid,
      remoteId: uuid,
      contentSlug: widget.slug,
      paragraphId: paragraphId,
      startOffset: startOffset,
      endOffset: endOffset,
      selectedText: selectedText,
      color: color,
      updatedAt: DateTime.now(),
    );
    setState(() => _highlights = [..._highlights, item]);
    unawaited(
      ref.read(readerSyncServiceProvider).saveHighlight(item).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }),
    );
    return true;
  }

  Future<void> _removeHighlight(
    ReaderHighlightItem item, {
    bool allowUndo = false,
  }) async {
    setState(() {
      _highlights = _highlights.where((h) => h.id != item.id).toList();
      _activeNote = null;
    });
    _showToast('برجسته‌سازی برداشته شد.', durationMs: 1500);
    await Future<void>.value();
    unawaited(
      ref.read(readerSyncServiceProvider).deleteHighlight(item).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }),
    );
  }

  Future<void> _openNoteEditor({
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
        _hasAnnotationOverlap(pId, startOffset, endOffset)) {
      _showToast(
        _overlapErrorMessage(pId, startOffset, endOffset, forNote: true),
        durationMs: 2200,
      );
      return;
    }
    if (_activeNote != null) {
      setState(() => _activeNote = null);
    }
    _selectionCooldownTimer?.cancel();
    _selectionClearCooldown = false;
    final settings = ref.read(readerSettingsProvider);
    final savedText = await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (_) => ReaderNoteEditorDialog(
        theme: settings.theme,
        isEditing: existing != null,
        initialText: existing?.noteText ?? '',
        selectedText:
            existing != null ? existing.selectedText : selectedText,
      ),
    );
    if (!mounted || savedText == null || savedText.isEmpty) return;
    if (existing == null &&
        startOffset != null &&
        endOffset != null &&
        _hasAnnotationOverlap(pId, startOffset, endOffset)) {
      _showToast(
        _overlapErrorMessage(pId, startOffset, endOffset, forNote: true),
        durationMs: 2200,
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
      selectedText:
          existing != null ? existing.selectedText : selectedText,
      noteText: savedText,
      updatedAt: DateTime.now(),
    );

    setState(() {
      _notes = [..._notes.where((n) => n.id != note.id), note];
      _activeNote = null;
    });
    _showToast(
      existing != null ? 'یادداشت به‌روز شد.' : 'یادداشتتان روی متن نشست.',
      durationMs: 2000,
    );
    await Future<void>.value();
    unawaited(
      ref.read(readerSyncServiceProvider).saveNote(note).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }),
    );
  }

  Future<bool> _confirmAndDeleteNote(ReaderNoteItem note) async {
    final t = ref.read(readerSettingsProvider).theme;
    final confirmed = await showAsbConfirmDialog(
      context,
      message: 'آیا از حذف این یادداشت اطمینان دارید؟',
      surfaceColor: t.cardSurface,
      borderColor: t.sheetBorder,
      textColor: t.textPrimary,
      secondaryTextColor: t.textSecondary,
      cancelBgColor: t.border,
    );
    if (confirmed != true || !mounted) return false;
    await _deleteNote(note);
    return true;
  }

  Future<void> _deleteNote(ReaderNoteItem note) async {
    setState(() {
      _notes = _notes.where((n) => n.id != note.id).toList();
      if (_activeNote?.id == note.id) _activeNote = null;
    });
    _showToast('یادداشت حذف شد.', durationMs: 1500);
    unawaited(
      ref.read(readerSyncServiceProvider).deleteNote(note).then((_) {
        ref.invalidate(librarySnapshotProvider);
      }),
    );
  }

  Future<void> _removeBookmark(
    String paragraphId, {
    bool animate = true,
  }) async {
    ReaderBookmarkItem? existing;
    for (final b in _bookmarks) {
      if (b.paragraphId == paragraphId) {
        existing = b;
        break;
      }
    }
    if (existing == null || _leavingBookmarkIds.contains(paragraphId)) return;

    _showToast('نشان برداشته شد.', durationMs: 1500);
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
      }),
    );

    if (!animate) {
      setState(() {
        _bookmarks =
            _bookmarks.where((b) => b.paragraphId != paragraphId).toList();
      });
      return;
    }

    setState(() => _leavingBookmarkIds.add(paragraphId));
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!mounted) return;
    setState(() {
      _leavingBookmarkIds.remove(paragraphId);
      _bookmarks =
          _bookmarks.where((b) => b.paragraphId != paragraphId).toList();
    });
  }

  Future<void> _toggleBookmark({
    required String paragraphId,
    required String snippet,
  }) async {
    ReaderBookmarkItem? existing;
    for (final b in _bookmarks) {
      if (b.paragraphId == paragraphId) {
        existing = b;
        break;
      }
    }
    if (existing != null) {
      await _removeBookmark(paragraphId);
      return;
    }
    setState(() {
      _bookmarks = [
        ..._bookmarks,
        ReaderBookmarkItem(
          id: 'bm_${widget.slug}_$paragraphId',
          contentSlug: widget.slug,
          paragraphId: paragraphId,
          snippet: snippet,
          updatedAt: DateTime.now(),
        ),
      ];
    });
    _showToast('نشان‌دار شد.', durationMs: 1500);
    unawaited(
      ref
          .read(readerSyncServiceProvider)
          .toggleBookmark(
            contentSlug: widget.slug,
            paragraphId: paragraphId,
            snippet: snippet,
            existing: null,
          )
          .then((_) {
        ref.invalidate(librarySnapshotProvider);
      }),
    );
  }

  Future<T?> _showReaderSheet<T>(
    WidgetBuilder builder, {
    Color? barrierColor,
  }) async {
    _footnotePopover.dismiss();
    setState(() => _sheetOpen = true);
    try {
      return await showAsbAdaptiveSheet<T>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        desktopMaxWidth: 520.0,
        desktopMaxHeightFactor: 0.84,
        barrierColor: barrierColor ??
            Colors.black.withValues(alpha: isDesktopNative ? 0.56 : 0.45),
        builder: builder,
      );
    } finally {
      if (mounted) {
        setState(() => _sheetOpen = false);
        if (isDesktopNative) {
          _readerFocusNode.requestFocus();
        }
      }
    }
  }

  void _openQuoteCard(
    String rawQuote,
    ReaderSettings settings, {
    List<List<QuoteStyledRun>>? styledParagraphs,
  }) {
    final quote = rawQuote.trim();
    if (quote.isEmpty) return;
    if (quote.length > 900) {
      _showToast('لطفاً متن کوتاه‌تری انتخاب کنید.', durationMs: 3000);
      return;
    }
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    final title = detail?.title ?? summary?.title ?? 'نشر اسب';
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
    final editor = detail?.editor ?? '';
    final canonicalUrl = detail?.canonicalUrl.isNotEmpty == true
        ? detail!.canonicalUrl
        : AppConfig.resolveSiteUrl(summary?.url ?? '/${widget.slug}');
    final isPremium = detail?.isPremium ?? summary?.isPremium ?? false;
    final isUpcoming = detail?.isUpcoming ?? summary?.isUpcoming ?? false;
    final readingTimeMinutes = detail?.readingTime ?? 0;
    final readingTimeText = detail?.readingTimeText ?? '';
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
      fontFamily: settings.font.fontFamily,
      initialThemeId: settings.theme.name,
    );
    if (isDesktopNative) {
      showAsbQuoteCardDesktopDialog(context, sheet);
      return;
    }
    _showReaderSheet<void>((_) => sheet);
  }

  void _openSettingsSheet() {
    final notifier = ref.read(readerSettingsProvider.notifier);
    _showReaderSheet<void>(
      (_) => Consumer(
        builder: (context, ref, _) {
          final current = ref.watch(readerSettingsProvider);
          return ReaderSettingsSheet(
            settings: current,
            onTheme: notifier.setTheme,
            onFont: notifier.setFont,
            onDecreaseFont: notifier.decreaseFontSize,
            onIncreaseFont: notifier.increaseFontSize,
            onLineHeight: notifier.setLineHeight,
            onWidthKind: notifier.setWidthKind,
            onNavigationMode: (mode) => unawaited(notifier.setNavigationMode(mode)),
            onPageTurnAnimation: (v) =>
                unawaited(notifier.setPageTurnAnimation(v)),
            onDesktopSpread: (spread) =>
                unawaited(notifier.setDesktopSpread(spread)),
            onFollowDeviceBrightness: isAndroidNative
                ? (follow) {
                    if (follow) {
                      unawaited(notifier.setFollowDeviceBrightness(true));
                      unawaited(ReaderBrightness.reset());
                    } else {
                      unawaited(() async {
                        final sys = await ReaderBrightness.getSystemBrightness() ??
                            _initialSystemBrightness;
                        final seedSlider = sys != null
                            ? ReaderBrightness.linearToSlider(sys)
                            : current.readerBrightness;
                        await notifier.setReaderBrightness(seedSlider);
                        await ReaderBrightness.set(
                          ReaderBrightness.sliderToLinear(seedSlider),
                        );
                      }());
                    }
                  }
                : null,
            onReaderBrightness: isAndroidNative
                ? (sliderVal) {
                    unawaited(notifier.setReaderBrightness(sliderVal));
                    unawaited(
                      ReaderBrightness.set(
                        ReaderBrightness.sliderToLinear(sliderVal),
                      ),
                    );
                  }
                : null,
          );
        },
      ),
      barrierColor: isDesktopNative ? Colors.black26 : Colors.transparent,
    );
  }

  void _openImageLightbox(
    String imgUrl,
    String caption,
    ReaderThemeKind t,
  ) {
    if (imgUrl.isEmpty) return;
    unawaited(
      showDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierColor: const Color(0xF20D0D0D),
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: Center(
                      child: InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 4.0,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: CachedNetworkImage(
                                  cacheManager: AsbImageCacheManager.instance,
                                  imageUrl: imgUrl,
                                  fit: BoxFit.contain,
                                ),
                              ),
                              if (caption.trim().isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  caption.trim(),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13,
                                    color: Color(0xFFDCD8CE),
                                    height: 1.6,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    top: 12,
                    end: 12,
                    child: Tooltip(
                      message: 'بستن',
                      child: Material(
                        color: const Color(0x991C1C1C),
                        shape: const CircleBorder(),
                        child: InkWell(
                          mouseCursor: SystemMouseCursors.click,
                          customBorder: const CircleBorder(),
                          onTap: () => Navigator.of(ctx).pop(),
                          child: const SizedBox(
                            width: 42,
                            height: 42,
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 22,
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
        ),
      ),
    );
  }

  void _openTocSheet(ReaderSettings settings) {
    final doc = _doc;
    if (doc == null) return;
    final String currentTocId;
    if (settings.navigationMode == ReaderNavigationMode.horizontal &&
        _pages.isNotEmpty) {
      final page = _pages[_currentPageIndex.clamp(0, _pages.length - 1)];
      final isEnd = page.entries.any((e) => e.kind == ReaderPageEntryKind.endSection);
      final topIdx = page.firstBlockIndex ??
          (isEnd ? math.max(0, doc.blocks.length - 1) : 0);
      currentTocId = resolveActiveReaderTocId(
        doc.toc,
        topIdx,
        footnotesVisible: page.hasFootnotesEntry,
        sourcesStartBlockIndex: doc.sourcesStartBlockIndex,
      );
    } else {
      final stateNow = _computeWeightedReadingState(doc);
      currentTocId = _computeActiveTocId(doc, stateNow.topBlockIdx);
    }
    if (currentTocId != _activeTocId && mounted) {
      setState(() => _activeTocId = currentTocId);
    }
    _showReaderSheet<void>(
      (ctx) => ReaderTocSheet(
        theme: settings.theme,
        toc: doc.toc,
        activeTocId: currentTocId,
        onJumpToBlock: (blockIndex) {
          Navigator.of(ctx).pop();
          unawaited(_jumpToTarget(blockIndex, isHeading: true));
        },
        onOpenFootnotes: () => unawaited(_scrollToFootnotes()),
        onLockedTap: () {
          Navigator.of(ctx).pop();
          unawaited(_scrollToEndKey(_paywallSectionKey));
        },
      ),
    );
  }

  void _openSearchSheet(ReaderSettings settings) {
    final doc = _doc;
    if (doc == null) return;
    _showReaderSheet<void>(
      (ctx) => ReaderSearchSheet(
        theme: settings.theme,
        blocks: doc.blocks,
        onJumpToMatch: (blockIndex, startOffset, endOffset) {
          Navigator.of(ctx).pop();
          unawaited(
            _jumpToTarget(
              blockIndex,
              startOffset: startOffset,
              endOffset: endOffset,
            ),
          );
        },
      ),
    );
  }

  void _openNotebookSheet(ReaderSettings settings, {int initialTab = 0}) {
    final doc = _doc;
    if (doc == null) return;
    final blockIdxById = <String, int>{
      for (var i = 0; i < doc.blocks.length; i++) doc.blocks[i].id: i,
    };

    List<ReaderHighlightItem> sortedHighlights() {
      final list = _highlights.toList();
      list.sort(
        (a, b) => (blockIdxById[a.paragraphId] ?? 999999)
            .compareTo(blockIdxById[b.paragraphId] ?? 999999),
      );
      return list;
    }

    List<ReaderNoteItem> sortedNotes() {
      final list = _notes.toList();
      list.sort(
        (a, b) => (blockIdxById[a.paragraphId] ?? 999999)
            .compareTo(blockIdxById[b.paragraphId] ?? 999999),
      );
      return list;
    }

    List<ReaderBookmarkItem> resolvedBookmarks() {
      final list = _bookmarks
          .where((b) => !_leavingBookmarkIds.contains(b.paragraphId))
          .map((b) {
        if (b.snippet.trim().isNotEmpty) return b;
        final idx = blockIdxById[b.paragraphId];
        if (idx == null) return b;
        final raw = doc.blocks[idx].plainText.trim();
        final trimmed = raw.length > 90 ? raw.substring(0, 90).trim() : raw;
        return ReaderBookmarkItem(
          id: b.id,
          remoteId: b.remoteId,
          contentSlug: b.contentSlug,
          paragraphId: b.paragraphId,
          snippet: trimmed,
          updatedAt: b.updatedAt,
        );
      }).toList();
      list.sort(
        (a, b) => (blockIdxById[a.paragraphId] ?? 999999)
            .compareTo(blockIdxById[b.paragraphId] ?? 999999),
      );
      return list;
    }

    _showReaderSheet<void>(
      (ctx) => StatefulBuilder(
        builder: (sheetCtx, sheetSetState) => ReaderNotebookSheet(
          theme: settings.theme,
          highlights: sortedHighlights(),
          notes: sortedNotes(),
          bookmarks: resolvedBookmarks(),
          footnotesCount: doc.footnotes.length,
          initialTab: initialTab,
          onJumpToHighlight: (h) {
            Navigator.of(ctx).pop();
            final idx = doc.blocks.indexWhere((b) => b.id == h.paragraphId);
            if (idx >= 0) {
              unawaited(
                _jumpToTarget(
                  idx,
                  startOffset: h.startOffset,
                  endOffset: h.endOffset,
                ),
              );
            }
          },
          onJumpToNote: (n) {
            Navigator.of(ctx).pop();
            final idx = doc.blocks.indexWhere((b) => b.id == n.paragraphId);
            if (idx >= 0) {
              unawaited(
                _jumpToTarget(
                  idx,
                  startOffset: n.startOffset,
                  endOffset: n.endOffset,
                ),
              );
            }
          },
          onJumpToBookmark: (b) {
            Navigator.of(ctx).pop();
            final idx = doc.blocks.indexWhere((blk) => blk.id == b.paragraphId);
            if (idx >= 0) {
              unawaited(_jumpToTarget(idx, isBookmark: true));
            }
          },
          onDeleteHighlight: (h) async {
            await _removeHighlight(h, allowUndo: false);
            if (sheetCtx.mounted) sheetSetState(() {});
          },
          onEditNote: (n) {
            Navigator.of(ctx).pop();
            _openNoteEditor(existing: n);
          },
          onDeleteNote: (n) async {
            final deleted = await _confirmAndDeleteNote(n);
            if (deleted && sheetCtx.mounted) sheetSetState(() {});
          },
          onDeleteBookmark: (b) async {
            await _removeBookmark(b.paragraphId, animate: false);
            if (sheetCtx.mounted) sheetSetState(() {});
          },
          onOpenFootnotes: () {
            Navigator.of(ctx).pop();
            _openFootnotesSheet(settings);
          },
        ),
      ),
    );
  }

  void _openFootnotesSheet(ReaderSettings settings) {
    final doc = _doc;
    if (doc == null) return;
    _showReaderSheet<void>(
      (ctx) => ReaderFootnotesSheet(
        theme: settings.theme,
        footnotes: doc.footnotes,
        onJumpToFootnote: (fn) {
          Navigator.of(ctx).pop();
          _jumpToFootnote(fn);
        },
        onOpenHref: _handleFootnoteLink,
      ),
    );
  }

  void _handleFootnoteLink(String href) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.startsWith('/work/')) {
      _footnotePopover.dismiss();
      context.push(trimmed);
      return;
    }
    final resolved = AppConfig.resolveSiteUrl(trimmed);
    final uri = Uri.tryParse(resolved);
    if (uri != null) {
      unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Set<String>>>(
      ownedSlugsProvider,
      (_, _) => _syncScreenSecurity(),
    );
    final settings = ref.watch(readerSettingsProvider);
    final t = settings.theme;
    final isHorizontal =
        settings.navigationMode == ReaderNavigationMode.horizontal;
    _applyBrightnessSetting(settings);
    if (_lastAppliedNavMode != null &&
        _lastAppliedNavMode != settings.navigationMode &&
        _doc != null) {
      final prevMode = _lastAppliedNavMode!;
      _lastAppliedNavMode = settings.navigationMode;
      if (settings.navigationMode == ReaderNavigationMode.horizontal) {
        if (_scrollController.hasClients &&
            _scrollController.position.maxScrollExtent > 0) {
          final w = _computeWeightedReadingState(_doc!);
          _lastBlockIndex = w.topBlockIdx;
          _lastCharOffset = 0;
          _scrollPercent = w.pct;
          final bId = _resolveVisibleParagraphId(_doc!, w.topBlockIdx);
          if (bId.isNotEmpty) _lastParagraphId = bId;
        }
        _pageController?.dispose();
        _pageController = null;
        _paginationCacheKey = '';
      } else if (prevMode == ReaderNavigationMode.horizontal) {
        final anchorId = _lastParagraphId;
        final anchorBlock = _lastBlockIndex;
        final anchorPct = _scrollPercent;
        _isRestoringScroll = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            _isRestoringScroll = false;
            return;
          }
          unawaited(
            _restoreVerticalAfterModeSwitch(
              anchorId: anchorId,
              anchorBlockIndex: anchorBlock,
              fallbackPercent: anchorPct,
            ),
          );
        });
      }
    } else {
      _lastAppliedNavMode = settings.navigationMode;
    }
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    final targetSlug = normalizeWorkSlug(widget.slug);
    final catalogBooks = ref.watch(catalogProvider.select((c) => c.books));
    WorkSummary? catalogWork;
    for (final b in catalogBooks) {
      if (normalizeWorkSlug(b.slug) == targetSlug || b.slug == widget.slug) {
        catalogWork = b;
        break;
      }
    }

    final title = (detail?.title.isNotEmpty == true)
        ? detail!.title
        : (summary?.title.isNotEmpty == true)
            ? summary!.title
            : (catalogWork?.title.isNotEmpty == true
                ? catalogWork!.title
                : 'کتاب‌خوان نشر اسب');
    final author = (detail?.author.isNotEmpty == true)
        ? detail!.author
        : (summary?.author.isNotEmpty == true)
            ? summary!.author
            : (catalogWork?.author ?? '');
    final translator = (detail?.translator.isNotEmpty == true)
        ? detail!.translator
        : (summary?.translator.isNotEmpty == true)
            ? summary!.translator
            : (catalogWork?.translator ?? '');
    final coverPath = (detail?.cover.isNotEmpty == true)
        ? detail!.cover
        : (summary?.cover.isNotEmpty == true)
            ? summary!.cover
            : (catalogWork?.cover ?? '');
    final coverUrl =
        coverPath.isNotEmpty ? AppConfig.resolveSiteUrl(coverPath) : '';

    final media = MediaQuery.of(context);
    final topInset = math.max(media.padding.top, 16.0);
    final bottomInset = math.max(media.padding.bottom, 12.0);
    final isMobile = media.size.width <= 768;
    final gutter = isMobile ? 26.0 : 20.0;
    final showTopBar = (_chromeVisible || _error != null) && !_sheetOpen;
    final showBottomBar = _chromeVisible &&
        !_sheetOpen &&
        !_loading &&
        _error == null &&
        _doc != null;

    final readerBarColor = t.background;
    final darkIcons = t != ReaderThemeKind.dark;
    AsbTheme.applySystemBars(readerBarColor, darkIcons: darkIcons);
    final isPremiumWork =
        detail?.isPremium ?? summary?.isPremium ?? catalogWork?.isPremium ?? false;
    final isPaywallLocked = (_loaded?.isPaywallLocked ?? false) ||
        (_loaded?.lockedHeadings.isNotEmpty ?? false);
    final showEndSection = (_doc?.footnotes.isNotEmpty ?? false) ||
        !isPaywallLocked ||
        isPaywallLocked;

    return Focus(
      focusNode: _readerFocusNode,
      autofocus: isDesktopNative,
      onKeyEvent: _handleReaderKeyEvent,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: AsbTheme.overlayStyleFor(readerBarColor, darkIcons: darkIcons),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: t.background,
          resizeToAvoidBottomInset: false,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDesktopNative)
                ClipRect(
                  child: AnimatedAlign(
                    alignment: Alignment.topCenter,
                    heightFactor: _isDesktopFullscreen ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      opacity: _isDesktopFullscreen ? 0.0 : 1.0,
                      duration: const Duration(milliseconds: 160),
                      child: IgnorePointer(
                        ignoring: _isDesktopFullscreen,
                        child: AsbDesktopTitleStrip(
                          isDark: t == ReaderThemeKind.dark,
                          backgroundColor: switch (t) {
                            ReaderThemeKind.light => const Color(0xFFEAE4D4),
                            ReaderThemeKind.sepia => const Color(0xFFE0D4B7),
                            ReaderThemeKind.dark => const Color(0xFF171717),
                          },
                          borderColor: t.border,
                          foregroundColor: t == ReaderThemeKind.dark
                              ? AsbColors.brandCream
                              : t.textPrimary,
                          controlColor: t == ReaderThemeKind.dark
                              ? const Color(0xFFA8A296)
                              : t.textSecondary,
                          onBrandTap: null,
                          onRequestClose: () {
                            _persistProgressNow();
                            unawaited(DesktopWindowControls.hideToTray());
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => _keepAwake.touch(),
            onPointerSignal: _handleReaderCtrlWheel,
            child: Stack(
              key: _readerStackKey,
            children: [
              // Centered Asb horse watermark (0.015 light / 0.03 dark)
              Positioned.fill(
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: t.watermarkOpacity,
                      child: SvgPicture.asset(
                        'assets/images/favicon.svg',
                        width: media.size.shortestSide * 0.6,
                        colorFilter: ColorFilter.mode(
                          t.textPrimary,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Main reading scroll view
              if (_loading)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => setState(() => _chromeVisible = !_chromeVisible),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 36),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_loadDoneTick)
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: AsbColors.ochre.withValues(alpha: 0.16),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: AsbColors.ochre,
                                  size: 24,
                                ),
                              )
                            else
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: _loadProgress > 0.02
                                      ? _loadProgress.clamp(0.0, 1.0)
                                      : null,
                                  minHeight: 4,
                                  backgroundColor: t.barBorder,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    AsbColors.ochre,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _loadDoneTick
                                  ? 'آماده شد'
                                  : (_loadProgress > 0.02
                                      ? 'در حال بارگیری… ${PersianUtils.toPersianDigits((_loadProgress * 100).round())}٪'
                                      : 'در حال بارگیری…'),
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: t.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else if (_error != null)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => setState(() => _chromeVisible = !_chromeVisible),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        24,
                        topInset + 84,
                        24,
                        bottomInset + 32,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: t.cardSurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: t.border),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 112,
                                child: AsbRoundedFrame(
                                  radius: 8,
                                  border: Border.all(color: t.border),
                                  child: AspectRatio(
                                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                                    child: coverUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            cacheManager:
                                                AsbImageCacheManager.instance,
                                            imageUrl: coverUrl,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) =>
                                                _ReaderCoverFallback(
                                              title: title,
                                              theme: t,
                                            ),
                                          )
                                        : _ReaderCoverFallback(
                                            title: title,
                                            theme: t,
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AsbFonts.display,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: t.textPrimary,
                                  height: 1.45,
                                ),
                              ),
                              if (author.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  author,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13.5,
                                    color: t.textSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 14,
                                  height: 1.75,
                                  color: t.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: () => unawaited(_load()),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AsbColors.ochre,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      child: const Text(
                                        'تلاش دوباره',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: _exitReader,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: t.textPrimary,
                                        side: BorderSide(color: t.border),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                      ),
                                      child: const Text(
                                        'بازگشت',
                                        style: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else if (_doc != null)
                Opacity(
                  opacity: _awaitingInitialRestore ? 0.0 : 1.0,
                  child: isHorizontal
                      ? LayoutBuilder(
                          builder: (ctx, constraints) {
                            final viewW = constraints.maxWidth;
                            final viewH = constraints.maxHeight;
                            final isDoubleSpread = isDesktopNative &&
                                viewW >= 980.0 &&
                                settings.desktopSpread ==
                                    ReaderPageSpread.double;
                            final colFullW =
                                isDoubleSpread ? (viewW - 1.0) / 2.0 : viewW;
                            final maxColW = isMobile
                                ? 700.0
                                : (isDoubleSpread
                                    ? 640.0
                                    : settings.widthKind.maxWidth);
                            final innerW =
                                math.min(colFullW, maxColW) - gutter * 2.0;
                            final topChromeH = topInset + 52.0;
                            final bottomChromeH = bottomInset + 64.0;
                            final padTop = isDesktopNative
                                ? 58.0
                                : topInset + 18.0;
                            final padBottom = isDesktopNative
                                ? 56.0
                                : bottomInset + 36.0;
                            final innerH =
                                math.max(160.0, viewH - padTop - padBottom);
                            _ensureHorizontalPagination(
                              doc: _doc!,
                              settings: settings,
                              pageWidth: innerW,
                              pageHeight: innerH,
                              isMobile: isMobile,
                              isDoubleSpread: isDoubleSpread,
                              isPaywallLocked: isPaywallLocked,
                              textScaler: MediaQuery.textScalerOf(ctx),
                            );

                            Widget buildCoverWidget(
                              BuildContext c,
                              double availableH,
                            ) =>
                                _ReaderCoverHeader(
                                  title: title,
                                  titleNote: detail?.titleNote ?? '',
                                  isTitleNoteActive:
                                      _activeFootnoteId == 'fn-title',
                                  onTapTitleNote:
                                      (detail?.titleNote.trim() ?? '').isEmpty
                                          ? null
                                          : (starCtx) {
                                              final doc = _doc;
                                              if (doc == null) return;
                                              ReaderFootnote? existing;
                                              for (final f in doc.footnotes) {
                                                if (f.isTitleNote) {
                                                  existing = f;
                                                  break;
                                                }
                                              }
                                              final note = existing ??
                                                  ReaderHtmlParser
                                                      .parseTitleNote(
                                                    detail!.titleNote,
                                                  );
                                              final numberedCount = doc
                                                  .footnotes
                                                  .where((f) => !f.isTitleNote)
                                                  .length;
                                              setState(() {
                                                _activeNote = null;
                                                _activeFootnoteId =
                                                    _activeFootnoteId ==
                                                                note.id &&
                                                            _footnotePopover
                                                                .isOpen
                                                        ? null
                                                        : note.id;
                                              });
                                              _footnotePopover.toggle(
                                                context: context,
                                                anchorContext: starCtx,
                                                note: note,
                                                totalCount:
                                                    doc.footnotes.isNotEmpty
                                                        ? doc.footnotes.length
                                                        : 1,
                                                numberedCount: numberedCount,
                                                readerTheme: settings.theme,
                                                onOpenIndex: (doc.footnotes
                                                                .length >=
                                                            2 &&
                                                        !isPaywallLocked)
                                                    ? () => unawaited(
                                                          _scrollToFootnotes(),
                                                        )
                                                    : null,
                                                onOpenHref: _handleFootnoteLink,
                                                onDismissed: () {
                                                  if (mounted &&
                                                      !_disposing &&
                                                      _activeFootnoteId ==
                                                          note.id) {
                                                    setState(
                                                      () => _activeFootnoteId =
                                                          null,
                                                    );
                                                  }
                                                },
                                              );
                                            },
                                  author: author,
                                  translator: translator,
                                  editor: detail?.editor ?? '',
                                  designer: detail?.designer ?? '',
                                  formattedDate: detail?.formattedDate ?? '',
                                  readingTime: detail?.readingTime ?? 0,
                                  coverUrl: coverUrl,
                                  screenWidth:
                                      isDoubleSpread ? viewW : media.size.width,
                                  minHeight:
                                      availableH.clamp(320.0, 540.0),
                                  theme: t,
                                  showBottomDivider: false,
                                );

                            Widget buildPaywallWidget(BuildContext c) =>
                                _ReaderPaywallSection(
                                  theme: t,
                                  detail: detail,
                                  isLoggedIn:
                                      ref.watch(authProvider).isLoggedIn,
                                  onRequireAuth: () async {
                                    final ok = await showAsbAuthModal(
                                      context,
                                      themeOverride: _readerModalTheme(),
                                    );
                                    if (ok && mounted) await _load();
                                  },
                                  onPurchase: ({
                                    required specialTier,
                                    required euroLane,
                                  }) {
                                    if (detail != null) {
                                      final hasSpecial = detail.specialPrice >
                                          detail.activePrice;
                                      final hasEur = detail.paypal &&
                                          (detail.paypalPrice ?? 0) > 0;
                                      showAsbAdaptiveSheet<void>(
                                        context: context,
                                        useRootNavigator: true,
                                        isScrollControlled: true,
                                        builder: (sheetCtx) => Theme(
                                          data: _readerModalTheme(),
                                          child: CheckoutSheet(
                                            slug: widget.slug,
                                            title: title,
                                            price: detail.activePrice,
                                            specialPrice: detail.specialPrice,
                                            hasPaypal: detail.paypal,
                                            paypalPrice: detail.paypalPrice,
                                            specialPaypalPrice:
                                                detail.specialPaypalPrice,
                                            preselectedSpecialTier: hasSpecial
                                                ? specialTier
                                                : null,
                                            preselectedEuroLane:
                                                hasEur ? euroLane : null,
                                            returnTo: detail.url.isNotEmpty
                                                ? detail.url
                                                : (widget.initialWork?.url
                                                            .isNotEmpty ==
                                                        true
                                                    ? widget.initialWork!.url
                                                    : '/'),
                                            onUnlocked: () {
                                              unawaited(_load());
                                            },
                                          ),
                                        ),
                                      );
                                    } else {
                                      Navigator.of(context).maybePop();
                                    }
                                  },
                                  onExitToWork: _exitReader,
                                  onRefresh: () => unawaited(_load()),
                                );

                            return ReaderHorizontalView(
                              pages: _pages,
                              controller: _pageController!,
                              currentSpread: _currentSpread,
                              settings: settings,
                              isDoubleSpread: isDoubleSpread,
                              isMobile: isMobile,
                              chromeVisible: _chromeVisible,
                              isSampleLocked: _isSampleLocked,
                              topInset: topInset,
                              bottomInset: bottomInset,
                              topChromeHeight: topChromeH,
                              bottomChromeHeight: bottomChromeH,
                              gutter: gutter,
                              contentPaddingTop: padTop,
                              contentPaddingBottom: padBottom,
                              hasActiveSelection: _selection != null,
                              onToggleChrome: _handleProseTap,
                              onSpreadChanged: _onHorizontalSpreadChanged,
                              buildCover: buildCoverWidget,
                              buildBlockSlice: (c, entry, g, lh) => _buildBlock(
                                entry.block!,
                                entry.blockIndex!,
                                settings,
                                isMobile: isMobile,
                                gutter: g,
                                sliceEntry: entry,
                                sliceLineHeightPx: lh,
                              ),
                              buildFigurePage: (c, entry) => _buildBlock(
                                entry.block!,
                                entry.blockIndex!,
                                settings,
                                isMobile: isMobile,
                                gutter: 0,
                                isStandaloneFigure: true,
                              ),
                              buildFootnotes: (c, entry) {
                                final fns = _doc!.footnotes;
                                final s = (entry.footnoteStart ?? 0)
                                    .clamp(0, fns.length);
                                final e = (entry.footnoteEnd ?? fns.length)
                                    .clamp(s, fns.length);
                                return _ReaderFootnotesBlock(
                                  footnotes: fns.sublist(s, e),
                                  theme: t,
                                  onTapBackref: _jumpToFootnote,
                                  onOpenHref: _handleFootnoteLink,
                                  horizontalPageMode: true,
                                  showHeading: entry.showFootnotesHeading,
                                  totalFootnotesCount: fns.length,
                                );
                              },
                              buildPaywall: buildPaywallWidget,
                              buildEndSection: (c) => _ReaderEndSection(
                                footnotes: const [],
                                showEndMark: true,
                                horizontalCentered: true,
                                isPremium: isPremiumWork,
                                workTitle: title,
                                creatorName: translator.isNotEmpty
                                    ? translator
                                    : author,
                                theme: t,
                                onTapBackref: _jumpToFootnote,
                                onOpenHref: _handleFootnoteLink,
                                onOpenTip: (amount) => _openReaderTip(
                                  workTitle: title,
                                  creatorName: translator.isNotEmpty
                                      ? translator
                                      : author,
                                  isTranslator: translator.isNotEmpty,
                                  initialAmount: amount,
                                ),
                              ),
                              onPointerDownForSelection:
                                  _handleMousePointerDown,
                              onPointerMoveForSelection:
                                  _handleMousePointerMove,
                              onPointerUpForSelection: _handleMousePointerEnd,
                              onPointerCancelForSelection:
                                  _handleMousePointerEnd,
                              onCtrlWheel: _handleReaderCtrlWheel,
                            );
                          },
                        )
                      : GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _handleProseTap,
                    child: Listener(
                      behavior: HitTestBehavior.translucent,
                      onPointerDown: _handleMousePointerDown,
                      onPointerMove: _handleMousePointerMove,
                      onPointerUp: _handleMousePointerEnd,
                      onPointerCancel: _handleMousePointerEnd,
                      child: Builder(
                        builder: (context) {
                          final baseDesktopW = settings.widthKind.maxWidth;
                          final fontScale = settings.fontSize > 22.0
                              ? (1.0 + ((settings.fontSize - 22.0) / 18.4) * 0.35)
                              : 1.0;
                          final maxProseW = isMobile
                              ? 700.0
                              : (baseDesktopW * fontScale).clamp(
                                  620.0,
                                  math.max(660.0, media.size.width - 64.0),
                                );
                          final centerPad = math.max(
                            0.0,
                            (media.size.width - maxProseW) / 2.0,
                          );
                          return ListView.builder(
                        controller: _scrollController,
                        physics: const ReaderCtrlZoomBlockScrollPhysics(),
                        cacheExtent: 900.0,
                        padding: EdgeInsets.fromLTRB(
                          centerPad,
                          topInset + 26,
                          centerPad,
                          bottomInset + 104,
                        ),
                        itemCount: _doc!.blocks.length +
                            1 +
                            (showEndSection ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Padding(
                              padding: EdgeInsets.symmetric(horizontal: gutter),
                              child: _ReaderCoverHeader(
                                title: title,
                                titleNote: detail?.titleNote ?? '',
                                isTitleNoteActive:
                                    _activeFootnoteId == 'fn-title',
                                onTapTitleNote: (detail?.titleNote.trim() ?? '')
                                        .isEmpty
                                    ? null
                                    : (starCtx) {
                                        final doc = _doc;
                                        if (doc == null) return;
                                        ReaderFootnote? existing;
                                        for (final f in doc.footnotes) {
                                          if (f.isTitleNote) {
                                            existing = f;
                                            break;
                                          }
                                        }
                                        final note = existing ??
                                            ReaderHtmlParser.parseTitleNote(
                                              detail!.titleNote,
                                            );
                                        final numberedCount = doc.footnotes
                                            .where((f) => !f.isTitleNote)
                                            .length;
                                        setState(() {
                                          _activeNote = null;
                                          _activeFootnoteId =
                                              _activeFootnoteId == note.id &&
                                                      _footnotePopover.isOpen
                                                  ? null
                                                  : note.id;
                                        });
                                        _footnotePopover.toggle(
                                          context: context,
                                          anchorContext: starCtx,
                                          note: note,
                                          totalCount: doc.footnotes.isNotEmpty
                                              ? doc.footnotes.length
                                              : 1,
                                          numberedCount: numberedCount,
                                          readerTheme: settings.theme,
                                          onOpenIndex: (doc.footnotes.length >=
                                                      2 &&
                                                  !isPaywallLocked)
                                              ? () => unawaited(
                                                    _scrollToFootnotes(),
                                                  )
                                              : null,
                                          onOpenHref: _handleFootnoteLink,
                                          onDismissed: () {
                                            if (mounted &&
                                                !_disposing &&
                                                _activeFootnoteId == note.id) {
                                              setState(
                                                () => _activeFootnoteId = null,
                                              );
                                            }
                                          },
                                        );
                                      },
                                author: author,
                                translator: translator,
                                editor: detail?.editor ?? '',
                                designer: detail?.designer ?? '',
                                formattedDate: detail?.formattedDate ?? '',
                                readingTime: detail?.readingTime ?? 0,
                                coverUrl: coverUrl,
                                screenWidth: media.size.width,
                                minHeight: (media.size.height * 0.68).clamp(
                                  340.0,
                                  540.0,
                                ),
                                theme: t,
                              ),
                            );
                          }
                          final blockIdx = index - 1;
                          if (blockIdx >= _doc!.blocks.length) {
                            final footnotesAtEnd =
                                _doc!.sourcesStartBlockIndex == null &&
                                    _doc!.footnotes.isNotEmpty;
                            return Padding(
                              padding: EdgeInsets.symmetric(horizontal: gutter),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (isPaywallLocked) ...[
                                    KeyedSubtree(
                                      key: _paywallSectionKey,
                                      child: _ReaderPaywallSection(
                                        theme: t,
                                        detail: detail,
                                        isLoggedIn:
                                            ref.watch(authProvider).isLoggedIn,
                                        onRequireAuth: () async {
                                          final ok = await showAsbAuthModal(
                                            context,
                                            themeOverride: _readerModalTheme(),
                                          );
                                          if (ok && mounted) {
                                            await _load();
                                          }
                                        },
                                        onPurchase: ({
                                          required specialTier,
                                          required euroLane,
                                        }) {
                                          if (detail != null) {
                                            final hasSpecial =
                                                detail.specialPrice >
                                                    detail.activePrice;
                                            final hasEur = detail.paypal &&
                                                (detail.paypalPrice ?? 0) > 0;
                                            showAsbAdaptiveSheet<void>(
                                              context: context,
                                              useRootNavigator: true,
                                              isScrollControlled: true,
                                              builder: (sheetCtx) => Theme(
                                                data: _readerModalTheme(),
                                                child: CheckoutSheet(
                                                slug: widget.slug,
                                                title: title,
                                                price: detail.activePrice,
                                                specialPrice:
                                                    detail.specialPrice,
                                                hasPaypal: detail.paypal,
                                                paypalPrice: detail.paypalPrice,
                                                specialPaypalPrice:
                                                    detail.specialPaypalPrice,
                                                preselectedSpecialTier:
                                                    hasSpecial
                                                        ? specialTier
                                                        : null,
                                                preselectedEuroLane:
                                                    hasEur ? euroLane : null,
                                                returnTo: detail.url.isNotEmpty
                                                    ? detail.url
                                                    : (widget.initialWork?.url
                                                                .isNotEmpty ==
                                                            true
                                                        ? widget
                                                            .initialWork!.url
                                                        : '/'),
                                                onUnlocked: () {
                                                  unawaited(_load());
                                                },
                                                ),
                                              ),
                                            );
                                          } else {
                                            Navigator.of(context).maybePop();
                                          }
                                        },
                                        onExitToWork: _exitReader,
                                        onRefresh: () => unawaited(_load()),
                                      ),
                                    ),
                                    if (_doc!.footnotes.isNotEmpty)
                                      _ReaderFootnotesBlock(
                                        key: _footnotesSectionKey,
                                        footnotes: _doc!.footnotes,
                                        theme: t,
                                        onTapBackref: _jumpToFootnote,
                                        onOpenHref: _handleFootnoteLink,
                                      ),
                                  ] else
                                    _ReaderEndSection(
                                      footnotesKey: footnotesAtEnd
                                          ? _footnotesSectionKey
                                          : null,
                                      footnotes: footnotesAtEnd
                                          ? _doc!.footnotes
                                          : const [],
                                      showEndMark: true,
                                      isPremium: isPremiumWork,
                                      workTitle: title,
                                      creatorName: translator.isNotEmpty
                                          ? translator
                                          : author,
                                      theme: t,
                                      onTapBackref: _jumpToFootnote,
                                      onOpenHref: _handleFootnoteLink,
                                      onOpenTip: (amount) => _openReaderTip(
                                        workTitle: title,
                                        creatorName: translator.isNotEmpty
                                            ? translator
                                            : author,
                                        isTranslator: translator.isNotEmpty,
                                        initialAmount: amount,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }
                          final block = _doc!.blocks[blockIdx];
                          final key = _blockKeys.putIfAbsent(
                            blockIdx,
                            () => GlobalKey(),
                          );
                          final blockWidget = KeyedSubtree(
                            key: key,
                            child: _buildBlock(
                              block,
                              blockIdx,
                              settings,
                              isMobile: isMobile,
                              gutter: gutter,
                            ),
                          );
                          if (_doc!.sourcesStartBlockIndex == blockIdx &&
                              !isPaywallLocked &&
                              _doc!.footnotes.isNotEmpty) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: gutter,
                                  ),
                                  child: _ReaderFootnotesBlock(
                                    key: _footnotesSectionKey,
                                    footnotes: _doc!.footnotes,
                                    theme: t,
                                    onTapBackref: _jumpToFootnote,
                                    onOpenHref: _handleFootnoteLink,
                                  ),
                                ),
                                blockWidget,
                              ],
                            );
                          }
                          return blockWidget;
                        },
                      );
                        },
                      ),
                    ),
                  ),
                ),

              // Soft non-blocking scrim on mobile vertical chrome reveal.
              if (!_loading &&
                  _error == null &&
                  !isHorizontal &&
                  !isDesktopNative)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      opacity: (_chromeVisible && !_sheetOpen) ? 1.0 : 0.0,
                      child: ColoredBox(
                        color: Colors.black.withValues(
                          alpha: t == ReaderThemeKind.dark ? 0.16 : 0.06,
                        ),
                      ),
                    ),
                  ),
                ),

              // Hidden-chrome thin 2px bottom progress edge + muted percentage
              // (vertical mode only; horizontal renders its own clean indicator).
              if (!_loading &&
                  _error == null &&
                  !showBottomBar &&
                  !_sheetOpen &&
                  !isHorizontal)
                ReaderHiddenProgressEdge(
                  theme: t,
                  progressPercent: _scrollPercent,
                  bottomSafeInset: bottomInset,
                  isSampleLocked: _isSampleLocked,
                ),

              // Full-width Theme-Shifted Top Bar (hidden on open, revealed on tap or error)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                top: showTopBar ? 0 : -(topInset + 64),
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: showTopBar ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !showTopBar,
                    child: ReaderTopBarPill(
                      theme: t,
                      isOfflineSaved: _isOfflineSaved,
                      onClose: _exitReader,
                      onSettings: _openSettingsSheet,
                      onToc: () => _openTocSheet(settings),
                      onSearch: () => _openSearchSheet(settings),
                      onNotebook: () => _openNotebookSheet(settings),
                      onToggleOffline: _toggleOffline,
                      isFullscreen: _isDesktopFullscreen,
                      onToggleFullscreen: isDesktopNative
                          ? () => unawaited(_toggleDesktopFullscreen())
                          : null,
                      workTitle: title,
                      workAuthor: author,
                      topInset: topInset,
                    ),
                  ),
                ),
              ),

              // Non-modal Floating RTL Note Card
              if (_activeNote != null)
                Positioned(
                  bottom: bottomInset + (showBottomBar ? 92 : 64),
                  left: 16,
                  right: 16,
                  child: Center(
                    child: ReaderNoteFloatingCard(
                      note: _activeNote!,
                      theme: t,
                      onEdit: () => _openNoteEditor(existing: _activeNote),
                      onClose: () => setState(() => _activeNote = null),
                    ),
                  ),
                ),

              // Custom 1:1 Asb touch-selection handles + floating toolbar
              ..._buildSelectionOverlay(settings, topInset),

              // Full-width Theme-Shifted Bottom Progress Bar (hidden on open, revealed on tap)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                bottom: showBottomBar ? 0 : -(bottomInset + 84),
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: showBottomBar ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !showBottomBar,
                    child: Builder(
                      builder: (_) {
                        final totalSpreads = spreadCountForPages(
                          _pages.length,
                          isDoubleSpread: _lastDoubleSpread,
                          hasStandaloneEnd: hasStandaloneEndPage(_pages),
                        );
                        final safeSpread = totalSpreads > 0
                            ? _currentSpread.clamp(0, totalSpreads - 1).toInt()
                            : 0;
                        return ReaderBottomProgressPill(
                          theme: t,
                          progressPercent: _scrollPercent,
                          onSeekPercent: _seekToPercent,
                          isSampleLocked: _isSampleLocked,
                          currentPage: isHorizontal && totalSpreads > 0
                              ? (safeSpread + 1)
                              : null,
                          secondPage: null,
                          totalPages: isHorizontal && totalSpreads > 0
                              ? totalSpreads
                              : null,
                          bottomInset: bottomInset,
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  ({
    Offset topLeft,
    Offset globalAnchor,
    double lineHeight,
  })? _caretAnchorInStack(
    RenderBox stackRo,
    ReaderBlock block,
    int blockIdx,
    int plainOffset, {
    required bool isEnd,
  }) {
    final mountedPara = _mountedParagraphForBlock(
      blockIdx,
      plainOffsetHint: plainOffset,
    );
    if (mountedPara == null) return null;
    final ro = mountedPara.ro;
    final localPlain = (plainOffset - mountedPara.startChar)
        .clamp(0, mountedPara.sliceBlock.plainText.length);
    final spanOff = plainOffsetToSpanOffset(mountedPara.sliceBlock, localPlain);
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

  List<Widget> _buildSelectionOverlay(
    ReaderSettings settings,
    double topInset,
  ) {
    final doc = _doc;
    final sel = _selection;
    if (doc == null || sel == null || sel.isEmpty || _sheetOpen) {
      return const [];
    }
    final stackRo = _readerStackKey.currentContext?.findRenderObject();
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

    final startAnchor = _caretAnchorInStack(
      stackRo,
      startBlock,
      sel.startBlockIndex,
      startSlice.start,
      isEnd: false,
    );
    final endAnchor = _caretAnchorInStack(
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
        _bookmarks.any((b) => b.paragraphId == startBlock.id);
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
          key: const ValueKey('sel-handle-start'),
          left: clampedStartX - AsbSelectionHandle.touchWidth / 2,
          top: startAnchor.topLeft.dy - 6.0,
          child: AsbSelectionHandle(
            lineHeight: startAnchor.lineHeight,
            liftBead: tooClose,
            onDragStart: (gp) =>
                _beginHandleDrag('start', gp, startAnchor.globalAnchor),
            onDragUpdate: (gp) => _updateSelectionHandle(gp),
            onDragEnd: _stopHandleDrag,
          ),
        ),
      if (endAnchor != null)
        Positioned(
          key: const ValueKey('sel-handle-end'),
          left: clampedEndX - AsbSelectionHandle.touchWidth / 2,
          top: endAnchor.topLeft.dy - 6.0,
          child: AsbSelectionHandle(
            lineHeight: endAnchor.lineHeight,
            liftBead: false,
            onDragStart: (gp) =>
                _beginHandleDrag('end', gp, endAnchor.globalAnchor),
            onDragUpdate: (gp) => _updateSelectionHandle(gp),
            onDragEnd: _stopHandleDrag,
          ),
        ),
      if (_draggingHandle == null)
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: FloatingSelectionPillDelegate(
              anchorX: anchorX,
              firstTop: pillFirstTop,
              lastBottom: pillLastBottom,
              safeTop: topInset,
              screenSize: stackRo.size,
            ),
            child: ReaderSelectionPill(
              theme: settings.theme,
              isBookmarked: startBookmarked,
              onHighlight: _highlightCurrentSelection,
              onAddNote: _noteCurrentSelection,
              onToggleBookmark: _bookmarkCurrentSelection,
              onShareQuote: () => _shareCurrentSelection(settings),
            ),
          ),
        ),
    ];
  }

  Widget _buildBlock(
    ReaderBlock block,
    int blockIdx,
    ReaderSettings settings, {
    required bool isMobile,
    required double gutter,
    ReaderPageEntry? sliceEntry,
    double sliceLineHeightPx = 0.0,
    bool isStandaloneFigure = false,
  }) {
    final t = settings.theme;
    final effectiveSize =
        settings.font.effectiveFontSize(settings.fontSize, isMobile: isMobile);
    final effectiveHeight =
        settings.font.effectiveLineHeight(settings.lineHeight, isMobile: isMobile);

    final activeJumpFlash =
        _jumpFlash?.blockIndex == blockIdx ? _jumpFlash : null;

    Widget withGutter(Widget child) => Padding(
          padding: EdgeInsets.symmetric(horizontal: gutter),
          child: child,
        );

    if (block.type == ReaderBlockType.divider) {
      if (sliceEntry != null && sliceLineHeightPx > 0) {
        return SizedBox(height: sliceLineHeightPx);
      }
      return withGutter(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Center(
            child: AsbThreeDotRule(width: isMobile ? 220 : 300),
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.horizontalRule) {
      if (sliceEntry != null && sliceLineHeightPx > 0) {
        return withGutter(
          SizedBox(
            height: sliceLineHeightPx,
            child: Center(
              child: Divider(height: 1, thickness: 1, color: t.border),
            ),
          ),
        );
      }
      return withGutter(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Divider(height: 1, thickness: 1, color: t.border),
        ),
      );
    }

    Color? resolveColorClass(String? colorClass) {
      return switch (colorClass) {
        'ochre' => AsbColors.ochre,
        'blue' => AsbColors.highlightBlue,
        'red' => AsbColors.highlightRed,
        'white' => Colors.white,
        'gray' => t.textSecondary,
        _ => null,
      };
    }

    TextSpan buildRichBlockSpan(TextStyle blockBaseStyle) {
      final blockColor = resolveColorClass(block.colorClass);
      final effectiveBase = blockColor != null
          ? blockBaseStyle.copyWith(color: blockColor)
          : blockBaseStyle;
      final text = block.plainText;
      if (block.inlineSpans.isEmpty || text.isEmpty) {
        return TextSpan(text: text, style: effectiveBase);
      }
      final cuts = <int>{0, text.length};
      for (final s in block.inlineSpans) {
        cuts.add(s.start.clamp(0, text.length));
        cuts.add(s.end.clamp(0, text.length));
      }
      final sortedCuts = cuts.toList()..sort();
      final children = <InlineSpan>[];
      for (var i = 0; i < sortedCuts.length - 1; i++) {
        final start = sortedCuts[i];
        final end = sortedCuts[i + 1];
        if (end <= start) continue;
        final seg = text.substring(start, end);
        var style = effectiveBase;
        for (final s in block.inlineSpans) {
          if (s.start <= start && s.end >= end) {
            final modColor = resolveColorClass(s.colorClass);
            style = style.copyWith(
              fontWeight: (s.bold || s.isSceneStart || s.isDropCap)
                  ? ((s.isSceneStart || s.isDropCap)
                      ? FontWeight.w700
                      : FontWeight.w600)
                  : style.fontWeight,
              fontStyle: s.italic ? FontStyle.italic : style.fontStyle,
              color: (s.isSceneStart || s.isDropCap)
                  ? AsbColors.ochre
                  : (modColor ?? style.color),
              backgroundColor: s.isMark
                  ? AsbColors.ochre.withValues(alpha: 0.22)
                  : style.backgroundColor,
              decoration:
                  s.isStrike ? TextDecoration.lineThrough : style.decoration,
              fontSize: s.isDropCap && effectiveBase.fontSize != null
                  ? effectiveBase.fontSize! * 1.5
                  : (s.isSub && effectiveBase.fontSize != null
                      ? effectiveBase.fontSize! * 0.78
                      : style.fontSize),
            );
          }
        }
        children.add(TextSpan(text: seg, style: style));
      }
      return TextSpan(style: effectiveBase, children: children);
    }

    if (block.type == ReaderBlockType.admonition) {
      final accent = switch (block.boxTone) {
        'blue' => AsbColors.highlightBlue,
        'red' => AsbColors.highlightRed,
        _ => AsbColors.ochre,
      };
      final bodyStyle = TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize * 0.94,
        color: t.textPrimary,
        height: effectiveHeight,
      );
      return withGutter(
        Container(
          margin: const EdgeInsets.symmetric(vertical: 16),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: t == ReaderThemeKind.dark ? 0.08 : 0.06),
            border: Border.all(color: t.border),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.only(start: 12),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(color: accent, width: 3),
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
                      fontSize: effectiveSize * 0.90,
                      fontWeight: FontWeight.w700,
                      color: accent,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text.rich(buildRichBlockSpan(bodyStyle)),
              ],
            ),
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.details) {
      final bodyStyle = TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize * 0.94,
        height: effectiveHeight,
        color: t.textPrimary,
      );
      return withGutter(
        _ReaderDetailsBlock(
          title: block.boxTitle ?? 'توضیحات',
          bodySpan: buildRichBlockSpan(bodyStyle),
          fontFamily: settings.font.fontFamily,
          fontSize: effectiveSize,
          lineHeight: effectiveHeight,
          theme: t,
        ),
      );
    }

    if (block.isHeading) {
      final size = readerHeadingFontSize(block.type, effectiveSize);
      final headingFlash = activeJumpFlash?.isHeading ?? false;
      final headingColor = resolveColorClass(block.colorClass) ?? AsbColors.ochre;
      final headingText = Text(
        block.plainText,
        style: TextStyle(
          fontFamily: AsbFonts.display,
          fontSize: size,
          fontWeight: FontWeight.w700,
          color: headingColor,
          height: 1.6,
          backgroundColor:
              headingFlash ? AsbColors.ochre.withValues(alpha: 0.24) : null,
        ),
      );
      if (sliceEntry != null && sliceEntry.estimatedHeight > 0) {
        return withGutter(
          SizedBox(
            height: sliceEntry.estimatedHeight,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: headingText,
            ),
          ),
        );
      }
      return withGutter(
        Padding(
          padding: const EdgeInsets.only(top: 40, bottom: 16),
          child: headingText,
        ),
      );
    }

    if (block.type == ReaderBlockType.figure) {
      final imgUrl = block.imageUrl.isNotEmpty
          ? AppConfig.resolveSiteUrl(block.imageUrl)
          : '';
      final imageWidget = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CachedNetworkImage(
          cacheManager: AsbImageCacheManager.instance,
          imageUrl: imgUrl,
          fit: BoxFit.contain,
          errorWidget: (_, _, _) => Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 18,
            ),
            decoration: BoxDecoration(
              color: t.cardSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.image_not_supported_outlined,
                  size: 18,
                  color: t.textSecondary,
                ),
                const SizedBox(width: 8),
                Text(
                  'تصویر در حالت آفلاین در دسترس نیست',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 12.5,
                    color: t.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return withGutter(
        Padding(
          padding: EdgeInsets.symmetric(
            vertical: isStandaloneFigure ? 0 : 16,
          ),
          child: Column(
            mainAxisSize:
                isStandaloneFigure ? MainAxisSize.min : MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (imgUrl.isNotEmpty)
                MouseRegion(
                  cursor: SystemMouseCursors.zoomIn,
                  child: GestureDetector(
                    onTap: () => _openImageLightbox(
                      imgUrl,
                      block.plainText,
                      t,
                    ),
                    child: isStandaloneFigure
                        ? ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  MediaQuery.sizeOf(context).height * 0.62,
                            ),
                            child: imageWidget,
                          )
                        : imageWidget,
                  ),
                ),
              if (block.plainText.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  block.plainText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: (effectiveSize - 3).clamp(11.0, 15.0),
                    color: t.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.pullquote) {
      final isCompactPull = MediaQuery.sizeOf(context).width <= 600;
      final pullStyle = TextStyle(
        fontFamily: AsbFonts.display,
        fontSize: isCompactPull ? (effectiveSize + 1.0) : (effectiveSize + 4.5),
        fontWeight: FontWeight.w700,
        color: t.textPrimary,
        height: 1.8,
      );
      Widget pullHairline() => Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color(0x00D49A00),
                  Color(0x8CE2B02A),
                  Color(0x00D49A00),
                ],
              ),
            ),
          );
      return withGutter(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isCompactPull ? 270 : 340,
              ),
              child: Column(
                children: [
                  pullHairline(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text.rich(
                      buildRichBlockSpan(pullStyle),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  pullHairline(),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.poem) {
      final poemStyle = TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize,
        fontStyle: FontStyle.italic,
        color: t.textPrimary,
        height: effectiveHeight,
      );
      return withGutter(
        Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 18),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: t.border),
          ),
          child: Text.rich(
            buildRichBlockSpan(poemStyle),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.listItem) {
      final listStyle = TextStyle(
        fontFamily: settings.font.fontFamily,
        fontSize: effectiveSize - 1,
        color: t.textPrimary,
        height: effectiveHeight,
      );
      return withGutter(
        Directionality(
          textDirection: block.isLtr ? TextDirection.ltr : TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  block.listMarker,
                  style: TextStyle(
                    fontFamily: settings.font.fontFamily,
                    fontSize: effectiveSize - 1,
                    color: t.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text.rich(buildRichBlockSpan(listStyle)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    var baseStyle = TextStyle(
      fontFamily: settings.font.fontFamily,
      fontSize: effectiveSize,
      height: effectiveHeight,
      color: resolveColorClass(block.colorClass) ?? t.textPrimary,
    );
    if (block.isColophon) {
      baseStyle = baseStyle.copyWith(
        fontFamily: AsbFonts.ui,
        fontSize: effectiveSize * 0.80,
        height: 1.75,
        color: resolveColorClass(block.colorClass) ?? t.textSecondary,
      );
    } else if (block.type == ReaderBlockType.editorialNote) {
      baseStyle = baseStyle.copyWith(
        fontFamily: AsbFonts.ui,
        fontSize: effectiveSize * 0.82,
        height: 1.95,
        fontStyle: FontStyle.italic,
        color: resolveColorClass(block.colorClass) ?? t.textSecondary,
      );
    } else if (block.isSmall) {
      baseStyle = baseStyle.copyWith(
        fontSize: effectiveSize * 0.82,
        height: 1.9,
        color: resolveColorClass(block.colorClass) ?? t.textSecondary,
      );
    }

    final blockHighlights = sliceEntry != null
        ? sliceHighlightsForRange(
            _highlights
                .where((h) => h.paragraphId == block.id)
                .toList(growable: false),
            sliceEntry.startChar,
            sliceEntry.endChar,
          )
        : _highlights
            .where((h) => h.paragraphId == block.id)
            .toList(growable: false);
    final blockNotes = sliceEntry != null
        ? sliceNotesForRange(
            _notes
                .where((n) => n.paragraphId == block.id)
                .toList(growable: false),
            sliceEntry.startChar,
            sliceEntry.endChar,
            isContinuation: sliceEntry.isContinuation,
          )
        : _notes
            .where((n) => n.paragraphId == block.id)
            .toList(growable: false);
    final hasBookmark = (sliceEntry == null || !sliceEntry.isContinuation) &&
        _bookmarks.any((b) => b.paragraphId == block.id);
    final isLeavingBookmark = _leavingBookmarkIds.contains(block.id);
    final isPaywallLocked = (_loaded?.isPaywallLocked ?? false) ||
        (_loaded?.lockedHeadings.isNotEmpty ?? false);

    final fullSelectionSlice =
        _selection?.sliceForBlock(blockIdx, _doc?.blocks[blockIdx].plainText.length ?? block.plainText.length);
    final ({int start, int end})? effectiveSelectionSlice;
    if (sliceEntry != null && fullSelectionSlice != null) {
      final s = (fullSelectionSlice.start - sliceEntry.startChar)
          .clamp(0, block.plainText.length);
      final e = (fullSelectionSlice.end - sliceEntry.startChar)
          .clamp(0, block.plainText.length);
      effectiveSelectionSlice = e > s ? (start: s, end: e) : null;
    } else {
      effectiveSelectionSlice = fullSelectionSlice;
    }

    return ReaderSelectableParagraph(
      block: block,
      richTextKey: sliceEntry != null
          ? _registerSliceKey(sliceEntry)
          : _richTextKeyFor(blockIdx),
      selectionSlice: effectiveSelectionSlice,
      hasActiveSelection: _selection != null,
      gutterWidth: gutter,
      indentWidth: isMobile ? 24.0 : 40.0,
      baseStyle: baseStyle,
      theme: t,
      highlights: blockHighlights,
      notes: blockNotes,
      hasBookmark: hasBookmark,
      isLeavingBookmark: isLeavingBookmark,
      activeFootnoteId: _activeFootnoteId,
      jumpFlash: activeJumpFlash,
      onTapProse: _handleProseTap,
      onLongPressAt: (globalPos) => _beginSelectionAt(
        blockIdx,
        globalPos,
        sliceEntry: sliceEntry,
      ),
      onTapHighlight: (h) {
        if (_wasJustClearingSelection()) return;
        _removeHighlight(h);
      },
      onTapNote: (note) {
        if (_wasJustClearingSelection()) return;
        setState(() {
          _footnotePopover.dismiss();
          _activeFootnoteId = null;
          _chromeVisible = false;
          _activeNote = note;
        });
      },
      onTapBookmarkRibbon: () => _removeBookmark(block.id),
      onTapFootnoteRef: (anchorRect, refItem) {
        final doc = _doc;
        if (doc == null) return;
        ReaderFootnote? found;
        for (final fn in doc.footnotes) {
          if (fn.id == refItem.id || fn.number == refItem.number) {
            found = fn;
            break;
          }
        }
        if (found == null) return;
        final tappedId = refItem.id;
        setState(() {
          _activeNote = null;
          _activeFootnoteId =
              _activeFootnoteId == tappedId && _footnotePopover.isOpen
                  ? null
                  : tappedId;
        });
        _footnotePopover.toggle(
          context: context,
          anchorRect: anchorRect,
          note: found,
          totalCount: doc.footnotes.length,
          numberedCount: doc.footnotes.where((f) => !f.isTitleNote).length,
          readerTheme: settings.theme,
          onOpenIndex: (doc.footnotes.length >= 2 && !isPaywallLocked)
              ? () => unawaited(_scrollToFootnotes())
              : null,
          onOpenHref: _handleFootnoteLink,
          onDismissed: () {
            if (mounted && !_disposing && _activeFootnoteId == tappedId) {
              setState(() => _activeFootnoteId = null);
            }
          },
        );
      },
    );
  }

  ThemeData _readerModalTheme() {
    return switch (ref.read(readerSettingsProvider).theme) {
      ReaderThemeKind.light => AsbTheme.light(),
      ReaderThemeKind.sepia => AsbTheme.sepia(),
      ReaderThemeKind.dark => AsbTheme.dark(),
    };
  }

  Future<void> _openReaderTip({
    required String workTitle,
    required String creatorName,
    bool? isTranslator,
    required int initialAmount,
  }) async {
    final modalTheme = _readerModalTheme();
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(
        context,
        description:
            'برای حمایت از آثار رایگان ما، لطفاً وارد حسابتان شوید یا ثبت‌نام کنید.',
        themeOverride: modalTheme,
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => Theme(
        data: modalTheme,
        child: TipSheet(
          slug: widget.slug,
          creatorName: creatorName,
          workTitle: workTitle,
          isTranslator: isTranslator,
          initialAmount: initialAmount,
          returnTo: _loaded?.detail?.url.isNotEmpty == true
              ? _loaded!.detail!.url
              : (widget.initialWork?.url.isNotEmpty == true
                  ? widget.initialWork!.url
                  : '/'),
        ),
      ),
    );
  }
}

class _ReaderDetailsBlock extends StatefulWidget {
  const _ReaderDetailsBlock({
    required this.title,
    required this.bodySpan,
    required this.fontFamily,
    required this.fontSize,
    required this.lineHeight,
    required this.theme,
  });

  final String title;
  final TextSpan bodySpan;
  final String fontFamily;
  final double fontSize;
  final double lineHeight;
  final ReaderThemeKind theme;

  @override
  State<_ReaderDetailsBlock> createState() => _ReaderDetailsBlockState();
}

class _ReaderDetailsBlockState extends State<_ReaderDetailsBlock> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: t.cardSurface,
        border: Border.all(color: t.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: widget.fontSize * 0.90,
                        fontWeight: FontWeight.w600,
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    _open ? '▴' : '▾',
                    style: const TextStyle(
                      color: AsbColors.ochre,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            Divider(height: 1, color: t.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Text.rich(widget.bodySpan),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReaderCoverHeader extends StatelessWidget {
  const _ReaderCoverHeader({
    required this.title,
    this.titleNote = '',
    this.isTitleNoteActive = false,
    this.onTapTitleNote,
    required this.author,
    required this.translator,
    required this.editor,
    required this.designer,
    required this.formattedDate,
    required this.readingTime,
    required this.coverUrl,
    required this.screenWidth,
    required this.minHeight,
    required this.theme,
    this.showBottomDivider = true,
  });

  final String title;
  final String titleNote;
  final bool isTitleNoteActive;
  final ValueChanged<BuildContext>? onTapTitleNote;
  final String author;
  final String translator;
  final String editor;
  final String designer;
  final String formattedDate;
  final int readingTime;
  final String coverUrl;
  final double screenWidth;
  final double minHeight;
  final ReaderThemeKind theme;
  final bool showBottomDivider;

  @override
  Widget build(BuildContext context) {
    final isNarrow = screenWidth <= 480;
    final coverW = isNarrow
        ? math.min(screenWidth * 0.66, 200.0)
        : math.min(screenWidth * 0.58, 240.0);

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (coverUrl.isNotEmpty) ...[
              SizedBox(
                width: coverW,
                child: AsbRoundedFrame(
                  radius: 6,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x38000000),
                      blurRadius: 28,
                      offset: Offset(0, 10),
                    ),
                  ],
                  child: AspectRatio(
                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                    child: CachedNetworkImage(
                      cacheManager: AsbImageCacheManager.instance,
                      imageUrl: coverUrl,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _ReaderCoverFallback(
                        title: title,
                        theme: theme,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 25.6),
            ] else ...[
              SizedBox(
                width: coverW,
                child: AsbRoundedFrame(
                  radius: 6,
                  border: Border.all(color: theme.border),
                  child: AspectRatio(
                    aspectRatio: AsbSpacing.bookCoverAspectRatio,
                    child: _ReaderCoverFallback(title: title, theme: theme),
                  ),
                ),
              ),
              const SizedBox(height: 25.6),
            ],
            AsbTitleWithNote(
              title: title,
              titleNote: titleNote,
              textAlign: TextAlign.center,
              isActive: isTitleNoteActive,
              activeColor: theme.textPrimary,
              onTapNote: onTapTitleNote,
              style: TextStyle(
                fontFamily: AsbFonts.display,
                fontSize: screenWidth <= 600 ? 28.8 : 35.2,
                fontWeight: FontWeight.w700,
                height: 1.4,
                color: theme.textPrimary,
              ),
            ),
            if (author.isNotEmpty ||
                translator.isNotEmpty ||
                editor.isNotEmpty ||
                designer.isNotEmpty ||
                formattedDate.isNotEmpty ||
                readingTime > 0)
              const SizedBox(height: 20),
            if (author.isNotEmpty)
              Text(
                author,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (translator.isNotEmpty)
              Text(
                'ترجمه‌ی $translator',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (editor.isNotEmpty)
              Text(
                'ویراسته‌ی $editor',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (designer.isNotEmpty)
              Text(
                'طراحیِ $designer',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (formattedDate.isNotEmpty)
              Text(
                formattedDate,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (readingTime > 0)
              Text(
                'زمان مطالعه: ${PersianUtils.toPersianDigits(readingTime)} دقیقه',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w500,
                  height: 1.95,
                  color: theme.textSecondary,
                ),
              ),
            if (showBottomDivider) ...[
              const SizedBox(height: 28),
              Container(
                width: math.min(160.0, screenWidth * 0.44),
                height: 1,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0x00D49A00),
                      Color(0x8CD49A00),
                      Color(0x00D49A00),
                    ],
                    stops: [0.0, 0.5, 1.0],
                  ),
                ),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReaderFootnotesBlock extends StatefulWidget {
  const _ReaderFootnotesBlock({
    super.key,
    required this.footnotes,
    required this.theme,
    required this.onTapBackref,
    this.onOpenHref,
    this.horizontalPageMode = false,
    this.showHeading = true,
    this.totalFootnotesCount,
  });

  final List<ReaderFootnote> footnotes;
  final ReaderThemeKind theme;
  final ValueChanged<ReaderFootnote> onTapBackref;
  final ValueChanged<String>? onOpenHref;
  final bool horizontalPageMode;
  final bool showHeading;
  final int? totalFootnotesCount;

  @override
  State<_ReaderFootnotesBlock> createState() => _ReaderFootnotesBlockState();
}

class _ReaderFootnotesBlockState extends State<_ReaderFootnotesBlock> {
  static const String _backrefSvg =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">'
      '<path d="M18 5v7a4 4 0 0 1-4 4H6m0 0 3-3m-3 3 3 3"/></svg>';

  static final RegExp _persianRe = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _latinRe = RegExp(r'[A-Za-z]');

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final effectiveTotal = widget.totalFootnotesCount ?? widget.footnotes.length;
    final heading = effectiveTotal == 1 ? 'پانویس' : 'پانویس‌ها';

    if (widget.horizontalPageMode) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeading)
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 16),
              child: Text(
                heading,
                style: const TextStyle(
                  fontFamily: AsbFonts.display,
                  fontSize: 17.6,
                  fontWeight: FontWeight.w700,
                  color: AsbColors.ochre,
                  height: 1.5,
                ),
              ),
            ),
          for (final fn in widget.footnotes) _buildFootnoteItem(fn),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 48),
      padding: const EdgeInsets.only(top: 24),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: widget.theme.border)),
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
              height: 1.5,
            ),
          ),
          const SizedBox(height: 24),
          for (final fn in widget.footnotes) _buildFootnoteItem(fn),
        ],
      ),
    );
  }

  Widget _buildFootnoteItem(ReaderFootnote fn) {
    final isLtr =
        !_persianRe.hasMatch(fn.text) && _latinRe.hasMatch(fn.text);
    final numLabel = fn.isTitleNote
        ? '*'
        : (isLtr
            ? '${fn.number}.'
            : '${PersianUtils.toPersianDigits(fn.number)}.');

    Widget backref = SvgPicture.string(
      _backrefSvg,
      width: 15,
      height: 15,
      colorFilter: const ColorFilter.mode(
        AsbColors.ochre,
        BlendMode.srcIn,
      ),
    );
    if (!isLtr) {
      backref = Transform.flip(flipX: true, child: backref);
    }

    final spans = buildAsbFootnoteSpans(
      note: fn,
      baseStyle: TextStyle(
        fontFamily: AsbFonts.primary,
        fontSize: 14.4,
        color: widget.theme.textSecondary,
        height: 1.8,
      ),
      recognizers: _recognizers,
      onOpenHref: widget.onOpenHref,
    );

    return Directionality(
      textDirection: isLtr ? TextDirection.ltr : TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: fn.isTitleNote ? 12 : 0,
              ),
              child: Text(
                numLabel,
                textAlign: fn.isTitleNote ? TextAlign.center : null,
                style: const TextStyle(
                  fontFamily: AsbFonts.primary,
                  fontSize: 14.4,
                  fontWeight: FontWeight.w700,
                  color: AsbColors.ochre,
                  height: 1.8,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    ...spans,
                    if (!fn.isTitleNote)
                      WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Tooltip(
                        message: 'بازگشت به متن',
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widget.onTapBackref(fn),
                            child: Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                6,
                                4,
                                6,
                                4,
                              ),
                              child: backref,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.start,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderEndSection extends StatefulWidget {
  const _ReaderEndSection({
    this.footnotesKey,
    required this.footnotes,
    required this.showEndMark,
    this.horizontalCentered = false,
    this.isPremium = true,
    this.workTitle = '',
    this.creatorName = '',
    required this.theme,
    required this.onTapBackref,
    this.onOpenHref,
    this.onOpenTip,
  });

  final GlobalKey? footnotesKey;
  final List<ReaderFootnote> footnotes;
  final bool showEndMark;
  final bool horizontalCentered;
  final bool isPremium;
  final String workTitle;
  final String creatorName;
  final ReaderThemeKind theme;
  final ValueChanged<ReaderFootnote> onTapBackref;
  final ValueChanged<String>? onOpenHref;
  final ValueChanged<int>? onOpenTip;

  @override
  State<_ReaderEndSection> createState() => _ReaderEndSectionState();
}

class _ReaderEndSectionState extends State<_ReaderEndSection> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.footnotes.isNotEmpty)
          _ReaderFootnotesBlock(
            key: widget.footnotesKey,
            footnotes: widget.footnotes,
            theme: widget.theme,
            onTapBackref: widget.onTapBackref,
            onOpenHref: widget.onOpenHref,
          ),
        if (widget.showEndMark)
          Padding(
            padding: widget.horizontalCentered
                ? const EdgeInsets.symmetric(vertical: 16)
                : const EdgeInsets.only(top: 56, bottom: 32),
            child: Column(
              children: [
                _endHairline(),
                const SizedBox(height: 17.6),
                const Text(
                  'پایان',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AsbFonts.display,
                    fontSize: 16.0,
                    fontWeight: FontWeight.w700,
                    color: AsbColors.ochre,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 17.6),
                _endHairline(),
              ],
            ),
          ),
        if (widget.showEndMark && !widget.isPremium && widget.onOpenTip != null)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 24),
            child: AsbSupportBox(
              title: widget.workTitle,
              creatorName: widget.creatorName,
              surfaceColor: widget.theme.cardSurface,
              bodyColor: widget.theme.background,
              borderColor: widget.theme.border,
              textPrimary: widget.theme.textPrimary,
              textSecondary: widget.theme.textSecondary,
              textMuted: widget.theme.textSecondary,
              onOpenTip: widget.onOpenTip!,
            ),
          ),
      ],
    );
  }

  Widget _endHairline() {
    return Container(
      width: 46,
      height: 1,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(0x00D49A00),
            Color(0xA6E2B02A),
            Color(0x00D49A00),
          ],
        ),
      ),
    );
  }
}

class _ReaderPaywallSection extends ConsumerStatefulWidget {
  const _ReaderPaywallSection({
    required this.theme,
    required this.detail,
    required this.isLoggedIn,
    required this.onRequireAuth,
    required this.onPurchase,
    required this.onExitToWork,
    required this.onRefresh,
  });

  final ReaderThemeKind theme;
  final WorkDetail? detail;
  final bool isLoggedIn;
  final VoidCallback onRequireAuth;
  final void Function({required bool specialTier, required bool euroLane})
      onPurchase;
  final VoidCallback onExitToWork;
  final VoidCallback onRefresh;

  @override
  ConsumerState<_ReaderPaywallSection> createState() =>
      _ReaderPaywallSectionState();
}

class _ReaderPaywallSectionState extends ConsumerState<_ReaderPaywallSection> {
  bool _specialTier = false;
  bool _euroLane = false;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final detail = widget.detail;
    final price = detail?.activePrice ?? 0;
    final specialPrice = detail?.specialPrice ?? 0;
    final hasSpecial = price > 0 && specialPrice > price;
    final hasEur =
        (detail?.paypal ?? false) && (detail?.paypalPrice ?? 0) > 0;
    final originalPrice = detail?.price ?? 0;
    final isOnSale = detail?.isOnSale ?? false;
    final salePercent = detail?.salePercent ?? 0;
    final saleUntil = detail?.formattedSaleUntil ?? '';

    return Container(
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.only(top: 56, bottom: 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.background.withValues(alpha: 0.0),
            theme.background,
          ],
          stops: const [0.0, 0.28],
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: CustomPaint(
            painter: _DashedBorderPainter(
              color: theme.border,
              radius: 16,
            ),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.background,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: AsbSvgIcon(
                      AsbIcons.lock,
                      size: 40,
                      color: AsbColors.ochre,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'پایان بخش رایگان',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.display,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: theme.textPrimary,
                    ),
                  ),
                  if (price > 0) ...[
                    const SizedBox(height: 16),
                    if (isOnSale && originalPrice > price)
                      Column(
                        children: [
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                PersianUtils.formatToman(originalPrice),
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 14,
                                  color: theme.textSecondary,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              Text(
                                PersianUtils.formatToman(price),
                                style: const TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: AsbColors.ochreHover,
                                ),
                              ),
                            ],
                          ),
                          if (salePercent > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${PersianUtils.toPersianDigits(salePercent)}٪ تخفیف${saleUntil.isNotEmpty ? ' تا $saleUntil' : ''}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12,
                                color: theme.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    if (hasSpecial || hasEur) ...[
                      if (isOnSale && originalPrice > price)
                        const SizedBox(height: 14),
                      AsbPaywallTierPicker(
                        price: price,
                        specialPrice: specialPrice,
                        hasPaypal: detail?.paypal ?? false,
                        paypalPrice: detail?.paypalPrice,
                        specialPaypalPrice: detail?.specialPaypalPrice,
                        selectedSpecial: _specialTier,
                        selectedEuro: _euroLane,
                        cardSurface: theme.cardSurface,
                        borderColor: theme.border,
                        textPrimary: theme.textPrimary,
                        textSecondary: theme.textSecondary,
                        onChanged: ({required special, required euro}) {
                          setState(() {
                            _specialTier = special;
                            _euroLane = euro;
                          });
                        },
                      ),
                    ] else if (!(isOnSale && originalPrice > price))
                      Text(
                        PersianUtils.formatToman(price),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AsbColors.ochre,
                        ),
                      ),
                  ],
                  const SizedBox(height: 18),
                  Builder(
                    builder: (context) {
                      final fw =
                          ref.watch(homeSpotlightProvider).valueOrNull?.freeWeek;
                      final slug = detail?.slug ?? '';
                      if (fw != null &&
                          slug.isNotEmpty &&
                          fw.slug == slug &&
                          !fw.isExpiredAt(DateTime.now())) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: FilledButton.icon(
                            onPressed: () async {
                              final ok = await claimFreeWeekWithAuth(
                                context,
                                ref,
                                fw.slug,
                              );
                              if (ok) widget.onRefresh();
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    },
                  ),
                  FilledButton(
                    onPressed: !widget.isLoggedIn
                        ? widget.onRequireAuth
                        : () => widget.onPurchase(
                              specialTier: _specialTier,
                              euroLane: _euroLane,
                            ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AsbColors.ochre,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      widget.isLoggedIn
                          ? 'پرداخت'
                          : 'برای پرداخت و مطالعه‌ی متن کامل اثر وارد شوید یا ثبت‌نام کنید.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: widget.isLoggedIn ? 15.5 : 14,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: widget.onExitToWork,
                    child: Text(
                      'بازگشت به صفحه‌ی اثر',
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 13.5,
                        color: theme.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Divider(height: 1, color: theme.border),
                  const SizedBox(height: 12),
                  Text(
                    'قفل اثر باز نشده‌است؟',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12.5,
                      color: theme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: widget.onRefresh,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.textPrimary,
                      side: BorderSide(color: theme.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      'تازه‌سازی صفحه',
                      style: TextStyle(fontFamily: AsbFonts.ui, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashLen = 6.0;
    const gapLen = 4.0;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist = next + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _ReaderCoverFallback extends StatelessWidget {
  const _ReaderCoverFallback({
    required this.title,
    required this.theme,
  });

  final String title;
  final ReaderThemeKind theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: theme.cardSurface,
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SvgPicture.asset(
            'assets/images/favicon.svg',
            width: 34,
            height: 34,
            colorFilter: ColorFilter.mode(
              theme == ReaderThemeKind.dark
                  ? AsbColors.brandCream.withValues(alpha: 0.78)
                  : AsbColors.charcoalMain.withValues(alpha: 0.72),
              BlendMode.srcIn,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: theme.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

double readerHeadingFontSize(ReaderBlockType type, double bodyFontSize) =>
    switch (type) {
      ReaderBlockType.heading2 => bodyFontSize * 1.24,
      ReaderBlockType.heading3 => bodyFontSize * 1.12,
      _ => bodyFontSize * 1.04,
    };

bool _defaultReaderCtrlZoomHeld() =>
    isDesktopNative &&
    (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed);

class ReaderCtrlZoomBlockScrollPhysics extends ScrollPhysics {
  const ReaderCtrlZoomBlockScrollPhysics({
    super.parent,
    this.isCtrlZoomHeld,
  });

  final bool Function()? isCtrlZoomHeld;

  @override
  ReaderCtrlZoomBlockScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      ReaderCtrlZoomBlockScrollPhysics(
        parent: buildParent(ancestor),
        isCtrlZoomHeld: isCtrlZoomHeld,
      );

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) {
    if ((isCtrlZoomHeld ?? _defaultReaderCtrlZoomHeld)()) {
      return false;
    }
    return super.shouldAcceptUserOffset(position);
  }
}
