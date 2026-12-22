import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_attachment.dart';
import '../services/halo_api.dart';

class AttachmentBatchResult {
  const AttachmentBatchResult({
    this.succeeded = 0,
    this.failed = 0,
    this.lastError,
  });

  final int succeeded;
  final int failed;
  final String? lastError;

  bool get hasFailures => failed > 0;
}

class AttachmentController extends ChangeNotifier {
  AttachmentController({
    required this.api,
    AttachmentTypeFilter type = AttachmentTypeFilter.all,
  }) : _query = AttachmentQuery(size: pageSize, type: type);

  static const int pageSize = 20;

  final HaloApi api;

  AttachmentQuery _query;
  List<HaloAttachment> _attachments = const [];
  List<HaloAttachmentPolicy> _policies = const [];
  List<HaloAttachmentGroup> _groups = const [];
  final Set<String> _busyNames = <String>{};
  final Map<String, DateTime> _deletedTombstones = <String, DateTime>{};
  Timer? _searchTimer;
  Timer? _uploadRefreshTimer;
  Timer? _deleteRefreshTimer;

  static const Duration _tombstoneTtl = Duration(seconds: 4);

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool scanning = false;
  bool _initialized = false;
  bool metadataLoading = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  String? policyError;
  String? groupError;
  int total = 0;
  bool hasMore = false;

  int _generation = 0;
  int _serverPage = 1;
  List<HaloAttachment>? _scanCache;
  String? _scanKey;
  bool _disposed = false;

  AttachmentQuery get query => _query;
  List<HaloAttachment> get attachments => _attachments;
  List<HaloAttachmentPolicy> get policies => _policies;
  List<HaloAttachmentGroup> get groups => _groups;
  bool get initialized => _initialized;
  bool isBusy(String name) => _busyNames.contains(name);

  String groupDisplayName(String? name) {
    if (name == null || name.isEmpty) return '未分组';
    for (final group in _groups) {
      if (group.name == name) return group.displayName;
    }
    return name;
  }

