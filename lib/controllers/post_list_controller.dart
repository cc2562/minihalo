import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_post.dart';
import '../models/halo_taxonomy.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';

class PostListController extends ChangeNotifier {
  PostListController({required this.api});

  static const int pageSize = 20;
  static const int _scanPageSize = 50;

  final HaloApi api;

  PostQuery _query = const PostQuery(size: pageSize);
  List<HaloPostSummary> _posts = const [];
  List<HaloCategory> _categories = const [];
  List<HaloTag> _tags = const [];
  final Set<String> _busyNames = <String>{};
  Timer? _searchTimer;

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool scanning = false;
  bool _initialized = false;
  bool taxonomyLoading = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  String? taxonomyError;
  int total = 0;
  bool hasMore = false;

  int _generation = 0;
  int _serverPage = 1;
  List<HaloPostSummary>? _scanFiltered;
  String? _scanKey;
  bool _disposed = false;

  PostQuery get query => _query;
  List<HaloPostSummary> get posts => _posts;
  List<HaloCategory> get categories => _categories;
  List<HaloTag> get tags => _tags;
  bool get initialized => _initialized;
  Set<String> get busyNames => _busyNames;
  bool get isLocalScanMode => _query.requiresLocalFilter;

  bool isBusy(String name) => _busyNames.contains(name);

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    await _reload(keepItems: false);
  }

  Future<void> refresh() {
    return _reload(keepItems: _posts.isNotEmpty);
  }

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _posts.isNotEmpty);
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

  void applyAdvancedFilters({
    required String? categoryName,
    required Set<String> tagNames,
    required PostSort sort,
  }) {
    _applyQuery(
      _query.copyWith(
        categoryName: categoryName,
        tagNames: Set<String>.unmodifiable(tagNames),
        sort: sort,
      ),
    );
  }

  void resetAdvancedFilters() {
    if (!_query.hasAdvancedFilters) return;
    _applyQuery(
      _query.copyWith(
        categoryName: null,
        tagNames: const <String>{},
        sort: PostSort.publishTimeDesc,
      ),
    );
  }

  void resetAllFilters() {
    _searchTimer?.cancel();
    if (_query.keyword.isEmpty &&
        _query.status == PostStatusFilter.all &&
        !_query.hasAdvancedFilters) {
      return;
    }
    _applyQuery(const PostQuery(size: pageSize));
  }

  void _applyQuery(PostQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    _invalidateScanCache();
    unawaited(_reload(keepItems: false));
  }

  void _invalidateScanCache() {
    _scanFiltered = null;
    _scanKey = null;
  }

  Future<void> loadTaxonomy() async {
    if (taxonomyLoading) return;
    taxonomyLoading = true;
    taxonomyError = null;
    _notify();
    try {
      final results = await Future.wait<dynamic>([
        api.fetchCategories(),
        api.fetchTags(),
      ]);
      if (_disposed) return;
      _categories = results[0] as List<HaloCategory>;
      _tags = results[1] as List<HaloTag>;
    } catch (e) {
      if (!_disposed) taxonomyError = e.toString();
    } finally {
      taxonomyLoading = false;
      _notify();
    }
  }

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _posts.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _posts = const [];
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
        _posts = filtered.sublist(0, end);
        total = filtered.length;
        hasMore = end < filtered.length;
        _serverPage = 1;
      } else {
        final page = await api.fetchPosts(
          _query.copyWith(page: 1, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        _posts = page.items;
        total = page.total;
        hasMore = page.hasNext;
        _serverPage = 1;
        _invalidateScanCache();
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
      final page = await api.fetchPosts(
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
      throw const HaloApiException('文章数量过多，无法完成完整扫描。请先使用关键词或分类缩小范围后再筛选。');
    }
    return all.where(_matchesLocalFilters).toList(growable: false);
  }

  bool _matchesLocalFilters(HaloPostSummary post) {
    if (_query.tagNames.isNotEmpty) {
      final names = post.tags.map((tag) => tag.name).toSet();
      if (!_query.tagNames.every(names.contains)) return false;
    }
    if (_query.status == PostStatusFilter.withUnpublishedChanges &&
        !post.hasUnpublishedChanges) {
      return false;
    }
    return true;
  }

  Future<void> loadMore() async {
    if (_disposed || loading || loadingMore || !hasMore || _posts.isEmpty) {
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
          _notify();
          return;
        }
        final start = _posts.length;
        final end = math.min(start + pageSize, filtered.length);
        _posts = <HaloPostSummary>[..._posts, ...filtered.sublist(start, end)];
        hasMore = end < filtered.length;
      } else {
        final nextPage = _serverPage + 1;
        final page = await api.fetchPosts(
          _query.copyWith(page: nextPage, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        final existing = _posts.map((post) => post.name).toSet();
        final fresh = page.items
            .where((post) => existing.add(post.name))
            .toList(growable: false);
        _posts = <HaloPostSummary>[..._posts, ...fresh];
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

  Future<void> publish(HaloPostSummary post) {
    return _runMutation(
      post,
      () => api.publishPost(post.name, headSnapshot: post.headSnapshot),
    );
  }

  Future<void> unpublish(HaloPostSummary post) {
    final shouldDrop =
        _query.status == PostStatusFilter.published ||
        _query.status == PostStatusFilter.withUnpublishedChanges;
    return _runMutation(
      post,
      () => api.unpublishPost(post.name),
      dropLocally: shouldDrop,
    );
  }

  Future<void> recycle(HaloPostSummary post) {
    return _runMutation(
      post,
      () => api.recyclePost(post.name),
      dropLocally: _query.status != PostStatusFilter.recycleBin,
    );
  }

  Future<void> restore(HaloPostSummary post) {
    return _runMutation(
      post,
      () => api.restorePost(post.name),
      dropLocally: _query.status == PostStatusFilter.recycleBin,
    );
  }

  Future<void> deletePermanently(HaloPostSummary post) {
    return _runMutation(
      post,
      () => api.deletePostPermanently(post.name),
      dropLocally: _query.status == PostStatusFilter.recycleBin,
    );
  }

  Future<void> _runMutation(
    HaloPostSummary post,
    Future<void> Function() action, {
    bool dropLocally = false,
  }) async {
    if (_busyNames.contains(post.name) || _disposed) return;
    _busyNames.add(post.name);
    _notify();
    try {
      await action();
      if (_disposed) return;
      if (dropLocally) _dropLocally(post.name);
      _notify();
      unawaited(_reload(keepItems: _posts.isNotEmpty));
    } finally {
      if (!_disposed) {
        _busyNames.remove(post.name);
        _notify();
      }
    }
  }

  void _dropLocally(String name) {
    final remaining = _posts.where((post) => post.name != name).toList();
    if (remaining.length != _posts.length) {
      _posts = remaining;
      if (total > 0) total--;
      final cached = _scanFiltered;
      if (cached != null) {
        _scanFiltered = cached
            .where((post) => post.name != name)
            .toList(growable: false);
      }
      if (total > _posts.length && !_query.requiresLocalFilter) {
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
