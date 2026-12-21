import '../utils/json_parse.dart';

enum AttachmentTypeFilter {
  all('全部'),
  image('图片'),
  video('视频'),
  audio('音频'),
  document('文档'),
  other('其他');

  const AttachmentTypeFilter(this.label);
  final String label;
}

enum AttachmentSort {
  newest('上传时间：最新', 'metadata.creationTimestamp,desc'),
  oldest('上传时间：最早', 'metadata.creationTimestamp,asc'),
  largest('文件大小：从大到小', null),
  smallest('文件大小：从小到大', null),
  nameAsc('名称：A → Z', null),
  nameDesc('名称：Z → A', null);

  const AttachmentSort(this.label, this.serverSort);
  final String label;
  final String? serverSort;
}

class AttachmentQuery {
  const AttachmentQuery({
    this.keyword = '',
    this.policyName,
    this.groupName,
    this.ungroupedOnly = false,
    this.type = AttachmentTypeFilter.all,
    this.sort = AttachmentSort.newest,
    this.page = 1,
    this.size = 20,
  }) : assert(!(ungroupedOnly && groupName != null));

  static const Object _unset = Object();

  final String keyword;
  final String? policyName;
  final String? groupName;
  final bool ungroupedOnly;
  final AttachmentTypeFilter type;
  final AttachmentSort sort;
  final int page;
  final int size;

  /// Halo 2.28's attachment search does not accept `policy` or `group`; when a
  /// concrete policy/group, "other" type, or local-only sort is selected we
  /// scan the complete result set and filter/sort/paginate locally.
  bool get requiresLocalScan =>
      policyName != null ||
      groupName != null ||
      type == AttachmentTypeFilter.other ||
      (sort != AttachmentSort.newest && sort != AttachmentSort.oldest);

  int get enabledFilterCount =>
      (policyName != null ? 1 : 0) +
      ((groupName != null || ungroupedOnly) ? 1 : 0) +
      (type != AttachmentTypeFilter.all ? 1 : 0) +
      (sort != AttachmentSort.newest ? 1 : 0);

  bool get hasAdvancedFilters => enabledFilterCount > 0;

  AttachmentQuery toServerQuery({int? page, int? size}) {
    return AttachmentQuery(
      keyword: keyword,
      ungroupedOnly: groupName == null && ungroupedOnly,
      type: type == AttachmentTypeFilter.other
          ? AttachmentTypeFilter.all
          : type,
      sort: sort == AttachmentSort.newest || sort == AttachmentSort.oldest
          ? sort
          : AttachmentSort.newest,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }

  AttachmentQuery copyWith({
    String? keyword,
    Object? policyName = _unset,
    Object? groupName = _unset,
    bool? ungroupedOnly,
    AttachmentTypeFilter? type,
    AttachmentSort? sort,
    int? page,
    int? size,
  }) {
    final nextPolicy = identical(policyName, _unset)
        ? this.policyName
        : policyName as String?;
    final nextGroup = identical(groupName, _unset)
        ? this.groupName
        : groupName as String?;
    return AttachmentQuery(
      keyword: keyword ?? this.keyword,
      policyName: nextPolicy,
      groupName: nextGroup,
      ungroupedOnly: nextGroup != null
          ? false
          : (ungroupedOnly ?? this.ungroupedOnly),
      type: type ?? this.type,
      sort: sort ?? this.sort,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }
}

class HaloAttachmentPolicy {
  const HaloAttachmentPolicy({required this.name, required this.displayName});

  final String name;
  final String displayName;

  factory HaloAttachmentPolicy.fromJson(Map<String, dynamic> json) {
    final name = jsonString(jsonMap(json['metadata'])['name']) ?? '';
    final spec = jsonMap(json['spec']);
    return HaloAttachmentPolicy(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
    );
  }
}

class HaloAttachmentGroup {
  const HaloAttachmentGroup({
    required this.name,
    required this.displayName,
    this.createdAt,
  });

  final String name;
  final String displayName;
  final DateTime? createdAt;

  factory HaloAttachmentGroup.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final name = jsonString(metadata['name']) ?? '';
    final spec = jsonMap(json['spec']);
    return HaloAttachmentGroup(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      createdAt: jsonDate(metadata['creationTimestamp']),
    );
  }
}

class HaloAttachment {
  const HaloAttachment({
    required this.name,
    required this.displayName,
    required this.mediaType,
    required this.size,
    this.policyName,
    this.groupName,
    this.permalink,
    this.thumbnails = const {},
    this.createdAt,
    this.ownerName,
    this.tags = const [],
  });

