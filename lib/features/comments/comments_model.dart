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

  bool get isCreatorReply => role != null && role!.isNotEmpty;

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
