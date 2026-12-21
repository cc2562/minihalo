import '../utils/json_parse.dart';

class HaloCommentSummary {
  const HaloCommentSummary({
    required this.name,
    required this.authorName,
    required this.content,
    this.authorAvatar,
    this.subjectTitle,
    this.createdAt,
    this.permalink,
    this.approved = false,
    this.hidden = false,
  });

  final String name;
  final String authorName;
  final String? authorAvatar;
  final String content;
  final String? subjectTitle;
  final DateTime? createdAt;
  final String? permalink;
  final bool approved;
  final bool hidden;

  String get statusLabel {
    if (hidden) return '已隐藏';
    return approved ? '已通过' : '待审核';
  }

  factory HaloCommentSummary.fromJson(Map<String, dynamic> json) {
    final comment = jsonMap(json['comment'] ?? json);
    final metadata = jsonMap(comment['metadata']);
    final spec = jsonMap(comment['spec']);
    final status = jsonMap(comment['status']);
    final owner = jsonMap(json['owner']);
    final specOwner = jsonMap(spec['owner']);
    final annotations = jsonMap(
      owner['annotations'] ?? specOwner['annotations'],
    );
    final subject = jsonMap(json['subject']);
    final subjectSpec = jsonMap(subject['spec']);

    final raw = jsonString(spec['raw']);
    final rendered = jsonString(spec['content']);
    final content = stripHtml(raw ?? rendered ?? '');
    final createdAt =
        jsonDate(spec['creationTime']) ??
        jsonDate(metadata['creationTimestamp']);
    final avatar = jsonString(
      annotations['avatar'] ?? annotations['avatarUrl'],
    );

    return HaloCommentSummary(
      name: jsonString(metadata['name']) ?? '',
      authorName:
          jsonString(owner['displayName']) ??
          jsonString(specOwner['displayName']) ??
          '访客',
      authorAvatar: avatar,
      content: content.isEmpty ? '（空评论）' : content,
      subjectTitle:
          jsonString(subjectSpec['title']) ??
          jsonString(subject['title']) ??
          jsonString(jsonMap(subject['metadata'])['name']),
      createdAt: createdAt,
      permalink: jsonString(json['permalink']),
      approved: jsonBool(spec['approved']),
      hidden: jsonBool(spec['hidden']) || jsonBool(status['hidden']),
    );
  }
}
