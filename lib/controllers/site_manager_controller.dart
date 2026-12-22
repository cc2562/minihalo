import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_session.dart';
import '../models/halo_site_account.dart';
import '../services/auth_storage_service.dart';

class SiteManagerController extends ChangeNotifier {
  SiteManagerController({required this.storage});

  final AuthStorageService storage;

  List<SavedHaloSite> sites = const [];
  String? activeSiteId;
  bool loading = false;
  String? error;
  bool _disposed = false;

  SavedHaloSite? get activeSite {
    for (final site in sites) {
      if (site.id == activeSiteId) return site;
    }
    return null;
  }

  SavedHaloSite? siteById(String id) {
    for (final site in sites) {
      if (site.id == id) return site;
    }
    return null;
  }

  List<SavedHaloSite> get sortedSites {
    final list = List<SavedHaloSite>.of(sites);
    list.sort((a, b) {
      if (a.id == activeSiteId) return -1;
      if (b.id == activeSiteId) return 1;
      final left = a.lastUsedAt;
      final right = b.lastUsedAt;
      if (left == null && right == null) return 0;
      if (left == null) return 1;
      if (right == null) return -1;
      return right.compareTo(left);
    });
    return list;
  }

  Future<void> load() async {
    if (_disposed) return;
    loading = true;
    error = null;
    _notify();
    try {
      final loaded = await storage.loadSavedSites();
      final active = await storage.loadActiveSiteId();
      if (_disposed) return;
      sites = loaded;
      activeSiteId = active;
    } catch (e) {
      if (!_disposed) error = e.toString();
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<void> rememberSession(HaloSession session) async {
    final normalized = HaloSession.normalizeSiteUrl(session.siteUrl);
    final saved = SavedHaloSite(
      id: SavedHaloSite.idFor(normalized),
      siteUrl: normalized,
      username: session.username,
      displayName: session.displayName,
      avatar: session.avatar,
      roles: List<String>.unmodifiable(session.roles),
      lastUsedAt: DateTime.now(),
    );
    try {
      await storage.saveSession(session);
      await load();
      return;
    } catch (e) {
      if (_disposed) return;
      final previous = siteById(saved.id);
      final next = SavedHaloSite(
        id: saved.id,
        siteUrl: saved.siteUrl,
        username: saved.username,
        displayName: saved.displayName,
        avatar: saved.avatar,
        roles: saved.roles,
        lastUsedAt: saved.lastUsedAt,
        lastPostName: previous?.lastPostName,
      );
      sites = [
        for (final item in sites)
          if (item.id == saved.id) next else item,
        if (!sites.any((item) => item.id == saved.id)) next,
      ];
      activeSiteId = saved.id;
      error = e.toString();
      _notify();
    }
  }

  Future<SavedHaloSite?> switchTo(String siteId) async {
    final target = await storage.switchSite(siteId);
    await load();
    return target;
  }

  Future<bool> removeSite(String id, {bool clearCookies = false}) async {
    final target = siteById(id);
    if (target == null) return false;
    await storage.removeSavedSite(id, keepSiteUrl: false);
    if (clearCookies) {
      await deleteCookiesForSite(target.siteUrl);
    }
    await load();
    return true;
  }

  Future<void> deleteCookiesForSite(String siteUrl) async {
    try {
      await CookieManager.instance().deleteCookies(url: WebUri(siteUrl));
    } catch (_) {
      // Cookie cleanup is best-effort and must not block site removal.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
