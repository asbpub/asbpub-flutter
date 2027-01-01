import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/asb_tokens.dart';

const int kVideoQuoteMaxChars = 600;
const int kVideoQuoteSlideChars = 200;
const int kVideoQuoteMaxSlides = 3;
const double kVideoQuoteOutroSec = 3.0;

const double kVideoQuoteLogicalW = 360.0;
const double kVideoQuoteLogicalH = 640.0;

const int kVideoQuoteExportW = 720;
const int kVideoQuoteExportH = 1280;
const int kVideoQuoteExportFps = 30;
const int kVideoQuoteExportBitrate = 4000000;

enum VideoQuoteBgStyle {
  aura('aura', 'مخملی'),
  mist('mist', 'مه‌آلود');

  const VideoQuoteBgStyle(this.id, this.label);
  final String id;
  final String label;
}

class VideoQuoteSlide {
  const VideoQuoteSlide({
    required this.text,
    required this.start,
    required this.duration,
    required this.end,
  });

  final String text;
  final double start;
  final double duration;
  final double end;
}

class VideoQuotePlan {
  const VideoQuotePlan({
    this.error,
    required this.slides,
    this.outroStart = 0.0,
    this.outroDuration = 0.0,
    this.totalDuration = 0.0,
    this.length = 0,
    this.maxChars = kVideoQuoteMaxChars,
  });

  final String? error;
  final List<VideoQuoteSlide> slides;
  final double outroStart;
  final double outroDuration;
  final double totalDuration;
  final int length;
  final int maxChars;

  bool get isValid => error == null && slides.isNotEmpty;
}

class VideoQuoteTimelineAlphas {
  const VideoQuoteTimelineAlphas({
    required this.chromeAlpha,
    required this.slideAlphas,
    required this.outroAlpha,
    required this.outroRise,
  });

  final double chromeAlpha;
  final List<double> slideAlphas;
  final double outroAlpha;
  final double outroRise;
}

class VideoQuoteOrbSpec {
  const VideoQuoteOrbSpec({
    required this.r,
    required this.g,
    required this.b,
    required this.alpha,
    required this.x,
    required this.y,
    required this.radius,
    required this.phase,
  });

  final int r;
  final int g;
  final int b;
  final double alpha;
  final double x;
  final double y;
  final double radius;
  final double phase;

  Color withAlpha(double a) =>
      Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));
}

class VideoQuoteAuraPreset {
  const VideoQuoteAuraPreset({
    required this.id,
    required this.label,
    required this.base,
    required this.swatch,
    required this.orbs,
    required this.mist,
    required this.text,
    required this.soft,
    required this.muted,
    required this.mark,
    required this.rule,
    required this.track,
    required this.isDark,
  });

  final String id;
  final String label;
  final Color base;
  final Color swatch;
  final List<VideoQuoteOrbSpec> orbs;
  final List<Color> mist;
  final Color text;
  final Color soft;
  final Color muted;
  final Color mark;
  final Color rule;
  final Color track;
  final bool isDark;
}

