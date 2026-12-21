import '../utils/json_parse.dart';

class HaloCategory {
  const HaloCategory({
    required this.name,
    required this.displayName,
    this.slug = '',
    this.parentName,
    this.description = '',
    this.cover = '',
    this.priority = 0,
    this.hideFromList = false,
    this.postCount,
    this.permalink,
  });

  final String name;
  final String displayName;
  final String slug;
  final String? parentName;
  final String description;
  final String cover;
  final int priority;
  final bool hideFromList;
  final int? postCount;
  final String? permalink;

  bool get hasCover => cover.trim().isNotEmpty;

  factory HaloCategory.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final status = jsonMap(json['status']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloCategory(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      slug: jsonString(spec['slug']) ?? '',
      parentName: jsonString(spec['parent']),
      description: jsonString(spec['description']) ?? '',
      cover: jsonString(spec['cover']) ?? '',
      priority: jsonInt(spec['priority']) ?? 0,
      hideFromList: jsonBool(spec['hideFromList']),
      postCount: jsonInt(status['postCount']),
      permalink: jsonString(status['permalink']),
    );
  }
}

class HaloCategoryInput {
  const HaloCategoryInput({
    required this.displayName,
    required this.slug,
    this.parentName,
    this.description = '',
    this.cover = '',
    this.priority = 0,
    this.hideFromList = false,
  });

  final String displayName;
  final String slug;
  final String? parentName;
  final String description;
  final String cover;
  final int priority;
  final bool hideFromList;
}

class HaloTag {
  const HaloTag({
    required this.name,
    required this.displayName,
    this.slug = '',
    this.color = '',
    this.description = '',
    this.cover = '',
    this.postCount,
    this.permalink,
  });

  final String name;
  final String displayName;
  final String slug;
  final String color;
  final String description;
  final String cover;
  final int? postCount;
  final String? permalink;

  bool get hasCover => cover.trim().isNotEmpty;

  factory HaloTag.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final status = jsonMap(json['status']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloTag(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      slug: jsonString(spec['slug']) ?? '',
      color: jsonString(spec['color']) ?? '',
      description: jsonString(spec['description']) ?? '',
      cover: jsonString(spec['cover']) ?? '',
      postCount: jsonInt(status['postCount']),
      permalink: jsonString(status['permalink']),
    );
  }
}

class HaloTagInput {
  const HaloTagInput({
    required this.displayName,
    required this.slug,
    this.color = '',
    this.description = '',
    this.cover = '',
  });

  final String displayName;
  final String slug;
  final String color;
  final String description;
  final String cover;
}