  final String name;
  final String displayName;
  final String mediaType;
  final int size;
  final String? policyName;
  final String? groupName;
  final String? permalink;
  final Map<String, String> thumbnails;
  final DateTime? createdAt;
  final String? ownerName;
  final List<String> tags;

  bool get isImage => mediaType.toLowerCase().startsWith('image/');
  bool get isVideo => mediaType.toLowerCase().startsWith('video/');
  bool get isAudio => mediaType.toLowerCase().startsWith('audio/');
  bool get isDocument => mediaType.toLowerCase().startsWith('application/');

  String get typeLabel {
    if (isImage) return '图片';
    if (isVideo) return '视频';
    if (isAudio) return '音频';
    if (mediaType.toLowerCase() == 'application/pdf') return 'PDF';
    if (isDocument) return '文档';
    return '文件';
  }

  String get extension {
    final dot = displayName.lastIndexOf('.');
    if (dot >= 0 && dot < displayName.length - 1) {
      return displayName.substring(dot + 1).toUpperCase();
    }
    final slash = mediaType.indexOf('/');
    if (slash >= 0 && slash < mediaType.length - 1) {
      return mediaType.substring(slash + 1).toUpperCase();
    }
    return 'FILE';
  }

  /// Prefers a compact thumbnail when Halo provides several sizes.
  String? get bestThumbnail {
    if (thumbnails.isEmpty) return null;
    const preferred = ['s', 'small', 'thumbnail', 'm', 'medium', 'l', 'large'];
    final lowerKeys = <String, String>{
      for (final entry in thumbnails.entries)
        entry.key.toLowerCase(): entry.value,
    };
    for (final key in preferred) {
      final value = lowerKeys[key];
      if (value != null && value.trim().isNotEmpty) return value;
    }
    for (final value in thumbnails.values) {
      if (value.trim().isNotEmpty) return value;
    }
    return null;
  }

  HaloAttachment copyWith({
    String? displayName,
    Object? groupName = _unset,
    String? permalink,
    Map<String, String>? thumbnails,
  }) {
    return HaloAttachment(
      name: name,
      displayName: displayName ?? this.displayName,
      mediaType: mediaType,
      size: size,
      policyName: policyName,
      groupName: identical(groupName, _unset)
          ? this.groupName
          : groupName as String?,
      permalink: permalink ?? this.permalink,
      thumbnails: thumbnails ?? this.thumbnails,
      createdAt: createdAt,
      ownerName: ownerName,
      tags: tags,
    );
  }

  static const Object _unset = Object();

  factory HaloAttachment.fromJson(Map<String, dynamic> json) {
    final data = json['attachment'] is Map ? jsonMap(json['attachment']) : json;
    final metadata = jsonMap(data['metadata']);
    final spec = jsonMap(data['spec']);
    final status = jsonMap(data['status']);
    final thumbnailMap = jsonMap(status['thumbnails']);
    return HaloAttachment(
      name: jsonString(metadata['name']) ?? '',
      displayName:
          jsonString(spec['displayName']) ??
          jsonString(metadata['name']) ??
          '未命名附件',
      mediaType: jsonString(spec['mediaType']) ?? 'application/octet-stream',
      size: jsonInt(spec['size']) ?? 0,
      policyName: jsonString(spec['policyName']),
      groupName: jsonString(spec['groupName']),
      permalink: jsonString(status['permalink']),
      thumbnails: {
        for (final entry in thumbnailMap.entries)
          if (entry.value?.toString().trim().isNotEmpty == true)
            entry.key: entry.value.toString(),
      },
      createdAt: jsonDate(metadata['creationTimestamp']),
      ownerName: jsonString(spec['ownerName']),
      tags: (spec['tags'] is List)
          ? (spec['tags'] as List)
                .map((item) => item?.toString() ?? '')
                .where((item) => item.isNotEmpty)
                .toList(growable: false)
          : const [],
    );
  }
}

class HaloAttachmentPage {
  const HaloAttachmentPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloAttachment> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloAttachmentPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 20,
  }) {
    final items = jsonMapList(json['items'])
        .map(HaloAttachment.fromJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final total = jsonInt(json['total']) ?? items.length;
    final hasNext = json['hasNext'] is bool
        ? json['hasNext'] == true
        : requestedPage * requestedSize < total;
    return HaloAttachmentPage(
      items: items,
      total: total,
      page: requestedPage,
      size: requestedSize,
      hasNext: hasNext,
    );
  }
}
