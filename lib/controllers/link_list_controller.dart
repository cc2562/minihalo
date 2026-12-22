import 'dart:async';

import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_link.dart';
import '../services/halo_api.dart';
import '../services/halo_api_service.dart';

class LinkListController extends ChangeNotifier {
  LinkListController({required this.api});

  static const int pageSize = 20;

  final HaloApi api;

  LinkQuery _query = const LinkQuery(size: pageSize);
  List<HaloLink> _links = const [];
  List<HaloLinkGroup> _groups = const [];
  List<HaloLinkApplication> _applications = const [];
  final Set<String> _busyNames = <String>{};
  final Set<String> _busyApplicationNames = <String>{};
  Timer? _searchTimer;

  bool loading = false;
  bool loadingMore = false;
  bool refreshing = false;
  bool _initialized = false;
  bool metadataLoading = false;
  bool mutating = false;
  String? error;
  String? refreshError;
  String? loadMoreError;
  String? groupError;
  int total = 0;
  bool hasMore = false;

  bool applicationsLoading = false;
  bool applicationsLoadingMore = false;
  bool applicationsLoaded = false;
  bool applicationsUnsupported = false;
  bool applicationsHasMore = false;
  String? applicationsError;
  int applicationsTotal = 0;

  int _generation = 0;
  int _applicationsGeneration = 0;
  int _serverPage = 1;
  int _applicationsPage = 1;
  bool _disposed = false;

  LinkQuery get query => _query;
  List<HaloLink> get links => _links;
  List<HaloLinkGroup> get groups => _groups;
  List<HaloLinkApplication> get applications => _applications;
  bool get initialized => _initialized;
  bool isBusy(String name) => _busyNames.contains(name);
  bool isApplicationBusy(String name) =>
      _busyApplicationNames.contains(name);

  int get pendingApplicationsCount =>
      applicationsTotal > 0 ? applicationsTotal : _applications.length;

  String groupDisplayName(String? name) {
    if (name == null || name.isEmpty) return '未分组';
    for (final group in _groups) {
      if (group.name == name) return group.displayName;
    }
    return name;
  }

  Future<void> ensureLoaded() async {
    if (_initialized || loading) return;
    await Future.wait([_reload(keepItems: false), loadGroups()]);
  }

  Future<void> refresh() async {
    await Future.wait([_reload(keepItems: _links.isNotEmpty), loadGroups()]);
  }

  Future<void> refreshSilently() async {
    if (!_initialized) return;
    await _reload(keepItems: _links.isNotEmpty);
  }

