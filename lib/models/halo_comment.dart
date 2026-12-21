import '../utils/json_parse.dart';

enum CommentStatusFilter {
  all('全部'),
  pending('待审核'),
  approved('已通过'),
  hidden('已隐藏');

  const CommentStatusFilter(this.label);
  final String label;
}

class CommentQuery {
  const CommentQuery({
    this.keyword = '',
    this.status = CommentStatusFilter.all,
    this.page = 1,
    this.size = 20,
  });

  final String keyword;
  final CommentStatusFilter status;
  final int page;
  final int size;

  /// Halo 2.28 has no `hidden` list query; hidden comments are filtered from a
  /// complete scan. Other states use the server-side `approved` filter.
  bool get requiresLocalScan => status == CommentStatusFilter.hidden;

  CommentQuery copyWith({
    String? keyword,
    CommentStatusFilter? status,
    int? page,
    int? size,
  }) {
    return CommentQuery(
      keyword: keyword ?? this.keyword,
      status: status ?? this.status,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }
}

class HaloComment {
  const HaloComment({
    required this.name,
    required this.authorName,
    required this.content,
    this.raw = '',
    this.authorAvatar,
    this.authorEmail,
    this.authorWebsite,
    this.subjectTitle,
    this.subjectName,
    this.subjectKind,
    this.createdAt,
    this.permalink,
    this.approved = false,
    this.hidden = false,
    this.replyCount = 0,
    this.pendingReplyCount = 0,
    this.top = false,
    this.priority = 0,
  });

  final String name;
  final String authorName;
  final String? authorAvatar;
  final String? authorEmail;
  final String? authorWebsite;
  final String content;
  final String raw;
  final String? subjectTitle;
  final String? subjectName;
  final String? subjectKind;
  final DateTime? createdAt;
  final String? permalink;
  final bool approved;
  final bool hidden;
  final int replyCount;
  final int pendingReplyCount;
  final bool top;
  final int priority;

  String get statusLabel {
    if (hidden) return '已隐藏';
    return approved ? '已通过' : '待审核';
  }

  bool get needsReview => !approved || pendingReplyCount > 0;

  HaloComment copyWith({
    bool? approved,
    bool? hidden,
    int? replyCount,
    int? pendingReplyCount,
    String? subjectTitle,
    String? permalink,
  }) {
    return HaloComment(
      name: name,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorEmail: authorEmail,
      authorWebsite: authorWebsite,
      content: content,
      raw: raw,
      subjectTitle: subjectTitle ?? this.subjectTitle,
      subjectName: subjectName,
      subjectKind: subjectKind,
      createdAt: createdAt,
      permalink: permalink ?? this.permalink,
      approved: approved ?? this.approved,
      hidden: hidden ?? this.hidden,
      replyCount: replyCount ?? this.replyCount,
      pendingReplyCount: pendingReplyCount ?? this.pendingReplyCount,
      top: top,
      priority: priority,
    );
  }

  factory HaloComment.fromListedJson(Map<String, dynamic> json) {
    final comment = json['comment'] is Map ? jsonMap(json['comment']) : json;
    final metadata = jsonMap(comment['metadata']);
    final spec = jsonMap(comment['spec']);
    final status = jsonMap(comment['status']);
    final owner = jsonMap(json['owner']);
    final specOwner = jsonMap(spec['owner']);
    final annotations = jsonMap(specOwner['annotations']);
    final subject = jsonMap(json['subject']);
    final subjectSpec = jsonMap(subject['spec']);
    final subjectRef = jsonMap(spec['subjectRef']);

    final rawText = jsonString(spec['raw']) ?? '';
    final rendered = jsonString(spec['content']) ?? '';
    final plain = stripHtml(rawText.isNotEmpty ? rawText : rendered);

    String? pickString(List<Object?> values) {
      for (final value in values) {
        final parsed = jsonString(value);
        if (parsed != null) return parsed;
      }
      return null;
    }

    final ownerName = pickString([specOwner['name']]);
    final emailFromOwner =
        jsonString(specOwner['kind'])?.toLowerCase() == 'email'
        ? ownerName
        : null;

    return HaloComment(
      name: jsonString(metadata['name']) ?? '',
      authorName:
          pickString([
            owner['displayName'],
            annotations['displayName'],
            specOwner['displayName'],
          ]) ??
          '访客',
      authorAvatar: pickString([
        owner['avatar'],
        annotations['avatar'],
        annotations['avatarUrl'],
      ]),
      authorEmail: pickString([
        owner['email'],
        annotations['email'],
        emailFromOwner,
      ]),
      authorWebsite: pickString([annotations['website'], annotations['url']]),
      content: plain.isEmpty ? '（空评论）' : plain,
      raw: rawText,
      subjectTitle: pickString([
        subjectSpec['title'],
        subject['title'],
        subject['displayName'],
        jsonMap(subject['metadata'])['name'],
        subjectRef['name'],
      ]),
      subjectName: jsonString(subjectRef['name']),
      subjectKind: jsonString(subjectRef['kind']),
      createdAt:
          jsonDate(spec['creationTime']) ??
          jsonDate(metadata['creationTimestamp']),
      permalink: jsonString(json['permalink']),
      approved: jsonBool(spec['approved']),
      hidden: jsonBool(spec['hidden']) || jsonBool(status['hidden']),
      replyCount: jsonInt(status['replyCount']) ?? 0,
      pendingReplyCount: jsonInt(status['pendingReplyCount']) ?? 0,
      top: jsonBool(spec['top']),
      priority: jsonInt(spec['priority']) ?? 0,
    );
  }
}

class HaloReply {
  const HaloReply({
    required this.name,
    required this.authorName,
    required this.content,
    this.raw = '',
    this.authorAvatar,
    this.authorEmail,
    this.authorWebsite,
    this.createdAt,
    this.permalink,
    this.approved = false,
    this.hidden = false,
    this.quoteReply,
  });