  String policyDisplayName(String? name) {
    if (name == null || name.isEmpty) return '未知策略';
    for (final policy in _policies) {
      if (policy.name == name) return policy.displayName;
    }
    return name;
  }

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    unawaited(loadMetadata());
    await _reload(keepItems: false);
  }

  Future<void> refresh() {
    if (_policies.isEmpty || _groups.isEmpty) unawaited(loadMetadata());
    return _reload(keepItems: _attachments.isNotEmpty);
  }

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _attachments.isNotEmpty);
  }

  Future<void> loadMetadata() async {
    if (metadataLoading || _disposed) return;
    metadataLoading = true;
    policyError = null;
    groupError = null;
    _notify();
    try {
      final results = await Future.wait<dynamic>([
        _loadPoliciesSafely(),
        _loadGroupsSafely(),
      ]);
      if (_disposed) return;
      _policies = results[0] as List<HaloAttachmentPolicy>;
      _groups = results[1] as List<HaloAttachmentGroup>;
    } finally {
      metadataLoading = false;
      _notify();
    }
  }

  Future<List<HaloAttachmentPolicy>> _loadPoliciesSafely() async {
    try {
      return await api.fetchStoragePolicies();
    } catch (e) {
      if (!_disposed) policyError = e.toString();
      return _policies;
    }
  }

  Future<List<HaloAttachmentGroup>> _loadGroupsSafely() async {
    try {
      return await api.fetchAttachmentGroups();
    } catch (e) {
      if (!_disposed) groupError = e.toString();
      return _groups;
    }
  }

  void setKeyword(String value) {
    _searchTimer?.cancel();
    final next = value.trim();
    if (next == _query.keyword) return;
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      if (_disposed) return;
      _applyQuery(_query.copyWith(keyword: next));
    });
  }

  void submitKeyword(String value) {
    _searchTimer?.cancel();
    final next = value.trim();
    if (next == _query.keyword) {
      refresh();
      return;
    }
    _applyQuery(_query.copyWith(keyword: next));
  }

  void clearKeyword() {
    _searchTimer?.cancel();
    if (_query.keyword.isEmpty) return;
    _applyQuery(_query.copyWith(keyword: ''));
  }

  void setGroupFilter({String? groupName, bool ungroupedOnly = false}) {
    _applyQuery(
      _query.copyWith(groupName: groupName, ungroupedOnly: ungroupedOnly),
    );
  }

  void applyAdvancedFilters({
    required String? policyName,
    required String? groupName,
    required bool ungroupedOnly,
    required AttachmentTypeFilter type,
    required AttachmentSort sort,
  }) {
    _applyQuery(
      _query.copyWith(
        policyName: policyName,
        groupName: groupName,
        ungroupedOnly: ungroupedOnly,
        type: type,
        sort: sort,
      ),
    );
  }

  void resetAdvancedFilters() {
    if (!_query.hasAdvancedFilters) return;
    _applyQuery(
      AttachmentQuery(keyword: _query.keyword, page: 1, size: pageSize),
    );
  }

  void resetAllFilters() {
    _searchTimer?.cancel();
    if (_query.keyword.isEmpty && !_query.hasAdvancedFilters) return;
    _applyQuery(const AttachmentQuery(size: pageSize));
  }

  void _applyQuery(AttachmentQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    _scanCache = null;
    _scanKey = null;
    unawaited(_reload(keepItems: false));
  }

  String _scanKeyFor(AttachmentQuery query) => [
    query.keyword.trim(),
    query.policyName ?? '',
    query.groupName ?? '',
    query.ungroupedOnly,
    query.type.name,
    query.sort.name,
  ].join('|');

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _attachments.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _attachments = const [];
      total = 0;
      hasMore = false;
      loadMoreError = null;
    }
    scanning = _query.requiresLocalScan;
    _notify();

    try {
      if (_query.requiresLocalScan) {
        final all = await api.fetchAttachments(
          _query.copyWith(page: 1, size: 100000),
        );
        if (generation != _generation || _disposed) return;
        final items = _filterTombstones(all.items, pruneMissing: true);
        _scanCache = items;
        _scanKey = _scanKeyFor(_query);
        final end = math.min(pageSize, items.length);
        _attachments = items.sublist(0, end);
        total = items.length;
        hasMore = end < items.length;
        _serverPage = 1;
      } else {
        final page = await api.fetchAttachments(
          _query.copyWith(page: 1, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        final filtered = _filterTombstones(page.items);
        final hiddenCount = page.items.length - filtered.length;
        _attachments = filtered;
        total = math.max(filtered.length, page.total - hiddenCount);
        hasMore = page.hasNext;
        _serverPage = 1;
        _scanCache = null;
        _scanKey = null;
      }
      _initialized = true;
      error = null;
      refreshError = null;
    } catch (e) {
      if (generation != _generation || _disposed) return;
      final message = e.toString();
      if (preserveItems) {
        refreshError = message;
      } else {
        error = message;
        _initialized = true;
      }
    } finally {
      if (generation == _generation && !_disposed) {
        loading = false;
        refreshing = false;
        scanning = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    if (_disposed ||
        loading ||
        loadingMore ||
        !hasMore ||
        _attachments.isEmpty) {
      return;
    }
    final generation = _generation;
    loadingMore = true;
    loadMoreError = null;
    _notify();
    try {
      if (_query.requiresLocalScan) {
        final cached = _scanCache;
        if (cached == null || _scanKey != _scanKeyFor(_query)) {
          _notify();
          return;
        }
        final start = _attachments.length;
        final end = math.min(start + pageSize, cached.length);
        _attachments = <HaloAttachment>[
          ..._attachments,
          ...cached.sublist(start, end),
        ];
        hasMore = end < cached.length;
      } else {
        final nextPage = _serverPage + 1;
        final page = await api.fetchAttachments(
          _query.copyWith(page: nextPage, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        final existing = _attachments.map((item) => item.name).toSet();
        final fresh = _filterTombstones(page.items)
            .where((item) => existing.add(item.name))
            .toList(growable: false);
        _attachments = <HaloAttachment>[..._attachments, ...fresh];
        _serverPage = nextPage;
        total = math.max(_attachments.length, page.total - _activeTombstoneCount());
        hasMore = page.hasNext && fresh.isNotEmpty;
      }
    } catch (e) {
      if (generation == _generation && !_disposed) {
        loadMoreError = e.toString();
      }
    } finally {
      if (generation == _generation && !_disposed) {
        loadingMore = false;
        _notify();
      }
    }
  }

  Future<HaloAttachment> renameAttachment(
    HaloAttachment attachment,
    String displayName,
  ) async {
    return _runAttachmentMutation(attachment, () async {
      final updated = await api.updateAttachment(
        attachment.name,
        displayName: displayName,
      );
      _applyUpdated(updated);
      return updated;
    });
  }

  Future<HaloAttachment> moveAttachment(
    HaloAttachment attachment,
    String? groupName,
  ) async {
    return _runAttachmentMutation(attachment, () async {
      final updated = await api.updateAttachment(
        attachment.name,
        groupName: groupName,
        clearGroup: groupName == null,
      );
      _applyUpdated(updated);
      return updated;
    });
  }

  Future<void> deleteAttachment(HaloAttachment attachment) async {
    await _runAttachmentMutation(
      attachment,
      () async {
        await api.deleteAttachment(attachment.name);
        _markDeleted(attachment.name);
        _dropLocally(attachment.name);
        return attachment;
      },
      reloadAfter: false,
    );
    _scheduleRefreshAfterDelete();
  }

  Future<T> _runAttachmentMutation<T>(
    HaloAttachment attachment,
    Future<T> Function() action, {
    bool reloadAfter = true,
  }) async {
    if (_busyNames.contains(attachment.name) || _disposed) {
      throw StateError('该附件正在处理中');
    }
    _busyNames.add(attachment.name);
    _notify();
    try {
      final result = await action();
      if (!_disposed) {
        _notify();
        if (reloadAfter) {
          unawaited(_reload(keepItems: _attachments.isNotEmpty));
        }
      }
      return result;
    } finally {
      if (!_disposed) {
        _busyNames.remove(attachment.name);
        _notify();
      }
    }
  }

  void _markDeleted(String name) {
    _deletedTombstones[name] = DateTime.now().add(_tombstoneTtl);
  }

  int _activeTombstoneCount() {
    final now = DateTime.now();
    _deletedTombstones.removeWhere((_, expiresAt) => now.isAfter(expiresAt));
    return _deletedTombstones.length;
  }

  List<HaloAttachment> _filterTombstones(
    List<HaloAttachment> items, {
    bool pruneMissing = false,
  }) {
    if (_deletedTombstones.isEmpty) return items;
    final now = DateTime.now();
    _deletedTombstones.removeWhere((_, expiresAt) => now.isAfter(expiresAt));
    if (_deletedTombstones.isEmpty) return items;
    if (pruneMissing) {
      final seenNames = items.map((item) => item.name).toSet();
      _deletedTombstones.removeWhere((name, _) => !seenNames.contains(name));
      if (_deletedTombstones.isEmpty) return items;
    }
    return items
        .where((item) => !_deletedTombstones.containsKey(item.name))
        .toList(growable: false);
  }

  void _scheduleRefreshAfterDelete() {
    _deleteRefreshTimer?.cancel();
    _deleteRefreshTimer = Timer(const Duration(milliseconds: 700), () {
      if (!_disposed && _initialized) {
        unawaited(_reload(keepItems: _attachments.isNotEmpty));
      }
    });
  }

  void _applyUpdated(HaloAttachment updated) {
    final index = _attachments.indexWhere((item) => item.name == updated.name);
    if (index < 0) return;
    final matches =
        (_query.groupName == null || updated.groupName == _query.groupName) &&
        (!_query.ungroupedOnly ||
            updated.groupName == null ||
            updated.groupName!.isEmpty);
    if (!matches) {
      _dropLocally(updated.name);
      return;
    }
    _attachments = <HaloAttachment>[
      ..._attachments.sublist(0, index),
      updated,
      ..._attachments.sublist(index + 1),
    ];
  }

  void _dropLocally(String name) {
    final remaining = _attachments.where((item) => item.name != name).toList();
    if (remaining.length != _attachments.length) {
      _attachments = remaining;
      if (total > 0) total--;
      final cached = _scanCache;
      if (cached != null) {
        _scanCache = cached.where((item) => item.name != name).toList();
      }
    }
  }

  Future<HaloAttachmentGroup> createGroup(String displayName) async {
    final group = await api.createAttachmentGroup(displayName);
    if (_disposed) return group;
    _groups = <HaloAttachmentGroup>[..._groups, group];
    _notify();
    return group;
  }

  Future<HaloAttachmentGroup> renameGroup(
    HaloAttachmentGroup group,
    String displayName,
  ) async {
    final updated = await api.renameAttachmentGroup(group.name, displayName);
    if (_disposed) return updated;
    _groups = [
      for (final item in _groups) item.name == group.name ? updated : item,
    ];
    _notify();
    return updated;
  }

  Future<void> deleteGroup(HaloAttachmentGroup group) async {
    await api.deleteAttachmentGroup(group.name);
    if (_disposed) return;
    _groups = _groups.where((item) => item.name != group.name).toList();
    if (_query.groupName == group.name) {
      _applyQuery(_query.copyWith(groupName: null, ungroupedOnly: false));
    } else {
      _notify();
      unawaited(refreshSilently());
    }
  }

  Future<AttachmentBatchResult> moveAttachments(
    Iterable<HaloAttachment> items,
    String? groupName,
  ) async {
    final list = items.toList(growable: false);
    if (list.isEmpty) return const AttachmentBatchResult();
    final names = list.map((item) => item.name).toSet();
    _busyNames.addAll(names);
    _notify();
    var succeeded = 0;
    var failed = 0;
    String? lastError;
    try {
      for (final item in list) {
        try {
          await api.updateAttachment(
            item.name,
            groupName: groupName,
            clearGroup: groupName == null,
          );
          succeeded++;
        } catch (e) {
          failed++;
          lastError = e.toString();
        }
      }
      if (!_disposed) {
        await _reload(keepItems: _attachments.isNotEmpty);
      }
    } finally {
      if (!_disposed) {
        _busyNames.removeAll(names);
        _notify();
      }
    }
    return AttachmentBatchResult(
      succeeded: succeeded,
      failed: failed,
      lastError: lastError,
    );
  }

  Future<AttachmentBatchResult> deleteAttachments(
    Iterable<HaloAttachment> items,
  ) async {
    final list = items.toList(growable: false);
    if (list.isEmpty) return const AttachmentBatchResult();
    final names = list.map((item) => item.name).toSet();
    _busyNames.addAll(names);
    _notify();
    var succeeded = 0;
    var failed = 0;
    String? lastError;
    try {
      for (final item in list) {
        try {
          await api.deleteAttachment(item.name);
          _markDeleted(item.name);
          _dropLocally(item.name);
          succeeded++;
        } catch (e) {
          failed++;
          lastError = e.toString();
        }
      }
      if (!_disposed) {
        _notify();
        _scheduleRefreshAfterDelete();
      }
    } finally {
      if (!_disposed) {
        _busyNames.removeAll(names);
        _notify();
      }
    }
    return AttachmentBatchResult(
      succeeded: succeeded,
      failed: failed,
      lastError: lastError,
    );
  }

  Future<HaloAttachment?> uploadAttachment({
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
    required String policyName,
    String? groupName,
    UploadProgressCallback? onProgress,
  }) {
    return api.uploadAttachment(
      stream: stream,
      length: length,
      fileName: fileName,
      policyName: policyName,
      groupName: groupName,
      onProgress: onProgress,
    );
  }

  Future<HaloAttachment?> uploadAttachmentFromUrl({
    required String url,
    String? filename,
    required String policyName,
    String? groupName,
  }) {
    return api.uploadAttachmentFromUrl(
      url: url,
      filename: filename,
      policyName: policyName,
      groupName: groupName,
    );
  }

  /// Debounces list refreshes while a multi-file upload queue is running.
  void scheduleRefreshAfterUpload() {
    _uploadRefreshTimer?.cancel();
    _uploadRefreshTimer = Timer(const Duration(milliseconds: 350), () {
      if (!_disposed && _initialized) unawaited(refreshSilently());
    });
  }

  Future<void> retryMetadata() => loadMetadata();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    _uploadRefreshTimer?.cancel();
    _deleteRefreshTimer?.cancel();
    super.dispose();
  }
}