  Future<void> loadGroups() async {
    if (metadataLoading || _disposed) return;
    metadataLoading = true;
    groupError = null;
    _notify();
    try {
      final groups = await api.fetchLinkGroups();
      if (_disposed) return;
      _groups = groups;
    } catch (e) {
      if (!_disposed) groupError = e.toString();
    } finally {
      metadataLoading = false;
      _notify();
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

  void setGroup(String? groupName) {
    final next = groupName?.trim().isEmpty == true ? null : groupName?.trim();
    if (next == _query.groupName) return;
    _applyQuery(_query.copyWith(groupName: next));
  }

  void resetFilters() {
    _searchTimer?.cancel();
    if (!_query.hasFilters) return;
    _applyQuery(const LinkQuery(size: pageSize));
  }

  void _applyQuery(LinkQuery next) {
    _query = next.copyWith(page: 1, size: pageSize);
    unawaited(_reload(keepItems: false));
  }

  Future<void> _reload({required bool keepItems}) async {
    if (_disposed) return;
    final generation = ++_generation;
    final preserveItems = keepItems && _links.isNotEmpty;
    if (preserveItems) {
      refreshing = true;
      refreshError = null;
    } else {
      loading = true;
      error = null;
      _links = const [];
      total = 0;
      hasMore = false;
      loadMoreError = null;
    }
    _notify();
    try {
      final page = await api.fetchLinks(
        _query.copyWith(page: 1, size: pageSize),
      );
      if (generation != _generation || _disposed) return;
      _links = page.items;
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
    if (_disposed || loading || loadingMore || !hasMore || _links.isEmpty) {
      return;
    }
    final generation = _generation;
    loadingMore = true;
    loadMoreError = null;
    _notify();
    try {
      final nextPage = _serverPage + 1;
      final page = await api.fetchLinks(
        _query.copyWith(page: nextPage, size: pageSize),
      );
      if (generation != _generation || _disposed) return;
      final existing = _links.map((item) => item.name).toSet();
      final fresh = page.items
          .where((item) => existing.add(item.name))
          .toList(growable: false);
      _links = <HaloLink>[..._links, ...fresh];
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

  HaloLinkDraft _draftFromLink(
    HaloLink link, {
    String? groupName,
    bool replaceGroup = false,
  }) {
    return HaloLinkDraft(
      displayName: link.displayName,
      url: link.url,
      logo: link.logo,
      description: link.description,
      priority: link.priority,
      groupName: replaceGroup ? groupName : link.groupName,
    );
  }

  Future<void> createLink(HaloLinkDraft draft) async {
    if (mutating || _disposed) throw StateError('正在处理中');
    mutating = true;
    _notify();
    try {
      await api.createLink(draft);
      if (_disposed) return;
      await _reload(keepItems: _links.isNotEmpty);
    } finally {
      mutating = false;
      _notify();
    }
  }

  Future<void> updateLink(HaloLink link, HaloLinkDraft draft) async {
    if (mutating || _disposed) throw StateError('正在处理中');
    mutating = true;
    _notify();
    try {
      final updated = await api.updateLink(link.name, draft);
      if (_disposed) return;
      final index = _links.indexWhere((item) => item.name == link.name);
      if (index >= 0) {
        _links = <HaloLink>[
          ..._links.sublist(0, index),
          updated.name.isEmpty ? link : updated,
          ..._links.sublist(index + 1),
        ];
        _notify();
      }
      await _reload(keepItems: _links.isNotEmpty);
    } finally {
      mutating = false;
      _notify();
    }
  }

  Future<void> moveLink(HaloLink link, String? groupName) async {
    if (_busyNames.contains(link.name) || _disposed) return;
    _busyNames.add(link.name);
    _notify();
    try {
      await api.updateLink(
        link.name,
        _draftFromLink(link, groupName: groupName, replaceGroup: true),
      );
      if (_disposed) return;
      if (_query.groupName != null && _query.groupName != groupName) {
        _links = _links
            .where((item) => item.name != link.name)
            .toList(growable: false);
        if (total > 0) total--;
        _notify();
      } else {
        final index = _links.indexWhere((item) => item.name == link.name);
        if (index >= 0) {
          _links = <HaloLink>[
            ..._links.sublist(0, index),
            HaloLink(
              name: link.name,
              displayName: link.displayName,
              url: link.url,
              logo: link.logo,
              description: link.description,
              priority: link.priority,
              groupName: groupName,
              createdAt: link.createdAt,
            ),
            ..._links.sublist(index + 1),
          ];
          _notify();
        }
      }
      unawaited(refreshSilently());
    } finally {
      if (!_disposed) {
        _busyNames.remove(link.name);
        _notify();
      }
    }
  }

  Future<void> deleteLink(HaloLink link) async {
    if (_busyNames.contains(link.name) || _disposed) return;
    _busyNames.add(link.name);
    _notify();
    try {
      await api.deleteLink(link.name);
      if (_disposed) return;
      _links = _links
          .where((item) => item.name != link.name)
          .toList(growable: false);
      if (total > 0) total--;
      _notify();
      unawaited(refreshSilently());
    } finally {
      if (!_disposed) {
        _busyNames.remove(link.name);
        _notify();
      }
    }
  }

  Future<void> createGroup(String displayName, {int priority = 0}) async {
    final created = await api.createLinkGroup(displayName, priority: priority);
    if (_disposed) return;
    _groups = [..._groups, created]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    _notify();
  }

  Future<void> updateGroup(
    HaloLinkGroup group, {
    required String displayName,
    required int priority,
  }) async {
    final updated = await api.updateLinkGroup(
      group.name,
      displayName: displayName,
      priority: priority,
    );
    if (_disposed) return;
    _groups = [
      for (final item in _groups) item.name == group.name ? updated : item,
    ]..sort((a, b) => a.priority.compareTo(b.priority));
    _notify();
    unawaited(refreshSilently());
  }

  Future<void> deleteGroup(HaloLinkGroup group) async {
    await api.deleteLinkGroup(group.name);
    if (_disposed) return;
    _groups = _groups
        .where((item) => item.name != group.name)
        .toList(growable: false);
    if (_query.groupName == group.name) {
      _query = _query.copyWith(groupName: null);
      _notify();
      unawaited(_reload(keepItems: false));
      return;
    }
    _notify();
    unawaited(refreshSilently());
  }

  Future<void> loadApplications({bool refresh = false}) async {
    if (_disposed || applicationsLoading) return;
    if (applicationsLoaded && !refresh) return;
    final generation = ++_applicationsGeneration;
    applicationsLoading = true;
    applicationsError = null;
    _notify();
    try {
      final page = await api.fetchLinkApplications(
        status: 'PENDING',
        page: 1,
        size: pageSize,
      );
      if (generation != _applicationsGeneration || _disposed) return;
      _applications = page.items
          .where((application) => application.isPending)
          .toList(growable: false);
      applicationsTotal = page.total;
      applicationsHasMore = page.hasNext;
      _applicationsPage = 1;
      applicationsLoaded = true;
      applicationsUnsupported = false;
      applicationsError = null;
    } catch (e) {
      if (generation != _applicationsGeneration || _disposed) return;
      if (e is HaloApiException && e.statusCode == 404) {
        applicationsUnsupported = true;
        applicationsLoaded = true;
        _applications = const [];
        applicationsTotal = 0;
        applicationsHasMore = false;
        applicationsError = null;
      } else {
        applicationsError = e.toString();
        applicationsLoaded = true;
      }
    } finally {
      if (generation == _applicationsGeneration && !_disposed) {
        applicationsLoading = false;
        _notify();
      }
    }
  }

  Future<void> loadMoreApplications() async {
    if (_disposed ||
        applicationsLoading ||
        applicationsLoadingMore ||
        !applicationsHasMore) {
      return;
    }
    final generation = _applicationsGeneration;
    applicationsLoadingMore = true;
    _notify();
    try {
      final nextPage = _applicationsPage + 1;
      final page = await api.fetchLinkApplications(
        status: 'PENDING',
        page: nextPage,
        size: pageSize,
      );
      if (generation != _applicationsGeneration || _disposed) return;
      final existing = _applications.map((item) => item.name).toSet();
      final fresh = page.items
          .where((item) => item.isPending && existing.add(item.name))
          .toList(growable: false);
      _applications = <HaloLinkApplication>[..._applications, ...fresh];
      _applicationsPage = nextPage;
      applicationsTotal = page.total;
      applicationsHasMore = page.hasNext && fresh.isNotEmpty;
    } catch (e) {
      if (generation == _applicationsGeneration && !_disposed) {
        applicationsError = e.toString();
      }
    } finally {
      if (generation == _applicationsGeneration && !_disposed) {
        applicationsLoadingMore = false;
        _notify();
      }
    }
  }

  Future<void> approveApplication(HaloLinkApplication application) async {
    if (_busyApplicationNames.contains(application.name) || _disposed) {
      return;
    }
    _busyApplicationNames.add(application.name);
    _notify();
    try {
      await api.approveLinkApplication(application.name);
      if (_disposed) return;
      _removeApplicationLocally(application.name);
      _notify();
      unawaited(refreshSilently());
    } finally {
      if (!_disposed) {
        _busyApplicationNames.remove(application.name);
        _notify();
      }
    }
  }

  Future<void> rejectApplication(HaloLinkApplication application) async {
    if (_busyApplicationNames.contains(application.name) || _disposed) {
      return;
    }
    _busyApplicationNames.add(application.name);
    _notify();
    try {
      await api.rejectLinkApplication(application.name);
      if (_disposed) return;
      _removeApplicationLocally(application.name);
      _notify();
    } finally {
      if (!_disposed) {
        _busyApplicationNames.remove(application.name);
        _notify();
      }
    }
  }

  void _removeApplicationLocally(String name) {
    final remaining = _applications
        .where((item) => item.name != name)
        .toList(growable: false);
    if (remaining.length != _applications.length) {
      _applications = remaining;
      if (applicationsTotal > 0) applicationsTotal--;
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
