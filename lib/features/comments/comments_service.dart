import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/api_client.dart';
import '../../core/providers/core_providers.dart';
import 'comments_model.dart';

const _visitorIdKey = 'asb_visitor_id';
const _likedWorksKey = 'asb_liked_works';
const _likedCommentsKey = 'asb_liked_comments';

class EngagementService {
  EngagementService(this._api);

  final AsbApiClient _api;

  Future<String> _visitorId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getString(_visitorIdKey);
      if (existing != null && existing.isNotEmpty) return existing;
      final generated = 'app_${DateTime.now().microsecondsSinceEpoch}';
      await prefs.setString(_visitorIdKey, generated);
      return generated;
    } catch (_) {
      return 'app_session';
    }
  }

  Future<bool> isWorkLikedLocally(String workKey) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_likedWorksKey) ?? const [];
      return list.contains(workKey);
    } catch (_) {
      return false;
    }
  }

  Future<void> _setWorkLikedLocally(String workKey, bool liked) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(prefs.getStringList(_likedWorksKey) ?? []);
      if (liked && !list.contains(workKey)) {
        list.add(workKey);
      } else if (!liked) {
        list.remove(workKey);
      }
      await prefs.setStringList(_likedWorksKey, list);
    } catch (_) {}
  }

  Future<Set<String>> loadLikedComments() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_likedCommentsKey) ?? const []).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> setCommentLikedLocally(String commentId, bool liked) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = List<String>.from(prefs.getStringList(_likedCommentsKey) ?? []);
      if (liked && !list.contains(commentId)) {
        list.add(commentId);
      } else if (!liked) {
        list.remove(commentId);
      }
      await prefs.setStringList(_likedCommentsKey, list);
    } catch (_) {}
  }

  Future<WorkEngagementStats> recordView(String workKey) async {
    final visitorId = await _visitorId();
    final liked = await isWorkLikedLocally(workKey);
    final res = await _api.postApi(
      '/view',
      data: {'url': workKey, 'visitorId': visitorId},
    );
    return WorkEngagementStats(
      views: res['views'] is num ? (res['views'] as num).round() : 0,
      likes: res['likes'] is num ? (res['likes'] as num).round() : 0,
      isLiked: liked,
    );
  }

  Future<WorkEngagementStats> toggleLike({
    required String workKey,
    required bool currentlyLiked,
  }) async {
    final visitorId = await _visitorId();
    final nextLiked = !currentlyLiked;
    final res = await _api.postApi(
      '/like',
      data: {
        'url': workKey,
        'action': nextLiked ? 'like' : 'unlike',
        'visitorId': visitorId,
      },
    );
    await _setWorkLikedLocally(workKey, nextLiked);
    return WorkEngagementStats(
      views: res['views'] is num ? (res['views'] as num).round() : 0,
      likes: res['likes'] is num ? (res['likes'] as num).round() : 0,
      isLiked: nextLiked,
    );
  }

  Future<List<WorkComment>> fetchComments(String workKey) async {
    final res = await _api.getApi(
      '/comments',
      queryParameters: {'url': workKey},
    );
    final raw = res['data'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(WorkComment.fromJson)
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> addComment({
    required String workKey,
    required String text,
    String? name,
    String? parentId,
  }) {
    return _api.postApi(
      '/comment/add',
      data: {
        'url': workKey,
        'text': text.trim(),
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
      },
    );
  }

  Future<int?> likeComment({
    required String workKey,
    required String commentId,
    required bool unlike,
  }) async {
    final visitorId = await _visitorId();
    final res = await _api.postApi(
      '/comment/like',
      data: {
        'url': workKey,
        'id': commentId,
        'action': unlike ? 'unlike' : 'like',
        'visitorId': visitorId,
      },
    );
    return res['likes'] is num ? (res['likes'] as num).round() : null;
  }
}

final engagementServiceProvider = Provider<EngagementService>((ref) {
  return EngagementService(ref.watch(apiClientProvider));
});
