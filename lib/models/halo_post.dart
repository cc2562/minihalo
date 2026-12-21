class HaloPostSummary {
  const HaloPostSummary({
    required this.name,
    required this.title,
    required this.slug,
    required this.published,
    required this.inProgress,
    this.headSnapshot,
    this.updateTime,
    this.permalink,
  });

  final String name;
  final String title;
  final String slug;
  final bool published;
  final bool inProgress;
  final String? headSnapshot;
  final DateTime? updateTime;
  final String? permalink;

  factory HaloPostSummary.fromListedPostJson(Map<String, dynamic> json) {
    final post = (json['post'] as Map<String, dynamic>?) ?? json;
    final metadata = (post['metadata'] as Map<String, dynamic>?) ?? const {};
    final spec = (post['spec'] as Map<String, dynamic>?) ?? const {};
    final status = (post['status'] as Map<String, dynamic>?) ?? const {};
    final annotations =
        (metadata['annotations'] as Map<String, dynamic>?) ?? const {};
    final phase = status['phase']?.toString() ?? '';
    final inProgress = status['inProgress'] == true;
    final lastModifyRaw =
        status['lastModifyTime'] ??
        annotations['content.halo.run/last-modify-time'] ??
        metadata['creationTimestamp'];

    return HaloPostSummary(
      name: metadata['name']?.toString() ?? '',
      title: (spec['title']?.toString().trim().isNotEmpty == true)
          ? spec['title'].toString().trim()
          : '无标题文章',
      slug: spec['slug']?.toString() ?? '',
      published: phase == 'PUBLISHED' || spec['publish'] == true,
      inProgress: inProgress,
      headSnapshot: spec['headSnapshot']?.toString(),
      updateTime: lastModifyRaw is String
          ? DateTime.tryParse(lastModifyRaw)?.toLocal()
          : null,
      permalink: status['permalink']?.toString(),
    );
  }
}

class HaloPostContent {
  const HaloPostContent({
    required this.raw,
    required this.content,
    required this.rawType,
    this.snapshotName,
  });

  final String raw;
  final String content;
  final String rawType;
  final String? snapshotName;

  factory HaloPostContent.fromJson(Map<String, dynamic> json) {
    return HaloPostContent(
      raw: json['raw']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      rawType: json['rawType']?.toString() ?? 'HTML',
      snapshotName: json['snapshotName']?.toString(),
    );
  }
}
