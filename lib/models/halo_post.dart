import '../utils/json_parse.dart';
import 'halo_taxonomy.dart';

enum PostStatusFilter {
  all('全部'),
  published('已发布'),
  draft('草稿'),
  withUnpublishedChanges('有未发布修改'),
  recycleBin('回收站');

  const PostStatusFilter(this.label);
  final String label;
}

enum PostSort {
  publishTimeDesc('发布时间', 'spec.publishTime,desc'),
  creationTimeDesc('创建时间', 'metadata.creationTimestamp,desc');

  const PostSort(this.label, this.queryValue);
  final String label;
  final String queryValue;
}

class PostQuery {
  const PostQuery({
    this.keyword = '',
    this.status = PostStatusFilter.all,
    this.categoryName,
    this.tagNames = const <String>{},
    this.sort = PostSort.publishTimeDesc,
    this.page = 1,
    this.size = 20,
  });

  static const Object _unset = Object();

  final String keyword;
  final PostStatusFilter status;
  final String? categoryName;
  final Set<String> tagNames;
  final PostSort sort;
  final int page;
  final int size;

  bool get requiresLocalFilter =>
      tagNames.isNotEmpty || status == PostStatusFilter.withUnpublishedChanges;

  bool get hasAdvancedFilters =>
      categoryName != null ||
      tagNames.isNotEmpty ||
      sort != PostSort.publishTimeDesc;

  int get enabledFilterCount =>
      (categoryName != null ? 1 : 0) +
      (tagNames.isNotEmpty ? 1 : 0) +
      (sort != PostSort.publishTimeDesc ? 1 : 0);

  /// Query sent to the server when the active filter needs a complete scan.
  PostQuery withoutUnsupportedFilters() {
    return PostQuery(
      keyword: keyword,
      status: status == PostStatusFilter.withUnpublishedChanges
          ? PostStatusFilter.published
          : status,
      categoryName: categoryName,
      sort: sort,
    );
  }

  String get scanKey =>
      '${keyword.trim()}|${status.name}|${categoryName ?? ''}|${sort.name}';

  PostQuery copyWith({
    String? keyword,
    PostStatusFilter? status,
    Object? categoryName = _unset,
    Set<String>? tagNames,
    PostSort? sort,
    int? page,
    int? size,
  }) {
    return PostQuery(
      keyword: keyword ?? this.keyword,
      status: status ?? this.status,
      categoryName: identical(categoryName, _unset)
          ? this.categoryName
          : categoryName as String?,
      tagNames: tagNames ?? this.tagNames,
      sort: sort ?? this.sort,
      page: page ?? this.page,
      size: size ?? this.size,
    );
  }
}

class HaloPostSummary {
  const HaloPostSummary({
    required this.name,
    required this.title,
    required this.slug,
    required this.published,
    required this.inProgress,
    this.phase = '',
    this.deleted = false,
    this.pinned = false,
    this.headSnapshot,
    this.releaseSnapshot,
    this.rawType,
    this.updateTime,
    this.publishTime,
    this.permalink,
    this.cover,
    this.excerpt = '',
    this.categories = const [],
    this.tags = const [],
    this.visitCount,
    this.commentCount,
    this.ownerName,
  });

  final String name;
  final String title;
  final String slug;
  final bool published;
  final bool inProgress;
  final String phase;
  final bool deleted;
  final bool pinned;
  final String? headSnapshot;
  final String? releaseSnapshot;
  final String? rawType;
  final DateTime? updateTime;
  final DateTime? publishTime;
  final String? permalink;
  final String? cover;
  final String excerpt;
  final List<HaloCategory> categories;
  final List<HaloTag> tags;
  final int? visitCount;
  final int? commentCount;
  final String? ownerName;

  bool get isDraft => !published && !deleted;
  bool get hasUnpublishedChanges {
    if (!published || deleted) return false;
    if (inProgress) return true;
    final head = headSnapshot?.trim() ?? '';
    final release = releaseSnapshot?.trim() ?? '';
    return head.isNotEmpty && release.isNotEmpty && head != release;
  }
  bool get hasCover => (cover?.trim().isNotEmpty ?? false);

  String get statusLabel {
    if (deleted) return '回收站';
    if (hasUnpublishedChanges) return '有未发布修改';
    if (published) return '已发布';
    switch (phase) {
      case 'PENDING_APPROVAL':
        return '待审核';
      case 'FAILED':
        return '发布失败';
      default:
        return '草稿';
    }
  }

  HaloPostSummary copyWith({
    String? title,
    bool? published,
    bool? inProgress,
    String? phase,
    bool? deleted,
    bool? pinned,
    String? headSnapshot,
    String? releaseSnapshot,
    String? permalink,
    String? cover,
    String? excerpt,
    List<HaloCategory>? categories,
    List<HaloTag>? tags,
    int? visitCount,
    int? commentCount,
  }) {
    return HaloPostSummary(
      name: name,
      title: title ?? this.title,
      slug: slug,
      published: published ?? this.published,
      inProgress: inProgress ?? this.inProgress,
      phase: phase ?? this.phase,
      deleted: deleted ?? this.deleted,
      pinned: pinned ?? this.pinned,
      headSnapshot: headSnapshot ?? this.headSnapshot,
      releaseSnapshot: releaseSnapshot ?? this.releaseSnapshot,
      rawType: rawType,
      updateTime: updateTime,
      publishTime: publishTime,
      permalink: permalink ?? this.permalink,
      cover: cover ?? this.cover,
      excerpt: excerpt ?? this.excerpt,
      categories: categories ?? this.categories,
      tags: tags ?? this.tags,
      visitCount: visitCount ?? this.visitCount,
      commentCount: commentCount ?? this.commentCount,
      ownerName: ownerName,
    );
  }

