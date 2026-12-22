import 'dart:convert';

import 'halo_session.dart';

class SavedHaloSite {
  const SavedHaloSite({
    required this.id,
    required this.siteUrl,
    this.username,
    this.displayName,
    this.avatar,
    this.roles = const [],
    this.lastUsedAt,
    this.lastPostName,
  });

  final String id;
  final String siteUrl;
  final String? username;
  final String? displayName;
  final String? avatar;
  final List<String> roles;
  final DateTime? lastUsedAt;
  final String? lastPostName;

  String get hostLabel {
    final uri = Uri.tryParse(siteUrl);
    return uri?.host.isNotEmpty == true ? uri!.host : siteUrl;
  }

  String get preferredName {
    final display = displayName?.trim() ?? '';
    if (display.isNotEmpty) return display;
    final user = username?.trim() ?? '';
    if (user.isNotEmpty) return user;
    return 'Halo 用户';
  }

  HaloSession toSession() => HaloSession(
    siteUrl: siteUrl,
    username: username,
    displayName: displayName,
    avatar: avatar,
    roles: roles,
  );

  /// Stable key derived from the normalized site URL so logging into the same
  /// domain replaces the existing entry instead of creating duplicates.
  static String idFor(String rawSiteUrl) {
    final normalized = HaloSession.normalizeSiteUrl(rawSiteUrl);
    return base64Url
        .encode(utf8.encode(normalized))
        .replaceAll('=', '');
  }

  static SavedHaloSite migrateLegacy({
    required String siteUrl,
    String? username,
    String? displayName,
    String? avatar,
    List<String> roles = const [],
    String? lastPostName,
    DateTime? lastUsedAt,
  }) {
    final normalized = HaloSession.normalizeSiteUrl(siteUrl);
    return SavedHaloSite(
      id: idFor(normalized),
      siteUrl: normalized,
      username: username,
      displayName: displayName,
      avatar: avatar,
      roles: List<String>.unmodifiable(roles),
      lastPostName: lastPostName,
      lastUsedAt: lastUsedAt,
    );
  }

  SavedHaloSite copyWith({
    String? username,
    String? displayName,
    String? avatar,
    List<String>? roles,
    DateTime? lastUsedAt,
    String? lastPostName,
    bool clearLastPostName = false,
  }) {
    return SavedHaloSite(
      id: id,
      siteUrl: siteUrl,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatar: avatar ?? this.avatar,
      roles: roles ?? this.roles,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      lastPostName: clearLastPostName
          ? null
          : lastPostName ?? this.lastPostName,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'siteUrl': siteUrl,
    if (username != null) 'username': username,
    if (displayName != null) 'displayName': displayName,
    if (avatar != null) 'avatar': avatar,
    'roles': roles,
    if (lastUsedAt != null) 'lastUsedAt': lastUsedAt!.toIso8601String(),
    if (lastPostName != null) 'lastPostName': lastPostName,
  };

  static SavedHaloSite? tryParse(Map<String, dynamic> json) {
    final siteUrl = HaloSession.normalizeSiteUrl(
      json['siteUrl']?.toString() ?? '',
    );
    if (siteUrl.isEmpty) return null;
    final rawRoles = json['roles'];
    final roles = rawRoles is List
        ? rawRoles
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    return SavedHaloSite(
      id: idFor(siteUrl),
      siteUrl: siteUrl,
      username: json['username']?.toString(),
      displayName: json['displayName']?.toString(),
      avatar: json['avatar']?.toString(),
      roles: roles,
      lastUsedAt: DateTime.tryParse(json['lastUsedAt']?.toString() ?? ''),
      lastPostName: json['lastPostName']?.toString(),
    );
  }
}
