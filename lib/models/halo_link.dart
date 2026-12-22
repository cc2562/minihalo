import '../utils/json_parse.dart';

class HaloLink {
  const HaloLink({
    required this.name,
    required this.displayName,
    required this.url,
    this.logo = '',
    this.description = '',
    this.priority = 0,
    this.groupName,
    this.createdAt,
  });

  final String name;
  final String displayName;
  final String url;
  final String logo;
  final String description;
  final int priority;
  final String? groupName;
  final DateTime? createdAt;

  bool get hasLogo => logo.trim().isNotEmpty;

  String get hostLabel {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return url;
  }

  factory HaloLink.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloLink(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      url: jsonString(spec['url']) ?? '',
      logo: jsonString(spec['logo']) ?? '',
      description: jsonString(spec['description']) ?? '',
      priority: jsonInt(spec['priority']) ?? 0,
      groupName: jsonString(spec['groupName']),
      createdAt: jsonDate(metadata['creationTimestamp']),
    );
  }
}

class HaloLinkGroup {
  const HaloLinkGroup({
    required this.name,
    required this.displayName,
    this.priority = 0,
    this.createdAt,
  });

  final String name;
  final String displayName;
  final int priority;
  final DateTime? createdAt;

  factory HaloLinkGroup.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloLinkGroup(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      priority: jsonInt(spec['priority']) ?? 0,
      createdAt: jsonDate(metadata['creationTimestamp']),
    );
  }
}

class HaloLinkDraft {
  const HaloLinkDraft({
    required this.displayName,
    required this.url,
    this.logo = '',
    this.description = '',
    this.priority = 0,
    this.groupName,
  });

  final String displayName;
  final String url;
  final String logo;
  final String description;
  final int priority;
  final String? groupName;

  static String? validateUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '请输入站点链接';
    final uri = Uri.tryParse(value);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return '请输入以 http:// 或 https:// 开头的有效链接';
    }
    return null;
  }

  Map<String, dynamic> toSpec() => {
    'displayName': displayName.trim(),
    'url': url.trim(),
    'logo': logo.trim(),
    'description': description.trim(),
    'priority': priority,
    if (groupName != null && groupName!.trim().isNotEmpty)
      'groupName': groupName!.trim(),
  };

  Map<String, dynamic> toCreatePayload() => {
    'apiVersion': 'core.halo.run/v1alpha1',
    'kind': 'Link',
    'metadata': {'generateName': 'link-'},
    'spec': toSpec(),
  };
}

class HaloLinkApplication {
  const HaloLinkApplication({
    required this.name,
    required this.displayName,
    required this.url,
    this.logo = '',
    this.description = '',
    this.email = '',
    this.backlink = '',
    this.status = 'PENDING',
    this.originType = 'FORM',
    this.createdAt,
  });

  final String name;
  final String displayName;
  final String url;
  final String logo;
  final String description;
  final String email;
  final String backlink;
  final String status;
  final String originType;
  final DateTime? createdAt;

  bool get isPending =>
      status == 'PENDING' || status == 'APPROVING';

  String get statusLabel => switch (status) {
    'PENDING' => '待通过',
    'APPROVING' => '审核中',
    'APPROVED' => '已通过',
    'REJECTED' => '已拒绝',
    _ => status.isEmpty ? '待通过' : status,
  };

  String get originLabel => originType == 'COMMENT' ? '评论识别' : '表单申请';

  String get hostLabel {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) return uri.host;
    return url;
  }

  factory HaloLinkApplication.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final origin = jsonMap(spec['origin']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloLinkApplication(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      url: jsonString(spec['url']) ?? '',
      logo: jsonString(spec['logo']) ?? '',
      description: jsonString(spec['description']) ?? '',
      email: jsonString(spec['email']) ?? '',
      backlink: jsonString(spec['backlink']) ?? '',
      status: (jsonString(spec['status']) ?? 'PENDING').toUpperCase(),
      originType: (jsonString(origin['type']) ?? 'FORM').toUpperCase(),
      createdAt: jsonDate(metadata['creationTimestamp']),
    );
  }
}

class HaloLinkApplicationPage {
  const HaloLinkApplicationPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloLinkApplication> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloLinkApplicationPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 20,
  }) {
    final items = jsonMapList(json['items'])
        .map(HaloLinkApplication.fromJson)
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
    return HaloLinkApplicationPage(
      items: items,
      total: total,
      page: page,
      size: size,
      hasNext: hasNext,
    );
  }
}

class LinkQuery {
  const LinkQuery({
    this.keyword = '',
    this.groupName,
    this.page = 1,
    this.size = 20,
  });

  final String keyword;
  final String? groupName;
  final int page;
  final int size;

  bool get hasFilters =>
      keyword.trim().isNotEmpty || (groupName?.trim().isNotEmpty ?? false);

  LinkQuery copyWith({
    String? keyword,
    Object? groupName = _unset,
    int? page,
    int? size,
  }) {
    return LinkQuery(
      keyword: keyword ?? this.keyword,
      groupName: identical(groupName, _unset)
          ? this.groupName
          : groupName as String?,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }

  static const Object _unset = Object();
}

class HaloLinkPage {
  const HaloLinkPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloLink> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;
}