/// Exact 6 aura presets ported from `asbpub/js/src/14c-video-quote.js`.
const List<VideoQuoteAuraPreset> kVideoQuoteAuras = [
  VideoQuoteAuraPreset(
    id: 'ochre-night',
    label: 'شب اخرایی',
    base: Color(0xFF090807),
    swatch: Color(0xFFC9962E),
    orbs: [
      VideoQuoteOrbSpec(r: 214, g: 148, b: 46, alpha: 0.36, x: 0.22, y: 0.24, radius: 0.72, phase: 0.2),
      VideoQuoteOrbSpec(r: 118, g: 68, b: 16, alpha: 0.48, x: 0.80, y: 0.76, radius: 0.78, phase: 1.8),
      VideoQuoteOrbSpec(r: 176, g: 118, b: 38, alpha: 0.26, x: 0.78, y: 0.20, radius: 0.56, phase: 3.4),
      VideoQuoteOrbSpec(r: 56, g: 34, b: 12, alpha: 0.52, x: 0.18, y: 0.84, radius: 0.68, phase: 4.9),
    ],
    mist: [
      Color(0xFFE2A43A),
      Color(0xFF985C18),
      Color(0xFFF4CA76),
      Color(0xFF623810),
      Color(0xFFC08226),
    ],
    text: Color(0xFFF6F2EA),
    soft: Color(0xFFD5CDC0),
    muted: Color(0xFFB0A594),
    mark: Color(0xFFE5B75B),
    rule: Color.fromRGBO(229, 183, 91, 0.40),
    track: Color.fromRGBO(246, 242, 234, 0.16),
    isDark: true,
  ),
  VideoQuoteAuraPreset(
    id: 'midnight-blue',
    label: 'آبی نیمه‌شب',
    base: Color(0xFF07111D),
    swatch: Color(0xFF2E7EB5),
    orbs: [
      VideoQuoteOrbSpec(r: 28, g: 88, b: 144, alpha: 0.56, x: 0.20, y: 0.22, radius: 0.74, phase: 0.6),
      VideoQuoteOrbSpec(r: 54, g: 132, b: 190, alpha: 0.34, x: 0.82, y: 0.72, radius: 0.68, phase: 2.2),
      VideoQuoteOrbSpec(r: 18, g: 46, b: 92, alpha: 0.58, x: 0.80, y: 0.18, radius: 0.62, phase: 3.9),
      VideoQuoteOrbSpec(r: 42, g: 108, b: 162, alpha: 0.24, x: 0.22, y: 0.82, radius: 0.64, phase: 5.1),
    ],
    mist: [
      Color(0xFF56A8E0),
      Color(0xFF1A4C84),
      Color(0xFF9ED4F6),
      Color(0xFF122E5C),
      Color(0xFF347EB8),
    ],
    text: Color(0xFFF1F6FA),
    soft: Color(0xFFC8D9E6),
    muted: Color(0xFF95B0C5),
    mark: Color(0xFF6BB8E6),
    rule: Color.fromRGBO(107, 184, 230, 0.40),
    track: Color.fromRGBO(241, 246, 250, 0.16),
    isDark: true,
  ),
  VideoQuoteAuraPreset(
    id: 'rose-dusk',
    label: 'شفق گلبهی',
    base: Color(0xFF170A0F),
    swatch: Color(0xFFB84C5C),
    orbs: [
      VideoQuoteOrbSpec(r: 148, g: 46, b: 68, alpha: 0.54, x: 0.24, y: 0.26, radius: 0.72, phase: 1.1),
      VideoQuoteOrbSpec(r: 204, g: 104, b: 112, alpha: 0.32, x: 0.80, y: 0.74, radius: 0.68, phase: 2.7),
      VideoQuoteOrbSpec(r: 84, g: 26, b: 48, alpha: 0.60, x: 0.82, y: 0.20, radius: 0.64, phase: 4.2),
      VideoQuoteOrbSpec(r: 168, g: 72, b: 82, alpha: 0.26, x: 0.20, y: 0.84, radius: 0.60, phase: 0.4),
    ],
    mist: [
      Color(0xFFD6727C),
      Color(0xFF7E263C),
      Color(0xFFEEA6AA),
      Color(0xFF52182E),
      Color(0xFFB24C5A),
    ],
    text: Color(0xFFFAF1F2),
    soft: Color(0xFFE2C8CC),
    muted: Color(0xFFC49DA3),
    mark: Color(0xFFE5989F),
    rule: Color.fromRGBO(229, 152, 159, 0.40),
    track: Color.fromRGBO(250, 241, 242, 0.16),
    isDark: true,
  ),
  VideoQuoteAuraPreset(
    id: 'amber',
    label: 'کهربایی',
    base: Color(0xFF150E04),
    swatch: Color(0xFFC98D1E),
    orbs: [
      VideoQuoteOrbSpec(r: 208, g: 142, b: 26, alpha: 0.48, x: 0.78, y: 0.24, radius: 0.72, phase: 0.8),
      VideoQuoteOrbSpec(r: 112, g: 68, b: 10, alpha: 0.58, x: 0.20, y: 0.76, radius: 0.76, phase: 2.4),
      VideoQuoteOrbSpec(r: 238, g: 186, b: 74, alpha: 0.26, x: 0.24, y: 0.18, radius: 0.54, phase: 3.7),
      VideoQuoteOrbSpec(r: 156, g: 96, b: 16, alpha: 0.34, x: 0.82, y: 0.82, radius: 0.66, phase: 5.2),
    ],
    mist: [
      Color(0xFFE2A228),
      Color(0xFF844C0C),
      Color(0xFFF6CC66),
      Color(0xFF60360A),
      Color(0xFFBA7616),
    ],
    text: Color(0xFFFBF5E6),
    soft: Color(0xFFDFD1B0),
    muted: Color(0xFFC4B188),
    mark: Color(0xFFEEBF5A),
    rule: Color.fromRGBO(238, 191, 90, 0.42),
    track: Color.fromRGBO(251, 245, 230, 0.16),
    isDark: true,
  ),
  VideoQuoteAuraPreset(
    id: 'sunlit-paper',
    label: 'آفتاب روی کاغذ',
    base: Color(0xFFF2E6CE),
    swatch: Color(0xFFDFC99F),
    orbs: [
      VideoQuoteOrbSpec(r: 255, g: 252, b: 242, alpha: 0.78, x: 0.22, y: 0.20, radius: 0.74, phase: 0.3),
      VideoQuoteOrbSpec(r: 214, g: 174, b: 104, alpha: 0.44, x: 0.84, y: 0.78, radius: 0.76, phase: 2.0),
      VideoQuoteOrbSpec(r: 232, g: 202, b: 146, alpha: 0.38, x: 0.80, y: 0.18, radius: 0.60, phase: 3.6),
      VideoQuoteOrbSpec(r: 194, g: 154, b: 96, alpha: 0.26, x: 0.18, y: 0.82, radius: 0.64, phase: 5.0),
    ],
    mist: [
      Color(0xFFFFFCF4),
      Color(0xFFD4AC66),
      Color(0xFFFFF6E2),
      Color(0xFFBA9052),
      Color(0xFFECD09A),
    ],
    text: Color(0xFF261E14),
    soft: Color(0xFF4A3E2C),
    muted: Color(0xFF6B5D44),
    mark: Color(0xFF846233),
    rule: Color.fromRGBO(132, 98, 51, 0.36),
    track: Color.fromRGBO(38, 30, 20, 0.14),
    isDark: false,
  ),
  VideoQuoteAuraPreset(
    id: 'soft-mist',
    label: 'مه روشن',
    base: Color(0xFFECE8DF),
    swatch: Color(0xFFFCFAF5),
    orbs: [
      VideoQuoteOrbSpec(r: 255, g: 255, b: 255, alpha: 0.88, x: 0.24, y: 0.22, radius: 0.76, phase: 0.9),
      VideoQuoteOrbSpec(r: 204, g: 194, b: 176, alpha: 0.48, x: 0.80, y: 0.76, radius: 0.72, phase: 2.6),
      VideoQuoteOrbSpec(r: 224, g: 214, b: 196, alpha: 0.42, x: 0.82, y: 0.20, radius: 0.62, phase: 4.1),
      VideoQuoteOrbSpec(r: 250, g: 248, b: 242, alpha: 0.60, x: 0.20, y: 0.84, radius: 0.66, phase: 5.5),
    ],
    mist: [
      Color(0xFFFFFFFF),
      Color(0xFFC0B6A4),
      Color(0xFFFAF7F0),
      Color(0xFFAEA494),
      Color(0xFFE2DACC),
    ],
    text: Color(0xFF1B1915),
    soft: Color(0xFF433E36),
    muted: Color(0xFF6E675D),
    mark: Color(0xFF7D7160),
    rule: Color.fromRGBO(125, 113, 96, 0.34),
    track: Color.fromRGBO(27, 25, 21, 0.12),
    isDark: false,
  ),
];

class VideoQuoteTrack {
  const VideoQuoteTrack({
    required this.id,
    required this.label,
    required this.file,
  });

  final String id;
  final String label;
  final String file;

  bool get isSilent => id == 'none' || file.isEmpty;
}

const List<VideoQuoteTrack> kVideoQuoteTracks = [
  VideoQuoteTrack(id: 'none', label: 'بدون صدا', file: ''),
  VideoQuoteTrack(id: 'horizon', label: 'دشت و افق', file: 'horizon.m4a'),
  VideoQuoteTrack(id: 'warm-paper', label: 'کاغذ گرم', file: 'warm-paper.m4a'),
  VideoQuoteTrack(id: 'pause', label: 'درنگ', file: 'pause.m4a'),
  VideoQuoteTrack(id: 'white-page', label: 'صفحه‌ی سفید', file: 'white-page.m4a'),
  VideoQuoteTrack(id: 'midnight', label: 'نیمه‌شب', file: 'midnight.m4a'),
  VideoQuoteTrack(id: 'mist-silence', label: 'مه و سکوت', file: 'mist-silence.m4a'),
];

class VideoQuoteCoverAccent {
  const VideoQuoteCoverAccent({
    required this.markColor,
    required this.ruleColor,
    required this.baseColor,
    required this.mistColors,
  });

  final Color markColor;
  final Color ruleColor;
  final Color baseColor;
  final List<Color> mistColors;
}

int _clamp255(num v) {
  if (!v.isFinite) return 40;
  return v.round().clamp(0, 255);
}

List<int> _mixRgb(List<num> a, List<num> b, double t) => [
      _clamp255(a[0] + (b[0] - a[0]) * t),
      _clamp255(a[1] + (b[1] - a[1]) * t),
      _clamp255(a[2] + (b[2] - a[2]) * t),
    ];

Color _rgbColor(List<int> rgb) => Color.fromARGB(255, rgb[0], rgb[1], rgb[2]);

