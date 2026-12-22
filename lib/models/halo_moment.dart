import '../utils/json_parse.dart';

class HaloMomentMedium {
  const HaloMomentMedium({
    required this.type,
    required this.url,
    this.mediaType = '',
    this.alt = '',
    this.caption = '',
  });

  final String type;
  final String url;
  final String mediaType;
  final String alt;
  final String caption;

  bool get isPhoto =>
      type.toUpperCase() == 'PHOTO' || mediaType.startsWith('image/');
  bool get isVideo =>
      type.toUpperCase() == 'VIDEO' || mediaType.startsWith('video/');
  bool get isAudio =>
      type.toUpperCase() == 'AUDIO' || mediaType.startsWith('audio/');

  factory HaloMomentMedium.fromJson(Map<String, dynamic> json) {
    final rawUrl = jsonString(json['url']) ?? jsonString(json['src']) ?? '';
    final rawType = jsonString(json['type']) ?? jsonString(json['mediaType']);
    final mediaType = (jsonString(json['mediaType']) ?? '').toLowerCase();
    final inferred = rawType?.toUpperCase() ?? '';
    final type = inferred == 'PHOTO' || inferred == 'VIDEO' || inferred == 'AUDIO'
        ? inferred
        : mediaType.startsWith('video/')
        ? 'VIDEO'
        : mediaType.startsWith('audio/')
        ? 'AUDIO'
        : 'PHOTO';
    return HaloMomentMedium(
      type: type,
      url: rawUrl,
      mediaType: mediaType,
      alt: jsonString(json['alt']) ?? '',
      caption: jsonString(json['caption']) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'url': url,
    if (mediaType.isNotEmpty) 'mediaType': mediaType,
    if (alt.isNotEmpty) 'alt': alt,
    if (caption.isNotEmpty) 'caption': caption,
  };

  static HaloMomentMedium? fromAttachment({
    required String permalink,
    required String mediaType,
    required String name,
  }) {
    final url = permalink.trim();
    if (url.isEmpty) return null;
    final lower = mediaType.toLowerCase();
    final type = lower.startsWith('video/')
        ? 'VIDEO'
        : lower.startsWith('audio/')
        ? 'AUDIO'
        : 'PHOTO';
    return HaloMomentMedium(
      type: type,
      url: url,
      mediaType: lower,
      alt: name,
    );
  }
}

class HaloMoment {
  const HaloMoment({
    required this.name,
    this.raw = '',
    this.html = '',
    this.media = const [],
    this.visible = 'PUBLIC',
    this.tags = const [],
    this.releaseTime,
    this.createdAt,
    this.authorName = '站长',
    this.authorAvatar,
    this.approved = true,
    this.commentCount,
    this.likeCount,
  });

  final String name;
  final String raw;
  final String html;
  final List<HaloMomentMedium> media;
  final String visible;
  final List<String> tags;
  final DateTime? releaseTime;
  final DateTime? createdAt;
  final String authorName;
  final String? authorAvatar;
  final bool approved;
  final int? commentCount;
  final int? likeCount;

  bool get isPublic => visible.toUpperCase() == 'PUBLIC';
  String get visibilityLabel => isPublic ? '公开' : '私有';

  String get plainContent {
    final preferred = html.trim().isNotEmpty ? html : raw;
    return stripHtml(preferred);
  }

