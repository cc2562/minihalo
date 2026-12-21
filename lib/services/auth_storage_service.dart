import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/halo_session.dart';

class AuthStorageService {
  AuthStorageService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kSiteUrl = 'halo_site_url';
  static const _kAuthMode = 'halo_auth_mode';
  static const _kPat = 'halo_pat';
  static const _kUsername = 'halo_username';
  static const _kDisplayName = 'halo_display_name';
  static const _kAvatar = 'halo_avatar';
  static const _kLastPostName = 'halo_last_post_name';

  Future<HaloSiteConfig?> loadSession() async {
    final siteUrl = await _storage.read(key: _kSiteUrl);
    if (siteUrl == null || siteUrl.trim().isEmpty) {
      return null;
    }
    final modeRaw = await _storage.read(key: _kAuthMode);
    final authMode = HaloAuthMode.fromStorage(modeRaw);
    final pat = await _storage.read(key: _kPat);
    if (authMode == HaloAuthMode.pat && (pat == null || pat.trim().isEmpty)) {
      return null;
    }
    return HaloSiteConfig(
      siteUrl: HaloSiteConfig.normalizeSiteUrl(siteUrl),
      authMode: authMode,
      pat: pat,
      username: await _storage.read(key: _kUsername),
      displayName: await _storage.read(key: _kDisplayName),
      avatar: await _storage.read(key: _kAvatar),
    );
  }

  Future<void> saveSession(HaloSiteConfig config) async {
    await _storage.write(key: _kSiteUrl, value: config.siteUrl);
    await _storage.write(key: _kAuthMode, value: config.authMode.storageKey);
    if (config.pat != null && config.pat!.trim().isNotEmpty) {
      await _storage.write(key: _kPat, value: config.pat!.trim());
    } else {
      await _storage.delete(key: _kPat);
    }
    if (config.username != null) {
      await _storage.write(key: _kUsername, value: config.username);
    }
    if (config.displayName != null) {
      await _storage.write(key: _kDisplayName, value: config.displayName);
    }
    if (config.avatar != null) {
      await _storage.write(key: _kAvatar, value: config.avatar);
    } else {
      await _storage.delete(key: _kAvatar);
    }
  }

  Future<String?> loadLastSiteUrl() async {
    return _storage.read(key: _kSiteUrl);
  }

  Future<void> saveLastPostName(String name) async {
    await _storage.write(key: _kLastPostName, value: name);
  }

  Future<String?> loadLastPostName() async {
    return _storage.read(key: _kLastPostName);
  }

  Future<void> clearSession({bool keepSiteUrl = true}) async {
    final lastUrl = keepSiteUrl ? await _storage.read(key: _kSiteUrl) : null;
    await _storage.delete(key: _kAuthMode);
    await _storage.delete(key: _kPat);
    await _storage.delete(key: _kUsername);
    await _storage.delete(key: _kDisplayName);
    await _storage.delete(key: _kAvatar);
    await _storage.delete(key: _kLastPostName);
    if (!keepSiteUrl) {
      await _storage.delete(key: _kSiteUrl);
    } else if (lastUrl != null) {
      await _storage.write(key: _kSiteUrl, value: lastUrl);
    }
  }
}