/// Samples weighted average + saturation-weighted dominant palette from raw RGBA pixels.
VideoQuoteCoverAccent? sampleVideoCoverAccentFromRgba(
  Uint8List rgba,
  int width,
  int height,
) {
  if (rgba.length < 4 || width <= 0 || height <= 0) return null;
  final totalPixels = math.min(width * height, rgba.length ~/ 4);
  if (totalPixels <= 0) return null;

  final step = math.max(1, totalPixels ~/ 864);
  double r = 0, gr = 0, b = 0, cnt = 0;
  double domR = 0, domG = 0, domB = 0, domW = 0;

  for (var p = 0; p < totalPixels; p += step) {
    final i = p * 4;
    final pr = rgba[i].toDouble();
    final pg = rgba[i + 1].toDouble();
    final pb = rgba[i + 2].toDouble();
    final maxC = math.max(pr, math.max(pg, pb));
    final minC = math.min(pr, math.min(pg, pb));
    final sat = maxC == 0 ? 0.0 : (maxC - minC) / maxC;
    final lum = (pr * 0.299 + pg * 0.587 + pb * 0.114) / 255.0;
    final w = 0.25 + sat * 2.2;
    r += pr * w;
    gr += pg * w;
    b += pb * w;
    cnt += w;
    final sw = 0.05 + sat * sat * 4.0 * ((lum > 0.12 && lum < 0.90) ? 1.4 : 0.4);
    domR += pr * sw;
    domG += pg * sw;
    domB += pb * sw;
    domW += sw;
  }

  if (cnt <= 0 || domW <= 0) return null;
  r /= cnt;
  gr /= cnt;
  b /= cnt;
  domR /= domW;
  domG /= domW;
  domB /= domW;

  final avg = <num>[r, gr, b];
  final dom = <num>[domR, domG, domB];
  const ivory = <num>[246, 240, 230];
  final deep = <int>[
    _clamp255(dom[0] * 0.14),
    _clamp255(dom[1] * 0.12),
    _clamp255(dom[2] * 0.13),
  ];
  final mid = _mixRgb(dom, avg, 0.28);
  final lift = _mixRgb(dom, ivory, 0.34);
  final shadow = _mixRgb(dom, deep, 0.55);
  final glow = _mixRgb(dom, ivory, 0.52);

  final lr = _clamp255(r * 0.72 + 246 * 0.28);
  final lg = _clamp255(gr * 0.72 + 240 * 0.28);
  final lb = _clamp255(b * 0.72 + 230 * 0.28);

  return VideoQuoteCoverAccent(
    markColor: Color.fromARGB(255, lr, lg, lb),
    ruleColor: Color.fromRGBO(lr, lg, lb, 0.42),
    baseColor: _rgbColor(deep),
    mistColors: [
      _rgbColor(lift),
      _rgbColor(shadow),
      _rgbColor(glow),
      _rgbColor(_mixRgb(deep, dom, 0.38)),
      _rgbColor(mid),
    ],
  );
}

Future<VideoQuoteCoverAccent?> sampleVideoCoverAccent(ui.Image image) async {
  try {
    final bd = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) return null;
    return sampleVideoCoverAccentFromRgba(
      bd.buffer.asUint8List(),
      image.width,
      image.height,
    );
  } catch (_) {
    return null;
  }
}

String normalizeVideoQuoteSpaces(String text) {
  return text
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'[ \t\f\v]+'), ' ')
      .replaceAll(RegExp(r'\n{2,}'), '\n')
      .trim();
}

String buildVideoQuoteFilename(
  String workKey,
  int paragraphIndex, [
  String ext = 'mp4',
]) {
  final cleanExt = ext.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();
  final finalExt = cleanExt.isEmpty ? 'mp4' : cleanExt;
  final rawKey = workKey.trim().replaceAll(RegExp(r'/+$'), '');
  final lastSeg = rawKey.isEmpty ? '' : rawKey.split('/').last;
  final slug = lastSeg
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final base = slug.isEmpty ? 'asb-quote-video' : 'asb-$slug';
  if (paragraphIndex >= 1) {
    return '$base-p$paragraphIndex.$finalExt';
  }
  return '$base.$finalExt';
}

List<String> _splitChunkByWords(String text, int maxChars) {
  final words = text
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  final out = <String>[];
  var cur = '';
  for (final w in words) {
    final cand = cur.isEmpty ? w : '$cur $w';
    if (cur.isEmpty || cand.length <= maxChars) {
      cur = cand;
    } else {
      out.add(cur);
      cur = w;
    }
  }
  if (cur.isNotEmpty) out.add(cur);
  return out;
}

List<String> _splitBalanced(String text, int targetParts) {
  final words = text
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return const [];
  if (targetParts <= 1 || words.length <= targetParts) {
    return [words.join(' ')];
  }
  final full = words.join(' ');
  final targetLen = full.length / targetParts;
  final parts = <String>[];
  var start = 0;
  for (var p = 0; p < targetParts - 1; p++) {
    var bestIdx = start + 1;
    var bestScore = double.infinity;
    var accLen = 0;
    for (var i = start; i < words.length - (targetParts - 1 - p); i++) {
      accLen += (i == start ? 0 : 1) + words[i].length;
      final word = words[i];
      final isSentenceEnd = RegExp(r'[.!؟?!؛:]$').hasMatch(word);
      final isSoftBreak = RegExp(r'[،,]$').hasMatch(word);
      final dist = (accLen - targetLen).abs();
      final penalty = isSentenceEnd ? -34.0 : (isSoftBreak ? -14.0 : 0.0);
      final score = dist + penalty;
      if (score < bestScore) {
        bestScore = score;
        bestIdx = i + 1;
      }
    }
    parts.add(words.sublist(start, bestIdx).join(' '));
    start = bestIdx;
  }
  parts.add(words.sublist(start).join(' '));
  return parts.where((p) => p.isNotEmpty).toList();
}

