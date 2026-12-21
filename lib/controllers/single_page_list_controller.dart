import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_post.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';

class SinglePageListController extends ChangeNotifier {
  SinglePageListController({required this.api});

  static const int pageSize = 20;
  static const int _scanPageSize = 50;

  final HaloApi api;

  PostQuery _query = const PostQuery(size: pageSize);
  List<HaloPostSummary> _pages = const [];
  final Set<String> _busyNames = <String>{};
  Timer? _searchTimer;

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool scanning = false;
  bool _initialized = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  int total = 0;
  bool hasMore = false;

  int _generation = 0;
  int _serverPage = 1;
  List<HaloPostSummary>? _scanFiltered;
  String? _scanKey;
  bool _disposed = false;

  PostQuery get query => _query;
  List<HaloPostSummary> get pages => _pages;
  bool get initialized => _initialized;
  bool get isLocalScanMode => _query.requiresLocalFilter;
  bool isBusy(String name) => _busyNames.contains(name);

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    await _reload(keepItems: false);
  }

  Future<void> refresh() => _reload(keepItems: _pages.isNotEmpty);

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _pages.isNotEmpty);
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

  void setStatus(PostStatusFilter status) {
    if (_query.status == status) return;
    _applyQuery(_query.copyWith(status: status));
  }

  void resetAllFilters() {
    _searchTimer?.cancel();
    if (_query.keyword.isEmpty && _query.status == PostStatusFilter.all) return;
    _applyQuery(const PostQuery(size: pageSize));
  }

  void _applyQuery(PostQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    _scanFiltered = null;
    _scanKey = null;
    unawaited(_reload(keepItems: false));
  }

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _pages.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _pages = const [];
      total = 0;
      hasMore = false;
      loadMoreError = null;
    }
    scanning = _query.requiresLocalFilter;
    _notify();
    try {
      if (_query.requiresLocalFilter) {
        final filtered = await _loadAllAndFilter(generation);
        if (filtered == null || generation != _generation || _disposed) return;
        final end = math.min(pageSize, filtered.length);
        _scanFiltered = filtered;
        _scanKey = _query.scanKey;
        _pages = filtered.sublist(0, end);
        total = filtered.length;
        hasMore = end < filtered.length;
        _serverPage = 1;
      } else {
        final page = await api.fetchSinglePages(
          _query.copyWith(page: 1, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        _pages = page.items;
        total = page.total;
        hasMore = page.hasNext;
        _serverPage = 1;
        _scanFiltered = null;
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

  Future<List<HaloPostSummary>?> _loadAllAndFilter(int generation) async {
    final base = _query.withoutUnsupportedFilters();
    final all = <HaloPostSummary>[];
    var pageNumber = 1;
    var completed = false;
    while (pageNumber <= 100) {
      final page = await api.fetchSinglePages(
        base.copyWith(page: pageNumber, size: _scanPageSize),
      );
      if (generation != _generation || _disposed) return null;
      all.addAll(page.items);
      if (!page.hasNext || page.items.isEmpty) {
        completed = true;
        break;
      }
      pageNumber++;
    }
    if (!completed) {
      throw const HaloApiException('单页面数量过多，无法完成完整扫描。请先使用关键词缩小范围后再筛选。');
    }
    return all
        .where((page) => page.hasUnpublishedChanges)
        .toList(growable: false);
  }

  Future<void> loadMore() async {
    if (_disposed || loading || loadingMore || !hasMore || _pages.isEmpty) {
      return;
    }
    final generation = _generation;
    loadingMore = true;
    loadMoreError = null;
    _notify();
    try {
      if (_query.requiresLocalFilter) {
        final filtered = _scanFiltered;
        if (filtered == null || _scanKey != _query.scanKey) {
          return;
        }
        final start = _pages.length;
        final end = math.min(start + pageSize, filtered.length);
        _pages = <HaloPostSummary>[
          ..._pages,
          ...filtered.sublist(start, end),
        ];
        hasMore = end < filtered.length;
      } else {
        final nextPage = _serverPage + 1;
        final page = await api.fetchSinglePages(
          _query.copyWith(page: nextPage, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        final existing = _pages.map((item) => item.name).toSet();
        final fresh = page.items
            .where((item) => existing.add(item.name))
            .toList(growable: false);
        _pages = <HaloPostSummary>[..._pages, ...fresh];
        _serverPage = nextPage;
        total = page.total;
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

  Future<void> publish(HaloPostSummary page) {
    return _runMutation(
      page,
      () => api.publishSinglePage(page.name, headSnapshot: page.headSnapshot),
    );
  }

  Future<void> unpublish(HaloPostSummary page) {
    final shouldDrop =
        _query.status == PostStatusFilter.published ||
        _query.status == PostStatusFilter.withUnpublishedChanges;
    return _runMutation(
      page,
      () => api.unpublishSinglePage(page.name),
      dropLocally: shouldDrop,
    );
  }

  Future<void> recycle(HaloPostSummary page) {
    return _runMutation(
      page,
      () => api.recycleSinglePage(page.name),
      dropLocally: _query.status != PostStatusFilter.recycleBin,
    );
  }

  Future<void> restore(HaloPostSummary page) {
    return _runMutation(
      page,
      () => api.restoreSinglePage(page.name),
      dropLocally: _query.status == PostStatusFilter.recycleBin,
    );
  }

  Future<void> deletePermanently(HaloPostSummary page) {
    return _runMutation(
      page,
      () => api.deleteSinglePagePermanently(page.name),
      dropLocally: _query.status == PostStatusFilter.recycleBin,
    );
  }

  Future<void> _runMutation(
    HaloPostSummary page,
    Future<void> Function() action, {
    bool dropLocally = false,
  }) async {
    if (_busyNames.contains(page.name) || _disposed) return;
    _busyNames.add(page.name);
    _notify();
    try {
      await action();
      if (_disposed) return;
      if (dropLocally) _dropLocally(page.name);
      _notify();
      unawaited(_reload(keepItems: _pages.isNotEmpty));
    } finally {
      if (!_disposed) {
        _busyNames.remove(page.name);
        _notify();
      }
    }
  }

  void _dropLocally(String name) {
    final remaining = _pages.where((item) => item.name != name).toList();
    if (remaining.length != _pages.length) {
      _pages = remaining;
      if (total > 0) total--;
      final cached = _scanFiltered;
      if (cached != null) {
        _scanFiltered = cached
            .where((item) => item.name != name)
            .toList(growable: false);
      }
      if (total > _pages.length && !_query.requiresLocalFilter) {
        hasMore = true;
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
