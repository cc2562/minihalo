import 'dart:convert';

import 'editor_target.dart';

class LocalDraftBackup {
  const LocalDraftBackup({
    required this.siteUrl,
    required this.targetType,
    required this.name,
    required this.title,
    required this.html,
    this.baseSnapshot,
    required this.savedAt,
    this.synced = false,
  });

  final String siteUrl;
  final EditorTargetType targetType;
  final String name;
  final String title;
  final String html;
  final String? baseSnapshot;
  final DateTime savedAt;
  final bool synced;

  bool get hasContent => html.isNotEmpty;

  LocalDraftBackup copyWith({
    String? name,
    String? title,
    String? html,
    String? baseSnapshot,
    DateTime? savedAt,
    bool? synced,
  }) {
    return LocalDraftBackup(
      siteUrl: siteUrl,
      targetType: targetType,
      name: name ?? this.name,
      title: title ?? this.title,
      html: html ?? this.html,
      baseSnapshot: baseSnapshot ?? this.baseSnapshot,
      savedAt: savedAt ?? this.savedAt,
      synced: synced ?? this.synced,
    );
  }

  Map<String, dynamic> toJson() => {
    'siteUrl': siteUrl,
    'targetType': targetType.name,
    'name': name,
    'title': title,
    'html': html,
    'baseSnapshot': baseSnapshot,
    'savedAt': savedAt.toIso8601String(),
    'synced': synced,
  };

  static LocalDraftBackup? tryParse(Map<String, dynamic> json) {
    final siteUrl = json['siteUrl']?.toString().trim() ?? '';
    final name = json['name']?.toString().trim() ?? '';
    if (siteUrl.isEmpty || name.isEmpty) return null;
    final rawTarget = json['targetType']?.toString() ?? '';
    final target = EditorTargetType.values.firstWhere(
      (value) => value.name == rawTarget,
      orElse: () => EditorTargetType.post,
    );
    final savedAt = DateTime.tryParse(json['savedAt']?.toString() ?? '');
    if (savedAt == null) return null;
    return LocalDraftBackup(
      siteUrl: siteUrl,
      targetType: target,
      name: name,
      title: json['title']?.toString() ?? '',
      html: json['html']?.toString() ?? '',
      baseSnapshot: json['baseSnapshot']?.toString(),
      savedAt: savedAt,
      synced: json['synced'] == true,
    );
  }

  static String keyFor({
    required String siteUrl,
    required EditorTargetType targetType,
    required String name,
  }) {
    final siteKey = base64Url
        .encode(utf8.encode(siteUrl))
        .replaceAll('=', '');
    return '$siteKey::${targetType.name}::$name';
  }
}

/// Lightweight content snapshot cached before a live editor task finishes.
class EditorDraftRecord {
  const EditorDraftRecord({
    required this.targetType,
    required this.name,
    required this.title,
    required this.html,
    this.snapshotName,
    required this.savedAt,
  });

  final EditorTargetType targetType;
  final String name;
  final String title;
  final String html;
  final String? snapshotName;
  final DateTime savedAt;
}