  final String name;
  final String authorName;
  final String? authorAvatar;
  final String? authorEmail;
  final String? authorWebsite;
  final String content;
  final String raw;
  final DateTime? createdAt;
  final String? permalink;
  final bool approved;
  final bool hidden;
  final String? quoteReply;

  String get statusLabel {
    if (hidden) return '已隐藏';
    return approved ? '已通过' : '待审核';
  }

  HaloReply copyWith({bool? approved, bool? hidden}) {
    return HaloReply(
      name: name,
      authorName: authorName,
      authorAvatar: authorAvatar,
      authorEmail: authorEmail,
      authorWebsite: authorWebsite,
      content: content,
      raw: raw,
      createdAt: createdAt,
      permalink: permalink,
      approved: approved ?? this.approved,
      hidden: hidden ?? this.hidden,
      quoteReply: quoteReply,
    );
  }

  factory HaloReply.fromListedJson(Map<String, dynamic> json) {
    final reply = json['reply'] is Map ? jsonMap(json['reply']) : json;
    final metadata = jsonMap(reply['metadata']);
    final spec = jsonMap(reply['spec']);
    final status = jsonMap(reply['status']);
    final owner = jsonMap(json['owner']);
    final specOwner = jsonMap(spec['owner']);
    final annotations = jsonMap(specOwner['annotations']);

    String? pickString(List<Object?> values) {
      for (final value in values) {
        final parsed = jsonString(value);
        if (parsed != null) return parsed;
      }
      return null;
    }

    final rawText = jsonString(spec['raw']) ?? '';
    final rendered = jsonString(spec['content']) ?? '';
    final plain = stripHtml(rawText.isNotEmpty ? rawText : rendered);
    final ownerName = pickString([specOwner['name']]);
    final emailFromOwner =
        jsonString(specOwner['kind'])?.toLowerCase() == 'email'
        ? ownerName
        : null;

    return HaloReply(
      name: jsonString(metadata['name']) ?? '',
      authorName:
          pickString([
            owner['displayName'],
            annotations['displayName'],
            specOwner['displayName'],
          ]) ??
          '访客',
      authorAvatar: pickString([
        owner['avatar'],
        annotations['avatar'],
        annotations['avatarUrl'],
      ]),
      authorEmail: pickString([
        owner['email'],
        annotations['email'],
        emailFromOwner,
      ]),
      authorWebsite: pickString([annotations['website'], annotations['url']]),
      content: plain.isEmpty ? '（空回复）' : plain,
      raw: rawText,
      createdAt:
          jsonDate(spec['creationTime']) ??
          jsonDate(metadata['creationTimestamp']),
      permalink: jsonString(json['permalink']),
      approved: jsonBool(spec['approved']),
      hidden: jsonBool(spec['hidden']) || jsonBool(status['hidden']),
      quoteReply: jsonString(spec['quoteReply']),
    );
  }
}

class HaloCommentPage {
  const HaloCommentPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloComment> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloCommentPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 20,
  }) {
    final items = jsonMapList(json['items'])
        .map(HaloComment.fromListedJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final total = jsonInt(json['total']) ?? items.length;
    final page = jsonInt(json['page']) ?? requestedPage;
    final size = jsonInt(json['size']) ?? requestedSize;
    final hasNext = json['hasNext'] is bool
        ? json['hasNext'] == true
        : requestedPage * requestedSize < total;
    return HaloCommentPage(
      items: items,
      total: total,
      page: page,
      size: size,
      hasNext: hasNext,
    );
  }
}

class HaloReplyPage {
  const HaloReplyPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloReply> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloReplyPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 50,
  }) {
    final items = jsonMapList(json['items'])
        .map(HaloReply.fromListedJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final total = jsonInt(json['total']) ?? items.length;
    final hasNext = json['hasNext'] is bool
        ? json['hasNext'] == true
        : requestedPage * requestedSize < total;
    return HaloReplyPage(
      items: items,
      total: total,
      page: requestedPage,
      size: requestedSize,
      hasNext: hasNext,
    );
  }
}