VideoQuotePlan splitVideoQuoteIntoSlides(
  String rawText, {
  int maxPerSlide = kVideoQuoteSlideChars,
  int maxSlides = kVideoQuoteMaxSlides,
}) {
  final clean = normalizeVideoQuoteSpaces(rawText);
  if (clean.isEmpty) {
    return const VideoQuotePlan(error: 'empty', slides: []);
  }
  final flatLen =
      clean.replaceAll('\n', ' ').replaceAll(RegExp(r'\s+'), ' ').trim().length;
  if (flatLen > kVideoQuoteMaxChars) {
    return VideoQuotePlan(
      error: 'too_long',
      slides: const [],
      length: flatLen,
      maxChars: kVideoQuoteMaxChars,
    );
  }

  List<String> texts;
  if (flatLen <= maxPerSlide) {
    texts = [clean];
  } else {
    final sentenceUnits = clean
        .split(RegExp(r'(?<=[.!؟?!؛\n])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final packed = <String>[];
    var cur = '';
    for (final unit in sentenceUnits) {
      final pieces =
          unit.length > maxPerSlide ? _splitChunkByWords(unit, maxPerSlide) : [unit];
      for (final piece in pieces) {
        final cand = cur.isEmpty ? piece : '$cur $piece';
        if (cur.isEmpty || cand.length <= maxPerSlide) {
          cur = cand;
        } else {
          packed.add(cur);
          cur = piece;
        }
      }
    }
    if (cur.isNotEmpty) packed.add(cur);

    final desiredParts =
        math.min(maxSlides, math.max(2, (flatLen / maxPerSlide).ceil()));
    if (packed.length != desiredParts) {
      texts = _splitBalanced(clean.replaceAll('\n', ' '), desiredParts);
    } else {
      texts = packed;
    }
    while (texts.length > maxSlides) {
      final tail = texts.removeLast();
      texts[texts.length - 1] = '${texts.last} $tail';
    }
  }

  final slides = <VideoQuoteSlide>[];
  var cursor = 0.0;
  for (final t in texts) {
    final len = t.replaceAll(RegExp(r'\s+'), ' ').length;
    final duration = texts.length == 1
        ? 9.0
        : (((4.2 + len * 0.018) * 2).round() / 2.0).clamp(5.5, 8.5);
    slides.add(
      VideoQuoteSlide(
        text: t,
        start: cursor,
        duration: duration,
        end: cursor + duration,
      ),
    );
    cursor += duration;
  }

  return VideoQuotePlan(
    slides: slides,
    outroStart: cursor,
    outroDuration: kVideoQuoteOutroSec,
    totalDuration: cursor + kVideoQuoteOutroSec,
    length: flatLen,
  );
}

double videoSmoothstep(double a, double b, double x) {
  final u = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return u * u * (3.0 - 2.0 * u);
}

VideoQuoteTimelineAlphas computeVideoTimelineAlphas(
  VideoQuotePlan plan,
  double sec,
) {
  final outroStart = plan.outroStart;
  final chromeEnter = videoSmoothstep(0.12, 0.72, sec);
  final chromeExit = 1.0 - videoSmoothstep(outroStart - 0.70, outroStart - 0.10, sec);
  final chromeAlpha = chromeEnter * chromeExit;

  final slideAlphas = <double>[];
  for (var i = 0; i < plan.slides.length; i++) {
    final s = plan.slides[i];
    final isLast = i == plan.slides.length - 1;
    final enterA = i == 0 ? 1.0 : videoSmoothstep(s.start + 0.05, s.start + 0.50, sec);
    final exitA = isLast
        ? (1.0 - videoSmoothstep(outroStart - 0.70, outroStart - 0.10, sec))
        : (1.0 - videoSmoothstep(s.end - 0.52, s.end - 0.04, sec));
    final a = (sec < s.start - 0.05 || sec > s.end + 0.05) ? 0.0 : (enterA * exitA);
    slideAlphas.add(a > 0.0005 ? a : 0.0);
  }

  final outroAlpha = videoSmoothstep(outroStart + 0.06, outroStart + 0.68, sec);
  final outroRise = (1.0 - outroAlpha) * 16.0;
  return VideoQuoteTimelineAlphas(
    chromeAlpha: chromeAlpha > 0.0005 ? chromeAlpha : 0.0,
    slideAlphas: slideAlphas,
    outroAlpha: outroAlpha > 0.0005 ? outroAlpha : 0.0,
    outroRise: outroRise,
  );
}

class VideoQuoteResolvedStyle {
  const VideoQuoteResolvedStyle({
    required this.isCover,
    required this.baseColor,
    required this.mistColors,
    required this.text,
    required this.soft,
    required this.muted,
    required this.mark,
    required this.rule,
    required this.track,
    required this.isDark,
    this.aura,
  });

  final bool isCover;
  final Color baseColor;
  final List<Color> mistColors;
  final Color text;
  final Color soft;
  final Color muted;
  final Color mark;
  final Color rule;
  final Color track;
  final bool isDark;
  final VideoQuoteAuraPreset? aura;
}

VideoQuoteResolvedStyle resolveVideoQuoteStyle({
  required String selectedColorId,
  VideoQuoteCoverAccent? coverAccent,
  bool hasCoverImage = false,
}) {
  if (selectedColorId == 'cover' && coverAccent != null && hasCoverImage) {
    return VideoQuoteResolvedStyle(
      isCover: true,
      baseColor: coverAccent.baseColor,
      mistColors: coverAccent.mistColors,
      text: const Color(0xFFF7F4EE),
      soft: const Color(0xFFDED8CE),
      muted: const Color(0xFFBEB7AB),
      mark: coverAccent.markColor,
      rule: coverAccent.ruleColor,
      track: const Color.fromRGBO(255, 255, 255, 0.16),
      isDark: true,
    );
  }
  final aura = kVideoQuoteAuras.firstWhere(
    (a) => a.id == selectedColorId,
    orElse: () => kVideoQuoteAuras.first,
  );
  return VideoQuoteResolvedStyle(
    isCover: false,
    baseColor: aura.base,
    mistColors: aura.mist,
    text: aura.text,
    soft: aura.soft,
    muted: aura.muted,
    mark: aura.mark,
    rule: aura.rule,
    track: aura.track,
    isDark: aura.isDark,
    aura: aura,
  );
}

class VideoQuoteSharedLayout {
  const VideoQuoteSharedLayout({
    required this.fontSize,
    required this.lineH,
    required this.anchorTopY,
    required this.ruleH,
    required this.slideLines,
  });

  final double fontSize;
  final double lineH;
  final double anchorTopY;
  final double ruleH;
  final List<List<String>> slideLines;
}

double _measureWordWidth(String text, TextStyle style) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.rtl,
    maxLines: 1,
  )..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

List<String> _wrapRtlLines(String text, TextStyle style, double maxW) {
  final paras = text.split('\n');
  final lines = <String>[];
  for (final para in paras) {
    final words = para
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) continue;
    var cur = '';
    for (final w in words) {
      final cand = cur.isEmpty ? w : '$cur $w';
      if (cur.isEmpty || _measureWordWidth(cand, style) <= maxW) {
        cur = cand;
      } else {
        lines.add(cur);
        cur = w;
      }
    }
    if (cur.isNotEmpty) lines.add(cur);
  }
  return lines;
}

/// Computes ONE shared layout anchor across all slides so persistent chrome never jumps.
VideoQuoteSharedLayout computeVideoQuoteLayout(VideoQuotePlan plan) {
  const maxTextW = kVideoQuoteLogicalW - 104.0;
  const safeTop = kVideoQuoteLogicalH * 0.16;
  const safeBottom = kVideoQuoteLogicalH * 0.72;
  const maxBlockH = safeBottom - safeTop - 44.0;

  var fontSize = 21.5;
  var lineH = 42.0;
  var slideLines = <List<String>>[];

  while (fontSize >= 15.5) {
    final style = TextStyle(
      fontFamily: AsbFonts.cardUi,
      fontWeight: FontWeight.w400,
      fontSize: fontSize,
    );
    lineH = (fontSize * 1.95).roundToDouble();
    var maxCount = 0;
    slideLines = <List<String>>[];
    for (final s in plan.slides) {
      final ls = _wrapRtlLines(s.text, style, maxTextW);
      slideLines.add(ls);
      if (ls.length > maxCount) maxCount = ls.length;
    }
    if (maxCount * lineH <= maxBlockH) break;
    fontSize -= 0.75;
  }

  var tallestCount = 1;
  for (final ls in slideLines) {
    if (ls.length > tallestCount) tallestCount = ls.length;
  }

  final totalTextH = math.max(lineH, (tallestCount - 1) * lineH);
  const centerY = kVideoQuoteLogicalH * 0.445;
  final anchorTopY = math.max(safeTop + 42.0, centerY - totalTextH / 2.0);
  final ruleH = totalTextH + 22.0;

  return VideoQuoteSharedLayout(
    fontSize: fontSize,
    lineH: lineH,
    anchorTopY: anchorTopY,
    ruleH: ruleH,
    slideLines: slideLines,
  );
}

