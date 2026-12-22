import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier, VoidCallback;

import '../models/editor_target.dart';
import '../models/halo_local_draft.dart';
import '../models/halo_post.dart';
import '../models/halo_post_settings.dart';
import '../models/halo_session.dart';
import '../models/halo_taxonomy.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';
import '../services/local_draft_service.dart';
import '../services/settings_storage_service.dart';
import '../utils/json_parse.dart';
import 'editor_bridge_controller.dart';

class EditorController extends ChangeNotifier {
  EditorController({
    required this.api,
    required this.session,
    required this.storage,
    required this.post,
    required this.onSessionExpired,
    this.target = EditorTargetType.post,
    LocalDraftService? localDrafts,
    this.preferences = const EditorPreferences(),
    EditorBridgeController? bridge,
  }) : localDrafts = localDrafts ?? LocalDraftService(),
       bridge = bridge ?? EditorBridgeController() {
    this.bridge.addListener(_onBridgeChanged);
  }

  final HaloApi api;
  final HaloSession session;
  final AuthStorageService storage;
  final VoidCallback onSessionExpired;
  final EditorTargetType target;
  final LocalDraftService localDrafts;
  EditorPreferences preferences;
  final EditorBridgeController bridge;

  HaloPostSummary post;
  bool saving = false;
  bool autoSaving = false;
  bool publishing = false;
  String? lastError;
  String? lastAutoSaveNotice;
  int autoSaveNoticeRevision = 0;
  DateTime? lastSavedAt;
  LocalDraftBackup? pendingLocalBackup;
  bool localBackupChecked = false;
  bool _saveFailed = false;
  bool _didMutate = false;
  bool _disposed = false;
  bool _lastDirty = false;
  int _lastContentRevision = -1;
  String? _snapshotName;
  Future<bool>? _saveTask;
  Timer? _autoSaveTimer;
  Timer? _localBackupTimer;

  bool get hasUnsavedChanges => bridge.isReady && bridge.activeState.isDirty;

  Future<bool> hasLiveUnsavedChanges() async {
    final live = await bridge.currentIsDirty();
    return live ?? hasUnsavedChanges;
  }

  bool get isBusy => saving || publishing || autoSaving;
  bool get canLeave => !isBusy && !hasUnsavedChanges;
  bool get didMutate => _didMutate;

  String get statusLabel {
    if (autoSaving) return '自动保存中…';
    if (publishing) return '正在发布…';
    if (saving) return '保存中…';
    if (!bridge.isReady) {
      return bridge.lastError != null ? '加载失败' : '正在加载…';
    }
    if (hasUnsavedChanges) {
      return _saveFailed ? '保存失败 · 仍有修改' : '未保存';
    }
    final savedAt = lastSavedAt;
    if (savedAt != null) {
      return '已保存 · ${_formatTime(savedAt)}';
    }
    return '已保存';
  }