  factory HaloMoment.fromJson(Map<String, dynamic> json) {
    final wrapped = json['moment'] is Map
        ? jsonMap(json['moment'])
        : json['spec'] is Map && json['metadata'] is Map
        ? json
        : jsonMap(json['moment'] ?? json);
    final metadata = jsonMap(wrapped['metadata']);
    final spec = jsonMap(wrapped['spec']);
    final content = jsonMap(spec['content']);
    final raw = jsonString(content['raw']) ?? jsonString(spec['raw']) ?? '';
    final html =
        jsonString(content['html']) ??
        jsonString(content['content']) ??
        jsonString(spec['html']) ??
        '';
    final mediaSource = content['medium'] is List
        ? content['medium']
        : spec['media'];
    final media = jsonMapList(mediaSource)
        .map(HaloMomentMedium.fromJson)
        .where((item) => item.url.isNotEmpty)
        .toList(growable: false);
    final tagsSource = spec['tags'] ?? wrapped['tags'];
    final tags = tagsSource is List
        ? tagsSource
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    final owner = jsonMap(json['owner']);
    final ownerSpec = jsonMap(owner['spec'] ?? owner);
    final stats = jsonMap(json['stats'] ?? wrapped['stats']);
    final annotations = jsonMap(metadata['annotations']);

    return HaloMoment(
      name: jsonString(metadata['name']) ?? '',
      raw: raw,
      html: html,
      media: media,
      visible: (jsonString(spec['visible']) ?? 'PUBLIC').toUpperCase(),
      tags: tags,
      releaseTime:
          jsonDate(spec['releaseTime']) ?? jsonDate(metadata['creationTimestamp']),
      createdAt:
          jsonDate(metadata['creationTimestamp']) ??
          jsonDate(annotations['moment.halo.run/created-at']),
      authorName:
          jsonString(ownerSpec['displayName']) ??
          jsonString(owner['displayName']) ??
          '站长',
      authorAvatar:
          jsonString(ownerSpec['avatar']) ?? jsonString(owner['avatar']),
      approved: spec['approved'] is bool ? spec['approved'] == true : true,
      commentCount: jsonInt(stats['totalComment'] ?? stats['approvedComment']),
      likeCount: jsonInt(stats['upvote'] ?? stats['likes']),
    );
  }
}

class MomentQuery {
  const MomentQuery({
    this.keyword = '',
    this.tag = '',
    this.visible = '',
    this.page = 1,
    this.size = 20,
  });

  final String keyword;
  final String tag;
  final String visible;
  final int page;
  final int size;

  bool get hasFilters =>
      keyword.trim().isNotEmpty ||
      tag.trim().isNotEmpty ||
      visible.trim().isNotEmpty;

  Map<String, dynamic> toQueryParameters() => {
    'page': page,
    'size': size,
    'sort': 'metadata.creationTimestamp,desc',
    if (keyword.trim().isNotEmpty) 'keyword': keyword.trim(),
    if (tag.trim().isNotEmpty) 'tag': tag.trim(),
    if (visible.trim().isNotEmpty) 'visible': visible.trim().toUpperCase(),
  };

  MomentQuery copyWith({
    String? keyword,
    String? tag,
    String? visible,
    int? page,
    int? size,
  }) {
    return MomentQuery(
      keyword: keyword ?? this.keyword,
      tag: tag ?? this.tag,
      visible: visible ?? this.visible,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }
}

class HaloMomentPage {
  const HaloMomentPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloMoment> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloMomentPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 20,
  }) {
    final items = jsonMapList(json['items'])
        .map(HaloMoment.fromJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final total = jsonInt(json['total']) ?? items.length;
    final page = jsonInt(json['page']) ?? requestedPage;
    final size = jsonInt(json['size']) ?? requestedSize;
    final explicitNext = json['hasNext'];
    final totalPages = jsonInt(json['totalPages']);
    final hasNext = explicitNext is bool
        ? explicitNext
        : totalPages != null
        ? page < totalPages
        : page * size < total;
    return HaloMomentPage(
      items: items,
      total: total,
      page: page,
      size: size,
      hasNext: hasNext,
    );
  }
}

class HaloMomentDraft {
  const HaloMomentDraft({
    required this.rawText,
    this.media = const [],
    this.visible = 'PUBLIC',
    this.tags = const [],
    this.releaseTime,
  });

  final String rawText;
  final List<HaloMomentMedium> media;
  final String visible;
  final List<String> tags;
  final DateTime? releaseTime;

  static String escapeHtml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  static String renderPlainTextHtml(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final paragraphs = normalized
        .split(RegExp(r'\n{2,}'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty);
    final rendered = paragraphs
        .map((part) => '<p>${escapeHtml(part).replaceAll('\n', '<br>')}</p>')
        .join();
    return rendered.isEmpty ? '<p></p>' : rendered;
  }

  Map<String, dynamic> toSpec() {
    final raw = rawText.trim();
    final html = renderPlainTextHtml(raw);
    return {
      'content': {
        'raw': html,
        'html': html,
        'medium': media
            .where((item) => item.url.trim().isNotEmpty)
            .map((item) => item.toJson())
            .toList(growable: false),
      },
      'visible': visible.toUpperCase() == 'PRIVATE' ? 'PRIVATE' : 'PUBLIC',
      'tags': tags
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty)
          .toSet()
          .toList(growable: false),
      if (releaseTime != null)
        'releaseTime': releaseTime!.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toCreatePayload() => {
    'apiVersion': 'moment.halo.run/v1alpha1',
    'kind': 'Moment',
    'metadata': {'generateName': 'moment-'},
    'spec': toSpec(),
  };
}
