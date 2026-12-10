/// Persian role labels matching `ROLE_META` and `CHIP_ROLE_WORD` in
/// `asbpub/js/src/09-interactive-comments-system.js:30-41`.
class AsbCommentRoleCopy {
  const AsbCommentRoleCopy({
    required this.headerLabel,
    required this.replyTarget,
    required this.chipLabel,
  });

  final String headerLabel;
  final String replyTarget;
  final String chipLabel;

  static const admin = AsbCommentRoleCopy(
    headerLabel: 'پاسخ نشر اسب',
    replyTarget: 'نشر اسب',
    chipLabel: 'نشر اسب پاسخ داده',
  );

  static const author = AsbCommentRoleCopy(
    headerLabel: 'پاسخ نویسنده‌ی اثر',
    replyTarget: 'نویسنده‌ی اثر',
    chipLabel: 'نویسنده پاسخ داده',
  );

  static const translator = AsbCommentRoleCopy(
    headerLabel: 'پاسخ مترجم اثر',
    replyTarget: 'مترجم اثر',
    chipLabel: 'مترجم پاسخ داده',
  );

  static const editor = AsbCommentRoleCopy(
    headerLabel: 'پاسخ ویراستار اثر',
    replyTarget: 'ویراستار اثر',
    chipLabel: 'ویراستار پاسخ داده',
  );

  static AsbCommentRoleCopy? fromRawRole(String? rawRole) {
    final key = (rawRole ?? '').trim().toLowerCase();
    return switch (key) {
      'admin' || 'مدیر' => admin,
      'author' || 'نویسنده' => author,
      'translator' || 'مترجم' => translator,
      'editor' || 'ویراستار' => editor,
      _ => null,
    };
  }
}

class WorkComment {
  const WorkComment({
    required this.id,
    required this.url,
    required this.name,
    required this.text,
    required this.date,
    required this.timestamp,
    this.parentId,
    this.likes = 0,
    this.role,
  });

  final String id;
  final String url;
  final String name;
  final String text;
  final String date;
  final int timestamp;
  final String? parentId;
  final int likes;
  final String? role;

  AsbCommentRoleCopy? get roleCopy => AsbCommentRoleCopy.fromRawRole(role);

  bool get isCreatorReply => role != null && role!.trim().isNotEmpty;

  /// Comment card heading: official role label (e.g. `پاسخ مترجم اثر`) for
  /// staff/creator replies, reader display name otherwise. Never leaks raw English role keys.
  String get displayAuthorLabel => roleCopy?.headerLabel ?? name;

  /// Quoted-parent / reply-to name (e.g. `مترجم اثر`) for staff/creator replies.
  String get displayTargetName => roleCopy?.replyTarget ?? name;

  WorkComment copyWith({int? likes}) => WorkComment(
        id: id,
        url: url,
        name: name,
        text: text,
        date: date,
        timestamp: timestamp,
        parentId: parentId,
        likes: likes ?? this.likes,
        role: role,
      );

  factory WorkComment.fromJson(Map<String, dynamic> json) {
    return WorkComment(
      id: (json['id'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      name: (json['name'] ?? 'خواننده‌ی نشر اسب').toString(),
      text: (json['text'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      timestamp: json['timestamp'] is num
          ? (json['timestamp'] as num).round()
          : 0,
      parentId: json['parentId']?.toString(),
      likes: json['likes'] is num ? (json['likes'] as num).round() : 0,
      role: json['role']?.toString(),
    );
  }
}

class WorkEngagementStats {
  const WorkEngagementStats({
    this.views = 0,
    this.likes = 0,
    this.isLiked = false,
  });

  final int views;
  final int likes;
  final bool isLiked;

  WorkEngagementStats copyWith({int? views, int? likes, bool? isLiked}) {
    return WorkEngagementStats(
      views: views ?? this.views,
      likes: likes ?? this.likes,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}
