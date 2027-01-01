import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_adaptive_sheet.dart';
import '../../shared/widgets/asb_close_button.dart';
import '../../shared/widgets/asb_desktop_share_helper.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_toast.dart';
import '../home/widgets/free_week_widgets.dart';
import 'quote_card_sheet.dart';
import 'video_quote_engine.dart';
import 'video_quote_native.dart';

class _VideoQuoteSurface {
  const _VideoQuoteSurface({
    required this.bg,
    required this.cardBg,
    required this.subtleBg,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.trackBg,
  });

  final Color bg;
  final Color cardBg;
  final Color subtleBg;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color trackBg;

  static _VideoQuoteSurface forThemeId(String id) {
    switch (id) {
      case 'sepia':
        return const _VideoQuoteSurface(
          bg: Color(0xFFF3EBDA),
          cardBg: Color(0xFFECE2CC),
          subtleBg: Color(0xFFE5D8BC),
          border: Color(0xFFD5C5A3),
          textPrimary: Color(0xFF2B2216),
          textSecondary: Color(0xFF564935),
          textMuted: Color(0xFF7B6B52),
          accent: AsbColors.ochre,
          accentSoft: Color(0x24D49A00),
          trackBg: Color(0x242B2216),
        );
      case 'dark':
        return const _VideoQuoteSurface(
          bg: Color(0xFF171717),
          cardBg: Color(0xFF212121),
          subtleBg: Color(0xFF2A2A2A),
          border: Color(0xFF333333),
          textPrimary: Color(0xFFF4F1EA),
          textSecondary: Color(0xFFC6C0B4),
          textMuted: Color(0xFF8E887D),
          accent: AsbColors.ochre,
          accentSoft: Color(0x28D49A00),
          trackBg: Color(0x29F4F1EA),
        );
      case 'light':
      default:
        return const _VideoQuoteSurface(
          bg: Color(0xFFFCFAF5),
          cardBg: Color(0xFFF4EFE4),
          subtleBg: Color(0xFFECE5D6),
          border: Color(0xFFDDD4C1),
          textPrimary: Color(0xFF1B1915),
          textSecondary: Color(0xFF4A443B),
          textMuted: Color(0xFF787066),
          accent: AsbColors.ochre,
          accentSoft: Color(0x1FD49A00),
          trackBg: Color(0x1F1B1915),
        );
    }
  }
}

/// Opens the quote-share format chooser (`نقل‌قول تصویری` vs `نقل‌قول ویدئویی`),
/// inheriting the active reader theme (`light` / `sepia` / `dark`).
Future<void> showAsbQuoteShareChooser(
  BuildContext context, {
  required QuoteCardSheet imageSheet,
  required String quote,
  required String bookTitle,
  String author = '',
  String translator = '',
  String editor = '',
  String canonicalUrl = '',
  String workKey = '',
  int paragraphIndex = 0,
  String coverUrl = '',
  bool isPremium = false,
  bool isUpcoming = false,
  int readingTimeMinutes = 0,
  String readingTimeText = '',
  String initialThemeId = 'light',
}) async {
  final surface = _VideoQuoteSurface.forThemeId(initialThemeId);

  Future<void> openImage() async {
    if (isDesktopNative) {
      await showAsbQuoteCardDesktopDialog(context, imageSheet);
      return;
    }
    await showAsbAdaptiveSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      desktopMaxWidth: 520.0,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => imageSheet,
    );
  }

  Future<void> openVideo() async {
    final plan = splitVideoQuoteIntoSlides(quote);
    if (plan.error == 'too_long') {
      if (context.mounted) {
        showAsbToast(
          context,
          'متن انتخاب‌شده برای ویدئو طولانی است (حداکثر ${PersianUtils.toPersianDigits(kVideoQuoteMaxChars)} نویسه). برای متن بلندتر از «نقل‌قول تصویری» استفاده کنید.',
          duration: const Duration(milliseconds: 3800),
        );
      }
      return;
    }
    if (!plan.isValid) {
      if (context.mounted) {
        showAsbToast(context, 'لطفاً بخش کوتاه‌تری انتخاب کنید.');
      }
      return;
    }

    final sheet = VideoQuoteSheet(
      quote: quote,
      plan: plan,
      bookTitle: bookTitle,
      author: author,
      translator: translator,
      editor: editor,
      canonicalUrl: canonicalUrl,
      workKey: workKey,
      paragraphIndex: paragraphIndex,
      coverUrl: coverUrl,
      isPremium: isPremium,
      isUpcoming: isUpcoming,
      readingTimeMinutes: readingTimeMinutes,
      readingTimeText: readingTimeText,
      initialThemeId: initialThemeId,
    );

    if (isDesktopNative) {
      await showAsbVideoQuoteDesktopDialog(context, sheet);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      constraints: const BoxConstraints(maxWidth: double.infinity),
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.60),
      builder: (_) => sheet,
    );
  }

  final choice = await (isDesktopNative
      ? showDialog<String>(
          context: context,
          useRootNavigator: true,
          barrierColor: Colors.black.withValues(alpha: 0.50),
          builder: (dlgCtx) => Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: _QuoteShareChooserCard(
                surface: surface,
                isDesktop: true,
                onSelectImage: () => Navigator.of(dlgCtx).pop('image'),
                onSelectVideo: () => Navigator.of(dlgCtx).pop('video'),
                onClose: () => Navigator.of(dlgCtx).pop(),
              ),
            ),
          ),
        )
      : showModalBottomSheet<String>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          constraints: const BoxConstraints(maxWidth: double.infinity),
          backgroundColor: Colors.transparent,
          barrierColor: Colors.black.withValues(alpha: 0.45),
          builder: (sheetCtx) => _QuoteShareChooserCard(
            surface: surface,
            isDesktop: false,
            onSelectImage: () => Navigator.of(sheetCtx).pop('image'),
            onSelectVideo: () => Navigator.of(sheetCtx).pop('video'),
            onClose: () => Navigator.of(sheetCtx).pop(),
          ),
        ));

  if (!context.mounted) return;
  if (choice == 'image') {
    await openImage();
  } else if (choice == 'video') {
    await openVideo();
  }
}