void _drawPresetAuraBg(
  Canvas canvas,
  double w,
  double h,
  VideoQuoteAuraPreset aura,
  double t,
) {
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = aura.base);
  final omega = (t / 12.0) * math.pi * 2.0;
  final maxDim = math.max(w, h);

  for (var i = 0; i < aura.orbs.length; i++) {
    final o = aura.orbs[i];
    final ox = (o.x + math.sin(omega + o.phase) * 0.14) * w;
    final oy = (o.y + math.cos(omega * 0.8 + o.phase * 1.3) * 0.11) * h;
    final rad = o.radius * maxDim * (1.0 + math.sin(omega + i) * 0.08);
    final shader = ui.Gradient.radial(
      Offset(ox, oy),
      rad,
      [
        o.withAlpha(o.alpha),
        o.withAlpha(o.alpha * 0.42),
        o.withAlpha(0.0),
      ],
      const [0.0, 0.45, 1.0],
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = shader);
  }

  if (aura.isDark) {
    final vig = ui.Gradient.radial(
      Offset(w / 2.0, h * 0.44),
      h * 0.68,
      const [Color.fromRGBO(0, 0, 0, 0.06), Color.fromRGBO(0, 0, 0, 0.44)],
      const [0.06, 1.0],
    );
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = vig);
  }
}

void _drawCoverAuraBg(
  Canvas canvas,
  double w,
  double h,
  ui.Image coverImage,
  Color baseColor,
  double t,
) {
  final omega = (t / 12.0) * math.pi * 2.0;
  final fullRect = Rect.fromLTWH(0, 0, w, h);
  canvas.save();
  canvas.clipRect(fullRect);
  canvas.drawRect(fullRect, Paint()..color = baseColor);

  final src = Rect.fromLTWH(
    0,
    0,
    coverImage.width.toDouble(),
    coverImage.height.toDouble(),
  );

  canvas.save();
  canvas.translate(
    w / 2.0 + math.sin(omega) * 26.0,
    h / 2.0 + math.cos(omega * 0.7) * 22.0,
  );
  canvas.rotate(math.sin(omega * 0.5) * 0.18);
  canvas.drawImageRect(
    coverImage,
    src,
    Rect.fromLTWH(-w * 0.92, -h * 0.82, w * 1.84, h * 1.64),
    Paint()
      ..filterQuality = FilterQuality.low
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28)
      ..colorFilter = const ColorFilter.mode(
        Color.fromRGBO(0, 0, 0, 0.24),
        BlendMode.darken,
      ),
  );
  canvas.restore();

  canvas.save();
  canvas.translate(
    w / 2.0 - math.cos(omega * 0.9) * 34.0,
    h / 2.0 + math.sin(omega * 0.8) * 28.0,
  );
  canvas.rotate(-0.55 + math.cos(omega * 0.5) * 0.22);
  canvas.drawImageRect(
    coverImage,
    src,
    Rect.fromLTWH(-w * 0.85, -h * 0.78, w * 1.7, h * 1.56),
    Paint()
      ..filterQuality = FilterQuality.low
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 34, sigmaY: 34)
      ..color = const Color.fromRGBO(255, 255, 255, 0.58),
  );
  canvas.restore();

  final veil = ui.Gradient.linear(
    Offset.zero,
    Offset(0, h),
    const [
      Color.fromRGBO(8, 8, 10, 0.42),
      Color.fromRGBO(8, 8, 10, 0.28),
      Color.fromRGBO(8, 8, 10, 0.58),
    ],
    const [0.0, 0.45, 1.0],
  );
  canvas.drawRect(fullRect, Paint()..shader = veil);
  canvas.restore();
}

Path _buildPlumePath(
  double w,
  double h, {
  required double x0,
  required double y0,
  required double mx1,
  required double my1,
  required double mx2,
  required double my2,
  required double x1,
  required double y1,
  required double thick,
  required double nx,
  required double ny,
  required double driftX,
  required double driftY,
  required double sway,
}) {
  final px0 = x0 * w + driftX;
  final py0 = y0 * h + driftY;
  final px1 = x1 * w + driftX * 0.72;
  final py1 = y1 * h - driftY * 0.62;
  final pmx1 = mx1 * w + sway * 1.15;
  final pmy1 = my1 * h + driftY * 0.85;
  final pmx2 = mx2 * w - sway * 0.95;
  final pmy2 = my2 * h - driftY * 0.55;
  final tk = thick * h;
  final ox = nx * tk;
  final oy = ny * tk;

  return Path()
    ..moveTo(px0 - ox * 0.45, py0 - oy * 0.45)
    ..cubicTo(
      pmx1 - ox * 0.95,
      pmy1 - oy * 0.95,
      pmx2 - ox * 0.65,
      pmy2 - oy * 0.65,
      px1 - ox * 0.25,
      py1 - oy * 0.25,
    )
    ..lineTo(px1 + ox * 0.65, py1 + oy * 0.65)
    ..cubicTo(
      pmx2 + ox * 1.15,
      pmy2 + oy * 1.15,
      pmx1 + ox * 0.45,
      pmy1 + oy * 0.45,
      px0 + ox * 0.85,
      py0 + oy * 0.85,
    )
    ..close();
}