  String _formatTime(DateTime time) {
    final local = time.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  void _onBridgeChanged() {
    if (_disposed) return;
    final liveTitle = bridge.activeState.postTitle.trim();
    if (liveTitle.isNotEmpty && liveTitle != post.title) {
      post = post.copyWith(title: liveTitle);
      _didMutate = true;
    }

    final state = bridge.activeState;
    final dirty = bridge.isReady && state.isDirty;
    final revision = state.changeRevision;
    if (dirty && (revision != _lastContentRevision || !_lastDirty)) {
      _lastContentRevision = revision;
      _scheduleLocalBackup();
      _scheduleAutoSave();
    } else if (!dirty) {
      _cancelTimers();
    }
    _lastDirty = dirty;
    if (!_disposed) notifyListeners();
  }

  void _cancelTimers() {
    _autoSaveTimer?.cancel();
    _autoSaveTimer = null;
    _localBackupTimer?.cancel();
    _localBackupTimer = null;
  }

  void _scheduleLocalBackup() {
    _localBackupTimer?.cancel();
    _localBackupTimer = Timer(const Duration(seconds: 2), () {
      unawaited(flushLocalBackup());
    });
  }

  void _scheduleAutoSave() {
    _autoSaveTimer?.cancel();
    if (!preferences.autoSaveEnabled) return;
    _autoSaveTimer = Timer(preferences.autoSaveInterval, () async {
      if (_disposed || isBusy || !bridge.isReady) return;
      final dirty = await bridge.currentIsDirty();
      if (dirty != true || _disposed || isBusy) return;
      await saveDraft(autoSave: true);
    });
  }

  Future<void> flushLocalBackup() async {
    if (_disposed || !bridge.isReady) return;
    final dirty = await bridge.currentIsDirty();
    if (dirty != true) return;
    final snapshot = await bridge.captureSnapshot();
    if (snapshot == null || snapshot.html.isEmpty) return;
    final liveTitle = bridge.activeState.postTitle.trim();
    final backup = LocalDraftBackup(
      siteUrl: session.siteUrl,
      targetType: target,
      name: post.name,
      title: liveTitle.isNotEmpty ? liveTitle : post.title,
      html: snapshot.html,
      baseSnapshot: _snapshotName,
      savedAt: DateTime.now(),
    );
    try {
      await localDrafts.save(backup);
    } catch (_) {
      // Local backup failure must never interrupt editing or cloud saves.
    }
  }

  Future<LocalDraftBackup?> loadLocalBackup() async {
    if (localBackupChecked) return pendingLocalBackup;
    localBackupChecked = true;
    try {
      pendingLocalBackup = await localDrafts.load(
        siteUrl: session.siteUrl,
        targetType: target,
        name: post.name,
      );
    } catch (_) {
      pendingLocalBackup = null;
    }
    return pendingLocalBackup;
  }

  Future<bool> restoreLocalBackup(LocalDraftBackup backup) async {
    final result = await bridge.setContent(backup.html);
    if (_disposed) return false;
    final ok = result?['ok'] == true;
    if (ok) {
      pendingLocalBackup = backup;
      _saveFailed = false;
      _didMutate = true;
      _lastDirty = true;
      _lastContentRevision = -1;
      _scheduleLocalBackup();
      _scheduleAutoSave();
      notifyListeners();
    }
    return ok;
  }

  Future<void> discardLocalBackup(LocalDraftBackup backup) async {
    pendingLocalBackup = null;
    await clearStoredLocalBackup();
    if (!_disposed) notifyListeners();
  }

  Future<void> clearStoredLocalBackup() async {
    pendingLocalBackup = null;
    try {
      await localDrafts.remove(
        siteUrl: session.siteUrl,
        targetType: target,
        name: post.name,
      );
    } catch (_) {
      // Ignore corrupted or unavailable preference storage.
    }
  }

  Future<bool> saveDraft({bool autoSave = false}) {
    final inFlight = _saveTask;
    if (inFlight != null) return inFlight;
    final task = _performSave(autoSave: autoSave);
    _saveTask = task;
    return task.whenComplete(() {
      if (identical(_saveTask, task)) _saveTask = null;
    });
  }

  Future<bool> _performSave({required bool autoSave}) async {
    if (_disposed) return false;
    saving = true;
    autoSaving = autoSave;
    _saveFailed = false;
    lastError = null;
    _notify();
    try {
      final snapshot = await bridge.captureSnapshot();
      if (snapshot == null) {
        throw const HaloApiException('未能从编辑器读取正文，请确认编辑器已就绪。');
      }
      final saved = target == EditorTargetType.post
          ? await api.saveDraftContent(
              postName: post.name,
              htmlContent: snapshot.html,
              rawType: snapshot.rawType,
              snapshotName: _snapshotName,
            )
          : await api.saveSinglePageContent(
              pageName: post.name,
              htmlContent: snapshot.html,
              rawType: snapshot.rawType,
              snapshotName: _snapshotName,
            );
      _snapshotName = saved.snapshotName ?? _snapshotName;
      lastSavedAt = DateTime.now();
      final latestRevision =
          await bridge.currentChangeRevision() ??
          bridge.activeState.changeRevision;
      if (latestRevision == snapshot.changeRevision) {
        await bridge.markClean();
      }
      _didMutate = true;
      final stillDirty =
          await bridge.currentIsDirty() ?? bridge.activeState.isDirty;
      if (!stillDirty) {
        pendingLocalBackup = null;
        try {
          await localDrafts.remove(
            siteUrl: session.siteUrl,
            targetType: target,
            name: post.name,
          );
        } catch (_) {
          // Cloud save already succeeded; a stale local backup is harmless.
        }
        _cancelTimers();
      } else {
        _scheduleLocalBackup();
        _scheduleAutoSave();
      }
      return true;
    } catch (e) {
      _saveFailed = true;
      lastError = '保存草稿失败：$e';
      if (autoSave) {
        lastAutoSaveNotice = '自动保存失败，已保留本地备份';
        autoSaveNoticeRevision += 1;
      }
      return false;
    } finally {
      saving = false;
      autoSaving = false;
      _notify();
    }
  }

  Future<bool> publish() async {
    if (publishing || _disposed) return false;
    publishing = true;
    lastError = null;
    _notify();
    try {
      var saved = await saveDraft();
      if (saved) {
        // A second pass closes the gap when the author kept typing during save.
        final dirtyAfterFirst = await bridge.currentIsDirty();
        if (dirtyAfterFirst == true) {
          saved = await saveDraft();
        }
      }
      if (!saved) {
        lastError = '${lastError ?? '保存草稿失败'}，未执行发布。';
        return false;
      }
      final stillDirty = await bridge.currentIsDirty();
      if (stillDirty == true) {
        lastError = '发布前仍有未保存的修改，请稍后重试。';
        return false;
      }
      if (target == EditorTargetType.post) {
        await api.publishPost(post.name, headSnapshot: _snapshotName);
      } else {
        await api.publishSinglePage(post.name);
      }
      _didMutate = true;
      await _refreshSummaryAfterPublish();
      return true;
    } catch (e) {
      lastError = '发布失败：$e';
      return false;
    } finally {
      publishing = false;
      _notify();
    }
  }

  Future<void> _refreshSummaryAfterPublish() async {
    try {
      final fresh = target == EditorTargetType.post
          ? await api.fetchPostByName(post.name)
          : await api.fetchSinglePageByName(post.name);
      if (fresh != null) {
        post = fresh;
        _snapshotName = fresh.headSnapshot ?? _snapshotName;
        return;
      }
    } catch (_) {
      // Publishing already succeeded; keep local state usable.
    }
    post = post.copyWith(
      published: true,
      inProgress: false,
      phase: 'PUBLISHED',
    );
  }

  Future<Map<String, dynamic>?> openPostSettings() => bridge.openPostSettings();

  Future<HaloPostSettings> loadPostSettings() {
    return api.fetchPostSettings(post.name);
  }

  /// Saves native article settings through a fresh GET + PUT, then reloads the
  /// Halo WebView editor so its in-memory post state (cover, tags, categories,
  /// visibility, etc.) picks up the saved values instead of overwriting them
  /// with stale data on a later WebView save. Unsaved editor content is
  /// restored after the reload.
  Future<HaloPostSettings> savePostSettings(HaloPostSettings settings) async {
    EditorSnapshot? unsavedSnapshot;
    var hadUnsavedContent = false;
    try {
      final liveDirty = await bridge.currentIsDirty();
      hadUnsavedContent = liveDirty ?? bridge.activeState.isDirty;
      if (hadUnsavedContent) {
        unsavedSnapshot = await bridge.captureSnapshot();
        await flushLocalBackup();
      }
    } catch (_) {
      hadUnsavedContent = false;
    }
    final saved = await api.updatePostSettings(post.name, settings);
    if (_disposed) return saved;
    final title = saved.title.trim().isNotEmpty
        ? saved.title.trim()
        : post.title;
    post = post.copyWith(
      title: title,
      cover: saved.cover,
      pinned: saved.pinned,
      excerpt: saved.excerptAutoGenerate
          ? post.excerpt
          : stripHtml(saved.excerptRaw),
      categories: saved.categoryNames
          .map((name) => HaloCategory(name: name, displayName: name))
          .toList(growable: false),
      tags: saved.tagNames
          .map((name) => HaloTag(name: name, displayName: name))
          .toList(growable: false),
    );
    _didMutate = true;
    _notify();
    try {
      final fresh = await api.fetchPostByName(post.name);
      if (fresh != null && !_disposed) {
        post = fresh;
        _snapshotName = fresh.headSnapshot ?? _snapshotName;
        _notify();
      }
    } catch (_) {
      // Keep local fields when refreshing the summary is temporarily unavailable.
    }
    if (_disposed) return saved;
    final reloaded = await bridge.reloadAndWait();
    if (_disposed) return saved;
    if (!reloaded) {
      try {
        await bridge.setTitle(title);
      } catch (_) {
        // The native setting is already saved; sync is best-effort.
      }
      return saved;
    }
    if (hadUnsavedContent && unsavedSnapshot != null) {
      final restored = await bridge.setContent(unsavedSnapshot.html);
      if (_disposed) return saved;
      if (restored?['ok'] != true) {
        lastError = '文章设置已保存，但未能恢复编辑器中的未保存正文，可从本地备份恢复。';
        _notify();
      } else {
        _lastDirty = true;
        _lastContentRevision = -1;
        _scheduleLocalBackup();
        _scheduleAutoSave();
        _notify();
      }
    }
    return saved;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelTimers();
    bridge.removeListener(_onBridgeChanged);
    bridge.dispose();
    super.dispose();
  }
}
