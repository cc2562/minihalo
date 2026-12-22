import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/batch_result.dart';
import '../models/halo_comment.dart';
import '../models/halo_stats.dart';
import '../services/halo_api.dart';

class CommentListController extends ChangeNotifier {
  CommentListController({required this.api});

  static const int pageSize = 20;

  final HaloApi api;

  CommentQuery _query = const CommentQuery(size: pageSize);
  List<HaloComment> _comments = const [];
  HaloCommentStatusCounts? _counts;
  final Set<String> _busyNames = <String>{};
  Timer? _searchTimer;

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool scanning = false;
  bool batchRunning = false;
  int batchDone = 0;
  int batchTotal = 0;
  bool _initialized = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  int total = 0;
  bool hasMore = false;

  int _generation = 0;
  int _serverPage = 1;
  List<HaloComment>? _scanCache;
  String? _scanKey;
  bool _disposed = false;

  CommentQuery get query => _query;
  List<HaloComment> get comments => _comments;
  HaloCommentStatusCounts? get counts => _counts;
  bool get initialized => _initialized;
  int? get pendingCount => _counts?.pending;
  bool isBusy(String name) => _busyNames.contains(name);

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    await _reload(keepItems: false);
  }

  Future<void> refresh() => _reload(keepItems: _comments.isNotEmpty);

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _comments.isNotEmpty);
  }

  Future<void> loadCounts() async {
    try {
      final counts = await api.fetchCommentStatusCounts();
      if (_disposed) return;
      _counts = counts;
      _notify();
    } catch (_) {
      // Counts are an enhancement; a permissions failure must not break lists.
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

  void setStatus(CommentStatusFilter status) {
    if (_query.status == status) return;
    _applyQuery(_query.copyWith(status: status));
  }

  void resetFilters() {
    _searchTimer?.cancel();
    if (_query.keyword.isEmpty && _query.status == CommentStatusFilter.all) {
      return;
    }
    _applyQuery(const CommentQuery(size: pageSize));
  }

  void _applyQuery(CommentQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    _scanCache = null;
    _scanKey = null;
    unawaited(_reload(keepItems: false));
  }

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _comments.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _comments = const [];
      total = 0;
      hasMore = false;
      loadMoreError = null;
    }
    scanning = _query.requiresLocalScan;
    _notify();

    try {
      if (_query.requiresLocalScan) {
        final all = await api.fetchComments(
          _query.copyWith(page: 1, size: 100000),
        );
        if (generation != _generation || _disposed) return;
        final items = all.items;
        _scanCache = items;
        _scanKey = _scanKeyFor(_query);
        final end = math.min(pageSize, items.length);
        _comments = items.sublist(0, end);
        total = items.length;
        hasMore = end < items.length;
        _serverPage = 1;
      } else {
        final page = await api.fetchComments(
          _query.copyWith(page: 1, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        _comments = page.items;
        total = page.total;
        hasMore = page.hasNext;
        _serverPage = 1;
        _scanCache = null;
        _scanKey = null;
      }
      _initialized = true;
      error = null;
      refreshError = null;
      unawaited(loadCounts());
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

  String _scanKeyFor(CommentQuery query) =>
      '${query.keyword.trim()}|${query.status.name}';

  Future<void> loadMore() async {
    if (_disposed || loading || loadingMore || !hasMore || _comments.isEmpty) {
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
        final start = _comments.length;
        final end = math.min(start + pageSize, cached.length);
        _comments = <HaloComment>[..._comments, ...cached.sublist(start, end)];
        hasMore = end < cached.length;
      } else {
        final nextPage = _serverPage + 1;
        final page = await api.fetchComments(
          _query.copyWith(page: nextPage, size: pageSize),
        );
        if (generation != _generation || _disposed) return;
        final existing = _comments.map((item) => item.name).toSet();
        final fresh = page.items
            .where((item) => existing.add(item.name))
            .toList(growable: false);
        _comments = <HaloComment>[..._comments, ...fresh];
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

  Future<void> approveComment(HaloComment comment) {
    return _runCommentMutation(
      comment,
      () => api.updateCommentFlags(comment.name, approved: true),
      update: (item) => item.copyWith(approved: true),
      dropWhen: (item) => _query.status == CommentStatusFilter.pending,
    );
  }

  Future<void> hideComment(HaloComment comment) {
    return _runCommentMutation(
      comment,
      () => api.updateCommentFlags(comment.name, hidden: true),
      update: (item) => item.copyWith(hidden: true),
      dropWhen: (item) =>
          _query.status == CommentStatusFilter.pending ||
          _query.status == CommentStatusFilter.approved,
    );
  }

  Future<void> showComment(HaloComment comment) {
    return _runCommentMutation(
      comment,
      () => api.updateCommentFlags(comment.name, hidden: false),
      update: (item) => item.copyWith(hidden: false),
      dropWhen: (item) => _query.status == CommentStatusFilter.hidden,
    );
  }

  Future<void> deleteComment(HaloComment comment) {
    return _runCommentMutation(
      comment,
      () => api.deleteComment(comment.name),
      update: null,
      dropWhen: (_) => true,
    );
  }

  Future<void> _runCommentMutation(
    HaloComment comment,
    Future<void> Function() action, {
    required HaloComment Function(HaloComment)? update,
    required bool Function(HaloComment) dropWhen,
  }) async {
    if (_busyNames.contains(comment.name) || _disposed) return;
    _busyNames.add(comment.name);
    _notify();
    try {
      await action();
      if (_disposed) return;
      final currentIndex = _comments.indexWhere(
        (item) => item.name == comment.name,
      );
      if (currentIndex >= 0) {
        final current = _comments[currentIndex];
        final next = update == null ? null : update(current);
        if (next == null || dropWhen(next)) {
          _dropLocally(comment.name);
        } else {
          _comments = <HaloComment>[
            ..._comments.sublist(0, currentIndex),
            next,
            ..._comments.sublist(currentIndex + 1),
          ];
        }
      }
      _notify();
      unawaited(loadCounts());
      unawaited(_reload(keepItems: _comments.isNotEmpty));
    } finally {
      if (!_disposed) {
        _busyNames.remove(comment.name);
        _notify();
      }
    }
  }

  void _dropLocally(String name) {
    final remaining = _comments.where((item) => item.name != name).toList();
    if (remaining.length != _comments.length) {
      _comments = remaining;
      if (total > 0) total--;
      final cached = _scanCache;
      if (cached != null) {
        _scanCache = cached.where((item) => item.name != name).toList();
      }
    }
  }

  Future<BatchOperationResult> batchApprove(Iterable<HaloComment> comments) {
    return _runBatch(
      comments.toList(growable: false),
      (comment) => api.updateCommentFlags(comment.name, approved: true),
    );
  }

  Future<BatchOperationResult> batchHide(Iterable<HaloComment> comments) {
    return _runBatch(
      comments.toList(growable: false),
      (comment) => api.updateCommentFlags(comment.name, hidden: true),
    );
  }

  Future<BatchOperationResult> batchDelete(Iterable<HaloComment> comments) {
    return _runBatch(
      comments.toList(growable: false),
      (comment) => api.deleteComment(comment.name),
    );
  }

  Future<BatchOperationResult> _runBatch(
    List<HaloComment> items,
    Future<void> Function(HaloComment) action, {
    int concurrency = 3,
  }) async {
    if (batchRunning || _disposed || items.isEmpty) {
      return const BatchOperationResult();
    }
    batchRunning = true;
    batchDone = 0;
    batchTotal = items.length;
    _notify();
    var succeeded = 0;
    var failed = 0;
    String? lastError;
    var index = 0;
    try {
      Future<void> worker() async {
        while (true) {
          if (index >= items.length) return;
          final item = items[index++];
          try {
            await action(item);
            succeeded++;
          } catch (e) {
            failed++;
            lastError ??= e.toString();
          }
          if (batchDone < batchTotal) batchDone++;
          _notify();
        }
      }

      final workerCount = math.min(concurrency, items.length);
      await Future.wait(List.generate(workerCount, (_) => worker()));
      if (_disposed) {
        return BatchOperationResult(
          succeeded: succeeded,
          failed: failed,
          lastError: lastError,
        );
      }
      await _reload(keepItems: _comments.isNotEmpty);
      unawaited(loadCounts());
      return BatchOperationResult(
        succeeded: succeeded,
        failed: failed,
        lastError: lastError,
      );
    } finally {
      if (!_disposed) {
        batchRunning = false;
        batchDone = 0;
        batchTotal = 0;
        _notify();
      }
    }
  }

  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  }) {
    return api.fetchReplies(commentName, page: page, size: size);
  }

  Future<HaloReply> createReply(
    String commentName,
    String raw, {
    String? quoteReply,
  }) async {
    final reply = await api.createReply(
      commentName,
      raw: raw,
      quoteReply: quoteReply,
    );
    _refreshAfterReplyChange();
    return reply;
  }

  Future<void> approveReply(HaloReply reply) async {
    await api.updateReplyFlags(reply.name, approved: true);
    _refreshAfterReplyChange();
  }

  Future<void> hideReply(HaloReply reply, {required bool hidden}) async {
    await api.updateReplyFlags(reply.name, hidden: hidden);
    _refreshAfterReplyChange();
  }

  Future<void> deleteReply(HaloReply reply) async {
    await api.deleteReply(reply.name);
    _refreshAfterReplyChange();
  }

  void _refreshAfterReplyChange() {
    if (_disposed) return;
    unawaited(loadCounts());
    unawaited(refreshSilently());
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
