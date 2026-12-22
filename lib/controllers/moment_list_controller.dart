import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_moment.dart';
import '../services/halo_api.dart';

class MomentListController extends ChangeNotifier {
  MomentListController({required this.api});

  static const int pageSize = 20;

  final HaloApi api;

  MomentQuery _query = const MomentQuery(size: pageSize);
  List<HaloMoment> _moments = const [];
  final Set<String> _busyNames = <String>{};
  Timer? _searchTimer;

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool _initialized = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  int total = 0;
  bool hasMore = false;

  int _generation = 0;
  int _serverPage = 1;
  bool _disposed = false;

  MomentQuery get query => _query;
  List<HaloMoment> get moments => _moments;
  bool get initialized => _initialized;
  bool isBusy(String name) => _busyNames.contains(name);

  Set<String> get availableTags {
    final tags = <String>{};
    for (final moment in _moments) {
      tags.addAll(moment.tags);
    }
    final sorted = tags.toList()..sort();
    return sorted.toSet();
  }

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    await _reload(keepItems: false);
  }

  Future<void> refresh() => _reload(keepItems: _moments.isNotEmpty);

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _moments.isNotEmpty);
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

  void setVisible(String visible) {
    final next = visible.trim().toUpperCase();
    if (next == _query.visible) return;
    _applyQuery(_query.copyWith(visible: next));
  }

  void setTag(String tag) {
    final next = tag.trim();
    if (next == _query.tag) return;
    _applyQuery(_query.copyWith(tag: next));
  }

  void resetFilters() {
    _searchTimer?.cancel();
    if (!_query.hasFilters) return;
    _applyQuery(const MomentQuery(size: pageSize));
  }

  void _applyQuery(MomentQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    unawaited(_reload(keepItems: false));
  }

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _moments.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _moments = const [];
      total = 0;
      hasMore = false;
      loadMoreError = null;
    }
    _notify();
    try {
      final page = await api.fetchMoments(
        _query.copyWith(page: 1, size: pageSize),
      );
      if (generation != _generation || _disposed) return;
      _moments = page.items;
      total = page.total;
      hasMore = page.hasNext;
      _serverPage = 1;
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
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    if (_disposed || loading || loadingMore || !hasMore || _moments.isEmpty) {
      return;
    }
    final generation = _generation;
    loadingMore = true;
    loadMoreError = null;
    _notify();
    try {
      final nextPage = _serverPage + 1;
      final page = await api.fetchMoments(
        _query.copyWith(page: nextPage, size: pageSize),
      );
      if (generation != _generation || _disposed) return;
      final existing = _moments.map((item) => item.name).toSet();
      final fresh = page.items
          .where((item) => existing.add(item.name))
          .toList(growable: false);
      _moments = <HaloMoment>[..._moments, ...fresh];
      _serverPage = nextPage;
      total = page.total;
      hasMore = page.hasNext && fresh.isNotEmpty;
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

  Future<void> createMoment(HaloMomentDraft draft) async {
    await api.createMoment(draft);
    if (_disposed) return;
    await refresh();
  }

  Future<void> updateMoment(HaloMoment moment, HaloMomentDraft draft) async {
    final updated = await api.updateMoment(moment.name, draft);
    if (_disposed) return;
    final index = _moments.indexWhere((item) => item.name == moment.name);
    if (index >= 0) {
      _moments = <HaloMoment>[
        ..._moments.sublist(0, index),
        updated.name.isEmpty ? moment : updated,
        ..._moments.sublist(index + 1),
      ];
      _notify();
    }
    await refresh();
  }

  HaloMomentDraft _draftFromMoment(
    HaloMoment moment, {
    String? rawText,
    String? visible,
  }) {
    return HaloMomentDraft(
      rawText: rawText ?? moment.plainContent,
      media: moment.media,
      visible: visible ?? moment.visible,
      tags: moment.tags,
      releaseTime: moment.releaseTime,
    );
  }

  Future<void> setVisibility(HaloMoment moment, String visible) async {
    if (_busyNames.contains(moment.name) || _disposed) return;
    _busyNames.add(moment.name);
    _notify();
    try {
      final updated = await api.updateMoment(
        moment.name,
        _draftFromMoment(moment, visible: visible),
      );
      if (_disposed) return;
      final index = _moments.indexWhere((item) => item.name == moment.name);
      if (index >= 0) {
        _moments = <HaloMoment>[
          ..._moments.sublist(0, index),
          updated.name.isEmpty ? moment : updated,
          ..._moments.sublist(index + 1),
        ];
        _notify();
      }
      unawaited(refreshSilently());
    } finally {
      if (!_disposed) {
        _busyNames.remove(moment.name);
        _notify();
      }
    }
  }

  Future<void> deleteMoment(HaloMoment moment) async {
    if (_busyNames.contains(moment.name) || _disposed) return;
    _busyNames.add(moment.name);
    _notify();
    try {
      await api.deleteMoment(moment.name);
      if (_disposed) return;
      _moments = _moments
          .where((item) => item.name != moment.name)
          .toList(growable: false);
      if (total > 0) total = math.max(0, total - 1);
      _notify();
      unawaited(refreshSilently());
    } finally {
      if (!_disposed) {
        _busyNames.remove(moment.name);
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _searchTimer?.cancel();
    super.dispose();
  }
}
