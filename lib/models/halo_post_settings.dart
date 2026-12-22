import '../utils/json_parse.dart';

class HaloPostSettings {
  const HaloPostSettings({
    required this.title,
    required this.slug,
    this.cover = '',
    this.categoryNames = const <String>{},
    this.tagNames = const <String>{},
    this.excerptAutoGenerate = true,
    this.excerptRaw = '',
    this.pinned = false,
    this.allowComment = true,
    this.visible = 'PUBLIC',
    this.publishTime,
  });

  final String title;
  final String slug;
  final String cover;
  final Set<String> categoryNames;
  final Set<String> tagNames;
  final bool excerptAutoGenerate;
  final String excerptRaw;
  final bool pinned;
  final bool allowComment;
  final String visible;
  final DateTime? publishTime;

  bool get isScheduled =>
      publishTime != null && publishTime!.toUtc().isAfter(DateTime.now().toUtc());

  /// Converts a selected local date/time to a strict ISO-8601 UTC string.
  ///
  /// A null value means "leave the existing publish time untouched" and is
  /// omitted from the request; an empty string is never sent to Halo.
  static String? encodePublishTime(DateTime? value) {
    if (value == null) return null;
    final encoded = value.toUtc().toIso8601String();
    final parsed = DateTime.tryParse(encoded);
    if (parsed == null || !encoded.endsWith('Z')) return null;
    return encoded;
  }

  static DateTime? parsePublishTime(Object? raw) {
    final text = jsonString(raw);
    if (text == null) return null;
    return DateTime.tryParse(text)?.toLocal();
  }

  /// Applies the editable fields to a freshly fetched post spec while leaving
  /// unknown plugin fields, annotations and metadata.version untouched.
  Map<String, dynamic> applyToSpec(Map<String, dynamic> originalSpec) {
    final spec = Map<String, dynamic>.from(originalSpec);
    spec['title'] = title.trim();
    spec['slug'] = slug.trim();
    spec['cover'] = cover.trim();
    spec['pinned'] = pinned;
    spec['allowComment'] = allowComment;
    spec['visible'] = visible.toUpperCase();
    spec['categories'] = categoryNames.toList(growable: false);
    spec['tags'] = tagNames.toList(growable: false);
    final existingExcerpt = Map<String, dynamic>.from(
      jsonMap(originalSpec['excerpt']),
    );
    final rawExcerpt = excerptRaw.trim();
    spec['excerpt'] = {
      ...existingExcerpt,
      'autoGenerate': excerptAutoGenerate,
      if (!excerptAutoGenerate)
        'raw': rawExcerpt
      else if (!existingExcerpt.containsKey('raw'))
        'raw': '',
    };
    final publishIso = encodePublishTime(publishTime);
    if (publishIso != null) {
      spec['publishTime'] = publishIso;
    } else {
      spec.remove('publishTime');
    }
    return spec;
  }

  Map<String, dynamic> applyToResource(Map<String, dynamic> resource) {
    final spec = applyToSpec(jsonMap(resource['spec']));
    return <String, dynamic>{...resource, 'spec': spec};
  }

  factory HaloPostSettings.fromSpec(Map<String, dynamic> spec) {
    final excerpt = jsonMap(spec['excerpt']);
    final categories = spec['categories'] is List
        ? (spec['categories'] as List)
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toSet()
        : <String>{};
    final tags = spec['tags'] is List
        ? (spec['tags'] as List)
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toSet()
        : <String>{};
    final cover = spec['cover']?.toString() ?? '';
    return HaloPostSettings(
      title: spec['title']?.toString() ?? '',
      slug: spec['slug']?.toString() ?? '',
      cover: cover,
      categoryNames: categories,
      tagNames: tags,
      excerptAutoGenerate: excerpt['autoGenerate'] is bool
          ? excerpt['autoGenerate'] == true
          : true,
      excerptRaw: excerpt['raw']?.toString() ?? '',
      pinned: spec['pinned'] == true,
      allowComment: spec['allowComment'] is bool
          ? spec['allowComment'] == true
          : true,
      visible: (spec['visible']?.toString() ?? 'PUBLIC').toUpperCase(),
      publishTime: parsePublishTime(spec['publishTime']),
    );
  }
}
