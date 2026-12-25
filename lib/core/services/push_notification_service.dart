import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/profile/profile_service.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../providers/core_providers.dart';
import '../utils/platform_utils.dart';
import 'install_telemetry_service.dart';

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
  static const String _desktopEnabledKey = 'asb_desktop_notif_enabled';
  static const String _desktopSeenWorkKey = 'asb_desktop_seen_work_slug';
  static const String _desktopSeenPreorderKey = 'asb_desktop_seen_preorder_slug';
  static const String _desktopSeenReplyCountKey = 'asb_desktop_seen_reply_count';
  static const String _desktopSeenInboxIdKey = 'asb_desktop_seen_inbox_id';
  static const String _desktopUnreadBadgeKey = 'asb_desktop_unread_badge';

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
  bool _isAppForeground = true;
  int _unreadBadgeCount = 0;
  Timer? _desktopPollTimer;
  Timer? _desktopInitTimer;

  void setForegroundState(bool isForeground) {
    _isAppForeground = isForeground;
    if (isForeground) {
      unawaited(clearAppBadge());
    }
  }

  Future<void> setAppBadge(int count) async {
    final clamped = count.clamp(0, 99);
    _unreadBadgeCount = clamped;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_desktopUnreadBadgeKey, clamped);
    } catch (_) {}
    try {
      await _channel.invokeMethod<void>('setBadgeCount', {'count': clamped});
    } on MissingPluginException {
      // Non-native test runner.
    } catch (_) {}
  }

  Future<void> clearAppBadge() => setAppBadge(0);

  void start({required void Function(String url) onNotificationLink}) {
    _onNotificationLink = onNotificationLink;
    if (!isAndroidNative && !isDesktopNative) return;
    if (_started) return;
    _started = true;

    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onNotificationTap':
          unawaited(clearAppBadge());
          final url = call.arguments?.toString().trim() ?? '';
          if (url.isNotEmpty) {
            _onNotificationLink?.call(url);
          }
          break;
        case 'onWindowFocused':
          unawaited(clearAppBadge());
          break;
        case 'onToggleNotifications':
          unawaited(toggleDesktopNotificationsFromTray());
          break;
        case 'onTokenRefresh':
          final nextToken = call.arguments?.toString().trim() ?? '';
          if (nextToken.isNotEmpty) {
            await _handleTokenRefresh(nextToken);
          }
          break;
      }
    });

    unawaited(clearAppBadge());

    if (isDesktopNative) {
      unawaited(_initDesktopNotifications());
      return;
    }

    unawaited(_consumeInitialLink());
  }

  void dispose() {
    _onNotificationLink = null;
    _stopDesktopPoller();
    if (_started) {
      _started = false;
      try {
        _channel.setMethodCallHandler(null);
      } catch (_) {}
    }
  }

  void _stopDesktopPoller() {
    _desktopInitTimer?.cancel();
    _desktopInitTimer = null;
    _desktopPollTimer?.cancel();
    _desktopPollTimer = null;
  }

  void _startDesktopPoller() {
    if (!isDesktopNative) return;
    _desktopInitTimer?.cancel();
    _desktopPollTimer?.cancel();
    _desktopInitTimer = Timer(
      const Duration(seconds: 6),
      () => unawaited(checkDesktopNotificationsNow()),
    );
    _desktopPollTimer = Timer.periodic(
      const Duration(minutes: 15),
      (_) => unawaited(checkDesktopNotificationsNow()),
    );
  }

  Future<bool> _isDesktopNotificationsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final optedOut = prefs.getBool(_userOptedOutKey) == true;
      return prefs.getBool(_desktopEnabledKey) ?? !optedOut;
    } catch (_) {
      return false;
    }
  }

  Future<void> _syncNativeNotificationsEnabled(bool enabled) async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<void>(
        'setNotificationsEnabled',
        <String, Object>{'enabled': enabled},
      );
    } catch (_) {}
  }

  Future<void> toggleDesktopNotificationsFromTray() async {
    if (!isDesktopNative) return;
    final enabled = await _isDesktopNotificationsEnabled();
    if (enabled) {
      await unsubscribe();
    } else {
      await subscribe();
    }
  }

  Future<void> _initDesktopNotifications() async {
    if (!isDesktopNative) return;
    final enabled = await _isDesktopNotificationsEnabled();
    unawaited(_syncNativeNotificationsEnabled(enabled));
    final cached = await loadCachedPrefs();
    await _saveCachedView(cached.copyWith(enabled: enabled));
    if (!enabled) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_desktopEnabledKey) == null) {
        await prefs.setBool(_desktopEnabledKey, true);
      }
      if (prefs.getBool(_firstRunPromptKey) != true) {
        await prefs.setBool(_firstRunPromptKey, true);
        await requestPermission();
      }
    } catch (_) {}
    _startDesktopPoller();
  }

  Future<void> _showDesktopNotification({
    required String title,
    required String body,
    required String link,
  }) async {
    if (!isDesktopNative) return;
    try {
      await _channel.invokeMethod<bool>('showLocalNotification', {
        'title': title,
        'body': body,
        'link': link,
      });
    } on MissingPluginException {
      // Non-native test runner.
    } catch (_) {}
  }

  /// Checks for new published works, new preorders, and new comment replies on
  /// desktop (Windows/macOS), silently seeding baselines on the very first run
  /// so installing the app never triggers spam notifications.
  Future<void> checkDesktopNotificationsNow() async {
    if (!isDesktopNative) return;
    if (!await _isDesktopNotificationsEnabled()) return;
    final prefs = await SharedPreferences.getInstance();
    final channelPrefs = await loadCachedPrefs();
    var newEvents = 0;

    if (channelPrefs.newWorks) {
      try {
        final res = await api.dio.get<dynamic>(AppConfig.booksJsonUrl);
        final raw = res.data is String ? jsonDecode(res.data as String) : res.data;
        final list = raw is List
            ? raw
            : (raw is Map && raw['books'] is List
                ? raw['books'] as List
                : const <dynamic>[]);
        Map<String, dynamic>? latest;
        for (final item in list) {
          if (item is! Map) continue;
          final map = Map<String, dynamic>.from(item);
          final cat = (map['category'] ?? '').toString();
          final upcoming = map['upcoming'] == true || map['is_upcoming'] == true;
          final slug = (map['slug'] ?? '').toString().trim();
          if (slug.isEmpty || cat == 'magazine' || cat == 'creators' || upcoming) {
            continue;
          }
          latest = map;
          break;
        }
        if (latest != null) {
          final slug = (latest['slug'] ?? '').toString().trim();
          final seen = prefs.getString(_desktopSeenWorkKey);
          if (seen == null || seen.isEmpty) {
            await prefs.setString(_desktopSeenWorkKey, slug);
          } else if (seen != slug) {
            await prefs.setString(_desktopSeenWorkKey, slug);
            final title = (latest['title'] ?? '').toString().trim();
            final author = (latest['author'] ?? '').toString().trim();
            final body = author.isNotEmpty ? '$title — $author' : title;
            newEvents++;
            await _showDesktopNotification(
              title: 'اثر تازه‌ای در نشر اسب منتشر شد',
              body: body,
              link: '/work/$slug',
            );
          }
        }
      } catch (_) {}
    }

    if (channelPrefs.preorder) {
      try {
        final res = await api.dio.get<dynamic>(AppConfig.preorderJsonUrl);
        final raw = res.data is String ? jsonDecode(res.data as String) : res.data;
        if (raw is Map) {
          String slug = '';
          String title = '';
          final landing = raw['landing'];
          if (landing is Map && (landing['slug'] ?? '').toString().trim().isNotEmpty) {
            slug = landing['slug'].toString().trim();
            title = (landing['title'] ?? '').toString().trim();
          } else if (raw['upcoming'] is List && (raw['upcoming'] as List).isNotEmpty) {
            final first = (raw['upcoming'] as List).first;
            if (first is Map) {
              slug = (first['slug'] ?? '').toString().trim();
              title = (first['title'] ?? '').toString().trim();
            }
          }
          if (slug.isNotEmpty) {
            final seen = prefs.getString(_desktopSeenPreorderKey);
            if (seen == null || seen.isEmpty) {
              await prefs.setString(_desktopSeenPreorderKey, slug);
            } else if (seen != slug) {
              await prefs.setString(_desktopSeenPreorderKey, slug);
              newEvents++;
              await _showDesktopNotification(
                title: 'پیش‌خرید تازه‌ای در نشر اسب آغاز شد',
                body: title.isNotEmpty ? title : 'برای مشاهده کلیک کنید.',
                link: '/preorder/$slug',
              );
            }
          }
        }
      } catch (_) {}
    }

    if (channelPrefs.comments && _hasSignedInUser) {
      try {
        final res = await api.getApi('/my/comments');
        final rawList = res['data'] is List
            ? res['data'] as List
            : (res['comments'] is List ? res['comments'] as List : const <dynamic>[]);
        var replyCount = 0;
        String latestLink = '/library';
        for (final item in rawList) {
          if (item is! Map) continue;
          final replies = item['replies'];
          final rc = replies is List
              ? replies.length
              : (item['reply_count'] is num ? (item['reply_count'] as num).toInt() : 0);
          if (rc > 0) {
            replyCount += rc;
            final slug = (item['story_slug'] ?? item['slug'] ?? '').toString().trim();
            if (slug.isNotEmpty) latestLink = '/work/$slug';
          }
        }
        final seenCount = prefs.getInt(_desktopSeenReplyCountKey);
        if (seenCount == null) {
          await prefs.setInt(_desktopSeenReplyCountKey, replyCount);
        } else if (replyCount > seenCount) {
          await prefs.setInt(_desktopSeenReplyCountKey, replyCount);
          newEvents++;
          await _showDesktopNotification(
            title: 'پاسخ تازه‌ای به دیدگاه شما',
            body: 'پاسخ جدیدی برای دیدگاه شما در نشر اسب ثبت شده است.',
            link: latestLink,
          );
        } else if (replyCount < seenCount) {
          await prefs.setInt(_desktopSeenReplyCountKey, replyCount);
        }
      } catch (_) {}
    }

    if (_hasSignedInUser) {
      try {
        final res = await api.getApi('/notifications');
        final rawItems = res['items'];
        if (rawItems is List && rawItems.isNotEmpty) {
          final firstRaw = rawItems.first;
          if (firstRaw is Map) {
            final newest = Map<String, dynamic>.from(firstRaw);
            final newestId = (newest['id'] ?? '').toString().trim();
            final seenId = prefs.getString(_desktopSeenInboxIdKey);
            if (newestId.isNotEmpty) {
              if (seenId == null || seenId.isEmpty) {
                await prefs.setString(_desktopSeenInboxIdKey, newestId);
              } else if (seenId != newestId) {
                await prefs.setString(_desktopSeenInboxIdKey, newestId);
                if (newest['read'] != true) {
                  newEvents++;
                  await _showDesktopNotification(
                    title: (newest['title'] ?? 'نشر اسب').toString(),
                    body: (newest['body'] ?? '').toString(),
                    link: (newest['link'] ?? '/').toString(),
                  );
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    if (newEvents > 0 && !_isAppForeground) {
      final current = prefs.getInt(_desktopUnreadBadgeKey) ?? _unreadBadgeCount;
      await setAppBadge(current + newEvents);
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
        data: {
          'fcm_token': token,
          'silent': true,
          'platform': InstallTelemetryService.platformKind(),
        },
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
    if (isDesktopNative) {
      final enabled = await _isDesktopNotificationsEnabled();
      final cached = await loadCachedPrefs();
      final client = supabase;
      final user = client?.auth.currentUser;
      if (client == null || user == null) {
        final next = cached.copyWith(enabled: enabled);
        await _saveCachedView(next);
        return next;
      }
      try {
        final row = await client
            .from('push_prefs')
            .select('notify_new_works, notify_comments, notify_news, notify_preorder')
            .eq('user_id', user.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 4));
        final next = NotificationPrefs(
          enabled: enabled,
          newWorks: row?['notify_new_works'] != false,
          comments: row?['notify_comments'] != false,
          news: row?['notify_news'] != false,
          preorder: row?['notify_preorder'] != false,
        );
        await _saveCachedView(next);
        return next;
      } catch (_) {
        final next = cached.copyWith(enabled: enabled);
        await _saveCachedView(next);
        return next;
      }
    }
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

    if (isDesktopNative) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_desktopEnabledKey, true);
        await prefs.setBool(_userOptedOutKey, false);
        await prefs.setBool(_firstRunPromptKey, true);
      } catch (_) {}
      await _saveCachedView(base.copyWith(enabled: true));
      unawaited(_syncNativeNotificationsEnabled(true));
      _startDesktopPoller();
      return const PushActionResult(
        ok: true,
        message: 'از این پس اعلان‌های اسب را دریافت می‌کنید.',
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
      await api.postApi(
        '/push/subscribe',
        data: {
          'fcm_token': token,
          'platform': InstallTelemetryService.platformKind(),
        },
      );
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
    if (isDesktopNative) {
      _stopDesktopPoller();
      await clearAppBadge();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_desktopEnabledKey, false);
        if (!silent) {
          await prefs.setBool(_userOptedOutKey, true);
        }
      } catch (_) {}
      await _saveCachedView(base.copyWith(enabled: false));
      unawaited(_syncNativeNotificationsEnabled(false));
      return const PushActionResult(
        ok: true,
        message: 'اعلان‌ها غیرفعال شدند.',
      );
    }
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
    if (isDesktopNative) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool(_userOptedOutKey) == true) return null;
        await prefs.setBool(_desktopEnabledKey, true);
        final cached = await loadCachedPrefs();
        await _saveCachedView(cached.copyWith(enabled: true));
        _startDesktopPoller();
      } catch (_) {}
      return null;
    }
    if (!_hasSignedInUser) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_userOptedOutKey) == true) return null;
      final cached = await loadCachedPrefs();
      if (await hasPermission()) {
        if (cached.enabled) {
          _prefsNotifier.value = cached;
          if (prefs.getBool('asb_push_plat_tagged_v1') != true) {
            final existingToken = await getFcmToken();
            if (existingToken != null && existingToken.isNotEmpty) {
              try {
                await api.postApi(
                  '/push/subscribe',
                  data: {
                    'fcm_token': existingToken,
                    'silent': true,
                    'platform': InstallTelemetryService.platformKind(),
                  },
                );
                await prefs.setBool('asb_push_plat_tagged_v1', true);
              } catch (_) {}
            }
          }
          return null;
        }
        final token = await getFcmToken();
        if (token == null || token.isEmpty) return null;
        await api.postApi(
          '/push/subscribe',
          data: {
            'fcm_token': token,
            'platform': InstallTelemetryService.platformKind(),
          },
        );
        await prefs.setBool('asb_push_plat_tagged_v1', true);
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