void _drawMistBg(
  Canvas canvas,
  double w,
  double h,
  Color baseColor,
  List<Color> mistColors,
  bool isDark,
  double t,
  ui.Image? coverImage,
) {
  final omega = (t / 12.0) * math.pi * 2.0;
  final fullRect = Rect.fromLTWH(0, 0, w, h);

  canvas.save();
  canvas.clipRect(fullRect);
  canvas.drawRect(fullRect, Paint()..color = baseColor);

  final amb = ui.Gradient.radial(
    Offset(w * 0.32, h * 0.36),
    h * 0.78,
    [
      mistColors[1].withValues(alpha: isDark ? 0.34 : 0.22),
      mistColors[3].withValues(alpha: isDark ? 0.22 : 0.14),
    ],
    const [0.0, 1.0],
  );
  canvas.drawRect(fullRect, Paint()..shader = amb);

  if (coverImage != null) {
    final src = Rect.fromLTWH(
      0,
      0,
      coverImage.width.toDouble(),
      coverImage.height.toDouble(),
    );
    canvas.drawImageRect(
      coverImage,
      src,
      Rect.fromLTWH(-28, -36, w + 56, h + 72),
      Paint()
        ..filterQuality = FilterQuality.low
        ..imageFilter = ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28)
        ..color = const Color.fromRGBO(255, 255, 255, 0.36),
    );
  }

  final plumes = [
    (
      c: mistColors[1],
      a: isDark ? 0.78 : 0.52,
      blur: 28.0,
      mode: BlendMode.srcOver,
      x0: -0.28, y0: 0.90, mx1: 0.24, my1: 0.52, mx2: 0.68, my2: 0.70, x1: 1.30, y1: 0.28,
      thick: 0.23, nx: -0.34, ny: 0.94, ph: 0.4, spd: 1.0,
      gx0: 0.0, gy0: 0.86, gx1: 1.0, gy1: 0.28,
    ),
    (
      c: mistColors[0],
      a: isDark ? 0.62 : 0.66,
      blur: 19.0,
      mode: isDark ? BlendMode.screen : BlendMode.srcOver,
      x0: -0.22, y0: 0.38, mx1: 0.30, my1: 0.08, mx2: 0.54, my2: 0.56, x1: 1.24, y1: 0.16,
      thick: 0.125, nx: 0.28, ny: 0.96, ph: 1.7, spd: 0.85,
      gx0: 0.04, gy0: 0.38, gx1: 0.96, gy1: 0.14,
    ),
    (
      c: mistColors[4],
      a: isDark ? 0.58 : 0.48,
      blur: 19.0,
      mode: isDark ? BlendMode.screen : BlendMode.srcOver,
      x0: -0.24, y0: 0.72, mx1: 0.30, my1: 0.92, mx2: 0.62, my2: 0.50, x1: 1.26, y1: 0.74,
      thick: 0.13, nx: -0.20, ny: 0.98, ph: 3.1, spd: 0.72,
      gx0: 0.0, gy0: 0.78, gx1: 1.0, gy1: 0.62,
    ),
    (
      c: mistColors[2],
      a: isDark ? 0.38 : 0.60,
      blur: 12.0,
      mode: isDark ? BlendMode.screen : BlendMode.srcOver,
      x0: -0.18, y0: 0.60, mx1: 0.38, my1: 0.34, mx2: 0.56, my2: 0.48, x1: 1.18, y1: 0.06,
      thick: 0.052, nx: 0.46, ny: 0.88, ph: 4.5, spd: 1.15,
      gx0: 0.06, gy0: 0.58, gx1: 0.94, gy1: 0.14,
    ),
    (
      c: mistColors[3],
      a: isDark ? 0.68 : 0.28,
      blur: 22.0,
      mode: BlendMode.srcOver,
      x0: -0.20, y0: 0.14, mx1: 0.40, my1: 0.36, mx2: 0.74, my2: 0.14, x1: 1.22, y1: 0.44,
      thick: 0.115, nx: 0.18, ny: 0.98, ph: 2.3, spd: 0.65,
      gx0: 0.12, gy0: 0.14, gx1: 0.88, gy1: 0.48,
    ),
  ];

  for (final p in plumes) {
    final driftX = math.sin(omega * p.spd + p.ph) * 28.0;
    final driftY = math.cos(omega * 0.7 + p.ph * 1.2) * 24.0;
    final sway = math.sin(omega * 0.9 + p.ph * 0.8) * 38.0;

    final path = _buildPlumePath(
      w,
      h,
      x0: p.x0,
      y0: p.y0,
      mx1: p.mx1,
      my1: p.my1,
      mx2: p.mx2,
      my2: p.my2,
      x1: p.x1,
      y1: p.y1,
      thick: p.thick,
      nx: p.nx,
      ny: p.ny,
      driftX: driftX,
      driftY: driftY,
      sway: sway,
    );
    final shader = ui.Gradient.linear(
      Offset(p.gx0 * w, p.gy0 * h),
      Offset(p.gx1 * w, p.gy1 * h),
      [
        p.c.withValues(alpha: 0.04),
        p.c.withValues(alpha: p.a),
        p.c.withValues(alpha: p.a * 0.82),
        p.c.withValues(alpha: 0.03),
      ],
      const [0.0, 0.28, 0.66, 1.0],
    );
    canvas.drawPath(
      path,
      Paint()
        ..blendMode = p.mode
        ..shader = shader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, p.blur),
    );
  }

  final ribbons = [
    (x0: -0.06, y0: 0.88, c1x: 0.48, c1y: 0.74, c2x: 0.20, c2y: 0.46, x1: 1.08, y1: 0.30, lw: 16.0, a: isDark ? 0.26 : 0.42, c: mistColors[2], bl: 10.0, ph: 0.9),
    (x0: -0.08, y0: 0.22, c1x: 0.36, c1y: 0.36, c2x: 0.68, c2y: 0.14, x1: 1.10, y1: 0.56, lw: 12.5, a: isDark ? 0.20 : 0.34, c: mistColors[0], bl: 11.5, ph: 2.7),
  ];

  for (final r in ribbons) {
    final sh = math.cos(omega * 0.85 + r.ph) * 24.0;
    final sv = math.sin(omega * 0.65 + r.ph) * 16.0;
    final path = Path()
      ..moveTo(w * r.x0, h * r.y0 + sv)
      ..cubicTo(
        w * r.c1x - sh,
        h * r.c1y + sv,
        w * r.c2x + sh,
        h * r.c2y - sv,
        w * r.x1,
        h * r.y1 - sv,
      );
    final shader = ui.Gradient.linear(
      Offset(w * math.max(0.0, r.x0), h * r.y0),
      Offset(w * math.min(1.0, r.x1), h * r.y1),
      [
        r.c.withValues(alpha: 0.0),
        r.c.withValues(alpha: r.a),
        r.c.withValues(alpha: r.a * 0.72),
        r.c.withValues(alpha: 0.0),
      ],
      const [0.0, 0.32, 0.72, 1.0],
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r.lw
        ..strokeCap = StrokeCap.round
        ..blendMode = isDark ? BlendMode.screen : BlendMode.srcOver
        ..shader = shader
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r.bl),
    );
  }

  if (isDark) {
    final veil = ui.Gradient.linear(
      Offset.zero,
      Offset(0, h),
      const [
        Color.fromRGBO(6, 6, 8, 0.22),
        Color.fromRGBO(6, 6, 8, 0.18),
        Color.fromRGBO(6, 6, 8, 0.42),
      ],
      const [0.0, 0.46, 1.0],
    );
    canvas.drawRect(fullRect, Paint()..shader = veil);
  } else {
    final veil = ui.Gradient.radial(
      Offset(w / 2.0, h * 0.44),
      h * 0.65,
      const [
        Color.fromRGBO(255, 252, 246, 0.24),
        Color.fromRGBO(255, 252, 246, 0.0),
      ],
      const [0.08, 1.0],
    );
    canvas.drawRect(fullRect, Paint()..shader = veil);
  }

  canvas.restore();
}

void _drawPictureAt(
  Canvas canvas,
  PictureInfo? pic,
  double x,
  double y,
  double targetSize, {
  double alpha = 1.0,
}) {
  if (pic == null || pic.size.width <= 0 || pic.size.height <= 0 || alpha <= 0.005) {
    return;
  }
  final bounds = Rect.fromLTWH(x, y, targetSize, targetSize);
  canvas.save();
  if (alpha < 0.999) {
    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0)),
    );
  }
  canvas.translate(x, y);
  canvas.scale(targetSize / pic.size.width, targetSize / pic.size.height);
  canvas.drawPicture(pic.picture);
  if (alpha < 0.999) {
    canvas.restore();
  }
  canvas.restore();
}

