import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/app/app_controller.dart';
import 'package:minihalo/main.dart';
import 'package:minihalo/models/halo_comment_summary.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:minihalo/services/halo_api.dart';

class _NoopStorage extends AuthStorageService {
  @override
  Future<String?> loadLastPostName() async => null;
}

class _SmokeApi implements HaloApi {
  final posts = <HaloPostSummary>[
    HaloPostSummary(
      name: 'post-1',
      title: 'Flutter 混合编辑器实践',
      slug: 'hybrid-editor',
      published: true,
      inProgress: false,
      phase: 'PUBLISHED',
      excerpt: '在手机上管理 Halo 博客。',
      updateTime: DateTime.now().subtract(const Duration(minutes: 12)),
      visitCount: 321,
      commentCount: 4,
    ),
    HaloPostSummary(
      name: 'post-2',
      title: '周末随笔',
      slug: 'weekend',
      published: false,
      inProgress: false,
      phase: 'DRAFT',
      updateTime: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ];

  @override
  Future<HaloSession> fetchCurrentUser() async =>
      const HaloSession(siteUrl: 'https://example.com', displayName: '站长');

  @override
  Future<HaloDashboardStats> fetchStats() async {
    return const HaloDashboardStats(
      posts: 7,
      visits: 1234,
      comments: 5,
      approvedComments: 3,
    );
  }

  @override
  Future<HaloCommentStatusCounts> fetchCommentStatusCounts() async {
    return const HaloCommentStatusCounts(all: 5, approved: 3, pending: 2);
  }

  @override
  Future<List<HaloCommentSummary>> fetchRecentComments({int size = 5}) async {
    return const [];
  }

  @override
  Future<HaloPostPage> fetchPosts(PostQuery query) async {
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, posts.length);
    return HaloPostPage(
      items: start >= posts.length ? const [] : posts.sublist(start, end),
      total: posts.length,
      page: query.page,
      size: query.size,
      hasNext: end < posts.length,
    );
  }

  @override
  Future<HaloPostSummary?> fetchPostByName(String name) async {
    for (final post in posts) {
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
  Future<HaloPostSummary> createDraft({String? title}) async {
    return HaloPostSummary(
      name: 'new-post',
      title: title?.trim().isNotEmpty == true ? title!.trim() : '无标题文章',
      slug: 'new-post',
      published: false,
      inProgress: false,
    );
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
  Future<void> publishPost(String name, {String? headSnapshot}) async {}
  @override
  Future<void> unpublishPost(String name) async {}
  @override
  Future<void> recyclePost(String name) async {}
  @override
  Future<void> restorePost(String name) async {}
  @override
  Future<void> deletePostPermanently(String name) async {}
}

void main() {
  testWidgets('已登录外壳在 320 宽度下可渲染仪表盘并切换到文章列表', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = AppController(storage: _NoopStorage());
    controller.initializing = false;
    controller.session = const HaloSession(
      siteUrl: 'https://example.com',
      displayName: '站长',
    );
    controller.api = _SmokeApi();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MiniHaloApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(tester.takeException(), isNull);
    expect(find.text('写新文章'), findsOneWidget);
    expect(find.text('1234'), findsOneWidget);
    expect(find.byIcon(Icons.article_outlined), findsOneWidget);

    await tester.tap(find.byTooltip('切换主题'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('外观主题'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.takeException(), isNull);
    expect(controller.themeMode, ThemeMode.dark);

    await tester.scrollUntilVisible(
      find.text('Flutter 混合编辑器实践'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.text('Flutter 混合编辑器实践'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.article_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    expect(tester.takeException(), isNull);
    expect(find.text('搜索标题、别名或摘要'), findsOneWidget);
    expect(find.text('Flutter 混合编辑器实践'), findsOneWidget);
    expect(find.text('新建文章'), findsOneWidget);

    await tester.tap(find.text('筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('筛选与排序'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
  });

  testWidgets('未登录时在 320 宽度展示无 PAT 入口的 WebView 登录页', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = AppController(storage: _NoopStorage());
    controller.initializing = false;
    controller.authNotice = '登录已过期，请重新登录';
    addTearDown(controller.dispose);

    await tester.pumpWidget(MiniHaloApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.text('MiniHalo'), findsOneWidget);
    expect(find.text('连接到站点'), findsOneWidget);
    expect(find.text('登录已过期，请重新登录'), findsOneWidget);
    expect(find.textContaining('PAT'), findsNothing);
    expect(find.text('Halo 站点地址'), findsOneWidget);
  });
}