class _QuoteShareChooserCard extends StatelessWidget {
  const _QuoteShareChooserCard({
    required this.surface,
    required this.isDesktop,
    required this.onSelectImage,
    required this.onSelectVideo,
    required this.onClose,
  });

  final _VideoQuoteSurface surface;
  final bool isDesktop;
  final VoidCallback onSelectImage;
  final VoidCallback onSelectVideo;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final bottomPad = isDesktop
        ? 18.0
        : math.max(MediaQuery.paddingOf(context).bottom, 12.0) + 16.0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        width: isDesktop ? null : double.infinity,
        padding: EdgeInsets.fromLTRB(18, isDesktop ? 16 : 12, 18, bottomPad),
        decoration: BoxDecoration(
          color: surface.bg,
          borderRadius: isDesktop
              ? BorderRadius.circular(20)
              : const BorderRadius.vertical(top: Radius.circular(22)),
          border: isDesktop ? Border.all(color: surface.border) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isDesktop)
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: surface.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            Row(
              children: [
                Text(
                  'اشتراک‌گذاری گزیده',
                  style: TextStyle(
                    fontFamily: AsbFonts.ui,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: surface.textPrimary,
                  ),
                ),
                const Spacer(),
                AsbCloseButton(
                  color: surface.textSecondary,
                  onPressed: onClose,
                ),
              ],
            ),
            const SizedBox(height: 8),
            _ChooserOptionTile(
              key: const ValueKey<String>('chooser_image_quote'),
              surface: surface,
              icon: Icons.image_outlined,
              title: 'نقل‌قول تصویری',
              subtitle: 'کارت ثابت با کادر نشر اسب',
              onTap: onSelectImage,
            ),
            const SizedBox(height: 10),
            _ChooserOptionTile(
              key: const ValueKey<String>('chooser_video_quote'),
              surface: surface,
              icon: Icons.smart_display_outlined,
              title: 'نقل‌قول ویدئویی',
              subtitle: 'ویدئوی عمودی متحرک برای استوری',
              onTap: onSelectVideo,
            ),
          ],
        ),
      ),
    );
  }
}

class _ChooserOptionTile extends StatelessWidget {
  const _ChooserOptionTile({
    super.key,
    required this.surface,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final _VideoQuoteSurface surface;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: surface.cardBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        mouseCursor: SystemMouseCursors.click,
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: surface.border,
              width: 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: surface.accentSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 22, color: surface.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: surface.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.2,
                        color: surface.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AsbAnimatedLeftArrow(
                size: 14,
                color: surface.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Non-dismissible desktop dialog hosting [VideoQuoteSheet] so accidental clicks
/// outside never discard the user's selected style or music.
Future<void> showAsbVideoQuoteDesktopDialog(
  BuildContext context,
  VideoQuoteSheet sheet,
) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.62),
    builder: (ctx) {
      final maxH = MediaQuery.sizeOf(ctx).height * 0.92;
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 440, maxHeight: maxH),
          child: sheet,
        ),
      );
    },
  );
}

