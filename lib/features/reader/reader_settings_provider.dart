import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/providers/core_providers.dart';
import 'reader_models.dart';

const _prefTheme = 'asb_reader_theme';
const _prefFont = 'asb_reader_font';
const _prefSize = 'asb_reader_size';
const _prefLineHeight = 'asb_reader_line_height';

const readerLineHeightPresets = [0.9, 1.0, 1.12, 1.26];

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
  });

  final ReaderThemeKind theme;
  final ReaderFontKind font;
  final double fontSize;
  final double lineHeight;

  ReaderSettings copyWith({
    ReaderThemeKind? theme,
    ReaderFontKind? font,
    double? fontSize,
    double? lineHeight,
  }) {
    return ReaderSettings(
      theme: theme ?? this.theme,
      font: font ?? this.font,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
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
    try {
      final prefs = await SharedPreferences.getInstance();
      state = ReaderSettings(
        theme: ReaderThemeKindX.fromKey(prefs.getString(_prefTheme)),
        font: ReaderFontKindX.fromKey(prefs.getString(_prefFont)),
        fontSize: (prefs.getDouble(_prefSize) ?? 18.0).clamp(14.0, 28.0),
        lineHeight: _normalizeLeadingScale(prefs.getDouble(_prefLineHeight)),
      );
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
    final next = (state.fontSize + 1.5).clamp(14.0, 28.0);
    state = state.copyWith(fontSize: next);
    await _persist();
  }

  Future<void> decreaseFontSize() async {
    final next = (state.fontSize - 1.5).clamp(14.0, 28.0);
    state = state.copyWith(fontSize: next);
    await _persist();
  }

  Future<void> setLineHeight(double value) async {
    state = state.copyWith(lineHeight: value.clamp(0.85, 1.35));
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefTheme, state.theme.name);
      await prefs.setString(_prefFont, state.font.storageKey);
      await prefs.setDouble(_prefSize, state.fontSize);
      await prefs.setDouble(_prefLineHeight, state.lineHeight);
    } catch (_) {}

    // Best-effort cloud sync to Supabase `user_settings` when signed in
    try {
      final client = ref.read(supabaseClientProvider);
      final user = client?.auth.currentUser;
      if (client != null && user != null) {
        await client.from('user_settings').upsert({
          'user_id': user.id,
          'theme': state.theme == ReaderThemeKind.dark
              ? 'night'
              : state.theme.name,
          'font_family': state.font.storageKey,
          'font_size': state.fontSize.round(),
          'line_height': state.lineHeight,
        });
      }
    } catch (_) {}
  }
}

final readerSettingsProvider =
    NotifierProvider<ReaderSettingsNotifier, ReaderSettings>(
  ReaderSettingsNotifier.new,
);
