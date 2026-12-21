import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/profile/profile_service.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';
import '../utils/platform_utils.dart';

class PushActionResult {
  const PushActionResult({required this.ok, required this.message});

  final bool ok;
  final String message;
}

/// Bridges Android Firebase Cloud Messaging (`ir.asbpub.app/push`), notification
/// tap deep-linking, device subscription endpoints (`/api/push/subscribe`,
/// `/api/push/unsubscribe`), and Supabase `push_subscriptions` / `push_prefs`
/// tables 1:1 with `profile_template.html` & `js/src/48-app-push.js`.
class PushNotificationService {
  PushNotificationService({
    required this.api,
    required this.supabase,
    MethodChannel? channel,
    this.isSignedInOverride,
  }) : _channel = channel ?? const MethodChannel('ir.asbpub.app/push');

  final AsbApiClient api;
  final SupabaseClient? supabase;
  final MethodChannel _channel;
  @visibleForTesting
  final bool Function()? isSignedInOverride;

  bool get _hasSignedInUser =>
      isSignedInOverride?.call() ?? (supabase?.auth.currentUser != null);

  static const String _deviceTokenKey = 'asb_push_device_token';
  static const String _pushViewCacheKey = 'asb_push_view';
  static const String _firstRunPromptKey = 'asb_app_push_auto';
  static const String _userOptedOutKey = 'asb_push_user_opted_out';

  final ValueNotifier<NotificationPrefs?> _prefsNotifier =
      ValueNotifier<NotificationPrefs?>(null);

  ValueListenable<NotificationPrefs?> get prefsListenable => _prefsNotifier;

  static const Map<String, String> channelColumnByKey = {
    'newWorks': 'notify_new_works',
    'comments': 'notify_comments',
    'news': 'notify_news',
    'preorder': 'notify_preorder',
  };

  void Function(String url)? _onNotificationLink;
  bool _started = false;