void _paintCenteredText(
  Canvas canvas,
  String text,
  double cx,
  double cy,
  TextStyle style, {
  TextDirection direction = TextDirection.rtl,
}) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: direction,
    textAlign: TextAlign.center,
    maxLines: 1,
  )..layout();
  tp.paint(canvas, Offset(cx - tp.width / 2.0, cy - tp.height / 2.0));
  tp.dispose();
}

void _drawPersistentQuoteChrome(
  Canvas canvas,
  double w,
  double h,
  VideoQuoteSharedLayout layout,
  VideoQuoteResolvedStyle style,
  String bookTitle,
  String author,
  double sec,
  double chromeAlpha,
  double totalProgress,
  PictureInfo? horsePic,
  PictureInfo? quotePic,
) {
  if (chromeAlpha <= 0.005) return;
  final fullRect = Rect.fromLTWH(0, 0, w, h);
  canvas.saveLayer(
    fullRect,
    Paint()..color = Color.fromRGBO(255, 255, 255, chromeAlpha.clamp(0.0, 1.0)),
  );

  final topY = layout.anchorTopY;
  _drawPictureAt(canvas, quotePic, w - 66.0, topY - 58.0, 28.0, alpha: 0.90);
  _drawPictureAt(canvas, horsePic, 52.0 - 14.0, topY - 44.0 - 14.0, 28.0, alpha: 0.65);

  final ruleGrow = videoSmoothstep(0.12, 0.72, sec);
  canvas.drawRect(
    Rect.fromLTWH(w - 38.0, topY - 8.0, 1.5, layout.ruleH * ruleGrow),
    Paint()..color = style.rule,
  );

  final creditFade = videoSmoothstep(0.25, 0.85, sec);
  if (creditFade > 0.005) {
    canvas.saveLayer(
      Rect.fromLTWH(0, h * 0.72, w, h * 0.14),
      Paint()..color = Color.fromRGBO(255, 255, 255, creditFade.clamp(0.0, 1.0)),
    );
    final cleanAuthor = author.trim();
    if (cleanAuthor.isNotEmpty) {
      _paintCenteredText(
        canvas,
        cleanAuthor,
        w / 2.0,
        h * 0.775,
        TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
          color: style.text,
        ),
      );
      canvas.drawRect(
        Rect.fromLTWH(w / 2.0 - 16.0, h * 0.800, 32.0, 1.5),
        Paint()..color = style.mark,
      );
      _paintCenteredText(
        canvas,
        bookTitle,
        w / 2.0,
        h * 0.826,
        TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w400,
          fontSize: 12.2,
          color: style.muted,
        ),
      );
    } else {
      canvas.drawRect(
        Rect.fromLTWH(w / 2.0 - 16.0, h * 0.790, 32.0, 1.5),
        Paint()..color = style.mark,
      );
      _paintCenteredText(
        canvas,
        bookTitle,
        w / 2.0,
        h * 0.818,
        TextStyle(
          fontFamily: AsbFonts.cardUi,
          fontWeight: FontWeight.w500,
          fontSize: 13.0,
          color: style.soft,
        ),
      );
    }
    canvas.restore();
  }

  const progY = kVideoQuoteLogicalH * 0.862;
  canvas.drawRect(
    Rect.fromLTWH(46.0, progY, w - 92.0, 1.5),
    Paint()..color = style.track,
  );
  final pw = (w - 92.0) * totalProgress.clamp(0.0, 1.0);
  canvas.drawRect(
    Rect.fromLTWH(w - 46.0 - pw, progY, pw, 1.5),
    Paint()..color = style.mark,
  );

  canvas.restore();
}

void _drawSlideWordsOnly(
  Canvas canvas,
  double w,
  VideoQuoteSlide slide,
  List<String> lines,
  VideoQuoteSharedLayout layout,
  double localSec,
  VideoQuoteResolvedStyle style,
  double layerAlpha,
) {
  if (layerAlpha <= 0.005 || lines.isEmpty) return;

  final topY = layout.anchorTopY;
  final lineH = layout.lineH;
  final wordsTotal = lines.fold<int>(
    0,
    (acc, l) => acc + l.split(' ').where((t) => t.isNotEmpty).length,
  );
  final revealWindow = math.max(2.6, math.min(5.8, slide.duration - 2.6));

  var wIdx = 0;
  for (var li = 0; li < lines.length; li++) {
    final y = topY + li * lineH;
    final words = lines[li].split(' ').where((t) => t.isNotEmpty).toList();
    var xCursor = w - 50.0;
    for (var wi = 0; wi < words.length; wi++) {
      final token = wi < words.length - 1 ? '${words[wi]} ' : words[wi];
      final startT = 0.25 + (wIdx / math.max(1, wordsTotal)) * revealWindow;
      final p = videoSmoothstep(startT, startT + 0.5, localSec);
      final alpha = (layerAlpha * p).clamp(0.0, 1.0);

      final tp = TextPainter(
        text: TextSpan(
          text: token,
          style: TextStyle(
            fontFamily: AsbFonts.cardUi,
            fontWeight: FontWeight.w400,
            fontSize: layout.fontSize,
            color: style.text.withValues(alpha: alpha),
          ),
        ),
        textDirection: TextDirection.rtl,
        maxLines: 1,
      )..layout();
      if (alpha > 0.005) {
        tp.paint(
          canvas,
          Offset(xCursor - tp.width, y - tp.height / 2.0 + (1.0 - p) * 6.0),
        );
      }
      xCursor -= tp.width;
      tp.dispose();
      wIdx++;
    }
  }
}

