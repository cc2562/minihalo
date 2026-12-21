class HaloSession {
  const HaloSession({
    required this.siteUrl,
    this.username,
    this.displayName,
    this.avatar,
    this.roles = const [],
  });

  final String siteUrl;
  final String? username;
  final String? displayName;
  final String? avatar;
  final List<String> roles;

  String get preferredName {
    final display = displayName?.trim() ?? '';
    if (display.isNotEmpty) return display;
    final user = username?.trim() ?? '';
    if (user.isNotEmpty) return user;
    return 'Halo 用户';
  }

  String get hostLabel {
    final uri = Uri.tryParse(siteUrl);
    return uri?.host.isNotEmpty == true ? uri!.host : siteUrl;
  }

  String? get resolvedAvatarUrl => resolveAssetUrl(avatar);

  /// Halo's editor preview route renders drafts and private posts for the
  /// current console session, unlike the public permalink which 404s until
  /// publication.
  String postPreviewUrl(String postName) =>
      '$siteUrl/preview/posts/${Uri.encodeComponent(postName)}';

  String singlePagePreviewUrl(String pageName) =>
      '$siteUrl/preview/singlepages/${Uri.encodeComponent(pageName)}';

  String? resolveAssetUrl(String? raw) => resolveUrl(siteUrl, raw);

  static String? resolveUrl(String siteUrl, String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme) return value;
    if (value.startsWith('//')) return 'https:$value';
    return value.startsWith('/') ? '$siteUrl$value' : '$siteUrl/$value';
  }

  HaloSession copyWith({
    String? siteUrl,
    String? username,
    String? displayName,
    String? avatar,
    List<String>? roles,
  }) {
    return HaloSession(
      siteUrl: siteUrl ?? this.siteUrl,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      avatar: avatar ?? this.avatar,
      roles: roles ?? this.roles,
    );
  }

  static String normalizeSiteUrl(String input) {
    var trimmed = input.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) {
      return trimmed.replaceAll(RegExp(r'/+$'), '');
    }
    final normalizedPath = uri.path.replaceAll(RegExp(r'/+$'), '');
    return uri
        .replace(path: normalizedPath, query: null, fragment: null)
        .toString()
        .replaceAll(RegExp(r'/+$'), '');
  }
}
