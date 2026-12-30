import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers/core_providers.dart';
import 'reader_models.dart';

const _prefTheme = 'asb_reader_theme';
const _prefFont = 'asb_reader_font';
const _prefSize = 'asb_reader_size';
const _prefLineHeight = 'asb_reader_line_height';
const _prefWidth = 'asb_reader_width';
const _prefNavMode = 'asb_reader_nav_mode';
const _prefPageAnim = 'asb_reader_page_anim';
const _prefDesktopSpread = 'asb_reader_desktop_spread';
const _prefFollowBrightness = 'asb_reader_follow_brightness';
const _prefBrightness = 'asb_reader_brightness';

const readerLineHeightPresets = [0.9, 1.0, 1.12, 1.26];

/// Snaps any reader font size (including legacy decimal values like 18.4 or 19.2)
/// onto clean even integers in `14..34`.
double normalizeReaderFontSize(double raw) {
  final clamped = raw.clamp(14.0, 34.0);
  final even = (clamped / 2.0).round() * 2;
  return even.clamp(14, 34).toDouble();
}

double _normalizeLeadingScale(double? raw) {
  if (raw == null) return 1.0;
  // Migrate legacy absolute Flutter line-height values (e.g. 1.65..2.35).
  if (raw >= 1.5) return 1.0;
  return raw.clamp(0.85, 1.35);
}

class ReaderSettings {
  const ReaderSettings({
    this.theme = ReaderThemeKind.light,
    this.font = ReaderFontKind.vazirmatn,
    this.fontSize = 18.0,
    this.lineHeight = 1.0,
    this.widthKind = ReaderWidthKind.standard,
    this.navigationMode = ReaderNavigationMode.vertical,
    this.pageTurnAnimation = true,
    this.desktopSpread = ReaderPageSpread.single,
    this.followDeviceBrightness = true,
    this.readerBrightness = 0.5,
  });

  final ReaderThemeKind theme;
  final ReaderFontKind font;
  final double fontSize;
  final double lineHeight;
  final ReaderWidthKind widthKind;
  final ReaderNavigationMode navigationMode;
  final bool pageTurnAnimation;
  final ReaderPageSpread desktopSpread;
  final bool followDeviceBrightness;
  final double readerBrightness;

  ReaderSettings copyWith({
    ReaderThemeKind? theme,
    ReaderFontKind? font,
    double? fontSize,
    double? lineHeight,
    ReaderWidthKind? widthKind,
    ReaderNavigationMode? navigationMode,
    bool? pageTurnAnimation,
    ReaderPageSpread? desktopSpread,
    bool? followDeviceBrightness,
    double? readerBrightness,
  }) {
    return ReaderSettings(
      theme: theme ?? this.theme,
      font: font ?? this.font,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      widthKind: widthKind ?? this.widthKind,
      navigationMode: navigationMode ?? this.navigationMode,
      pageTurnAnimation: pageTurnAnimation ?? this.pageTurnAnimation,
      desktopSpread: desktopSpread ?? this.desktopSpread,
      followDeviceBrightness:
          followDeviceBrightness ?? this.followDeviceBrightness,
      readerBrightness: readerBrightness ?? this.readerBrightness,
    );
  }
}

class ReaderSettingsNotifier extends Notifier<ReaderSettings> {
  @override
  ReaderSettings build() {
    Future.microtask(_load);
    return const ReaderSettings();
  }

  Future<void> _load() async {
    var hasFont = false;
    var hasSize = false;
    var hasLineHeight = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      hasFont = prefs.containsKey(_prefTheme) || prefs.containsKey(_prefFont);
      final explicitFont = prefs.containsKey(_prefFont);
      hasSize = prefs.containsKey(_prefSize);
      hasLineHeight = prefs.containsKey(_prefLineHeight);
      state = ReaderSettings(
        theme: ReaderThemeKindX.fromKey(prefs.getString(_prefTheme)),
        font: ReaderFontKindX.fromKey(prefs.getString(_prefFont)),
        fontSize: normalizeReaderFontSize(prefs.getDouble(_prefSize) ?? 18.0),
        lineHeight: _normalizeLeadingScale(prefs.getDouble(_prefLineHeight)),
        widthKind: ReaderWidthKindX.fromKey(prefs.getString(_prefWidth)),
        navigationMode:
            ReaderNavigationModeX.fromKey(prefs.getString(_prefNavMode)),
        pageTurnAnimation: prefs.getBool(_prefPageAnim) ?? true,
        desktopSpread:
            ReaderPageSpreadX.fromKey(prefs.getString(_prefDesktopSpread)),
        followDeviceBrightness: prefs.getBool(_prefFollowBrightness) ?? true,
        readerBrightness: (prefs.getDouble(_prefBrightness) ?? 0.5).clamp(0.0, 1.0),
      );
      hasFont = explicitFont;
    } catch (_) {}