  factory HaloPostSummary.fromListedPostJson(
    Map<String, dynamic> json, {
    Map<String, HaloCategory> categoryFallback = const {},
    Map<String, HaloTag> tagFallback = const {},
  }) {
    final wrapped = json['post'] ?? json['page'] ?? json['singlePage'];
    final post = wrapped is Map ? jsonMap(wrapped) : json;
    final metadata = jsonMap(post['metadata']);
    final spec = jsonMap(post['spec']);
    final status = jsonMap(post['status']);
    final annotations = jsonMap(metadata['annotations']);
    final labels = jsonMap(metadata['labels']);
    final stats = jsonMap(json['stats'] ?? status['stats']);

    final phase = jsonString(status['phase']) ?? '';
    final publishedLabel =
        labels['content.halo.run/published']?.toString() == 'true';
    final published =
        phase == 'PUBLISHED' ||
        (phase.isEmpty && jsonBool(spec['publish']) && publishedLabel);
    final deleted =
        jsonBool(spec['deleted']) ||
        labels['content.halo.run/deleted']?.toString() == 'true';

    final resolvedCategories = jsonMapList(json['categories'])
        .map(HaloCategory.fromJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final resolvedTags = jsonMapList(json['tags'])
        .map(HaloTag.fromJson)
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);

    final categoryIds = _stringList(spec['categories']);
    final tagIds = _stringList(spec['tags']);

    final categories = resolvedCategories.isNotEmpty
        ? resolvedCategories
        : (categoryIds.isEmpty
              ? const <HaloCategory>[]
              : categoryIds
                    .map(
                      (id) =>
                          categoryFallback[id] ??
                          HaloCategory(name: id, displayName: id),
                    )
                    .toList(growable: false));
    final tags = resolvedTags.isNotEmpty
        ? resolvedTags
        : (tagIds.isEmpty
              ? const <HaloTag>[]
              : tagIds
                    .map(
                      (id) =>
                          tagFallback[id] ?? HaloTag(name: id, displayName: id),
                    )
                    .toList(growable: false));

    final specExcerpt = stripHtml(
      jsonMap(spec['excerpt'])['raw']?.toString() ?? '',
    );
    final statusExcerpt = stripHtml(
      jsonMap(status['excerpt'])['raw']?.toString() ?? '',
    );
    final excerpt = specExcerpt.isNotEmpty ? specExcerpt : statusExcerpt;

    final owner = jsonMap(json['owner']);
    final ownerSpec = jsonMap(owner['spec'] ?? owner);
    final ownerName =
        jsonString(ownerSpec['displayName']) ?? jsonString(post['owner']);

    final lastModifyRaw =
        status['lastModifyTime'] ??
        annotations['content.halo.run/last-modify-time'] ??
        metadata['creationTimestamp'];

    return HaloPostSummary(
      name: jsonString(metadata['name']) ?? '',
      title: jsonString(spec['title']) ?? '无标题文章',
      slug: jsonString(spec['slug']) ?? '',
      published: published,
      inProgress: jsonBool(status['inProgress']),
      phase: phase,
      deleted: deleted,
      pinned: jsonBool(spec['pinned']),
      headSnapshot: jsonString(spec['headSnapshot']),
      releaseSnapshot: jsonString(spec['releaseSnapshot']),
      rawType: jsonString(spec['rawType']),
      updateTime: jsonDate(lastModifyRaw),
      publishTime: jsonDate(spec['publishTime']),
      permalink: jsonString(status['permalink']),
      cover: jsonString(spec['cover']),
      excerpt: excerpt,
      categories: categories,
      tags: tags,
      visitCount: jsonInt(stats['visit']),
      commentCount: jsonInt(stats['totalComment'] ?? stats['approvedComment']),
      ownerName: ownerName,
    );
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value
        .map((item) => item?.toString().trim() ?? '')
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }
}

class HaloPostPage {
  const HaloPostPage({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
    required this.hasNext,
  });

  final List<HaloPostSummary> items;
  final int total;
  final int page;
  final int size;
  final bool hasNext;

  factory HaloPostPage.fromJson(
    Map<String, dynamic> json, {
    int requestedPage = 1,
    int requestedSize = 20,
    Map<String, HaloCategory> categoryFallback = const {},
    Map<String, HaloTag> tagFallback = const {},
  }) {
    final items = jsonMapList(json['items'])
        .map(
          (item) => HaloPostSummary.fromListedPostJson(
            item,
            categoryFallback: categoryFallback,
            tagFallback: tagFallback,
          ),
        )
        .where((post) => post.name.isNotEmpty)
        .toList(growable: false);
    final totalValue = jsonInt(json['total']);
    final total = totalValue ?? items.length;
    final page = jsonInt(json['page']) ?? requestedPage;
    final size = jsonInt(json['size']) ?? requestedSize;
    final explicitNext = json['hasNext'];
    final totalPages = jsonInt(json['totalPages']);
    final hasNext = explicitNext is bool
        ? explicitNext
        : totalPages != null
        ? page < totalPages
        : requestedPage * requestedSize < total;

    return HaloPostPage(
      items: items,
      total: total,
      page: page,
      size: size,
      hasNext: hasNext,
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
      snapshotName: jsonString(json['snapshotName']),
    );
  }
}
