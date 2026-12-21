import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../models/halo_session.dart';

class AuthStorageService {
  AuthStorageService({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const _kSiteUrl = 'halo_site_url';
  static const _kUsername = 'halo_username';
  static const _kDisplayName = 'halo_display_name';
  static const _kAvatar = 'halo_avatar';
  static const _kRoles = 'halo_roles';
  static const _kLastPostName = 'halo_last_post_name';
  static const _kThemeMode = 'minihalo_theme_mode';

  // Legacy prototype keys. They are removed on read and never written again.
  static const _kLegacyAuthMode = 'halo_auth_mode';
  static const _kLegacyPat = 'halo_pat';

  Future<HaloSession?> loadSession() async {
    await _purgeLegacyAuth();
    final siteUrl = await _storage.read(key: _kSiteUrl);
    if (siteUrl == null || siteUrl.trim().isEmpty) {
      return null;
    }
    return HaloSession(
      siteUrl: HaloSession.normalizeSiteUrl(siteUrl),
      username: await _storage.read(key: _kUsername),
      displayName: await _storage.read(key: _kDisplayName),
      avatar: await _storage.read(key: _kAvatar),
      roles: _decodeRoles(await _storage.read(key: _kRoles)),
    );
  }

  Future<void> saveSession(HaloSession session) async {
    await _storage.write(key: _kSiteUrl, value: session.siteUrl);
    await _writeOrDelete(_kUsername, session.username);
    await _writeOrDelete(_kDisplayName, session.displayName);
    await _writeOrDelete(_kAvatar, session.avatar);
    await _storage.write(key: _kRoles, value: jsonEncode(session.roles));
    await _purgeLegacyAuth();
  }

  Future<String?> loadLastSiteUrl() {
    return _storage.read(key: _kSiteUrl);
  }

  Future<void> saveLastPostName(String name) {
    return _storage.write(key: _kLastPostName, value: name);
  }

  Future<String?> loadLastPostName() {
    return _storage.read(key: _kLastPostName);
  }

  Future<void> clearLastPostName() {
    return _storage.delete(key: _kLastPostName);
  }

  Future<ThemeMode> loadThemeMode() async {
    final raw = await _storage.read(key: _kThemeMode);
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    return _storage.write(key: _kThemeMode, value: value);
  }

  Future<void> clearSession({bool keepSiteUrl = true}) async {
    final lastUrl = keepSiteUrl ? await _storage.read(key: _kSiteUrl) : null;
    await _purgeLegacyAuth();
    await _storage.delete(key: _kUsername);
    await _storage.delete(key: _kDisplayName);
    await _storage.delete(key: _kAvatar);
    await _storage.delete(key: _kRoles);
    await _storage.delete(key: _kLastPostName);
    if (!keepSiteUrl) {
      await _storage.delete(key: _kSiteUrl);
    } else if (lastUrl != null) {
      await _storage.write(key: _kSiteUrl, value: lastUrl);
    }
  }

  Future<void> _writeOrDelete(String key, String? value) async {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      await _storage.delete(key: key);
    } else {
      await _storage.write(key: key, value: trimmed);
    }
  }

  Future<void> _purgeLegacyAuth() async {
    await _storage.delete(key: _kLegacyAuthMode);
    await _storage.delete(key: _kLegacyPat);
  }

  List<String> _decodeRoles(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .map((item) => item.toString())
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {
      // A damaged cache should never prevent the session from loading.
    }
    return const [];
  }
}
