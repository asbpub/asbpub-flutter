import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/models/work_summary.dart';
import '../../core/theme/asb_theme.dart';
import '../../core/theme/asb_tokens.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/utils/persian_utils.dart';
import 'quote_card_sheet.dart';
import 'reader_html_parser.dart';
import 'reader_models.dart';
import 'reader_overlays.dart';
import 'reader_settings_provider.dart';
import 'reader_sync_service.dart';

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
  final Map<int, GlobalKey> _blockKeys = {};

  ParsedReaderDocument? _doc;
  LoadedReaderContent? _loaded;
  bool _loading = true;
  String? _error;

  bool _chromeVisible = true;
  double _scrollPercent = 0.0;
  bool _isOfflineSaved = false;
  ThemeMode _savedAppThemeMode = ThemeMode.system;

  List<ReaderHighlightItem> _highlights = const [];
  List<ReaderNoteItem> _notes = const [];
  List<ReaderBookmarkItem> _bookmarks = const [];

  // Active selection state for the floating black action pill
  String? _selectedParagraphId;
  int _selStart = 0;
  int _selEnd = 0;
  String _selectedText = '';

  // Active floating cards
  ReaderFootnote? _activeFootnote;
  ReaderNoteItem? _activeNote;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    final isDark = _savedAppThemeMode == ThemeMode.dark;
    AsbTheme.applySystemBars(
      isDark ? const Color(0xFF171717) : AsbColors.lightBody,
      darkIcons: !isDark,
    );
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
          _loading = false;
        });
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

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    if (max <= 0) return;
    final pct = (_scrollController.offset / max * 100.0).clamp(0.0, 100.0);
    if ((pct - _scrollPercent).abs() >= 1.0) {
      setState(() => _scrollPercent = pct);
    }
  }

  void _seekToPercent(double pct) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    _scrollController.jumpTo((pct / 100.0) * max);
    setState(() => _scrollPercent = pct);
  }

  void _jumpToBlock(int index) {
    final key = _blockKeys[index];
    final ctx = key?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        alignment: 0.15,
      );
    }
  }

  Future<void> _toggleOffline() async {
    final sync = ref.read(readerSyncServiceProvider);
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    if (_isOfflineSaved) {
      await sync.removeOffline(widget.slug);
      if (mounted) {
        setState(() => _isOfflineSaved = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('نسخه‌ی آفلاین حذف شد.')),
        );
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
      );
      if (mounted) {
        setState(() => _isOfflineSaved = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('اثر برای مطالعه‌ی کاملاً آفلاین ذخیره شد.'),
          ),
        );
      }
    }
  }

  Future<void> _applyHighlight(String color) async {
    final pId = _selectedParagraphId;
    if (pId == null || _selectedText.trim().isEmpty) return;
    final item = ReaderHighlightItem(
      id: 'hl_${DateTime.now().microsecondsSinceEpoch}',
      contentSlug: widget.slug,
      paragraphId: pId,
      startOffset: _selStart,
      endOffset: _selEnd,
      selectedText: _selectedText,
      color: color,
      updatedAt: DateTime.now(),
    );
    setState(() {
      _highlights = [..._highlights, item];
      _selectedParagraphId = null;
      _selectedText = '';
    });
    await ref.read(readerSyncServiceProvider).saveHighlight(item);
  }

  Future<void> _openNoteEditor({ReaderNoteItem? existing}) async {
    final controller = TextEditingController(text: existing?.noteText ?? '');
    final pId = existing?.paragraphId ?? _selectedParagraphId;
    if (pId == null) return;
    final savedText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          existing == null ? 'افزودن یادداشت' : 'ویرایش یادداشت',
          style: const TextStyle(fontFamily: AsbFonts.reading),
        ),
        content: TextField(
          controller: controller,
          maxLines: 4,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'یادداشت خود را بنویسید…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            style: FilledButton.styleFrom(
              backgroundColor: AsbColors.ochre,
              foregroundColor: Colors.white,
            ),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (savedText == null || savedText.isEmpty) return;

    final note = ReaderNoteItem(
      id: existing?.id ?? 'note_${DateTime.now().microsecondsSinceEpoch}',
      remoteId: existing?.remoteId,
      contentSlug: widget.slug,
      paragraphId: pId,
      startOffset: existing?.startOffset ?? _selStart,
      endOffset: existing?.endOffset ?? _selEnd,
      selectedText: existing?.selectedText ?? _selectedText,
      noteText: savedText,
      updatedAt: DateTime.now(),
    );

    setState(() {
      _notes = [
        ..._notes.where((n) => n.id != note.id),
        note,
      ];
      _activeNote = note;
      _selectedParagraphId = null;
      _selectedText = '';
    });
    await ref.read(readerSyncServiceProvider).saveNote(note);
  }

  Future<void> _toggleBookmarkForSelected() async {
    final pId = _selectedParagraphId;
    if (pId == null) return;
    ReaderBookmarkItem? existing;
    for (final b in _bookmarks) {
      if (b.paragraphId == pId) {
        existing = b;
        break;
      }
    }
    final snippet = _selectedText;
    setState(() {
      if (existing != null) {
        _bookmarks = _bookmarks.where((b) => b.paragraphId != pId).toList();
      } else {
        _bookmarks = [
          ..._bookmarks,
          ReaderBookmarkItem(
            id: 'bm_${widget.slug}_$pId',
            contentSlug: widget.slug,
            paragraphId: pId,
            snippet: snippet,
            updatedAt: DateTime.now(),
          ),
        ];
      }
      _selectedParagraphId = null;
      _selectedText = '';
    });
    await ref.read(readerSyncServiceProvider).toggleBookmark(
          contentSlug: widget.slug,
          paragraphId: pId,
          snippet: snippet,
          existing: existing,
        );
  }

  void _openQuoteCard(ReaderSettings settings) {
    final quote = _selectedText.trim();
    if (quote.isEmpty) return;
    final title =
        _loaded?.detail?.title ?? widget.initialWork?.title ?? 'نشر اسب';
    final author = _loaded?.detail?.author ?? widget.initialWork?.author ?? '';
    setState(() {
      _selectedParagraphId = null;
      _selectedText = '';
    });
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuoteCardSheet(
        quote: quote,
        bookTitle: title,
        author: author,
        fontFamily: settings.font.fontFamily,
      ),
    );
  }

  void _openSettingsSheet(ReaderSettings settings) {
    final notifier = ref.read(readerSettingsProvider.notifier);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Consumer(
        builder: (context, ref, _) {
          final current = ref.watch(readerSettingsProvider);
          return ReaderSettingsSheet(
            settings: current,
            onThemeChanged: notifier.setTheme,
            onFontChanged: notifier.setFont,
            onIncreaseSize: notifier.increaseFontSize,
            onDecreaseSize: notifier.decreaseFontSize,
            onLineHeightChanged: notifier.setLineHeight,
          );
        },
      ),
    );
  }

  void _openSearchSheet(ReaderSettings settings) {
    final doc = _doc;
    if (doc == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReaderSearchSheet(
        blocks: doc.blocks,
        theme: settings.theme,
        onSelectMatch: (blockIndex, _) => _jumpToBlock(blockIndex),
      ),
    );
  }

  void _openTocAndFootnotesSheet(ReaderSettings settings,
      {int initialTab = 0}) {
    final doc = _doc;
    if (doc == null) return;
    final t = settings.theme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DefaultTabController(
        length: 3,
        initialIndex: initialTab,
        child: Container(
          height: MediaQuery.of(context).size.height * 0.68,
          decoration: BoxDecoration(
            color: t.cardSurface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: t.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              TabBar(
                labelColor: AsbColors.ochre,
                unselectedLabelColor: t.textSecondary,
                indicatorColor: AsbColors.ochre,
                tabs: [
                  const Tab(text: 'فهرست'),
                  Tab(
                    text:
                        'پانویس‌ها (${PersianUtils.toPersianDigits(doc.footnotes.length)})',
                  ),
                  Tab(
                    text:
                        'نشانک‌ها (${PersianUtils.toPersianDigits(_bookmarks.length)})',
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    doc.toc.isEmpty
                        ? Center(
                            child: Text(
                              'این اثر سرفصل جداگانه ندارد.',
                              style: TextStyle(color: t.textSecondary),
                            ),
                          )
                        : ListView.builder(
                            itemCount: doc.toc.length,
                            itemBuilder: (_, i) {
                              final entry = doc.toc[i];
                              return ListTile(
                                enabled: !entry.isLocked,
                                leading: entry.isLocked
                                    ? const Icon(Icons.lock_outline, size: 18)
                                    : null,
                                title: Text(
                                  entry.title,
                                  style: TextStyle(
                                    color: entry.isLocked
                                        ? t.textSecondary
                                        : t.textPrimary,
                                  ),
                                ),
                                onTap: entry.isLocked
                                    ? null
                                    : () {
                                        Navigator.of(ctx).pop();
                                        _jumpToBlock(entry.blockIndex);
                                      },
                              );
                            },
                          ),
                    doc.footnotes.isEmpty
                        ? Center(
                            child: Text(
                              'پانویسی در این اثر وجود ندارد.',
                              style: TextStyle(color: t.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: doc.footnotes.length,
                            separatorBuilder: (_, _) =>
                                Divider(color: t.border),
                            itemBuilder: (_, i) {
                              final f = doc.footnotes[i];
                              return Text(
                                '${PersianUtils.toPersianDigits(f.number)}. ${f.text}',
                                style: TextStyle(
                                  color: t.textPrimary,
                                  height: 1.75,
                                ),
                              );
                            },
                          ),
                    _bookmarks.isEmpty
                        ? Center(
                            child: Text(
                              'هنوز نشانکی ثبت نکرده‌اید.',
                              style: TextStyle(color: t.textSecondary),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _bookmarks.length,
                            itemBuilder: (_, i) {
                              final bm = _bookmarks[i];
                              return ListTile(
                                leading: const Icon(
                                  Icons.bookmark_rounded,
                                  color: AsbColors.ochre,
                                ),
                                title: Text(
                                  bm.snippet.isNotEmpty
                                      ? bm.snippet
                                      : bm.paragraphId,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: t.textPrimary),
                                ),
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  final idx = doc.blocks.indexWhere(
                                    (b) => b.id == bm.paragraphId,
                                  );
                                  if (idx >= 0) _jumpToBlock(idx);
                                },
                              );
                            },
                          ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _savedAppThemeMode = ref.watch(themeModeProvider);
    final settings = ref.watch(readerSettingsProvider);
    final t = settings.theme;
    final detail = _loaded?.detail;
    final summary = widget.initialWork;
    final title = detail?.title ?? summary?.title ?? 'کتاب‌خوان نشر اسب';
    final author = detail?.author ?? summary?.author ?? '';
    final translator = detail?.translator ?? summary?.translator ?? '';

    final readerBarColor = t == ReaderThemeKind.dark
        ? const Color(0xFF171717)
        : (t == ReaderThemeKind.sepia ? t.background : AsbColors.lightBody);
    final darkIcons = t != ReaderThemeKind.dark;
    AsbTheme.applySystemBars(readerBarColor, darkIcons: darkIcons);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AsbTheme.overlayStyleFor(readerBarColor, darkIcons: darkIcons),
      child: Scaffold(
        backgroundColor: t.background,
        body: Stack(
          children: [
            // Centered Asb horse watermark matching 16-reader-core.css (0.015 light / 0.03 dark)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Opacity(
                    opacity: t.watermarkOpacity,
                    child: SvgPicture.asset(
                      'assets/images/favicon.svg',
                      width: MediaQuery.of(context).size.shortestSide * 0.6,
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
                    style: TextStyle(color: t.textPrimary),
                  ),
                ),
              )
            else if (_doc != null)
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  setState(() {
                    if (_activeFootnote != null || _activeNote != null) {
                      _activeFootnote = null;
                      _activeNote = null;
                    } else {
                      _chromeVisible = !_chromeVisible;
                    }
                  });
                },
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(22, 88, 22, 110),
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
                      child: _buildBlock(block, settings),
                    );
                  },
                ),
              ),

            // Floating Top Charcoal Pill
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: _chromeVisible ? MediaQuery.of(context).padding.top + 10 : -80,
              left: 0,
              right: 0,
              child: Center(
                child: ReaderTopBarPill(
                  isOfflineSaved: _isOfflineSaved,
                  onClose: () => Navigator.of(context).pop(),
                  onSettings: () => _openSettingsSheet(settings),
                  onToc: () => _openTocAndFootnotesSheet(settings, initialTab: 0),
                  onSearch: () => _openSearchSheet(settings),
                  onFootnotes: () =>
                      _openTocAndFootnotesSheet(settings, initialTab: 1),
                  onToggleOffline: _toggleOffline,
                ),
              ),
            ),

            // Floating Black Selection Pill
            if (_selectedParagraphId != null && _selectedText.trim().isNotEmpty)
              Positioned(
                top: MediaQuery.of(context).padding.top + 74,
                left: 0,
                right: 0,
                child: Center(
                  child: ReaderSelectionPill(
                    onHighlight: _applyHighlight,
                    onNote: () => _openNoteEditor(),
                    onBookmark: _toggleBookmarkForSelected,
                    onShareQuote: () => _openQuoteCard(settings),
                    onDismiss: () => setState(() {
                      _selectedParagraphId = null;
                      _selectedText = '';
                    }),
                  ),
                ),
              ),

            // Floating Footnote Card
            if (_activeFootnote != null && _doc != null)
              Positioned(
                top: MediaQuery.of(context).padding.top + 96,
                left: 20,
                right: 20,
                child: Center(
                  child: ReaderFootnoteCard(
                    footnote: _activeFootnote!,
                    totalFootnotes: _doc!.footnotes.length,
                    theme: t,
                    onClose: () => setState(() => _activeFootnote = null),
                    onOpenAllFootnotes: () {
                      setState(() => _activeFootnote = null);
                      _openTocAndFootnotesSheet(settings, initialTab: 1);
                    },
                  ),
                ),
              ),

            // Floating RTL Note Card (above bottom pill)
            if (_activeNote != null)
              Positioned(
                bottom: MediaQuery.of(context).padding.bottom + 80,
                left: 18,
                right: 18,
                child: ReaderNoteFloatingCard(
                  note: _activeNote!,
                  theme: t,
                  onEdit: () => _openNoteEditor(existing: _activeNote),
                  onClose: () => setState(() => _activeNote = null),
                ),
              ),

            // Floating Bottom Progress Pill
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              bottom: _chromeVisible
                  ? MediaQuery.of(context).padding.bottom + 14
                  : -80,
              left: 0,
              right: 0,
              child: Center(
                child: ReaderBottomProgressPill(
                  percent: _scrollPercent,
                  onSeek: _seekToPercent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBlock(ReaderBlock block, ReaderSettings settings) {
    final t = settings.theme;
    if (block.type == ReaderBlockType.divider) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: SizedBox(
            width: 80,
            child: Divider(color: t.border),
          ),
        ),
      );
    }

    if (block.isHeading) {
      final size = switch (block.type) {
        ReaderBlockType.heading2 => settings.fontSize + 5,
        ReaderBlockType.heading3 => settings.fontSize + 3,
        _ => settings.fontSize + 1.5,
      };
      return Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 12),
        child: Text(
          block.plainText,
          style: TextStyle(
            fontFamily: settings.font.fontFamily,
            fontSize: size,
            fontWeight: FontWeight.w600,
            color: t.textPrimary,
            height: 1.5,
          ),
        ),
      );
    }

    if (block.type == ReaderBlockType.figure) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (block.imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(block.imageUrl, fit: BoxFit.contain),
              ),
            if (block.plainText.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                block.plainText,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: (settings.fontSize - 3).clamp(11.0, 15.0),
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
            fontSize: settings.fontSize + 2,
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
            fontSize: settings.fontSize,
            fontStyle: FontStyle.italic,
            color: t.textPrimary,
            height: 2.2,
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
                  fontSize: settings.fontSize - 1,
                  color: t.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  block.plainText,
                  style: TextStyle(
                    fontFamily: settings.font.fontFamily,
                    fontSize: settings.fontSize - 1,
                    color: t.textPrimary,
                    height: settings.lineHeight,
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
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      color: t.textPrimary,
    );

    final blockHighlights = _highlights
        .where((h) => h.paragraphId == block.id)
        .toList(growable: false);
    final blockNotes = _notes
        .where((n) => n.paragraphId == block.id)
        .toList(growable: false);
    final hasBookmark = _bookmarks.any((b) => b.paragraphId == block.id);

    final span = _buildRichParagraphSpan(
      block: block,
      baseStyle: baseStyle,
      theme: t,
      highlights: blockHighlights,
      notes: blockNotes,
    );

    Widget child = SelectableText.rich(
      span,
      textAlign: TextAlign.justify,
      textDirection: TextDirection.rtl,
      onSelectionChanged: (selection, cause) {
        if (!selection.isValid || selection.isCollapsed) return;
        // Adjust for optional leading indent WidgetSpan (1 char in TextSpan tree)
        final offsetShift = block.indentFirstLine ? 1 : 0;
        final rawStart = (selection.start - offsetShift).clamp(
          0,
          block.plainText.length,
        );
        final rawEnd = (selection.end - offsetShift).clamp(
          0,
          block.plainText.length,
        );
        if (rawEnd <= rawStart) return;
        final picked = block.plainText.substring(rawStart, rawEnd);
        if (picked.trim().isNotEmpty) {
          setState(() {
            _selectedParagraphId = block.id;
            _selStart = rawStart;
            _selEnd = rawEnd;
            _selectedText = picked;
          });
        }
      },
    );

    if (block.type == ReaderBlockType.blockquote) {
      child = Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(
          border: const Border(
            right: BorderSide(color: AsbColors.ochre, width: 3),
          ),
          color: t.cardSurface.withValues(alpha: 0.55),
        ),
        child: child,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          if (hasBookmark)
            const Positioned(
              top: 4,
              left: -18,
              child: Icon(
                Icons.bookmark_rounded,
                size: 16,
                color: AsbColors.ochre,
              ),
            ),
        ],
      ),
    );
  }

  TextSpan _buildRichParagraphSpan({
    required ReaderBlock block,
    required TextStyle baseStyle,
    required ReaderThemeKind theme,
    required List<ReaderHighlightItem> highlights,
    required List<ReaderNoteItem> notes,
  }) {
    final text = block.plainText;
    final cuts = <int>{0, text.length};
    for (final s in block.inlineSpans) {
      cuts.add(s.start.clamp(0, text.length));
      cuts.add(s.end.clamp(0, text.length));
    }
    for (final h in highlights) {
      cuts.add(h.startOffset.clamp(0, text.length));
      cuts.add(h.endOffset.clamp(0, text.length));
    }
    for (final n in notes) {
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
      children.add(
        WidgetSpan(
          child: SizedBox(width: baseStyle.fontSize! * 2.0),
        ),
      );
    }

    for (var i = 0; i < sortedCuts.length - 1; i++) {
      final start = sortedCuts[i];
      final end = sortedCuts[i + 1];

      // Insert any footnote marker positioned exactly at `start`
      for (final f in block.footnoteRefs) {
        if (f.offset == start) {
          children.add(_footnoteMarkerSpan(f, baseStyle.fontSize ?? 18.0));
        }
      }

      if (end <= start) continue;
      final segment = text.substring(start, end);

      var style = baseStyle;
      for (final s in block.inlineSpans) {
        if (s.start <= start && s.end >= end) {
          style = style.copyWith(
            fontWeight: s.bold ? FontWeight.w600 : style.fontWeight,
            fontStyle: s.italic ? FontStyle.italic : style.fontStyle,
          );
        }
      }
      for (final h in highlights) {
        if (h.startOffset <= start && h.endOffset >= end) {
          style = style.copyWith(backgroundColor: h.highlightFill(theme));
        }
      }

      ReaderNoteItem? matchedNote;
      for (final n in notes) {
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

      children.add(
        TextSpan(
          text: segment,
          style: style,
          recognizer: matchedNote != null
              ? (TapGestureRecognizer()
                ..onTap = () => setState(() => _activeNote = matchedNote))
              : null,
        ),
      );
    }

    // Trailing footnote markers at end of paragraph
    for (final f in block.footnoteRefs) {
      if (f.offset == text.length) {
        children.add(_footnoteMarkerSpan(f, baseStyle.fontSize ?? 18.0));
      }
    }

    return TextSpan(style: baseStyle, children: children);
  }

  InlineSpan _footnoteMarkerSpan(
    ReaderFootnoteRef refItem,
    double baseFontSize,
  ) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.aboveBaseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final doc = _doc;
          if (doc == null) return;
          ReaderFootnote? found;
          for (final fn in doc.footnotes) {
            if (fn.id == refItem.id || fn.number == refItem.number) {
              found = fn;
              break;
            }
          }
          if (found != null) {
            setState(() {
              _activeNote = null;
              _activeFootnote = found;
            });
          }
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            4,
            2,
            4,
            (baseFontSize * 0.36).clamp(4.0, 8.0),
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
    );
  }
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
    required this.theme,
  });

  final String title;
  final String author;
  final String translator;
  final String editor;
  final String designer;
  final String formattedDate;
  final int readingTime;
  final ReaderThemeKind theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 34),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AsbFonts.reading,
              fontSize: 26,
              fontWeight: FontWeight.w600,
              color: theme.textPrimary,
            ),
          ),
          if (author.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              author,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AsbFonts.ui,
                fontSize: 16,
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
              style: TextStyle(fontSize: 14, color: theme.textSecondary),
            ),
          ],
          if (editor.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'ویراسته‌ی $editor',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: theme.textSecondary),
            ),
          ],
          if (designer.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'طراحی $designer',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: theme.textSecondary),
            ),
          ],
          if (formattedDate.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              formattedDate,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: theme.textSecondary),
            ),
          ],
          if (readingTime > 0) ...[
            const SizedBox(height: 4),
            Text(
              'زمان مطالعه: ${PersianUtils.toPersianDigits(readingTime)} دقیقه',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: theme.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
