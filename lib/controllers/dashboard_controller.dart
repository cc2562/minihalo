import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_comment.dart';
import '../models/halo_post.dart';
import '../models/halo_stats.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api.dart';

class DashboardData {
  const DashboardData({
    required this.stats,
    required this.pendingComments,
    required this.recentPosts,
    required this.recentComments,
    required this.continuePost,
    this.momentsAvailable = false,
    this.linksAvailable = false,
  });

  final HaloDashboardStats stats;
  final int? pendingComments;
  final List<HaloPostSummary> recentPosts;
  final List<HaloComment> recentComments;
  final HaloPostSummary? continuePost;
  final bool momentsAvailable;
  final bool linksAvailable;
}

class DashboardController extends ChangeNotifier {
  DashboardController({required this.api, required this.storage});

  final HaloApi api;
  final AuthStorageService storage;

  DashboardData? data;
  bool loading = false;
  bool refreshing = false;
  String? error;
  String? refreshError;

  int _generation = 0;
  bool _disposed = false;
  bool _refreshQueued = false;

  Future<void> load() async {
    if (loading || refreshing || _disposed) {
      _refreshQueued = true;
      return;
    }
    final hadData = data != null;
    loading = !hadData;
    refreshing = hadData;
    if (!hadData) error = null;
    refreshError = null;
    _notify();
    final generation = ++_generation;

    try {
      final results = await Future.wait<dynamic>([
        api.fetchStats(),
        api.fetchPosts(
          const PostQuery(sort: PostSort.creationTimeDesc, page: 1, size: 5),
        ),
        _loadPendingComments(),
        _loadRecentComments(),
        _loadContinuePost(),
        _probeMoments(),
        _probeLinks(),
      ]);
      if (generation != _generation || _disposed) return;

      final stats = results[0] as HaloDashboardStats;
      final page = results[1] as HaloPostPage;
      final pending = results[2] as int?;
      final comments = results[3] as List<HaloComment>;
      final continueResult = results[4] as _ContinueResult;
      final momentsAvailable = results[5] as bool;
      final linksAvailable = results[6] as bool;

      data = DashboardData(
        stats: stats,
        pendingComments: pending,
        recentPosts: page.items.take(5).toList(growable: false),
        recentComments: comments.take(5).toList(growable: false),
        continuePost: continueResult.post,
        momentsAvailable: momentsAvailable,
        linksAvailable: linksAvailable,
      );
      error = null;
    } catch (e) {
      if (generation != _generation || _disposed) return;
      final message = e.toString();
      if (data == null) {
        error = message;
      } else {
        refreshError = message;
      }
    } finally {
      if (generation == _generation && !_disposed) {
        loading = false;
        refreshing = false;
        _notify();
        if (_refreshQueued) {
          _refreshQueued = false;
          unawaited(load());
        }
      }
    }
  }

  Future<void> refresh() => load();

  Future<int?> _loadPendingComments() async {
    try {
      final counts = await api.fetchCommentStatusCounts();
      return counts.pending;
    } catch (_) {
      return null;
    }
  }

  Future<List<HaloComment>> _loadRecentComments() async {
    try {
      return await api.fetchRecentComments(size: 5);
    } catch (_) {
      // Comment permissions are optional for the dashboard.
      return const [];
    }
  }

  Future<bool> _probeMoments() async {
    try {
      return await api.probeMomentsPlugin();
    } catch (_) {
      // An uninstalled plugin (404/405) or probe failure stays silent.
      return false;
    }
  }

  Future<bool> _probeLinks() async {
    try {
      return await api.probeLinksPlugin();
    } catch (_) {
      return false;
    }
  }

  Future<_ContinueResult> _loadContinuePost() async {
    try {
      final name = await storage.loadLastPostName();
      if (name == null || name.trim().isEmpty) {
        return const _ContinueResult(post: null);
      }
      final post = await api.fetchPostByName(name);
      if (post == null || post.deleted) {
        await storage.clearLastPostName();
        return const _ContinueResult(post: null);
      }
      return _ContinueResult(post: post);
    } catch (_) {
      return const _ContinueResult(post: null);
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

class _ContinueResult {
  const _ContinueResult({required this.post});

  final HaloPostSummary? post;
}