  void start({required void Function(String url) onNotificationLink}) {
    _onNotificationLink = onNotificationLink;
    if (!isAndroidNative) return;
    if (_started) return;
    _started = true;

    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onNotificationTap':
          final url = call.arguments?.toString().trim() ?? '';
          if (url.isNotEmpty) {
            _onNotificationLink?.call(url);
          }
          break;
        case 'onTokenRefresh':
          final nextToken = call.arguments?.toString().trim() ?? '';
          if (nextToken.isNotEmpty) {
            await _handleTokenRefresh(nextToken);
          }
          break;
      }
    });

    unawaited(_consumeInitialLink());
  }

  void dispose() {
    _onNotificationLink = null;
    if (_started) {
      _started = false;
      try {
        _channel.setMethodCallHandler(null);
      } catch (_) {}
    }
  }

  Future<void> _consumeInitialLink() async {
    try {
      final link = await _channel.invokeMethod<String>('consumeInitialLink');
      final clean = link?.trim() ?? '';
      if (clean.isNotEmpty) {
        _onNotificationLink?.call(clean);
      }
    } on MissingPluginException {
      // Non-native test environments.
    } catch (_) {}
  }

  Future<bool> hasPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('hasPermission');
      return res == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('requestPermission');
      return res == true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> getFcmToken() async {
    try {
      final token = await _channel.invokeMethod<String>('getToken');
      final clean = token?.trim() ?? '';
      if (clean.isEmpty) return null;
      await _rememberDeviceToken(clean);
      return clean;
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _rememberDeviceToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_deviceTokenKey, token);
      await prefs.setBool('asb_notifications_enabled', true);
    } catch (_) {}
  }

  Future<String?> _readStoredDeviceToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getString(_deviceTokenKey)?.trim() ?? '';
      return t.isEmpty ? null : t;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleTokenRefresh(String token) async {
    final prev = await _readStoredDeviceToken();
    await _rememberDeviceToken(token);
    final user = supabase?.auth.currentUser;
    if (user == null) return;
    if (prev == null && !(await loadCachedPrefs()).enabled) return;
    try {
      await api.postApi(
        '/push/subscribe',
        data: {'fcm_token': token, 'silent': true},
      );
    } catch (_) {}
  }

  Future<NotificationPrefs> loadCachedPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pushViewCacheKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final subscribed = decoded['subscribed'] == true;
          final row = decoded['prefs'];
          if (row is Map<String, dynamic>) {
            return NotificationPrefs(
              enabled: subscribed,
              newWorks: row['notify_new_works'] != false,
              comments: row['notify_comments'] != false,
              news: row['notify_news'] != false,
              preorder: row['notify_preorder'] != false,
            );
          }
          return NotificationPrefs(enabled: subscribed);
        }
      }
      final legacyEnabled = prefs.getBool('asb_notifications_enabled') ?? false;
      return NotificationPrefs(enabled: legacyEnabled);
    } catch (_) {
      return const NotificationPrefs();
    }
  }

  Future<void> _saveCachedView(NotificationPrefs state) async {
    _prefsNotifier.value = state;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('asb_notifications_enabled', state.enabled);
      await prefs.setString(
        _pushViewCacheKey,
        jsonEncode({
          'subscribed': state.enabled,
          'prefs': {
            'notify_new_works': state.newWorks,
            'notify_comments': state.comments,
            'notify_news': state.news,
            'notify_preorder': state.preorder,
          },
        }),
      );
    } catch (_) {}
  }

  Future<NotificationPrefs?> fetchRemoteState() async {
    final client = supabase;
    final user = client?.auth.currentUser;
    if (client == null || user == null) {
      return const NotificationPrefs(enabled: false);
    }
    try {
      var deviceToken = await _readStoredDeviceToken();
      if (deviceToken == null && await hasPermission()) {
        deviceToken = await getFcmToken();
      }
      final subs = await client
          .from('push_subscriptions')
          .select('fcm_token')
          .eq('user_id', user.id)
          .timeout(const Duration(seconds: 4));
      var subscribed = false;
      if (deviceToken != null) {
        subscribed = subs.any(
          (row) => row['fcm_token']?.toString() == deviceToken,
        );
      }

      final row = await client
          .from('push_prefs')
          .select('notify_new_works, notify_comments, notify_news, notify_preorder')
          .eq('user_id', user.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 4));

      final next = NotificationPrefs(
        enabled: subscribed,
        newWorks: row?['notify_new_works'] != false,
        comments: row?['notify_comments'] != false,
        news: row?['notify_news'] != false,
        preorder: row?['notify_preorder'] != false,
      );
      await _saveCachedView(next);
      return next;
    } catch (_) {
      return null;
    }
  }

  Future<PushActionResult> subscribe({NotificationPrefs? current}) async {
    final base = current ?? await loadCachedPrefs();
    final allowed = await requestPermission();
    if (!allowed) {
      return const PushActionResult(
        ok: false,
        message: 'دریافت اعلان‌ها تأیید نشد.',
      );
    }

    final token = await getFcmToken();
    if (token == null || token.isEmpty) {
      return const PushActionResult(
        ok: false,
        message: 'فعال کردن اعلان‌ها انجام نشد. لطفاً دوباره تلاش کنید.',
      );
    }

    try {
      await api.postApi('/push/subscribe', data: {'fcm_token': token});
      await _saveCachedView(base.copyWith(enabled: true));
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_userOptedOutKey, false);
        await prefs.setBool(_firstRunPromptKey, true);
      } catch (_) {}
      return const PushActionResult(
        ok: true,
        message: 'از این پس اعلان‌های اسب را دریافت می‌کنید.',
      );
    } catch (_) {
      return const PushActionResult(
        ok: false,
        message: 'فعال کردن اعلان‌ها انجام نشد. لطفاً دوباره تلاش کنید.',
      );
    }
  }

  Future<PushActionResult> unsubscribe({
    NotificationPrefs? current,
    bool silent = false,
  }) async {
    final base = current ?? await loadCachedPrefs();
    final deviceToken = await _readStoredDeviceToken() ??
        (await hasPermission() ? await getFcmToken() : null);

    try {
      await api.postApi(
        '/push/unsubscribe',
        data: deviceToken != null
            ? {'fcm_token': deviceToken}
            : <String, dynamic>{},
      );
      await _saveCachedView(base.copyWith(enabled: false));
      if (!silent) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(_userOptedOutKey, true);
        } catch (_) {}
      }
      return const PushActionResult(
        ok: true,
        message: 'اعلان‌ها غیرفعال شدند.',
      );
    } catch (_) {
      if (silent) {
        return const PushActionResult(ok: false, message: '');
      }
      return const PushActionResult(
        ok: false,
        message: 'غیرفعال کردن اعلان‌ها انجام نشد. لطفاً دوباره تلاش کنید.',
      );
    }
  }

  Future<PushActionResult> updateChannelPref({
    required NotificationPrefs current,
    required String channelKey,
    required bool enabled,
  }) async {
    final column = channelColumnByKey[channelKey];
    final client = supabase;
    final user = client?.auth.currentUser;
    if (column == null || client == null || user == null) {
      return const PushActionResult(
        ok: false,
        message: 'ذخیره نشد. لطفاً دوباره تلاش کنید.',
      );
    }

    try {
      await client
          .from('push_prefs')
          .upsert({'user_id': user.id, column: enabled}, onConflict: 'user_id')
          .timeout(const Duration(seconds: 4));

      final next = switch (channelKey) {
        'newWorks' => current.copyWith(newWorks: enabled),
        'comments' => current.copyWith(comments: enabled),
        'news' => current.copyWith(news: enabled),
        'preorder' => current.copyWith(preorder: enabled),
        _ => current,
      };
      await _saveCachedView(next);
      return PushActionResult(
        ok: true,
        message: enabled ? 'اعلان این بخش فعال شد.' : 'اعلان این بخش غیرفعال شد.',
      );
    } catch (_) {
      return const PushActionResult(
        ok: false,
        message: 'ذخیره نشد. لطفاً دوباره تلاش کنید.',
      );
    }
  }

  Future<bool> shouldShowFirstRunPrompt() async {
    try {
      if (supabase?.auth.currentUser == null) return false;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_firstRunPromptKey) == true) return false;
      final cached = await loadCachedPrefs();
      if (cached.enabled) {
        await prefs.setBool(_firstRunPromptKey, true);
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> markFirstRunPromptShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_firstRunPromptKey, true);
    } catch (_) {}
  }

  /// Ensures push notifications default to ON in the Flutter app unless the
  /// user explicitly turned them off in Profile.
  Future<PushActionResult?> ensureDefaultSubscribed() async {
    if (!_hasSignedInUser) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_userOptedOutKey) == true) return null;
      final cached = await loadCachedPrefs();
      if (await hasPermission()) {
        if (cached.enabled) {
          _prefsNotifier.value = cached;
          return null;
        }
        final token = await getFcmToken();
        if (token == null || token.isEmpty) return null;
        await api.postApi('/push/subscribe', data: {'fcm_token': token});
        await _saveCachedView(cached.copyWith(enabled: true));
        await prefs.setBool(_userOptedOutKey, false);
        await prefs.setBool(_firstRunPromptKey, true);
        return const PushActionResult(
          ok: true,
          message: 'از این پس اعلان‌های اسب را دریافت می‌کنید.',
        );
      }
      if (prefs.getBool(_firstRunPromptKey) == true) return null;
      await prefs.setBool(_firstRunPromptKey, true);
      return await subscribe(current: cached);
    } catch (_) {
      return null;
    }
  }
}

final pushNotificationServiceProvider =
    Provider<PushNotificationService>((ref) {
  return PushNotificationService(
    api: ref.watch(apiClientProvider),
    supabase: ref.watch(supabaseClientProvider),
  );
});
