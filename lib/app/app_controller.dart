import 'dart:async';

import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart' show ChangeNotifier, ThemeMode;

import '../models/halo_session.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';
import '../services/local_draft_service.dart';
import '../services/settings_storage_service.dart';

class AppController extends ChangeNotifier {
  AppController({
    AuthStorageService? storage,
    SettingsStorageService? settingsStorage,
    LocalDraftService? localDrafts,
  }) : storage = storage ?? AuthStorageService(),
       settingsStorage = settingsStorage ?? SettingsStorageService(),
       localDrafts = localDrafts ?? LocalDraftService();

  final AuthStorageService storage;
  final SettingsStorageService settingsStorage;
  final LocalDraftService localDrafts;

  bool initializing = true;
  HaloSession? session;
  HaloApi? api;
  ThemeMode themeMode = ThemeMode.system;
  EditorPreferences editorPreferences = const EditorPreferences();
  String? authNotice;

  bool _clearingSession = false;

  bool get isAuthenticated => session != null && api != null;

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
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  Future<void> completeLogin(HaloSession newSession) async {
    _clearingSession = false;
    try {
      await storage.saveSession(newSession);
    } catch (_) {
      // The live session still works even when secure storage is unavailable.
    }
    session = newSession;
    api = HaloApiService(
      config: newSession,
      onUnauthorized: handleUnauthorized,
    );
    authNotice = null;
    notifyListeners();
  }

  Future<void> logout({String? notice}) async {
    if (_clearingSession) return;
    _clearingSession = true;
    try {
      try {
        await storage.clearSession(keepSiteUrl: true);
      } catch (_) {
        // Local UI state is still signed out below.
      }
      try {
        await CookieManager.instance().deleteAllCookies();
      } catch (_) {
        // Cookie cleanup failure must not trap the user in a signed-in shell.
      }
    } finally {
      session = null;
      api = null;
      authNotice = notice;
      _clearingSession = false;
      notifyListeners();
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

  Future<void> updateEditorPreferences(EditorPreferences next) async {
    editorPreferences = next;
    notifyListeners();
    try {
      await settingsStorage.save(next);
    } catch (_) {
      // Keep the in-memory preference for this run.
    }
  }
}
