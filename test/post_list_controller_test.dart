import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/controllers/post_list_controller.dart';
import 'package:minihalo/models/halo_comment_summary.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/halo_api.dart';
import 'package:minihalo/services/halo_api_service.dart';

typedef FetchPostsHandler = Future<HaloPostPage> Function(
  PostQuery query,
  int callIndex,
);

HaloPostSummary _post(
  int index, {
  bool published = true,
  bool inProgress = false,
  bool deleted = false,
  List<String> tags = const [],
}) {
  return HaloPostSummary(
    name: 'post-$index',
    title: '文章 $index',
    slug: 'post-$index',
    published: published,
    inProgress: inProgress,
    phase: published ? 'PUBLISHED' : 'DRAFT',
    deleted: deleted,
    tags: [for (final tag in tags) HaloTag(name: tag, displayName: tag)],
  );
}

HaloPostPage _slicePage(List<HaloPostSummary> posts, PostQuery query) {
  final start = (query.page - 1) * query.size;
  if (start >= posts.length) {
    return HaloPostPage(
      items: const [],
      total: posts.length,
      page: query.page,
      size: query.size,
      hasNext: false,
    );
  }
  final end = (start + query.size).clamp(0, posts.length);
  return HaloPostPage(
    items: posts.sublist(start, end),
    total: posts.length,
    page: query.page,
    size: query.size,
    hasNext: end < posts.length,
  );
}

class FakeHaloApi implements HaloApi {
  FakeHaloApi(this.serverPosts);

  List<HaloPostSummary> serverPosts;
  FetchPostsHandler? fetchPostsHandler;
  final List<PostQuery> postQueries = [];
  final List<String> publishedNames = [];
  final List<String> unpublishedNames = [];
  final List<String> recycledNames = [];
  final List<String> restoredNames = [];
  int fetchPostsCalls = 0;

  @override
  Future<HaloPostPage> fetchPosts(PostQuery query) {
    fetchPostsCalls++;
    postQueries.add(query);
    final handler = fetchPostsHandler;
    if (handler != null) return handler(query, fetchPostsCalls);
    return Future.value(_slicePage(_visibleFor(query), query));
  }

  List<HaloPostSummary> _visibleFor(PostQuery query) {
    return serverPosts
        .where((post) {
          if (query.status == PostStatusFilter.recycleBin) return post.deleted;
          if (post.deleted) return false;
          switch (query.status) {
            case PostStatusFilter.published:
            case PostStatusFilter.withUnpublishedChanges:
              return post.published;
            case PostStatusFilter.draft:
              return !post.published;
            case PostStatusFilter.all:
            case PostStatusFilter.recycleBin:
              return true;
          }
        })
        .where((post) {
          return query.keyword.isEmpty || post.title.contains(query.keyword);
        })
        .toList(growable: false);
  }

  @override
  Future<HaloSession> fetchCurrentUser() async {
    return const HaloSession(siteUrl: 'https://example.com');
  }

  @override
  Future<HaloDashboardStats> fetchStats() async {
    return const HaloDashboardStats();
  }

  @override
  Future<HaloCommentStatusCounts> fetchCommentStatusCounts() async {
    return const HaloCommentStatusCounts();
  }

  @override
  Future<List<HaloCommentSummary>> fetchRecentComments({int size = 5}) async {
    return const [];
  }

  @override
  Future<HaloPostSummary?> fetchPostByName(String name) async {
    for (final post in serverPosts) {
      if (post.name == name) return post;
    }
    return null;
  }

  @override
  Future<List<HaloCategory>> fetchCategories() async => const [];

  @override
  Future<List<HaloTag>> fetchTags() async => const [];

  @override
  Future<HaloPostContent> fetchPostHeadContent(String name) async {
    return const HaloPostContent(
      raw: '<p></p>',
      content: '<p></p>',
      rawType: 'HTML',
    );
  }

  @override
  Future<HaloPostSummary> createDraft({String? title}) {
    throw UnimplementedError();
  }

  @override
  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) async {
    return HaloPostContent(
      raw: htmlContent,
      content: htmlContent,
      rawType: rawType ?? 'HTML',
      snapshotName: 'snap-1',
    );
  }

  @override
  Future<void> publishPost(String name, {String? headSnapshot}) async {
    publishedNames.add(name);
  }

  @override
  Future<void> unpublishPost(String name) async {
    unpublishedNames.add(name);
  }

  @override
  Future<void> recyclePost(String name) async {
    recycledNames.add(name);
    serverPosts = serverPosts.where((post) => post.name != name).toList();
  }

  @override
  Future<void> restorePost(String name) async {
    restoredNames.add(name);
    serverPosts = [
      for (final post in serverPosts)
        if (post.name == name) post.copyWith(deleted: false) else post,
    ];
  }

  @override
  Future<void> deletePostPermanently(String name) async {
    serverPosts = serverPosts.where((post) => post.name != name).toList();
  }
}

