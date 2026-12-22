import 'dart:async';

import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart' show ChangeNotifier, ThemeMode;

import '../models/halo_session.dart';
import '../models/halo_site_account.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';
import '../services/local_draft_service.dart';
import '../services/settings_storage_service.dart';
import '../controllers/site_manager_controller.dart';

class AppController extends ChangeNotifier {
  AppController({
    AuthStorageService? storage,
    SettingsStorageService? settingsStorage,
    LocalDraftService? localDrafts,
  }) : storage = storage ?? AuthStorageService(),
       settingsStorage = settingsStorage ?? SettingsStorageService(),
       localDrafts = localDrafts ?? LocalDraftService() {
    siteManager = SiteManagerController(storage: this.storage);
  }

  final AuthStorageService storage;
  final SettingsStorageService settingsStorage;
  final LocalDraftService localDrafts;
  late final SiteManagerController siteManager;

  bool initializing = true;
  HaloSession? session;
  HaloApi? api;
  ThemeMode themeMode = ThemeMode.system;
  AppColorPreferences colorPreferences = const AppColorPreferences();
  EditorPreferences editorPreferences = const EditorPreferences();
  String? authNotice;
  int siteRevision = 0;

  bool _clearingSession = false;
  bool _switchingSite = false;

  bool get isAuthenticated => session != null && api != null;
  List<SavedHaloSite> get savedSites => siteManager.sites;
  String? get activeSiteId => siteManager.activeSiteId;

  HaloApi get requireApi {
    final current = api;
    if (current == null) {
      throw StateError('Halo API is not available without an active session.');
    }
    return current;
  }

  Future<void> initialize() async {
    try {
      themeMode = await storage.loadThemeMode();
    } catch (_) {
      themeMode = ThemeMode.system;
    }
    try {
      colorPreferences = await settingsStorage.loadColorPreferences();
    } catch (_) {
      colorPreferences = const AppColorPreferences();
    }
    try {
      editorPreferences = await settingsStorage.load();
    } catch (_) {
      editorPreferences = const EditorPreferences();
    }
    try {
      final restored = await storage.loadSession();
      if (restored != null) {
        session = restored;
        api = HaloApiService(
          config: restored,
          onUnauthorized: handleUnauthorized,
        );
      }
    } catch (_) {
      session = null;
      api = null;
    }
    try {
      await siteManager.load();
    } catch (_) {
      // Saved sites are an enhancement; a damaged cache must not block startup.
    }
    initializing = false;
    notifyListeners();
  }

  Future<void> completeLogin(HaloSession newSession) async {
    _clearingSession = false;
    try {
      await siteManager.rememberSession(newSession);
    } catch (_) {
      try {
        await storage.saveSession(newSession);
      } catch (_) {
        // The live session still works even when secure storage is unavailable.
      }
    }
    session = newSession;
    api = HaloApiService(
      config: newSession,
      onUnauthorized: handleUnauthorized,
    );
    authNotice = null;
    siteRevision++;
    notifyListeners();
  }

  Future<void> logout({String? notice}) async {
    if (_clearingSession) return;
    if (session == null && api == null) {
      if (notice != null && notice != authNotice) {
        authNotice = notice;
        notifyListeners();
      }
      return;
    }
    _clearingSession = true;
    final current = session;
    try {
      try {
        await storage.clearSession(keepSiteUrl: true);
      } catch (_) {
        // Local UI state is still signed out below.
      }
      try {
        if (current != null) {
          await CookieManager.instance().deleteCookies(
            url: WebUri(current.siteUrl),
          );
        }
      } catch (_) {
        // Cookie cleanup failure must not trap the user in a signed-in shell.
      }
      try {
        await siteManager.load();
      } catch (_) {
        // Keep in-memory state usable even if site listing cannot reload.
      }
    } finally {
      session = null;
      api = null;
      authNotice = notice;
      siteRevision++;
      _clearingSession = false;
      notifyListeners();
    }
  }

  Future<String?> switchSite(String siteId) async {
    if (_switchingSite) return '正在切换站点，请稍候';
    final target = siteManager.siteById(siteId);
    if (target == null) return '站点不存在或已被移除';
    if (target.siteUrl == session?.siteUrl) return null;
    _switchingSite = true;
    try {
      final switched = await siteManager.switchTo(siteId);
      if (switched == null) return '站点不存在或已被移除';
      return await _activateSite(switched);
    } catch (e) {
      return '切换站点失败：$e';
    } finally {
      _switchingSite = false;
    }
  }

  Future<String?> removeSavedSite(
    String siteId, {
    bool clearCookies = false,
  }) async {
    final wasActive = siteManager.activeSiteId == siteId;
    final removed = await siteManager.removeSite(
      siteId,
      clearCookies: clearCookies,
    );
    if (!removed) return '站点不存在或已被移除';
    if (!wasActive) {
      notifyListeners();
      return null;
    }
    final next = siteManager.activeSite;
    if (next == null) {
      session = null;
      api = null;
      authNotice = '已移除当前站点';
      siteRevision++;
      notifyListeners();
      return null;
    }
    try {
      return await _activateSite(next);
    } catch (e) {
      return '切换站点失败：$e';
    }
  }

  Future<String?> _activateSite(SavedHaloSite target) async {
    session = target.toSession();
    api = HaloApiService(
      config: session!,
      onUnauthorized: handleUnauthorized,
    );
    authNotice = null;
    siteRevision++;
    notifyListeners();
    try {
      final fresh = await api!.fetchCurrentUser();
      if (session?.siteUrl == fresh.siteUrl) {
        session = fresh;
        try {
          await siteManager.rememberSession(fresh);
        } catch (_) {
          // The active session is already updated in memory.
        }
        notifyListeners();
      }
      return null;
    } on HaloApiException catch (e) {
      if (e.statusCode == 401) {
        if (session != null) {
          await logout(notice: '该站点登录已过期，请重新登录');
        } else {
          authNotice = '该站点登录已过期，请重新登录';
          notifyListeners();
        }
        return '该站点登录已过期，请重新登录';
      }
      return '站点已切换，但校验登录状态失败：$e';
    } catch (e) {
      if (session == null) return '该站点登录已过期，请重新登录';
      return '站点已切换，但校验登录状态失败：$e';
    }
  }

  Future<void> handleUnauthorized() {
    if (session == null) return Future<void>.value();
    return logout(notice: '登录已过期，请重新登录');
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (themeMode == mode) return;
    themeMode = mode;
    notifyListeners();
    try {
      await storage.saveThemeMode(mode);
    } catch (_) {
      // Keep the in-memory preference for this run.
    }
  }

  Future<void> updateColorPreferences(AppColorPreferences next) async {
    colorPreferences = next;
    notifyListeners();
    try {
      await settingsStorage.saveColorPreferences(next);
    } catch (_) {
      // Keep the in-memory preference for this run.
    }
  }

  Future<void> updateEditorPreferences(EditorPreferences next) async {
    editorPreferences = next;
    notifyListeners();
    try {
      await settingsStorage.save(next);
    } catch (_) {
      // Keep the in-memory preference for this run.
    }
  }

  @override
  void dispose() {
    siteManager.dispose();
    super.dispose();
  }
}
