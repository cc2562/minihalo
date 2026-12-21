import 'package:material_ui/material_ui.dart' show ChangeNotifier, VoidCallback;

import '../models/halo_post.dart';
import '../models/halo_session.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';
import 'editor_bridge_controller.dart';

class EditorController extends ChangeNotifier {
  EditorController({
    required this.api,
    required this.session,
    required this.storage,
    required this.post,
    required this.onSessionExpired,
  }) {
    bridge.addListener(_onBridgeChanged);
  }

  final HaloApi api;
  final HaloSession session;
  final AuthStorageService storage;
  final VoidCallback onSessionExpired;
  final EditorBridgeController bridge = EditorBridgeController();

  HaloPostSummary post;
  bool saving = false;
  bool publishing = false;
  String? lastError;
  bool _saveFailed = false;
  bool _didMutate = false;
  bool _disposed = false;
  String? _snapshotName;
  Future<bool>? _saveTask;

  bool get hasUnsavedChanges => bridge.isReady && bridge.activeState.isDirty;

  Future<bool> hasLiveUnsavedChanges() async {
    final live = await bridge.currentIsDirty();
    return live ?? hasUnsavedChanges;
  }

  bool get isBusy => saving || publishing;
  bool get canLeave => !isBusy && !hasUnsavedChanges;
  bool get didMutate => _didMutate;

  String get statusLabel {
    if (publishing) return '正在发布…';
    if (saving) return '保存中…';
    if (!bridge.isReady) {
      return bridge.lastError != null ? '加载失败' : '正在加载…';
    }
    if (hasUnsavedChanges) {
      return _saveFailed ? '保存失败 · 仍有修改' : '未保存';
    }
    return '已保存';
  }

  void _onBridgeChanged() {
    if (_disposed) return;
    final liveTitle = bridge.activeState.postTitle.trim();
    if (liveTitle.isNotEmpty && liveTitle != post.title) {
      post = post.copyWith(title: liveTitle);
      _didMutate = true;
    }
    notifyListeners();
  }

  Future<bool> saveDraft() {
    final inFlight = _saveTask;
    if (inFlight != null) return inFlight;
    final task = _performSave();
    _saveTask = task;
    return task.whenComplete(() {
      if (identical(_saveTask, task)) _saveTask = null;
    });
  }

  Future<bool> _performSave() async {
    if (_disposed) return false;
    saving = true;
    _saveFailed = false;
    lastError = null;
    _notify();
    try {
      final snapshot = await bridge.captureSnapshot();
      if (snapshot == null) {
        throw const HaloApiException('未能从编辑器读取正文，请确认编辑器已就绪。');
      }
      final saved = await api.saveDraftContent(
        postName: post.name,
        htmlContent: snapshot.html,
        rawType: snapshot.rawType,
        snapshotName: _snapshotName,
      );
      _snapshotName = saved.snapshotName ?? _snapshotName;
      final latestRevision =
          await bridge.currentChangeRevision() ??
          bridge.activeState.changeRevision;
      if (latestRevision == snapshot.changeRevision) {
        await bridge.markClean();
      }
      _didMutate = true;
      return true;
    } catch (e) {
      _saveFailed = true;
      lastError = '保存草稿失败：$e';
      return false;
    } finally {
      saving = false;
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
      await api.publishPost(post.name, headSnapshot: _snapshotName);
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
      final fresh = await api.fetchPostByName(post.name);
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

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    bridge.removeListener(_onBridgeChanged);
    bridge.dispose();
    super.dispose();
  }
}
