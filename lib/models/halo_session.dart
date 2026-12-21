enum HaloAuthMode {
  webViewCookie('webview_cookie', 'WebView 登录 (Cookie)'),

  /// 已弃用：托管 Console 编辑器原生依赖 Session Cookie，PAT 模式不再作为主流程维护。
  pat('pat', '个人令牌 (PAT·已弃用)');

  const HaloAuthMode(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static HaloAuthMode fromStorage(String? value) {
    return HaloAuthMode.values.firstWhere(
      (mode) => mode.storageKey == value,
      orElse: () => HaloAuthMode.webViewCookie,
    );
  }
}

class HaloSiteConfig {
  const HaloSiteConfig({
    required this.siteUrl,
    required this.authMode,
    this.pat,
    this.username,
    this.displayName,
    this.avatar,
    this.roles = const [],
  });

  final String siteUrl;
  final HaloAuthMode authMode;
  final String? pat;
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

  String? get resolvedAvatarUrl {
    final raw = avatar?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    if (raw.startsWith('/')) {
      return '$siteUrl$raw';
    }
    return '$siteUrl/$raw';
  }

  HaloSiteConfig copyWith({
    String? siteUrl,
    HaloAuthMode? authMode,
    String? pat,
    String? username,
    String? displayName,
    String? avatar,
    List<String>? roles,
  }) {
    return HaloSiteConfig(
      siteUrl: siteUrl ?? this.siteUrl,
      authMode: authMode ?? this.authMode,
      pat: pat ?? this.pat,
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
        .replace(
          path: normalizedPath,
          queryParameters: null,
          fragment: null,
        )
        .toString()
        .replaceAll(RegExp(r'/+$'), '');
  }
}