Future<void> _waitFor(bool Function() predicate, {String? reason}) async {
  final stopwatch = Stopwatch()..start();
  while (!predicate()) {
    if (stopwatch.elapsed > const Duration(seconds: 3)) {
      fail('等待条件超时${reason == null ? '' : '：$reason'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('服务端分页累积结果并去重、正确结束', () async {
    final api = FakeHaloApi([for (var i = 0; i < 45; i++) _post(i)]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);

    await controller.ensureLoaded();
    expect(controller.posts.length, 20);
    expect(controller.total, 45);
    expect(controller.hasMore, isTrue);
    expect(api.postQueries.single.page, 1);

    await controller.loadMore();
    expect(controller.posts.length, 40);
    expect(controller.posts.map((post) => post.name).toSet().length, 40);
    expect(controller.hasMore, isTrue);

    await controller.loadMore();
    expect(controller.posts.length, 45);
    expect(controller.hasMore, isFalse);
    expect(api.postQueries.map((query) => query.page).toList(), [1, 2, 3]);
  });

  test('标签筛选扫描完整结果集，在本地筛选分页并复用缓存', () async {
    final api = FakeHaloApi([
      for (var i = 0; i < 45; i++)
        _post(i, tags: i < 25 ? ['flutter'] : ['dart']),
    ]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    api.postQueries.clear();
    final callsBefore = api.fetchPostsCalls;

    controller.applyAdvancedFilters(
      categoryName: null,
      tagNames: {'flutter'},
      sort: PostSort.publishTimeDesc,
    );
    await _waitFor(
      () =>
          !controller.loading &&
          !controller.refreshing &&
          controller.total == 25 &&
          controller.posts.length == 20,
      reason: '标签扫描完成',
    );

    expect(api.fetchPostsCalls - callsBefore, 1);
    final scanQuery = api.postQueries.last;
    expect(scanQuery.page, 1);
    expect(scanQuery.size, 50);
    expect(scanQuery.tagNames, isEmpty);
    expect(scanQuery.status, PostStatusFilter.all);
    expect(controller.scanning, isFalse);
    expect(controller.hasMore, isTrue);
    expect(
      controller.posts.every(
        (post) => post.tags.any((tag) => tag.name == 'flutter'),
      ),
      isTrue,
    );

    await controller.loadMore();
    expect(controller.posts.length, 25);
    expect(controller.hasMore, isFalse);
    expect(api.fetchPostsCalls - callsBefore, 1, reason: '第二页应复用本地扫描缓存');
  });

  test('有未发布修改筛选只拉取已发布文章，再按 inProgress 过滤', () async {
    final api = FakeHaloApi([
      for (var i = 0; i < 30; i++)
        _post(i, published: true, inProgress: i < 21),
    ]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    api.postQueries.clear();

    controller.setStatus(PostStatusFilter.withUnpublishedChanges);
    await _waitFor(
      () =>
          !controller.loading &&
          !controller.scanning &&
          controller.total == 21 &&
          controller.posts.length == 20,
      reason: '未发布修改筛选完成',
    );

    final rawQuery = api.postQueries.single;
    expect(rawQuery.status, PostStatusFilter.published);
    expect(rawQuery.tagNames, isEmpty);
    final params = HaloApiService.buildPostListParams(rawQuery);
    expect(params['publishPhase'], 'PUBLISHED');

    await controller.loadMore();
    expect(controller.posts.length, 21);
    expect(controller.hasMore, isFalse);
    expect(
      controller.posts.every((post) => post.hasUnpublishedChanges),
      isTrue,
    );
  });

  test('过期响应不会覆盖较新的筛选结果', () async {
    final first = Completer<HaloPostPage>();
    final api = FakeHaloApi([]);
    api.fetchPostsHandler = (query, callIndex) {
      if (callIndex == 1) return first.future;
      return Future.value(
        HaloPostPage(
          items: [_post(99)],
          total: 1,
          page: 1,
          size: 20,
          hasNext: false,
        ),
      );
    };
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);

    final firstLoad = controller.ensureLoaded();
    controller.setStatus(PostStatusFilter.published);
    await _waitFor(
      () =>
          !controller.loading &&
          controller.posts.length == 1 &&
          controller.posts.single.name == 'post-99',
      reason: '第二次请求先完成',
    );

    first.complete(
      HaloPostPage(
        items: [_post(1)],
        total: 1,
        page: 1,
        size: 20,
        hasNext: false,
      ),
    );
    await firstLoad;
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(controller.posts.single.name, 'post-99');
    expect(controller.query.status, PostStatusFilter.published);
  });

  test('关键词输入防抖 350ms，连续输入只触发最后一次查询', () async {
    final api = FakeHaloApi([for (var i = 0; i < 10; i++) _post(i)]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    final calls = api.fetchPostsCalls;

    controller.setKeyword('f');
    controller.setKeyword('fl');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(api.fetchPostsCalls, calls);

    await _waitFor(
      () => api.fetchPostsCalls == calls + 1 && !controller.loading,
      reason: '防抖查询发出',
    );
    expect(api.postQueries.last.keyword, 'fl');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(api.fetchPostsCalls, calls + 1);
  });

  test('回收文章后本地移除并重新拉取列表', () async {
    final api = FakeHaloApi([_post(1), _post(2)]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    final target = controller.posts.first;

    await controller.recycle(target);
    expect(api.recycledNames, [target.name]);
    expect(controller.posts.any((post) => post.name == target.name), isFalse);
    await _waitFor(
      () => !controller.loading && !controller.refreshing,
      reason: '回收后的列表刷新完成',
    );
    expect(controller.posts.length, 1);
    expect(controller.posts.single.name, 'post-2');
    expect(controller.error, isNull);
  });

  test('回收站中恢复文章后本地移除', () async {
    final api = FakeHaloApi([_post(1, deleted: true)]);
    final controller = PostListController(api: api);
    addTearDown(controller.dispose);

    controller.setStatus(PostStatusFilter.recycleBin);
    await _waitFor(
      () => !controller.loading && controller.posts.isNotEmpty,
      reason: '回收站列表加载',
    );
    final target = controller.posts.single;
    await controller.restore(target);
    expect(api.restoredNames, [target.name]);
    expect(controller.posts, isEmpty);
  });
}