void _drawOutroLayer(
  Canvas canvas,
  double w,
  double h,
  VideoQuoteResolvedStyle style,
  double alpha,
  double rise,
  ui.Image? coverImage,
  PictureInfo? horsePic,
) {
  if (alpha <= 0.005) return;
  canvas.saveLayer(
    Rect.fromLTWH(0, 0, w, h),
    Paint()..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0)),
  );
  canvas.translate(0, rise);

  double titleY = h * 0.44;
  if (coverImage != null && coverImage.width > 0) {
    const cw = 160.0;
    final ch = math
        .min(256.0, (coverImage.height / coverImage.width * cw).roundToDouble());
    final cx = (w - cw) / 2.0;
    final cy = h * 0.19;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx, cy, cw, ch),
      const Radius.circular(8.0),
    );

    // Drop shadow behind cover
    canvas.drawRRect(
      rrect.shift(const Offset(0, 16)),
      Paint()
        ..color = style.isDark
            ? const Color.fromRGBO(0, 0, 0, 0.68)
            : const Color.fromRGBO(38, 30, 20, 0.20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawImageRect(
      coverImage,
      Rect.fromLTWH(
        0,
        0,
        coverImage.width.toDouble(),
        coverImage.height.toDouble(),
      ),
      Rect.fromLTWH(cx, cy, cw, ch),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx + 0.5, cy + 0.5, cw - 1.0, ch - 1.0),
        const Radius.circular(8.0),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = style.isDark
            ? const Color.fromRGBO(255, 255, 255, 0.16)
            : const Color.fromRGBO(38, 30, 20, 0.12),
    );

    titleY = cy + ch + 48.0;
  } else {
    final logoY = h * 0.37;
    _drawPictureAt(
      canvas,
      horsePic,
      w / 2.0 - 19.0,
      logoY - 19.0,
      38.0,
      alpha: 0.96,
    );
    titleY = logoY + 42.0;
  }

  _paintCenteredText(
    canvas,
    'نشر اسب',
    w / 2.0,
    titleY,
    TextStyle(
      fontFamily: AsbFonts.cardUi,
      fontWeight: FontWeight.w700,
      fontSize: 18.5,
      color: style.text,
    ),
  );

  canvas.drawRect(
    Rect.fromLTWH(w / 2.0 - 28.0, titleY + 24.0, 56.0, 1.5),
    Paint()..color = style.mark,
  );

  _paintCenteredText(
    canvas,
    'سر در پی افق‌ها',
    w / 2.0,
    titleY + 48.0,
    TextStyle(
      fontFamily: AsbFonts.cardUi,
      fontWeight: FontWeight.w500,
      fontSize: 13.5,
      color: style.soft,
    ),
  );

  _paintCenteredText(
    canvas,
    'asbpub.org',
    w / 2.0,
    titleY + 74.0,
    TextStyle(
      fontFamily: AsbFonts.cardUi,
      fontWeight: FontWeight.w400,
      fontSize: 12.0,
      color: style.muted,
    ),
    direction: TextDirection.ltr,
  );

  canvas.restore();
}

void paintVideoQuoteFrame({
  required Canvas canvas,
  required Size size,
  required VideoQuotePlan plan,
  required VideoQuoteSharedLayout layout,
  required double sec,
  required VideoQuoteBgStyle bgStyle,
  required VideoQuoteResolvedStyle style,
  required String bookTitle,
  required String author,
  ui.Image? coverImage,
  PictureInfo? horsePic,
  PictureInfo? quotePic,
  PictureInfo? outroHorsePic,
}) {
  if (!plan.isValid || size.width <= 0 || size.height <= 0) return;

  const w = kVideoQuoteLogicalW;
  const h = kVideoQuoteLogicalH;
  canvas.save();
  canvas.scale(size.width / w, size.height / h);
  canvas.clipRect(const Rect.fromLTWH(0, 0, w, h));

  if (style.isCover && coverImage != null) {
    if (bgStyle == VideoQuoteBgStyle.mist) {
      _drawMistBg(canvas, w, h, style.baseColor, style.mistColors, true, sec, coverImage);
    } else {
      _drawCoverAuraBg(canvas, w, h, coverImage, style.baseColor, sec);
    }
  } else {
    if (bgStyle == VideoQuoteBgStyle.mist) {
      _drawMistBg(canvas, w, h, style.baseColor, style.mistColors, style.isDark, sec, null);
    } else {
      _drawPresetAuraBg(canvas, w, h, style.aura ?? kVideoQuoteAuras.first, sec);
    }
  }

  final totalProgress = (sec / plan.totalDuration).clamp(0.0, 1.0);
  final tl = computeVideoTimelineAlphas(plan, sec);

  _drawPersistentQuoteChrome(
    canvas,
    w,
    h,
    layout,
    style,
    bookTitle,
    author,
    sec,
    tl.chromeAlpha,
    totalProgress,
    horsePic,
    quotePic,
  );

  for (var i = 0; i < plan.slides.length; i++) {
    final alpha = tl.slideAlphas[i];
    if (alpha > 0.005) {
      final s = plan.slides[i];
      _drawSlideWordsOnly(
        canvas,
        w,
        s,
        layout.slideLines[i],
        layout,
        math.max(0.0, sec - s.start),
        style,
        alpha,
      );
    }
  }

  _drawOutroLayer(
    canvas,
    w,
    h,
    style,
    tl.outroAlpha,
    tl.outroRise,
    coverImage,
    outroHorsePic ?? horsePic,
  );

  canvas.restore();
}

Future<Uint8List> renderVideoQuoteFrameRgba({
  required int width,
  required int height,
  required VideoQuotePlan plan,
  required VideoQuoteSharedLayout layout,
  required double sec,
  required VideoQuoteBgStyle bgStyle,
  required VideoQuoteResolvedStyle style,
  required String bookTitle,
  required String author,
  ui.Image? coverImage,
  PictureInfo? horsePic,
  PictureInfo? quotePic,
  PictureInfo? outroHorsePic,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(
    recorder,
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  paintVideoQuoteFrame(
    canvas: canvas,
    size: Size(width.toDouble(), height.toDouble()),
    plan: plan,
    layout: layout,
    sec: sec,
    bgStyle: bgStyle,
    style: style,
    bookTitle: bookTitle,
    author: author,
    coverImage: coverImage,
    horsePic: horsePic,
    quotePic: quotePic,
    outroHorsePic: outroHorsePic,
  );
  final picture = recorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(width, height);
    final bd = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (bd == null) {
      throw StateError('Failed to extract RGBA bytes from rendered frame');
    }
    return bd.buffer.asUint8List();
  } finally {
    image?.dispose();
    picture.dispose();
  }
}

class VideoQuotePainter extends CustomPainter {
  const VideoQuotePainter({
    required this.plan,
    required this.layout,
    required this.sec,
    required this.bgStyle,
    required this.style,
    required this.bookTitle,
    required this.author,
    this.coverImage,
    this.horsePic,
    this.quotePic,
    this.outroHorsePic,
  });

  final VideoQuotePlan plan;
  final VideoQuoteSharedLayout layout;
  final double sec;
  final VideoQuoteBgStyle bgStyle;
  final VideoQuoteResolvedStyle style;
  final String bookTitle;
  final String author;
  final ui.Image? coverImage;
  final PictureInfo? horsePic;
  final PictureInfo? quotePic;
  final PictureInfo? outroHorsePic;

  @override
  void paint(Canvas canvas, Size size) {
    paintVideoQuoteFrame(
      canvas: canvas,
      size: size,
      plan: plan,
      layout: layout,
      sec: sec,
      bgStyle: bgStyle,
      style: style,
      bookTitle: bookTitle,
      author: author,
      coverImage: coverImage,
      horsePic: horsePic,
      quotePic: quotePic,
      outroHorsePic: outroHorsePic,
    );
  }

  @override
  bool shouldRepaint(covariant VideoQuotePainter oldDelegate) =>
      oldDelegate.sec != sec ||
      oldDelegate.bgStyle != bgStyle ||
      oldDelegate.style != style ||
      oldDelegate.plan != plan ||
      oldDelegate.layout != layout ||
      oldDelegate.coverImage != coverImage ||
      oldDelegate.horsePic != horsePic ||
      oldDelegate.quotePic != quotePic ||
      oldDelegate.outroHorsePic != outroHorsePic;
}
