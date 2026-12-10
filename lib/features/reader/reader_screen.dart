import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/models/work_summary.dart';
import '../../core/network/asb_image_cache.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/persian_utils.dart';
import '../../shared/widgets/asb_editorial_widgets.dart';
import '../../shared/widgets/asb_footnote_popover.dart';
import '../library/library_service.dart';
import 'quote_card_sheet.dart';
import 'reader_html_parser.dart';
import 'reader_models.dart';
import 'reader_overlays.dart';
import 'reader_settings_provider.dart';
import 'reader_sync_service.dart';
import 'reader_touch_selection.dart';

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

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scrollController = ScrollController();
  final _readerStackKey = GlobalKey();
  final _footnotePopover = AsbFootnotePopoverController();
  final Map<int, GlobalKey> _blockKeys = {};
  final Map<int, GlobalKey> _proseRichTextKeys = {};

  ReaderSelectionRange? _selection;
  String? _draggingHandle;
  DateTime? _selectionClearedAt;

  Timer? _progressDebounce;
  Timer? _flashTimer;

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
  String? _flashedBlockId;
  bool _isOfflineSaved = false;
  ReaderImmersiveNotifier? _immersiveNotifier;

  List<ReaderHighlightItem> _highlights = const [];
  List<ReaderNoteItem> _notes = const [];
  List<ReaderBookmarkItem> _bookmarks = const [];

  ReaderNoteItem? _activeNote;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _immersiveNotifier = ref.read(readerImmersiveProvider.notifier);
      _immersiveNotifier?.setImmersive(true);
      unawaited(AsbTheme.setImmersive(true));
    });
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _progressDebounce?.cancel();
    _flashTimer?.cancel();
    _footnotePopover.dismiss();
    _persistProgressNow();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    final immersive = _immersiveNotifier;
    if (immersive != null) {
      Future.microtask(() => immersive.setImmersive(false));
    }
    unawaited(AsbTheme.setImmersive(false));
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sync = ref.read(readerSyncServiceProvider);

      if (widget.initialHtmlOverride != null) {
        final parsed = ReaderHtmlParser.parse(widget.initialHtmlOverride!);
        if (mounted) {
          setState(() {
            _doc = parsed;
            _loading = false;
          });
        }
        return;
      }

      final loaded = await sync.loadWorkHtml(widget.slug);
      final parsed = ReaderHtmlParser.parse(
        loaded.html,
        lockedHeadings: loaded.lockedHeadings,
      );
      final annotations = await sync.loadLocalAnnotations(widget.slug);

      if (mounted) {
        setState(() {
          _loaded = loaded;
          _doc = parsed;
          _isOfflineSaved = loaded.isOfflineSaved;
          _highlights = annotations.highlights;
          _notes = annotations.notes;
          _bookmarks = annotations.bookmarks;
          _scrollPercent = annotations.scrollPercent;
          _lastParagraphId = annotations.lastParagraphId;
          if (parsed.toc.isNotEmpty) {
            _activeTocId = parsed.toc.first.id;
          }
          _loading = false;
        });

        if (annotations.scrollPercent > 1.0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_scrollController.hasClients) return;
            final maxExtent = _scrollController.position.maxScrollExtent;
            if (maxExtent > 0) {
              _scrollController.jumpTo(
                ((annotations.scrollPercent / 100.0) * maxExtent)
                    .clamp(0.0, maxExtent),
              );
            }
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error =
              'بارگذاری متن اثر ناموفق بود. اتصال اینترنت یا وضعیت انتشار فایل اثر را بررسی کنید.';
        });
      }
    }
  }

  void _handleProseTap() {
    if (_selection != null) {
      _clearSelection();
      return;
    }
    if (_selectionClearedAt != null &&
        DateTime.now().difference(_selectionClearedAt!).inMilliseconds < 280) {
      return;
    }
    if (_footnotePopover.isOpen) {
      _footnotePopover.dismiss();
      return;
    }
    if (_activeNote != null) {
      setState(() => _activeNote = null);
      return;
    }
    setState(() => _chromeVisible = !_chromeVisible);
  }

  void _clearSelection() {
    setState(() {
      _selection = null;
      _draggingHandle = null;
      _selectionClearedAt = DateTime.now();
    });
  }

  GlobalKey _richTextKeyFor(int blockIdx) =>
      _proseRichTextKeys.putIfAbsent(blockIdx, () => GlobalKey());

  void _beginSelectionAt(int blockIdx, Offset globalPosition) {
    final doc = _doc;
    if (doc == null || blockIdx < 0 || blockIdx >= doc.blocks.length) return;
    final rp = _proseRichTextKeys[blockIdx]?.currentContext?.findRenderObject();
    if (rp is! RenderParagraph || !rp.hasSize) return;
    final block = doc.blocks[blockIdx];
    final local = rp.globalToLocal(globalPosition);
    final pos = rp.getPositionForOffset(local);
    final plainPos = spanOffsetToPlainOffset(block, pos.offset);
    final word = findPersianWordRange(block.plainText, plainPos);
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

  void _updateSelectionHandle(Offset globalPosition) {
    final doc = _doc;
    final sel = _selection;
    final activeHandle = _draggingHandle;
    if (doc == null || sel == null || activeHandle == null) return;

    // Offset slightly upward (`HANDLE_REACH = 24px`) so the thumb never hides the
    // line it is sizing (`14-e-reader-engine.js:3345`).
    final target = globalPosition - const Offset(0, 24);
    int? hitIdx;
    RenderParagraph? hitRp;
    var bestDist = double.infinity;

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
    _clearSelection();
    for (final s in slices) {
      await _applyHighlight(
        paragraphId: s.block.id,
        startOffset: s.start,
        endOffset: s.end,
        selectedText: s.text,
        color: color,
      );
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
    _clearSelection();
    if (firstSlice == null || selectedText.isEmpty) return;
    await _openNoteEditor(
      paragraphId: firstBlock.id,
      startOffset: firstSlice.start,
      endOffset: firstSlice.end,
      selectedText: selectedText,
    );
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
    _clearSelection();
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
    _clearSelection();
    if (quote.isEmpty) return;
    if (quote.length > 900) {
      _showToast('لطفاً متن کوتاه‌تری انتخاب کنید.');
      return;
    }
    _openQuoteCard(quote, settings);
  }

  void _onScroll() {
    if (_footnotePopover.isOpen) {
      _footnotePopover.dismiss();
    }
    if (_selection != null && mounted) {
      setState(() {});
    }
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollController.offset / max * 100.0).clamp(0.0, 100.0);

    final doc = _doc;
    if (doc != null && doc.blocks.isNotEmpty) {
      final approxIdx = ((pct / 100.0) * (doc.blocks.length - 1))
          .round()
          .clamp(0, doc.blocks.length - 1);
      final blockId = doc.blocks[approxIdx].id;
      if (blockId.isNotEmpty) {
        _lastParagraphId = blockId;
      }
      var nextTocId = _activeTocId;
      for (final entry in doc.toc) {
        if (!entry.isLocked && entry.blockIndex <= approxIdx) {
          nextTocId = entry.id;
        }
      }
      if ((pct - _scrollPercent).abs() >= 0.8 || nextTocId != _activeTocId) {
        setState(() {
          _scrollPercent = pct;
          _activeTocId = nextTocId;
        });
      }
    } else if ((pct - _scrollPercent).abs() >= 0.8) {
      setState(() => _scrollPercent = pct);
    }

    if (widget.initialHtmlOverride == null) {
      _progressDebounce?.cancel();
      _progressDebounce = Timer(
        const Duration(milliseconds: 900),
        _persistProgressNow,
      );
    }
  }

  void _persistProgressNow() {
    if (widget.initialHtmlOverride != null || _doc == null) return;
    final fallbackId = _doc!.blocks.isNotEmpty ? _doc!.blocks.first.id : '';
    final pId = _lastParagraphId.isNotEmpty ? _lastParagraphId : fallbackId;
    unawaited(
      ref.read(readerSyncServiceProvider).saveProgress(
            contentSlug: widget.slug,
            paragraphId: pId,
            scrollPercent: _scrollPercent,
          ),
    );
  }

  void _seekToPercent(double pct) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo(((pct / 100.0) * max).clamp(0.0, max));
    setState(() => _scrollPercent = pct);
  }

  void _jumpToBlock(int index) {
    final doc = _doc;
    if (doc == null || index < 0 || index >= doc.blocks.length) return;
    final targetId = doc.blocks[index].id;
    final key = _blockKeys[index];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.14,
      );
    } else if (_scrollController.hasClients && doc.blocks.length > 1) {
      final frac = index / (doc.blocks.length - 1);
      final max = _scrollController.position.maxScrollExtent;
      _scrollController.animateTo(
        (frac * max).clamp(0.0, max),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
    _flashTimer?.cancel();
    setState(() => _flashedBlockId = targetId);
    _flashTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _flashedBlockId = null);
    });
  }

  void _jumpToParagraphId(String paragraphId) {
    final doc = _doc;
    if (doc == null) return;
    final idx = doc.blocks.indexWhere((b) => b.id == paragraphId);
    if (idx >= 0) _jumpToBlock(idx);
  }

  void _jumpToFootnote(ReaderFootnote note) {
    final doc = _doc;
    if (doc == null) return;
    final idx = doc.blocks.indexWhere(
      (b) => b.footnoteRefs.any((r) => r.id == note.id || r.number == note.number),
    );
    if (idx >= 0) _jumpToBlock(idx);
  }

  void _showToast(String message, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            message,
            style: const TextStyle(fontFamily: AsbFonts.ui),
          ),
          action: action,
        ),
      );
  }

  Future<void> _toggleOffline() async {
    final sync = ref.read(readerSyncServiceProvider);
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    if (_isOfflineSaved) {
      await sync.removeOffline(widget.slug);
      ref.invalidate(librarySnapshotProvider);
      if (mounted) {
        setState(() => _isOfflineSaved = false);
        _showToast('نسخه‌ی آفلاین حذف شد.');
      }
    } else if (_loaded != null && _loaded!.html.isNotEmpty) {
      await sync.saveForOffline(
        slug: widget.slug,
        title: detail?.title ?? summary?.title ?? widget.slug,
        author: detail?.author ?? summary?.author ?? '',
        translator: detail?.translator ?? summary?.translator ?? '',
        cover: detail?.cover ?? summary?.cover ?? '',
        category: detail?.category ?? summary?.category ?? '',
        isPremium: detail?.isPremium ?? summary?.isPremium ?? false,
        html: _loaded!.html,
        detail: detail,
      );
      ref.invalidate(librarySnapshotProvider);
      if (mounted) {
        setState(() => _isOfflineSaved = true);
        _showToast('اثر برای مطالعه‌ی کاملاً آفلاین ذخیره شد.');
      }
    }
  }

  Future<void> _applyHighlight({
    required String paragraphId,
    required int startOffset,
    required int endOffset,
    required String selectedText,
    required String color,
  }) async {
    if (selectedText.trim().isEmpty || endOffset <= startOffset) return;
    final overlaps = _highlights.any(
      (h) =>
          h.paragraphId == paragraphId &&
          startOffset < h.endOffset &&
          endOffset > h.startOffset,
    );
    if (overlaps) {
      _showToast(
        'این بخش پیش‌تر برجسته شده است (برای حذف روی آن ضربه بزنید).',
      );
      return;
    }
    final item = ReaderHighlightItem(
      id: 'hl_${DateTime.now().microsecondsSinceEpoch}',
      contentSlug: widget.slug,
      paragraphId: paragraphId,
      startOffset: startOffset,
      endOffset: endOffset,
      selectedText: selectedText,
      color: color,
      updatedAt: DateTime.now(),
    );
    setState(() => _highlights = [..._highlights, item]);
    await ref.read(readerSyncServiceProvider).saveHighlight(item);
  }

  Future<void> _removeHighlight(
    ReaderHighlightItem item, {
    bool allowUndo = true,
  }) async {
    setState(() {
      _highlights = _highlights.where((h) => h.id != item.id).toList();
    });
    await ref.read(readerSyncServiceProvider).deleteHighlight(item);
    _showToast(
      'برجسته‌سازی حذف شد.',
      action: allowUndo
          ? SnackBarAction(
              label: 'بازگردانی',
              textColor: AsbColors.ochre,
              onPressed: () {
                if (!mounted) return;
                setState(() => _highlights = [..._highlights, item]);
                unawaited(
                  ref.read(readerSyncServiceProvider).saveHighlight(item),
                );
              },
            )
          : null,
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
    final settings = ref.read(readerSettingsProvider);
    final t = settings.theme;
    final controller = TextEditingController(text: existing?.noteText ?? '');
    final savedText = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: t.cardSurface,
          title: Text(
            existing == null ? 'افزودن یادداشت' : 'ویرایش یادداشت',
            style: TextStyle(
              fontFamily: AsbFonts.ui,
              color: t.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: TextField(
            controller: controller,
            maxLines: 4,
            autofocus: true,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              color: t.textPrimary,
              fontSize: 14.5,
              height: 1.7,
            ),
            decoration: InputDecoration(
              hintText: 'یادداشت خود را بنویسید…',
              hintStyle: TextStyle(
                fontFamily: AsbFonts.ui,
                color: t.textSecondary,
              ),
              filled: true,
              fillColor: t.background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: t.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AsbColors.ochre),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'انصراف',
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  color: t.textSecondary,
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              style: FilledButton.styleFrom(
                backgroundColor: AsbColors.ochre,
                foregroundColor: Colors.white,
              ),
              child: const Text(
                'ذخیره',
                style: TextStyle(fontFamily: AsbFonts.ui),
              ),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (savedText == null || savedText.isEmpty) return;

    final note = ReaderNoteItem(
      id: existing?.id ?? 'note_${DateTime.now().microsecondsSinceEpoch}',
      remoteId: existing?.remoteId,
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
      _activeNote = note;
    });
    await ref.read(readerSyncServiceProvider).saveNote(note);
  }

  Future<void> _deleteNote(ReaderNoteItem note) async {
    setState(() {
      _notes = _notes.where((n) => n.id != note.id).toList();
      if (_activeNote?.id == note.id) _activeNote = null;
    });
    await ref.read(readerSyncServiceProvider).deleteNote(note);
    _showToast('یادداشت حذف شد.');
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
    setState(() {
      if (existing != null) {
        _bookmarks =
            _bookmarks.where((b) => b.paragraphId != paragraphId).toList();
      } else {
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
      }
    });
    await ref.read(readerSyncServiceProvider).toggleBookmark(
          contentSlug: widget.slug,
          paragraphId: paragraphId,
          snippet: snippet,
          existing: existing,
        );
    _showToast(existing != null ? 'نشانک حذف شد.' : 'نشانک ثبت شد.');
  }

  Future<T?> _showReaderSheet<T>(WidgetBuilder builder) async {
    _footnotePopover.dismiss();
    setState(() => _sheetOpen = true);
    try {
      return await showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.45),
        builder: builder,
      );
    } finally {
      if (mounted) {
        setState(() => _sheetOpen = false);
      }
    }
  }

  void _openQuoteCard(String rawQuote, ReaderSettings settings) {
    final quote = rawQuote.trim();
    if (quote.isEmpty) return;
    if (quote.length > 900) {
      _showToast('لطفاً متن کوتاه‌تری انتخاب کنید.');
      return;
    }
    final title =
        _loaded?.detail?.title ?? widget.initialWork?.title ?? 'نشر اسب';
    final author = _loaded?.detail?.author ?? widget.initialWork?.author ?? '';
    _showReaderSheet<void>(
      (_) => QuoteCardSheet(
        quote: quote,
        bookTitle: title,
        author: author,
        fontFamily: settings.font.fontFamily,
        initialThemeId: settings.theme.name,
      ),
    );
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
          );
        },
      ),
    );
  }

  void _openTocSheet(ReaderSettings settings) {
    final doc = _doc;
    if (doc == null) return;
    _showReaderSheet<void>(
      (ctx) => ReaderTocSheet(
        theme: settings.theme,
        toc: doc.toc,
        activeTocId: _activeTocId,
        footnotesCount: doc.footnotes.length,
        onJumpToBlock: (blockIndex) {
          Navigator.of(ctx).pop();
          _jumpToBlock(blockIndex);
        },
        onLockedTap: () {
          Navigator.of(ctx).pop();
          _showToast('برای مطالعه‌ی بخش‌های قفل، نسخه‌ی کامل اثر را تهیه کنید.');
        },
        onOpenFootnotes: () {
          Navigator.of(ctx).pop();
          _openFootnotesSheet(settings);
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
        onJumpToBlock: (blockIndex) {
          Navigator.of(ctx).pop();
          _jumpToBlock(blockIndex);
        },
      ),
    );
  }

  void _openNotebookSheet(ReaderSettings settings, {int initialTab = 0}) {
    final doc = _doc;
    if (doc == null) return;
    _showReaderSheet<void>(
      (ctx) => ReaderNotebookSheet(
        theme: settings.theme,
        highlights: _highlights,
        notes: _notes,
        bookmarks: _bookmarks,
        footnotesCount: doc.footnotes.length,
        initialTab: initialTab,
        onJumpToParagraph: (paragraphId) {
          Navigator.of(ctx).pop();
          _jumpToParagraphId(paragraphId);
        },
        onDeleteHighlight: (h) {
          Navigator.of(ctx).pop();
          _removeHighlight(h);
        },
        onEditNote: (n) {
          Navigator.of(ctx).pop();
          _openNoteEditor(existing: n);
        },
        onDeleteNote: (n) {
          Navigator.of(ctx).pop();
          _deleteNote(n);
        },
        onDeleteBookmark: (b) {
          Navigator.of(ctx).pop();
          _toggleBookmark(paragraphId: b.paragraphId, snippet: b.snippet);
        },
        onOpenFootnotes: () {
          Navigator.of(ctx).pop();
          _openFootnotesSheet(settings);
        },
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
    final settings = ref.watch(readerSettingsProvider);
    final t = settings.theme;
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    final title = detail?.title ?? summary?.title ?? 'کتاب‌خوان نشر اسب';
    final author = detail?.author ?? summary?.author ?? '';
    final translator = detail?.translator ?? summary?.translator ?? '';
    final coverPath = detail?.cover ?? summary?.cover ?? '';
    final coverUrl =
        coverPath.isNotEmpty ? AppConfig.resolveSiteUrl(coverPath) : '';

    final media = MediaQuery.of(context);
    final topInset = math.max(media.padding.top, 16.0);
    final bottomInset = math.max(media.padding.bottom, 12.0);
    final isMobile = media.size.width <= 768;
    final gutter = isMobile ? 26.0 : 20.0;
    final showBars = _chromeVisible && !_sheetOpen;

    final readerBarColor = t == ReaderThemeKind.dark
        ? const Color(0xFF171717)
        : (t == ReaderThemeKind.sepia ? t.background : AsbColors.lightBody);
    final darkIcons = t != ReaderThemeKind.dark;
    AsbTheme.applySystemBars(readerBarColor, darkIcons: darkIcons);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AsbTheme.overlayStyleFor(readerBarColor, darkIcons: darkIcons),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: t.background,
          body: Stack(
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
                const Center(
                  child: CircularProgressIndicator(color: AsbColors.ochre),
                )
              else if (_error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                )
              else if (_doc != null)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _handleProseTap,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: EdgeInsets.fromLTRB(
                          gutter,
                          topInset + 26,
                          gutter,
                          bottomInset + 104,
                        ),
                        itemCount: _doc!.blocks.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return _ReaderCoverHeader(
                              title: title,
                              author: author,
                              translator: translator,
                              editor: detail?.editor ?? '',
                              designer: detail?.designer ?? '',
                              formattedDate: detail?.formattedDate ?? '',
                              readingTime: detail?.readingTime ?? 0,
                              coverUrl: coverUrl,
                              isMobile: isMobile,
                              theme: t,
                            );
                          }
                          final blockIdx = index - 1;
                          final block = _doc!.blocks[blockIdx];
                          final key = _blockKeys.putIfAbsent(
                            blockIdx,
                            () => GlobalKey(),
                          );
                          return KeyedSubtree(
                            key: key,
                            child: _buildBlock(
                              block,
                              blockIdx,
                              settings,
                              isMobile: isMobile,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

              // Hidden-chrome thin 2px bottom progress edge + muted percentage
              if (!_loading && _error == null && !showBars && !_sheetOpen)
                ReaderHiddenProgressEdge(
                  theme: t,
                  progressPercent: _scrollPercent,
                  bottomSafeInset: bottomInset,
                ),

              // Floating Top Charcoal Pill (hidden on open, revealed on tap)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                top: showBars ? topInset + 14 : -92,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: showBars ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !showBars,
                    child: Center(
                      child: ReaderTopBarPill(
                        theme: t,
                        isOfflineSaved: _isOfflineSaved,
                        onClose: () {
                          unawaited(AsbTheme.setImmersive(false));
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
                        },
                        onSettings: _openSettingsSheet,
                        onToc: () => _openTocSheet(settings),
                        onSearch: () => _openSearchSheet(settings),
                        onNotebook: () => _openNotebookSheet(settings),
                        onToggleOffline: _toggleOffline,
                      ),
                    ),
                  ),
                ),
              ),

              // Non-modal Floating RTL Note Card
              if (_activeNote != null)
                Positioned(
                  bottom: bottomInset + (showBars ? 84 : 34),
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

              // Floating Bottom Progress Pill (hidden on open, revealed on tap)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                bottom: showBars ? bottomInset + 20 : -92,
                left: 0,
                right: 0,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: showBars ? 1.0 : 0.0,
                  child: IgnorePointer(
                    ignoring: !showBars,
                    child: Center(
                      child: ReaderBottomProgressPill(
                        theme: t,
                        progressPercent: _scrollPercent,
                        onSeekPercent: _seekToPercent,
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

    final startRo =
        _proseRichTextKeys[sel.startBlockIndex]?.currentContext?.findRenderObject();
    final endRo =
        _proseRichTextKeys[sel.endBlockIndex]?.currentContext?.findRenderObject();
    if (startRo is! RenderParagraph ||
        !startRo.attached ||
        !startRo.hasSize ||
        endRo is! RenderParagraph ||
        !endRo.attached ||
        !endRo.hasSize) {
      return const [];
    }

    final startBoxes = startRo.getBoxesForSelection(
      TextSelection(
        baseOffset: plainOffsetToSpanOffset(startBlock, startSlice.start),
        extentOffset: plainOffsetToSpanOffset(startBlock, startSlice.end),
      ),
    );
    final endBoxes = endRo.getBoxesForSelection(
      TextSelection(
        baseOffset: plainOffsetToSpanOffset(endBlock, endSlice.start),
        extentOffset: plainOffsetToSpanOffset(endBlock, endSlice.end),
      ),
    );
    if (startBoxes.isEmpty || endBoxes.isEmpty) return const [];

    final first = startBoxes.first;
    final last = endBoxes.last;

    Offset toStack(RenderParagraph rp, Offset p) =>
        stackRo.globalToLocal(rp.localToGlobal(p));

    final firstTopLeft = toStack(startRo, Offset(first.left, first.top));
    final firstBottomRight = toStack(startRo, Offset(first.right, first.bottom));
    final lastTopLeft = toStack(endRo, Offset(last.left, last.top));
    final lastBottomRight = toStack(endRo, Offset(last.right, last.bottom));

    final stackW = stackRo.size.width;
    final startLineH = (firstBottomRight.dy - firstTopLeft.dy).abs();
    final endLineH = (lastBottomRight.dy - lastTopLeft.dy).abs();

    final rawStartX = first.direction == TextDirection.rtl
        ? firstBottomRight.dx
        : firstTopLeft.dx;
    final rawEndX = last.direction == TextDirection.rtl
        ? lastTopLeft.dx
        : lastBottomRight.dx;

    final clampedStartX = rawStartX.clamp(10.0, stackW - 10.0);
    final clampedEndX = rawEndX.clamp(10.0, stackW - 10.0);
    final sameLine = sel.startBlockIndex == sel.endBlockIndex &&
        (firstTopLeft.dy - lastTopLeft.dy).abs() < 4.0;
    final tooClose = sameLine && (clampedStartX - clampedEndX).abs() < 34.0;

    final startBookmarked =
        _bookmarks.any((b) => b.paragraphId == startBlock.id);
    final anchorX = sameLine
        ? (firstTopLeft.dx + firstBottomRight.dx) / 2
        : (clampedStartX + firstTopLeft.dx + firstBottomRight.dx) / 3;

    return [
      Positioned(
        left: clampedStartX - AsbSelectionHandle.touchWidth / 2,
        top: firstTopLeft.dy - 6.0,
        child: AsbSelectionHandle(
          lineHeight: startLineH,
          liftBead: tooClose,
          onDragStart: () => setState(() => _draggingHandle = 'start'),
          onDragUpdate: _updateSelectionHandle,
          onDragEnd: () => setState(() => _draggingHandle = null),
        ),
      ),
      Positioned(
        left: clampedEndX - AsbSelectionHandle.touchWidth / 2,
        top: lastTopLeft.dy - 6.0,
        child: AsbSelectionHandle(
          lineHeight: endLineH,
          liftBead: false,
          onDragStart: () => setState(() => _draggingHandle = 'end'),
          onDragUpdate: _updateSelectionHandle,
          onDragEnd: () => setState(() => _draggingHandle = null),
        ),
      ),
      if (_draggingHandle == null)
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _FloatingSelectionPillDelegate(
              anchorX: anchorX,
              firstTop: firstTopLeft.dy,
              lastBottom: lastBottomRight.dy,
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
  }) {
    final t = settings.theme;
    final effectiveSize =
        settings.font.effectiveFontSize(settings.fontSize, isMobile: isMobile);
    final effectiveHeight =
        settings.font.effectiveLineHeight(settings.lineHeight, isMobile: isMobile);

    if (block.type == ReaderBlockType.divider) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: AsbThreeDotRule(width: 220)),
      );
    }

    if (block.isHeading) {
      final size = switch (block.type) {
        ReaderBlockType.heading2 => effectiveSize + 5,
        ReaderBlockType.heading3 => effectiveSize + 3,
        _ => effectiveSize + 1.5,
      };
      final flashed = _flashedBlockId == block.id;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        decoration: flashed
            ? BoxDecoration(
                color: AsbColors.ochre.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
              )
            : null,
        child: Text(
          block.plainText,
          style: TextStyle(
            fontFamily: settings.font.fontFamily,
            fontSize: size,
            fontWeight: FontWeight.w700,
            color: t.textPrimary,
            height: 1.5,
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.figure) {
      final imgUrl = block.imageUrl.isNotEmpty
          ? AppConfig.resolveSiteUrl(block.imageUrl)
          : '';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (imgUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CachedNetworkImage(
                  cacheManager: AsbImageCacheManager.instance,
                  imageUrl: imgUrl,
                  fit: BoxFit.contain,
                ),
              ),
            if (block.plainText.isNotEmpty) ...[
              const SizedBox(height: 8),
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
      );
    }

    if (block.type == ReaderBlockType.pullquote) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 20),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          border: Border.symmetric(
            horizontal: BorderSide(
              color: AsbColors.ochre.withValues(alpha: 0.45),
            ),
          ),
        ),
        child: Text(
          block.plainText,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AsbFonts.display,
            fontSize: effectiveSize + 2,
            fontWeight: FontWeight.w700,
            color: t.textPrimary,
            height: 1.8,
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.poem) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 18),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: t.border),
        ),
        child: Text(
          block.plainText,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: settings.font.fontFamily,
            fontSize: effectiveSize,
            fontStyle: FontStyle.italic,
            color: t.textPrimary,
            height: effectiveHeight,
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.listItem) {
      return Directionality(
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
                child: Text(
                  block.plainText,
                  style: TextStyle(
                    fontFamily: settings.font.fontFamily,
                    fontSize: effectiveSize - 1,
                    color: t.textPrimary,
                    height: effectiveHeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final baseStyle = TextStyle(
      fontFamily: settings.font.fontFamily,
      fontSize: effectiveSize,
      height: effectiveHeight,
      color: t.textPrimary,
    );

    final blockHighlights = _highlights
        .where((h) => h.paragraphId == block.id)
        .toList(growable: false);
    final blockNotes =
        _notes.where((n) => n.paragraphId == block.id).toList(growable: false);
    final hasBookmark = _bookmarks.any((b) => b.paragraphId == block.id);
    final flashed = _flashedBlockId == block.id;

    return _ReaderSelectableParagraph(
      block: block,
      richTextKey: _richTextKeyFor(blockIdx),
      selectionSlice: _selection?.sliceForBlock(blockIdx, block.plainText.length),
      baseStyle: baseStyle,
      theme: t,
      highlights: blockHighlights,
      notes: blockNotes,
      hasBookmark: hasBookmark,
      flashed: flashed,
      onTapProse: _handleProseTap,
      onLongPressAt: (globalPos) => _beginSelectionAt(blockIdx, globalPos),
      onTapHighlight: _removeHighlight,
      onTapNote: (note) => setState(() {
        _footnotePopover.dismiss();
        _activeNote = note;
      }),
      onTapBookmarkRibbon: () => _toggleBookmark(
        paragraphId: block.id,
        snippet: block.plainText,
      ),
      onTapFootnoteRef: (anchorCtx, refItem) {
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
        setState(() => _activeNote = null);
        _footnotePopover.toggle(
          context: context,
          anchorContext: anchorCtx,
          note: found,
          totalCount: doc.footnotes.length,
          onOpenIndex: () => _openFootnotesSheet(settings),
          onOpenHref: _handleFootnoteLink,
        );
      },
    );
  }
}

class _ReaderSelectableParagraph extends StatefulWidget {
  const _ReaderSelectableParagraph({
    required this.block,
    required this.richTextKey,
    required this.selectionSlice,
    required this.baseStyle,
    required this.theme,
    required this.highlights,
    required this.notes,
    required this.hasBookmark,
    required this.flashed,
    required this.onTapProse,
    required this.onLongPressAt,
    required this.onTapHighlight,
    required this.onTapNote,
    required this.onTapBookmarkRibbon,
    required this.onTapFootnoteRef,
  });

  final ReaderBlock block;
  final GlobalKey richTextKey;
  final ({int start, int end})? selectionSlice;
  final TextStyle baseStyle;
  final ReaderThemeKind theme;
  final List<ReaderHighlightItem> highlights;
  final List<ReaderNoteItem> notes;
  final bool hasBookmark;
  final bool flashed;
  final VoidCallback onTapProse;
  final ValueChanged<Offset> onLongPressAt;
  final ValueChanged<ReaderHighlightItem> onTapHighlight;
  final ValueChanged<ReaderNoteItem> onTapNote;
  final VoidCallback onTapBookmarkRibbon;
  final void Function(BuildContext anchorCtx, ReaderFootnoteRef refItem)
      onTapFootnoteRef;

  @override
  State<_ReaderSelectableParagraph> createState() =>
      _ReaderSelectableParagraphState();
}

class _ReaderSelectableParagraphState
    extends State<_ReaderSelectableParagraph> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _buildParagraphSpan() {
    _clearRecognizers();

    final block = widget.block;
    final text = block.plainText;
    final baseStyle = widget.baseStyle;
    final cuts = <int>{0, text.length};

    int firstLeadEnd = 0;
    if (block.isFirstProseParagraph && text.isNotEmpty) {
      for (final s in block.inlineSpans) {
        if (s.start == 0 && s.bold && s.end > 0) {
          firstLeadEnd = s.end.clamp(0, text.length);
          break;
        }
      }
      if (firstLeadEnd > 0) cuts.add(firstLeadEnd);
    }

    for (final s in block.inlineSpans) {
      cuts.add(s.start.clamp(0, text.length));
      cuts.add(s.end.clamp(0, text.length));
    }
    for (final h in widget.highlights) {
      cuts.add(h.startOffset.clamp(0, text.length));
      cuts.add(h.endOffset.clamp(0, text.length));
    }
    for (final n in widget.notes) {
      if (n.startOffset != null && n.endOffset != null) {
        cuts.add(n.startOffset!.clamp(0, text.length));
        cuts.add(n.endOffset!.clamp(0, text.length));
      }
    }
    for (final f in block.footnoteRefs) {
      cuts.add(f.offset.clamp(0, text.length));
    }

    final sortedCuts = cuts.toList()..sort();
    final children = <InlineSpan>[];

    if (block.indentFirstLine) {
      // Pure text em-spaces avoid combining a leading WidgetSpan with inline
      // footnote WidgetSpans under RTL TextAlign.justify.
      children.add(const TextSpan(text: '\u2003\u2003'));
    }

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];

      for (final f in block.footnoteRefs) {
        if (f.offset == start) {
          children.add(_footnoteRefSpan(f, baseStyle.fontSize ?? 18.0));
        }
      }

      if (end <= start) continue;
      final segment = text.substring(start, end);
      var style = baseStyle;

      final isFirstLead = firstLeadEnd > 0 && end <= firstLeadEnd;
      if (isFirstLead) {
        style = style.copyWith(
          fontWeight: FontWeight.w700,
          fontSize:
              baseStyle.fontSize != null ? baseStyle.fontSize! * 1.08 : null,
          color: AsbColors.ochre,
        );
      }

      for (final s in block.inlineSpans) {
        if (s.start <= start && s.end >= end) {
          style = style.copyWith(
            fontWeight: s.bold
                ? (isFirstLead ? FontWeight.w700 : FontWeight.w600)
                : style.fontWeight,
            fontStyle: s.italic ? FontStyle.italic : style.fontStyle,
          );
        }
      }

      ReaderHighlightItem? matchedHighlight;
      for (final h in widget.highlights) {
        if (h.startOffset <= start && h.endOffset >= end) {
          matchedHighlight = h;
          style = style.copyWith(backgroundColor: h.highlightFill(widget.theme));
        }
      }

      ReaderNoteItem? matchedNote;
      for (final n in widget.notes) {
        if (n.startOffset != null &&
            n.endOffset != null &&
            n.startOffset! <= start &&
            n.endOffset! >= end) {
          matchedNote = n;
          style = style.copyWith(
            backgroundColor: AsbColors.highlightPink.withValues(alpha: 0.16),
            decoration: TextDecoration.underline,
            decorationColor: AsbColors.highlightPink,
            decorationThickness: 1.5,
          );
          break;
        }
      }

      TapGestureRecognizer? recognizer;
      if (matchedNote != null) {
        final targetNote = matchedNote;
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onTapNote(targetNote);
        _recognizers.add(recognizer);
      } else if (matchedHighlight != null) {
        final targetHighlight = matchedHighlight;
        recognizer = TapGestureRecognizer()
          ..onTap = () => widget.onTapHighlight(targetHighlight);
        _recognizers.add(recognizer);
      }

      children.add(
        TextSpan(
          text: segment,
          style: style,
          recognizer: recognizer,
        ),
      );
    }

    for (final f in block.footnoteRefs) {
      if (f.offset == text.length) {
        children.add(_footnoteRefSpan(f, baseStyle.fontSize ?? 18.0));
      }
    }

    return TextSpan(style: baseStyle, children: children);
  }

  InlineSpan _footnoteRefSpan(
    ReaderFootnoteRef refItem,
    double baseFontSize,
  ) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.aboveBaseline,
      baseline: TextBaseline.alphabetic,
      child: Builder(
        builder: (anchorCtx) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onTapFootnoteRef(anchorCtx, refItem),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              2,
              0,
              2,
              (baseFontSize * 0.34).clamp(4.0, 7.0),
            ),
            child: Text(
              PersianUtils.toPersianDigits(refItem.number),
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: (baseFontSize * 0.72).clamp(10.0, 14.0),
                fontWeight: FontWeight.w500,
                color: AsbColors.ochre,
                height: 1.0,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final block = widget.block;
    final align = block.textAlign ??
        (block.isColophon ? TextAlign.center : TextAlign.justify);
    final dir = block.isLtr ? TextDirection.ltr : TextDirection.rtl;

    List<TextBox> selectionBoxes = const [];
    final slice = widget.selectionSlice;
    if (slice != null) {
      final ro = widget.richTextKey.currentContext?.findRenderObject();
      if (ro is RenderParagraph && ro.attached && ro.hasSize) {
        selectionBoxes = ro.getBoxesForSelection(
          TextSelection(
            baseOffset: plainOffsetToSpanOffset(block, slice.start),
            extentOffset: plainOffsetToSpanOffset(block, slice.end),
          ),
        );
      }
    }

    final selColor = widget.theme == ReaderThemeKind.dark
        ? const Color(0x57E2B02A) // rgba(226, 176, 42, 0.34)
        : const Color(0x52D49A00); // rgba(212, 154, 0, 0.32)

    Widget prose = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: widget.onTapProse,
      onLongPressStart: (details) =>
          widget.onLongPressAt(details.globalPosition),
      child: CustomPaint(
        painter: selectionBoxes.isEmpty
            ? null
            : ReaderSelectionHighlightPainter(
                boxes: selectionBoxes,
                color: selColor,
              ),
        child: RichText(
          key: widget.richTextKey,
          text: _buildParagraphSpan(),
          textAlign: align,
          textDirection: dir,
          textScaler: MediaQuery.textScalerOf(context),
        ),
      ),
    );

    if (block.type == ReaderBlockType.blockquote) {
      prose = Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(
          border: const BorderDirectional(
            start: BorderSide(color: AsbColors.ochre, width: 3),
          ),
          color: widget.theme.cardSurface.withValues(alpha: 0.55),
        ),
        child: prose,
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: widget.flashed
          ? BoxDecoration(
              color: AsbColors.ochre.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            )
          : null,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          prose,
          if (widget.hasBookmark)
            PositionedDirectional(
              top: 4,
              start: -21,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTapBookmarkRibbon,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: SvgPicture.string(
                    ReaderOverlaySvgs.bookmarkFilled,
                    width: 12,
                    height: 16,
                    colorFilter: const ColorFilter.mode(
                      AsbColors.ochre,
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FloatingSelectionPillDelegate extends SingleChildLayoutDelegate {
  const _FloatingSelectionPillDelegate({
    required this.anchorX,
    required this.firstTop,
    required this.lastBottom,
    required this.safeTop,
    required this.screenSize,
  });

  final double anchorX;
  final double firstTop;
  final double lastBottom;
  final double safeTop;
  final Size screenSize;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.min(screenSize.width * 0.92, 352.0),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final maxX = math.max(12.0, size.width - childSize.width - 12.0);
    final x = (anchorX - childSize.width / 2).clamp(12.0, maxX);
    var y = firstTop - childSize.height - 14.0;
    if (y < safeTop + 8.0) {
      y = (lastBottom + 38.0)
          .clamp(safeTop + 8.0, size.height - childSize.height - 16.0);
    }
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(covariant _FloatingSelectionPillDelegate oldDelegate) =>
      oldDelegate.anchorX != anchorX ||
      oldDelegate.firstTop != firstTop ||
      oldDelegate.lastBottom != lastBottom ||
      oldDelegate.safeTop != safeTop ||
      oldDelegate.screenSize != screenSize;
}

class _ReaderCoverHeader extends StatelessWidget {
  const _ReaderCoverHeader({
    required this.title,
    required this.author,
    required this.translator,
    required this.editor,
    required this.designer,
    required this.formattedDate,
    required this.readingTime,
    required this.coverUrl,
    required this.isMobile,
    required this.theme,
  });

  final String title;
  final String author;
  final String translator;
  final String editor;
  final String designer;
  final String formattedDate;
  final int readingTime;
  final String coverUrl;
  final bool isMobile;
  final ReaderThemeKind theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 34),
      child: Column(
        children: [
          if (coverUrl.isNotEmpty) ...[
            Container(
              width: isMobile ? 168 : 200,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2E000000),
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: AspectRatio(
                aspectRatio: AsbSpacing.bookCoverAspectRatio,
                child: CachedNetworkImage(
                  cacheManager: AsbImageCacheManager.instance,
                  imageUrl: coverUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 22),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.display,
              fontSize: isMobile ? 28 : 34,
              fontWeight: FontWeight.w700,
              height: 1.35,
              color: theme.textPrimary,
            ),
          ),
          if (author.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              author,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 16.5,
                fontWeight: FontWeight.w600,
                color: AsbColors.ochre,
              ),
            ),
          ],
          if (translator.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'ترجمه‌ی $translator',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14.5,
                fontWeight: FontWeight.w500,
                height: 1.85,
                color: theme.textSecondary,
              ),
            ),
          ],
          if (editor.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'ویراسته‌ی $editor',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.85,
                color: theme.textSecondary,
              ),
            ),
          ],
          if (designer.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'طراحی $designer',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 14,
                fontWeight: FontWeight.w500,
                height: 1.85,
                color: theme.textSecondary,
              ),
            ),
          ],
          if (formattedDate.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              formattedDate,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                height: 1.85,
                color: theme.textSecondary,
              ),
            ),
          ],
          if (readingTime > 0) ...[
            const SizedBox(height: 4),
            Text(
              'زمان مطالعه: ${PersianUtils.toPersianDigits(readingTime)} دقیقه',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 13.5,
                height: 1.85,
                color: theme.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 26),
          const AsbThreeDotRule(width: 220),
        ],
      ),
    );
  }
}
