import '../utils/json_parse.dart';

class HaloCategory {
  const HaloCategory({
    required this.name,
    required this.displayName,
    this.slug = '',
    this.parentName,
  });

  final String name;
  final String displayName;
  final String slug;
  final String? parentName;

  factory HaloCategory.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloCategory(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      slug: jsonString(spec['slug']) ?? '',
      parentName: jsonString(spec['parent']),
    );
  }
}

class HaloTag {
  const HaloTag({
    required this.name,
    required this.displayName,
    this.slug = '',
    this.color = '',
  });

  final String name;
  final String displayName;
  final String slug;
  final String color;

  factory HaloTag.fromJson(Map<String, dynamic> json) {
    final metadata = jsonMap(json['metadata']);
    final spec = jsonMap(json['spec']);
    final name = jsonString(metadata['name']) ?? '';
    return HaloTag(
      name: name,
      displayName: jsonString(spec['displayName']) ?? name,
      slug: jsonString(spec['slug']) ?? '',
      color: jsonString(spec['color']) ?? '',
    );
  }
}