    // Best-effort remote pull matching `01a-reading-preferences.top.js`:
    // adopt remote values only for keys not yet chosen locally.
    if (hasFont && hasSize && hasLineHeight) return;
    try {
      final client = ref.read(supabaseClientProvider);
      final user = client?.auth.currentUser;
      if (client == null || user == null) return;
      final row = await client
          .from('user_settings')
          .select('font_family, font_size, line_height')
          .eq('user_id', user.id)
          .maybeSingle();
      if (row == null) return;

      var next = state;
      var changed = false;
      final prefs = await SharedPreferences.getInstance();

      if (!hasFont && row['font_family'] is String) {
        final f = ReaderFontKindX.fromKey(row['font_family'] as String);
        next = next.copyWith(font: f);
        await prefs.setString(_prefFont, f.storageKey);
        changed = true;
      }
      if (!hasSize && row['font_size'] != null) {
        final rawSize = (row['font_size'] as num).toDouble();
        // Web stores rem (0.9..1.8); convert rem -> px (16px baseline)
        final px = normalizeReaderFontSize(
          rawSize <= 4.0 ? rawSize * 16.0 : rawSize,
        );
        next = next.copyWith(fontSize: px);
        await prefs.setDouble(_prefSize, px);
        changed = true;
      }
      if (!hasLineHeight && row['line_height'] != null) {
        final lh = _normalizeLeadingScale(
          (row['line_height'] as num).toDouble(),
        );
        next = next.copyWith(lineHeight: lh);
        await prefs.setDouble(_prefLineHeight, lh);
        changed = true;
      }
      if (changed) state = next;
    } catch (_) {}
  }

  Future<void> setTheme(ReaderThemeKind theme) async {
    state = state.copyWith(theme: theme);
    await _persist();
  }

  Future<void> setFont(ReaderFontKind font) async {
    state = state.copyWith(font: font);
    await _persist();
  }

  Future<void> increaseFontSize() async {
    final next = normalizeReaderFontSize(
      normalizeReaderFontSize(state.fontSize) + 2.0,
    );
    state = state.copyWith(fontSize: next);
    await _persist();
  }

  Future<void> decreaseFontSize() async {
    final next = normalizeReaderFontSize(
      normalizeReaderFontSize(state.fontSize) - 2.0,
    );
    state = state.copyWith(fontSize: next);
    await _persist();
  }

  Future<void> resetFontSize() async {
    state = state.copyWith(fontSize: 18.0);
    await _persist();
  }

  Future<void> setLineHeight(double value) async {
    state = state.copyWith(lineHeight: value.clamp(0.85, 1.35));
    await _persist();
  }

  Future<void> setWidthKind(ReaderWidthKind value) async {
    state = state.copyWith(widthKind: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefWidth, value.storageKey);
    } catch (_) {}
  }

  Future<void> setNavigationMode(ReaderNavigationMode value) async {
    state = state.copyWith(navigationMode: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefNavMode, value.storageKey);
    } catch (_) {}
  }

  Future<void> setPageTurnAnimation(bool value) async {
    state = state.copyWith(pageTurnAnimation: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefPageAnim, value);
    } catch (_) {}
  }

  Future<void> setDesktopSpread(ReaderPageSpread value) async {
    state = state.copyWith(desktopSpread: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefDesktopSpread, value.storageKey);
    } catch (_) {}
  }

  Future<void> setFollowDeviceBrightness(bool value) async {
    state = state.copyWith(followDeviceBrightness: value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefFollowBrightness, value);
    } catch (_) {}
  }

  Future<void> setReaderBrightness(double value) async {
    final clamped = value.clamp(0.0, 1.0);
    state = state.copyWith(
      readerBrightness: clamped,
      followDeviceBrightness: false,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefBrightness, clamped);
      await prefs.setBool(_prefFollowBrightness, false);
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefTheme, state.theme.name);
      await prefs.setString(_prefFont, state.font.storageKey);
      await prefs.setDouble(_prefSize, state.fontSize);
      await prefs.setDouble(_prefLineHeight, state.lineHeight);
      await prefs.setString(_prefWidth, state.widthKind.storageKey);
    } catch (_) {}

    // Best-effort cloud sync to Supabase `user_settings` when signed in.
    // Website stores `font_size` in rem (`0.9..1.8`) on 16px root baseline.
    try {
      final client = ref.read(supabaseClientProvider);
      final user = client?.auth.currentUser;
      if (client != null && user != null) {
        final rem = double.parse(
          (state.fontSize / 16.0).clamp(0.9, 1.8).toStringAsFixed(2),
        );
        await client.from('user_settings').upsert(
          {
            'user_id': user.id,
            'font_family': state.font.storageKey,
            'font_size': rem,
            'line_height': state.lineHeight,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          onConflict: 'user_id',
        );
      }
    } catch (_) {}
  }
}

final readerSettingsProvider =
    NotifierProvider<ReaderSettingsNotifier, ReaderSettings>(
  ReaderSettingsNotifier.new,
);
