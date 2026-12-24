import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_provider.dart';
import '../services/push_notification_service.dart';
import 'core_providers.dart';

class AsbInboxNotification {
  const AsbInboxNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.link,
    required this.code,
    required this.createdAt,
    required this.read,
  });

  final String id;
  final String kind;
  final String title;
  final String body;
  final String link;
  final String code;
  final String createdAt;
  final bool read;

  factory AsbInboxNotification.fromJson(Map<String, dynamic> json) {
    return AsbInboxNotification(
      id: (json['id'] ?? '').toString(),
      kind: (json['kind'] ?? 'news').toString(),
      title: (json['title'] ?? 'نشر اسب').toString(),
      body: (json['body'] ?? '').toString(),
      link: (json['link'] ?? '/').toString(),
      code: (json['code'] ?? '').toString(),
      createdAt: (json['createdAt'] ?? '').toString(),
      read: json['read'] == true,
    );
  }

  AsbInboxNotification copyWith({bool? read}) {
    return AsbInboxNotification(
      id: id,
      kind: kind,
      title: title,
      body: body,
      link: link,
      code: code,
      createdAt: createdAt,
      read: read ?? this.read,
    );
  }
}

class NotificationsInboxState {
  const NotificationsInboxState({
    this.items = const <AsbInboxNotification>[],
    this.unreadCount = 0,
    this.isLoading = false,
    this.hasLoaded = false,
  });

  final List<AsbInboxNotification> items;
  final int unreadCount;
  final bool isLoading;
  final bool hasLoaded;

  NotificationsInboxState copyWith({
    List<AsbInboxNotification>? items,
    int? unreadCount,
    bool? isLoading,
    bool? hasLoaded,
  }) {
    return NotificationsInboxState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      isLoading: isLoading ?? this.isLoading,
      hasLoaded: hasLoaded ?? this.hasLoaded,
    );
  }
}

class NotificationsInboxNotifier
    extends StateNotifier<NotificationsInboxState> {
  NotificationsInboxNotifier(this._ref) : super(const NotificationsInboxState());

  final Ref _ref;
  DateTime? _lastFetch;

  void reset() {
    _lastFetch = null;
    state = const NotificationsInboxState();
  }

  Future<void> refresh({bool force = false}) async {
    final auth = _ref.read(authProvider);
    if (!auth.isLoggedIn) {
      reset();
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inSeconds < 30) {
      return;
    }
    _lastFetch = now;
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    try {
      final res = await _ref.read(apiClientProvider).getApi('/notifications');
      if (!mounted) return;
      final rawItems = res['items'];
      final parsed = <AsbInboxNotification>[];
      if (rawItems is List) {
        for (final entry in rawItems) {
          if (entry is Map) {
            parsed.add(
              AsbInboxNotification.fromJson(Map<String, dynamic>.from(entry)),
            );
          }
        }
      }
      final unread = res['unreadCount'] is num
          ? (res['unreadCount'] as num).toInt()
          : parsed.where((e) => !e.read).length;
      state = NotificationsInboxState(
        items: parsed,
        unreadCount: unread < 0 ? 0 : unread,
        isLoading: false,
        hasLoaded: true,
      );
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isLoading: false, hasLoaded: true);
      }
    }
  }

  Future<void> markRead(String id) async {
    final idx = state.items.indexWhere((it) => it.id == id);
    if (idx == -1 || state.items[idx].read) return;
    final updated = List<AsbInboxNotification>.from(state.items);
    updated[idx] = updated[idx].copyWith(read: true);
    final nextUnread = updated.where((e) => !e.read).length;
    state = state.copyWith(items: updated, unreadCount: nextUnread);
    if (nextUnread == 0) {
      unawaited(_ref.read(pushNotificationServiceProvider).clearAppBadge());
    }
    try {
      await _ref
          .read(apiClientProvider)
          .postApi('/notifications/read', data: {'id': id});
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    if (state.unreadCount == 0 && state.items.every((e) => e.read)) return;
    final updated =
        state.items.map((e) => e.copyWith(read: true)).toList(growable: false);
    state = state.copyWith(items: updated, unreadCount: 0);
    unawaited(_ref.read(pushNotificationServiceProvider).clearAppBadge());
    try {
      await _ref
          .read(apiClientProvider)
          .postApi('/notifications/read', data: {'all': true});
    } catch (_) {}
  }
}

final notificationsInboxProvider = StateNotifierProvider<
    NotificationsInboxNotifier, NotificationsInboxState>((ref) {
  final notifier = NotificationsInboxNotifier(ref);
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  if (userId != null && userId.isNotEmpty) {
    unawaited(notifier.refresh(force: true));
  }
  return notifier;
});
