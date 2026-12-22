import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../models/halo_session.dart';
import '../models/halo_site_account.dart';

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
  static const _kSavedSites = 'minihalo_saved_sites';
  static const _kActiveSiteId = 'minihalo_active_site_id';
  static const _kSitesInitialized = 'minihalo_sites_initialized';

  // Legacy prototype keys. They are removed on read and never written again.
  static const _kLegacyAuthMode = 'halo_auth_mode';
  static const _kLegacyPat = 'halo_pat';

  Future<HaloSession?> loadSession() async {
    await _purgeLegacyAuth();
    final sites = await loadSavedSites();
    if (sites.isEmpty) return null;
    final activeId = await _storage.read(key: _kActiveSiteId);
    if (activeId == null || activeId.trim().isEmpty) return null;
    for (final site in sites) {
      if (site.id == activeId) return site.toSession();
    }
    return null;
  }

  /// Loads saved sites and upgrades the v0.5.0 single-site storage into the
  /// first record without asking the user to do anything.
  Future<List<SavedHaloSite>> loadSavedSites() async {
    final stored = await _readSites();
    final initialized = await _storage.read(key: _kSitesInitialized);
    if (initialized == 'true') return stored;
    if (stored.isNotEmpty) {
      await _storage.write(key: _kSitesInitialized, value: 'true');
      return stored;
    }
    final legacy = await _readLegacySite();
    if (legacy == null) return const [];
    await _writeSites([legacy]);
    await _storage.write(key: _kActiveSiteId, value: legacy.id);
    await _storage.write(key: _kSitesInitialized, value: 'true');
    return [legacy];
  }

  Future<SavedHaloSite?> loadActiveSite() async {
    final sites = await loadSavedSites();
    final activeId = await _storage.read(key: _kActiveSiteId);
    if (activeId == null || activeId.trim().isEmpty) return null;
    for (final site in sites) {
      if (site.id == activeId) return site;
    }
    return null;
  }

  Future<String?> loadActiveSiteId() async {
    final active = await loadActiveSite();
    return active?.id;
  }

  Future<void> saveSession(HaloSession session) async {
    final normalized = HaloSession.normalizeSiteUrl(session.siteUrl);
    final site = HaloSession(
      siteUrl: normalized,
      username: session.username,
      displayName: session.displayName,
      avatar: session.avatar,
      roles: session.roles,
    );
    final sites = List<SavedHaloSite>.from(await loadSavedSites());
    final id = SavedHaloSite.idFor(normalized);
    final index = sites.indexWhere((item) => item.id == id);
    final previous = index >= 0 ? sites[index] : null;
    final saved = SavedHaloSite(
      id: id,
      siteUrl: normalized,
      username: site.username,
      displayName: site.displayName,
      avatar: site.avatar,
      roles: List<String>.unmodifiable(site.roles),
      lastUsedAt: DateTime.now(),
      lastPostName: previous?.lastPostName,
    );
    if (index >= 0) {
      sites[index] = saved;
    } else {
      sites.add(saved);
    }
    await _writeSites(sites);
    await _storage.write(key: _kActiveSiteId, value: id);
    await _storage.write(key: _kSitesInitialized, value: 'true');
    await _writeLegacySession(saved);
    await _purgeLegacyAuth();
  }

  Future<SavedHaloSite?> switchSite(String siteId) async {
    final sites = List<SavedHaloSite>.from(await loadSavedSites());
    final index = sites.indexWhere((item) => item.id == siteId);
    if (index < 0) return null;
    final now = DateTime.now();
    final target = sites[index].copyWith(lastUsedAt: now);
    sites[index] = target;
    await _writeSites(sites);
    await _storage.write(key: _kActiveSiteId, value: target.id);
    await _writeLegacySession(target);
    return target;
  }

  /// Removes a site from the saved list. When the active site is removed the
  /// next saved site becomes active; if none remain the legacy session fields
  /// are cleared (the site URL can optionally stay for login prefill).
  Future<void> removeSavedSite(String id, {bool keepSiteUrl = false}) async {
    final sites = List<SavedHaloSite>.from(await loadSavedSites());
    final removed = sites.where((item) => item.id == id).toList();
    if (removed.isEmpty) return;
    sites.removeWhere((item) => item.id == id);
    await _writeSites(sites);
    await _storage.write(key: _kSitesInitialized, value: 'true');
    final activeId = await _storage.read(key: _kActiveSiteId);
    if (activeId != id) return;
    if (sites.isNotEmpty) {
      final next = sites.last.copyWith(lastUsedAt: DateTime.now());
      sites[sites.length - 1] = next;
      await _writeSites(sites);
      await _storage.write(key: _kActiveSiteId, value: next.id);
      await _writeLegacySession(next);
      return;
    }
    await _storage.delete(key: _kActiveSiteId);
    await _clearLegacySessionFields(keepSiteUrl: keepSiteUrl);
  }

  Future<String?> loadLastSiteUrl() async {
    final active = await loadActiveSite();
    if (active != null) return active.siteUrl;
    return _storage.read(key: _kSiteUrl);
  }

  Future<void> saveLastPostName(String name) async {
    final trimmed = name.trim();
    final sites = List<SavedHaloSite>.from(await loadSavedSites());
    final activeId = await _storage.read(key: _kActiveSiteId);
    final index = sites.indexWhere((item) => item.id == activeId);
    if (index >= 0) {
      sites[index] = sites[index].copyWith(
        lastPostName: trimmed.isEmpty ? null : trimmed,
        clearLastPostName: trimmed.isEmpty,
      );
      await _writeSites(sites);
    }
    if (trimmed.isEmpty) {
      await _storage.delete(key: _kLastPostName);
    } else {
      await _storage.write(key: _kLastPostName, value: trimmed);
    }
  }

  Future<String?> loadLastPostName() async {
    final active = await loadActiveSite();
    if (active != null) return active.lastPostName;
    return _storage.read(key: _kLastPostName);
  }

  Future<void> clearLastPostName() async {
    await saveLastPostName('');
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
    final active = await loadActiveSite();
    if (active != null) {
      final sites = List<SavedHaloSite>.from(await loadSavedSites());
      sites.removeWhere((item) => item.id == active.id);
      await _writeSites(sites);
    }
    await _storage.write(key: _kSitesInitialized, value: 'true');
    await _storage.delete(key: _kActiveSiteId);
    await _clearLegacySessionFields(keepSiteUrl: keepSiteUrl);
  }

  Future<List<SavedHaloSite>> _readSites() async {
    final raw = await _storage.read(key: _kSavedSites);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final sites = <SavedHaloSite>[];
      final seen = <String>{};
      for (final item in decoded) {
        if (item is! Map) continue;
        final site = SavedHaloSite.tryParse(Map<String, dynamic>.from(item));
        if (site != null && seen.add(site.id)) sites.add(site);
      }
      return sites;
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeSites(List<SavedHaloSite> sites) async {
    if (sites.isEmpty) {
      await _storage.delete(key: _kSavedSites);
      return;
    }
    await _storage.write(
      key: _kSavedSites,
      value: jsonEncode(sites.map((site) => site.toJson()).toList()),
    );
  }

  Future<SavedHaloSite?> _readLegacySite() async {
    final siteUrl = await _storage.read(key: _kSiteUrl);
    if (siteUrl == null || siteUrl.trim().isEmpty) return null;
    final lastPostName = await _storage.read(key: _kLastPostName);
    return SavedHaloSite.migrateLegacy(
      siteUrl: siteUrl,
      username: await _storage.read(key: _kUsername),
      displayName: await _storage.read(key: _kDisplayName),
      avatar: await _storage.read(key: _kAvatar),
      roles: _decodeRoles(await _storage.read(key: _kRoles)),
      lastPostName: lastPostName?.trim().isEmpty == true ? null : lastPostName,
    );
  }

  Future<void> _writeLegacySession(SavedHaloSite site) async {
    await _storage.write(key: _kSiteUrl, value: site.siteUrl);
    await _writeOrDelete(_kUsername, site.username);
    await _writeOrDelete(_kDisplayName, site.displayName);
    await _writeOrDelete(_kAvatar, site.avatar);
    await _storage.write(key: _kRoles, value: jsonEncode(site.roles));
    if (site.lastPostName != null && site.lastPostName!.isNotEmpty) {
      await _storage.write(key: _kLastPostName, value: site.lastPostName!);
    } else {
      await _storage.delete(key: _kLastPostName);
    }
  }

  Future<void> _clearLegacySessionFields({required bool keepSiteUrl}) async {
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