class VideoQuoteSheet extends StatefulWidget {
  const VideoQuoteSheet({
    super.key,
    required this.quote,
    required this.plan,
    required this.bookTitle,
    this.author = '',
    this.translator = '',
    this.editor = '',
    this.canonicalUrl = '',
    this.workKey = '',
    this.paragraphIndex = 0,
    this.coverUrl = '',
    this.isPremium = false,
    this.isUpcoming = false,
    this.readingTimeMinutes = 0,
    this.readingTimeText = '',
    this.initialThemeId = 'light',
  });

  final String quote;
  final VideoQuotePlan plan;
  final String bookTitle;
  final String author;
  final String translator;
  final String editor;
  final String canonicalUrl;
  final String workKey;
  final int paragraphIndex;
  final String coverUrl;
  final bool isPremium;
  final bool isUpcoming;
  final int readingTimeMinutes;
  final String readingTimeText;
  final String initialThemeId;

  @override
  State<VideoQuoteSheet> createState() => _VideoQuoteSheetState();
}

class _VideoQuoteSheetState extends State<VideoQuoteSheet>
    with SingleTickerProviderStateMixin {
  late final _VideoQuoteSurface _surface;
  late final VideoQuoteSharedLayout _layout;
  late final Ticker _ticker;

  Duration _lastTick = Duration.zero;
  double _playbackSec = 0.0;
  bool _isPlaying = true;
  bool _isScrubbing = false;
  bool _isExporting = false;
  double _exportProgress = 0.0;

  VideoQuoteBgStyle _bgStyle = VideoQuoteBgStyle.aura;
  String _selectedColorId = 'ochre-night';
  bool _userPickedColor = false;
  int _selectedTrackIndex = 0;
  bool _loadingAudio = false;
  int _audioToken = 0;
  File? _activeAudioFile;

  ui.Image? _coverImage;
  VideoQuoteCoverAccent? _coverAccent;
  PictureInfo? _horsePic;
  PictureInfo? _quotePic;
  PictureInfo? _outroHorsePic;
  Color? _loadedMarkColor;
  Color? _loadedOutroHorseColor;
  int _vectorEpoch = 0;

  @override
  void initState() {
    super.initState();
    _surface = _VideoQuoteSurface.forThemeId(widget.initialThemeId);
    _layout = computeVideoQuoteLayout(widget.plan);
    _reloadVectorsIfNeeded();
    if (widget.coverUrl.trim().isNotEmpty) {
      unawaited(_loadCover(widget.coverUrl.trim()));
    }
    _ticker = createTicker(_onTick)..start();
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastTick).inMicroseconds / 1000000.0).clamp(0.0, 0.1);
    _lastTick = elapsed;
    if (!_isPlaying || _isScrubbing || _isExporting || !mounted) return;
    final total = widget.plan.totalDuration;
    if (total <= 0) return;
    final prev = _playbackSec;
    final next = (_playbackSec + dt) % total;
    setState(() => _playbackSec = next);
    if (next < prev && _activeAudioFile != null) {
      unawaited(
        VideoQuoteNativeBridge.audioPlay(
          path: _activeAudioFile!.path,
          positionMs: 0,
          loop: true,
        ),
      );
    }
  }

  VideoQuoteResolvedStyle _currentStyle() => resolveVideoQuoteStyle(
        selectedColorId: _selectedColorId,
        coverAccent: _coverAccent,
        hasCoverImage: _coverImage != null,
      );

  Future<void> _loadCover(String url) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(url);
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      final decoded = frame.image;
      final accent = await sampleVideoCoverAccent(decoded);
      if (!mounted) {
        decoded.dispose();
        return;
      }
      final old = _coverImage;
      setState(() {
        _coverImage = decoded;
        _coverAccent = accent;
        if (!_userPickedColor && accent != null) {
          _selectedColorId = 'cover';
        }
      });
      old?.dispose();
      await _reloadVectorsIfNeeded();
    } catch (_) {
      // Cover fallback: stay cleanly on preset aura palettes with horse outro mark.
    }
  }

  Future<void> _reloadVectorsIfNeeded() async {
    final st = _currentStyle();
    final outroColor = st.isDark ? st.text : st.mark;
    if (_loadedMarkColor == st.mark && _loadedOutroHorseColor == outroColor) {
      return;
    }
    final epoch = ++_vectorEpoch;
    final h = await QuoteCardRenderer.loadHorseVector(st.mark);
    final q = await QuoteCardRenderer.loadQuoteVector(st.mark);
    final oh = await QuoteCardRenderer.loadHorseVector(outroColor);
    if (!mounted || epoch != _vectorEpoch) {
      h?.picture.dispose();
      q?.picture.dispose();
      oh?.picture.dispose();
      return;
    }
    final oldH = _horsePic;
    final oldQ = _quotePic;
    final oldOH = _outroHorsePic;
    setState(() {
      _horsePic = h;
      _quotePic = q;
      _outroHorsePic = oh;
      _loadedMarkColor = st.mark;
      _loadedOutroHorseColor = outroColor;
    });
    oldH?.picture.dispose();
    oldQ?.picture.dispose();
    oldOH?.picture.dispose();
  }

  Future<void> _selectColor(String colorId) async {
    if (_selectedColorId == colorId && _userPickedColor) return;
    setState(() {
      _userPickedColor = true;
      _selectedColorId = colorId;
    });
    await _reloadVectorsIfNeeded();
  }

  Future<void> _stepMusic(int delta) async {
    final len = kVideoQuoteTracks.length;
    final next = (_selectedTrackIndex + delta + len) % len;
    await _selectTrackIndex(next);
  }

  Future<void> _selectTrackIndex(int idx) async {
    final token = ++_audioToken;
    final track = kVideoQuoteTracks[idx.clamp(0, kVideoQuoteTracks.length - 1)];
    setState(() {
      _selectedTrackIndex = idx;
      _activeAudioFile = null;
      _loadingAudio = !track.isSilent;
    });
    unawaited(VideoQuoteNativeBridge.audioStop());
    if (track.isSilent) return;

    try {
      final file = await VideoQuoteAudioCache.ensureTrackFile(track);
      if (!mounted || token != _audioToken) return;
      setState(() {
        _activeAudioFile = file;
        _loadingAudio = false;
      });
      if (_isPlaying && !_isExporting) {
        await VideoQuoteNativeBridge.audioPlay(
          path: file.path,
          positionMs: (_playbackSec * 1000).round(),
          loop: true,
        );
      }
    } catch (_) {
      if (!mounted || token != _audioToken) return;
      setState(() {
        _selectedTrackIndex = 0;
        _activeAudioFile = null;
        _loadingAudio = false;
      });
      showAsbToast(context, 'بارگیری این موسیقی انجام نشد.');
    }
  }

  void _togglePlay() {
    setState(() => _isPlaying = !_isPlaying);
    if (_isPlaying) {
      _lastTick = Duration.zero;
      final file = _activeAudioFile;
      if (file != null) {
        unawaited(
          VideoQuoteNativeBridge.audioPlay(
            path: file.path,
            positionMs: (_playbackSec * 1000).round(),
            loop: true,
          ),
        );
      }
    } else {
      unawaited(VideoQuoteNativeBridge.audioPause());
    }
  }

  void _seekToLocalDx(double dx, double width) {
    if (width <= 0 || widget.plan.totalDuration <= 0) return;
    // RTL scrubber: right edge = 0, left edge = totalDuration
    final ratio = ((width - dx) / width).clamp(0.0, 1.0);
    setState(() => _playbackSec = ratio * widget.plan.totalDuration);
  }

  String _buildCaption() => buildQuoteShareCaption(
        title: widget.bookTitle,
        author: widget.author,
        translator: widget.translator,
        editor: widget.editor,
        canonicalUrl: widget.canonicalUrl,
        isPremium: widget.isPremium,
        isUpcoming: widget.isUpcoming,
        readingTimeMinutes: widget.readingTimeMinutes,
        readingTimeText: widget.readingTimeText,
      );

  Future<void> _copyCaption() async {
    await Clipboard.setData(ClipboardData(text: _buildCaption()));
    if (mounted) {
      showAsbToast(context, 'متن توضیح کپی شد.');
    }
  }

  String _formatClock(double sec) {
    final whole = math.max(0, sec.floor());
    final m = whole ~/ 60;
    final s = (whole % 60).toString().padLeft(2, '0');
    return PersianUtils.toPersianDigits('$m:$s');
  }

  String _metaSubtitle() {
    final dur =
        '${PersianUtils.toPersianDigits(widget.plan.totalDuration.round())} ثانیه';
    if (widget.plan.slides.length > 1) {
      return '$dur | ${PersianUtils.toPersianDigits(widget.plan.slides.length)} اسلاید';
    }
    return dur;
  }

  Future<void> _exportVideo() async {
    if (_isExporting) return;
    final wasPlaying = _isPlaying;
    setState(() {
      _isExporting = true;
      _isPlaying = false;
      _exportProgress = 0.0;
    });
    unawaited(VideoQuoteNativeBridge.audioStop());

    String? outPath;
    PictureInfo? expHorse;
    PictureInfo? expQuote;
    PictureInfo? expOutroHorse;

    try {
      final track = kVideoQuoteTracks[_selectedTrackIndex];
      File? audioFile = _activeAudioFile;
      if (!track.isSilent && audioFile == null) {
        audioFile = await VideoQuoteAudioCache.ensureTrackFile(track);
      }

      final filename = buildVideoQuoteFilename(
        widget.workKey,
        widget.paragraphIndex,
        'mp4',
      );
      if (isDesktopNative) {
        final home = Platform.isWindows
            ? Platform.environment['USERPROFILE']
            : Platform.environment['HOME'];
        Directory targetDir;
        if (home != null && home.isNotEmpty) {
          final dl = Directory(p.join(home, 'Downloads'));
          targetDir = await dl.exists()
              ? dl
              : await getApplicationDocumentsDirectory();
        } else {
          targetDir = await getApplicationDocumentsDirectory();
        }
        outPath = p.join(targetDir.path, filename);
      } else {
        final tempDir = await getTemporaryDirectory();
        outPath = p.join(tempDir.path, filename);
      }

      final style = _currentStyle();
      final outroColor = style.isDark ? style.text : style.mark;
      expHorse = await QuoteCardRenderer.loadHorseVector(style.mark);
      expQuote = await QuoteCardRenderer.loadQuoteVector(style.mark);
      expOutroHorse = await QuoteCardRenderer.loadHorseVector(outroColor);

      final durationMs = (widget.plan.totalDuration * 1000).round();
      await VideoQuoteNativeBridge.encoderStart(
        outputPath: outPath,
        width: kVideoQuoteExportW,
        height: kVideoQuoteExportH,
        fps: kVideoQuoteExportFps,
        bitrate: kVideoQuoteExportBitrate,
        durationMs: durationMs,
        audioPath: track.isSilent ? null : audioFile?.path,
      );

      final totalFrames =
          (widget.plan.totalDuration * kVideoQuoteExportFps).ceil();
      final frameStepUs = (1000000.0 / kVideoQuoteExportFps).round();

      for (var i = 0; i < totalFrames; i++) {
        if (!mounted) {
          await VideoQuoteNativeBridge.encoderCancel();
          return;
        }
        final sec = i / kVideoQuoteExportFps;
        final rgba = await renderVideoQuoteFrameRgba(
          width: kVideoQuoteExportW,
          height: kVideoQuoteExportH,
          plan: widget.plan,
          layout: _layout,
          sec: sec,
          bgStyle: _bgStyle,
          style: style,
          bookTitle: widget.bookTitle,
          author: widget.author,
          coverImage: _coverImage,
          horsePic: expHorse,
          quotePic: expQuote,
          outroHorsePic: expOutroHorse,
        );
        await VideoQuoteNativeBridge.encoderAddFrame(
          rgba: rgba,
          ptsUs: i * frameStepUs,
        );
        if (i % 4 == 0 || i == totalFrames - 1) {
          if (mounted) {
            setState(() => _exportProgress = (i + 1) / totalFrames);
          }
          await Future<void>.delayed(Duration.zero);
        }
      }

      final finishedPath = await VideoQuoteNativeBridge.encoderFinish();
      if (!mounted) return;

      if (isDesktopNative) {
        showAsbToast(context, 'ویدئو در پوشه‌ی بارگیری‌ها ذخیره شد.');
        await revealFileInExplorer(finishedPath);
      } else {
        await VideoQuoteNativeBridge.saveVideoToGallery(
          path: finishedPath,
          filename: filename,
        );
        final caption = _buildCaption();
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(finishedPath, mimeType: 'video/mp4')],
            text: caption,
            title: 'نشر اسب',
          ),
        );
      }
    } catch (_) {
      await VideoQuoteNativeBridge.encoderCancel();
      if (mounted) {
        showAsbToast(
          context,
          'ساخت ویدئو روی این دستگاه انجام نشد.',
          duration: const Duration(milliseconds: 3200),
        );
      }
    } finally {
      expHorse?.picture.dispose();
      expQuote?.picture.dispose();
      expOutroHorse?.picture.dispose();
      if (mounted) {
        setState(() {
          _isExporting = false;
          _isPlaying = wasPlaying;
          _lastTick = Duration.zero;
        });
        if (_isPlaying && _activeAudioFile != null) {
          unawaited(
            VideoQuoteNativeBridge.audioPlay(
              path: _activeAudioFile!.path,
              positionMs: (_playbackSec * 1000).round(),
              loop: true,
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _audioToken++;
    _vectorEpoch++;
    _ticker.dispose();
    unawaited(VideoQuoteNativeBridge.audioStop());
    if (_isExporting) {
      unawaited(VideoQuoteNativeBridge.encoderCancel());
    }
    _coverImage?.dispose();
    _horsePic?.picture.dispose();
    _quotePic?.picture.dispose();
    _outroHorsePic?.picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaH = MediaQuery.sizeOf(context).height;
    final previewH = isDesktopNative
        ? (mediaH * 0.44).clamp(250.0, 390.0)
        : (mediaH * 0.40).clamp(230.0, 360.0);
    final previewW = previewH * (9.0 / 16.0);
    final style = _currentStyle();
    final track = kVideoQuoteTracks[_selectedTrackIndex];
    final hasCoverSwatch = _coverImage != null && _coverAccent != null;
    final exportPct = (_exportProgress * 100).round().clamp(0, 100);
    final primaryLabel = _isExporting
        ? 'در حال ساخت… ${PersianUtils.toPersianDigits(exportPct)}٪'
        : (isDesktopNative ? 'ذخیره‌ی ویدئو' : 'ذخیره و اشتراک‌گذاری');
    final bottomPad = isDesktopNative
        ? 16.0
        : math.max(MediaQuery.paddingOf(context).bottom, 12.0) + 14.0;

    return PopScope(
      canPop: !_isExporting,
      child: Focus(
        autofocus: isDesktopNative,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              !_isExporting) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            width: isDesktopNative ? null : double.infinity,
            padding: EdgeInsets.fromLTRB(16, isDesktopNative ? 14 : 12, 16, bottomPad),
            decoration: BoxDecoration(
              color: _surface.bg,
              borderRadius: isDesktopNative
                  ? BorderRadius.circular(20)
                  : const BorderRadius.vertical(top: Radius.circular(22)),
              border: isDesktopNative ? Border.all(color: _surface.border) : null,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header: stacked title + duration/slide subtitle on right, close on left
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'نقل‌قول ویدئویی',
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: _surface.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _metaSubtitle(),
                              key: const ValueKey<String>('vq_meta_subtitle'),
                              style: TextStyle(
                                fontFamily: AsbFonts.ui,
                                fontSize: 12,
                                color: _surface.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AsbCloseButton(
                        color: _surface.textSecondary,
                        onPressed: _isExporting
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Flat 0px 9:16 live preview (no rounded corners so video edges match)
                  Center(
                    child: Container(
                      width: previewW,
                      height: previewH,
                      decoration: BoxDecoration(
                        border: Border.all(color: _surface.border),
                      ),
                      child: ClipRect(
                        child: CustomPaint(
                          painter: VideoQuotePainter(
                            plan: widget.plan,
                            layout: _layout,
                            sec: _playbackSec,
                            bgStyle: _bgStyle,
                            style: style,
                            bookTitle: widget.bookTitle,
                            author: widget.author,
                            coverImage: _coverImage,
                            horsePic: _horsePic,
                            quotePic: _quotePic,
                            outroHorsePic: _outroHorsePic,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Playback + RTL scrubber with milestone ticks
                  Row(
                    children: [
                      Material(
                        color: _surface.accent,
                        shape: const CircleBorder(),
                        child: InkWell(
                          key: const ValueKey<String>('vq_play_toggle'),
                          mouseCursor: SystemMouseCursors.click,
                          customBorder: const CircleBorder(),
                          onTap: _isExporting ? null : _togglePlay,
                          child: SizedBox(
                            width: 34,
                            height: 34,
                            child: Icon(
                              _isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, constraints) {
                            final trackW = constraints.maxWidth;
                            final total = math.max(0.01, widget.plan.totalDuration);
                            final ratio = (_playbackSec / total).clamp(0.0, 1.0);
                            final milestones = <double>[
                              for (var i = 1; i < widget.plan.slides.length; i++)
                                widget.plan.slides[i].start,
                              widget.plan.outroStart,
                            ];
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragStart: (d) {
                                if (_isExporting) return;
                                _isScrubbing = true;
                                unawaited(VideoQuoteNativeBridge.audioPause());
                                _seekToLocalDx(d.localPosition.dx, trackW);
                              },
                              onHorizontalDragUpdate: (d) {
                                if (_isExporting) return;
                                _seekToLocalDx(d.localPosition.dx, trackW);
                              },
                              onHorizontalDragEnd: (_) {
                                if (!_isScrubbing) return;
                                _isScrubbing = false;
                                if (_isPlaying && _activeAudioFile != null) {
                                  unawaited(
                                    VideoQuoteNativeBridge.audioPlay(
                                      path: _activeAudioFile!.path,
                                      positionMs: (_playbackSec * 1000).round(),
                                      loop: true,
                                    ),
                                  );
                                }
                              },
                              onTapDown: (d) {
                                if (_isExporting) return;
                                _seekToLocalDx(d.localPosition.dx, trackW);
                                if (_isPlaying && _activeAudioFile != null) {
                                  unawaited(
                                    VideoQuoteNativeBridge.audioPlay(
                                      path: _activeAudioFile!.path,
                                      positionMs: (_playbackSec * 1000).round(),
                                      loop: true,
                                    ),
                                  );
                                }
                              },
                              child: SizedBox(
                                height: 28,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: _surface.trackBg,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                    ),
                                    Positioned(
                                      right: 0,
                                      width: trackW * ratio,
                                      child: Container(
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: _surface.accent,
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                      ),
                                    ),
                                    for (final mSec in milestones)
                                      Positioned(
                                        right: (trackW * (mSec / total) - 1)
                                            .clamp(0.0, math.max(0.0, trackW - 2)),
                                        child: Container(
                                          width: 2,
                                          height: 9,
                                          decoration: BoxDecoration(
                                            color: _surface.bg,
                                            borderRadius: BorderRadius.circular(1),
                                          ),
                                        ),
                                      ),
                                    Positioned(
                                      right: (trackW * ratio - 6)
                                          .clamp(0.0, math.max(0.0, trackW - 12)),
                                      child: Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: _surface.accent,
                                          shape: BoxShape.circle,
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x33000000),
                                              blurRadius: 3,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${_formatClock(_playbackSec)} / ${_formatClock(widget.plan.totalDuration)}',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 11.5,
                          color: _surface.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Background style switch: مخملی / مه‌آلود
                  Container(
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _surface.cardBg,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: _surface.border),
                    ),
                    child: Row(
                      children: [
                        for (final mode in VideoQuoteBgStyle.values)
                          Expanded(
                            child: GestureDetector(
                              key: ValueKey<String>('vq_style_${mode.id}'),
                              onTap: _isExporting
                                  ? null
                                  : () => setState(() => _bgStyle = mode),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _bgStyle == mode
                                      ? _surface.accent
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  mode.label,
                                  style: TextStyle(
                                    fontFamily: AsbFonts.ui,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: _bgStyle == mode
                                        ? Colors.white
                                        : _surface.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Swatches row: dynamic cover swatch + 6 aura presets
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (hasCoverSwatch)
                        _VideoSwatchCircle(
                          key: const ValueKey<String>('vq_swatch_cover'),
                          label: 'رنگ جلد اثر',
                          selected: _selectedColorId == 'cover',
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              _coverAccent!.markColor,
                              _coverAccent!.baseColor,
                            ],
                          ),
                          onTap: _isExporting ? null : () => _selectColor('cover'),
                        ),
                      for (final preset in kVideoQuoteAuras)
                        _VideoSwatchCircle(
                          key: ValueKey<String>('vq_swatch_${preset.id}'),
                          label: preset.label,
                          selected: _selectedColorId == preset.id,
                          color: preset.swatch,
                          onTap:
                              _isExporting ? null : () => _selectColor(preset.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Option B music stepper + 7 indicator dots
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    decoration: BoxDecoration(
                      color: _surface.cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: !track.isSilent ? _surface.accent : _surface.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        _VideoMusicArrowButton(
                          key: const ValueKey<String>('vq_music_prev'),
                          tooltip: 'قطعه‌ی قبلی',
                          pointRight: true,
                          surface: _surface,
                          enabled: !_isExporting,
                          onTap: () => _stepMusic(-1),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_loadingAudio) ...[
                                    SizedBox(
                                      width: 13,
                                      height: 13,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: _surface.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ] else ...[
                                    Icon(
                                      track.isSilent
                                          ? Icons.volume_off_rounded
                                          : Icons.music_note_rounded,
                                      size: 15,
                                      color: track.isSilent
                                          ? _surface.textMuted
                                          : _surface.accent,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Flexible(
                                    child: Text(
                                      track.label,
                                      key: const ValueKey<String>('vq_music_name'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.ui,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _surface.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${PersianUtils.toPersianDigits(_selectedTrackIndex + 1)} از ${PersianUtils.toPersianDigits(kVideoQuoteTracks.length)}',
                                key: const ValueKey<String>('vq_music_count'),
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontSize: 11,
                                  color: _surface.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _VideoMusicArrowButton(
                          key: const ValueKey<String>('vq_music_next'),
                          tooltip: 'قطعه‌ی بعدی',
                          pointRight: false,
                          surface: _surface,
                          enabled: !_isExporting,
                          onTap: () => _stepMusic(1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < kVideoQuoteTracks.length; i++)
                        GestureDetector(
                          key: ValueKey<String>('vq_music_dot_$i'),
                          onTap: _isExporting ? null : () => _selectTrackIndex(i),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              width: i == _selectedTrackIndex ? 16 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: i == _selectedTrackIndex
                                    ? _surface.accent
                                    : _surface.textMuted.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Actions row: 1 compact row on both mobile and desktop
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: FilledButton(
                          key: const ValueKey<String>('vq_export_btn'),
                          onPressed: _isExporting ? null : _exportVideo,
                          style: FilledButton.styleFrom(
                            backgroundColor: _surface.accent,
                            disabledBackgroundColor:
                                _surface.accent.withValues(alpha: 0.72),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            primaryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton(
                          key: const ValueKey<String>('vq_copy_caption_btn'),
                          onPressed: _copyCaption,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _surface.textPrimary,
                            side: BorderSide(color: _surface.border),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const Text(
                            'کپی متن',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: AsbFonts.ui,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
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
    );
  }
}

class _VideoMusicArrowButton extends StatefulWidget {
  const _VideoMusicArrowButton({
    super.key,
    required this.tooltip,
    required this.pointRight,
    required this.surface,
    required this.enabled,
    required this.onTap,
  });

  final String tooltip;
  final bool pointRight;
  final _VideoQuoteSurface surface;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_VideoMusicArrowButton> createState() => _VideoMusicArrowButtonState();
}

class _VideoMusicArrowButtonState extends State<_VideoMusicArrowButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _nudgeCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );

  @override
  void dispose() {
    _nudgeCtrl.dispose();
    super.dispose();
  }

  void _handleTap() {
    if (!widget.enabled) return;
    _nudgeCtrl.forward(from: 0.0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final iconColor =
        widget.enabled ? widget.surface.accent : widget.surface.textMuted;
    final rawArrow = AsbSvgIcon(
      AsbIcons.viewAllArrow,
      size: 14,
      color: iconColor,
    );
    final arrow = widget.pointRight
        ? Transform.flip(flipX: true, child: rawArrow)
        : rawArrow;
    return Tooltip(
      message: widget.tooltip,
      child: Material(
        color: widget.surface.subtleBg,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: widget.enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          borderRadius: BorderRadius.circular(8),
          onTap: widget.enabled ? _handleTap : null,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AsbColors.ochre.withValues(alpha: 0.40),
              ),
            ),
            alignment: Alignment.center,
            child: AnimatedBuilder(
              animation: _nudgeCtrl,
              builder: (_, child) {
                final mag = math.sin(_nudgeCtrl.value * math.pi) * 3.5;
                final dx = widget.pointRight ? mag : -mag;
                return Transform.translate(
                  offset: Offset(dx, 0),
                  child: child,
                );
              },
              child: arrow,
            ),
          ),
        ),
      ),
    );
  }
}

class _VideoSwatchCircle extends StatelessWidget {
  const _VideoSwatchCircle({
    super.key,
    required this.label,
    required this.selected,
    this.color,
    this.gradient,
    this.onTap,
  });

  final String label;
  final bool selected;
  final Color? color;
  final Gradient? gradient;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? AsbColors.ochre : Colors.transparent,
                width: 2,
              ),
            ),
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                gradient: gradient,
                border: Border.all(
                  color: const Color(0x33000000),
                  width: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
