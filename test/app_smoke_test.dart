import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/app/app_controller.dart';
import 'package:minihalo/main.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/stub_halo_api.dart';

class _NoopStorage extends AuthStorageService {
  @override
  Future<String?> loadLastPostName() async => null;
}

class _SmokeApi extends StubHaloApi {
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

  final comments = <HaloComment>[
    HaloComment(
      name: 'comment-1',
      authorName: '读者甲',
      content: '写得很清楚，感谢分享！',
      subjectTitle: 'Flutter 混合编辑器实践',
      createdAt: DateTime.now().subtract(const Duration(minutes: 30)),
      approved: false,
      replyCount: 1,
      pendingReplyCount: 1,
      permalink: 'https://example.com/comments/1',
    ),
    HaloComment(
      name: 'comment-2',
      authorName: '读者乙',
      content: '期待下一篇内容。',
      subjectTitle: '周末随笔',
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      approved: true,
      permalink: 'https://example.com/comments/2',
    ),
  ];

  final attachments = <HaloAttachment>[
    HaloAttachment(
      name: 'att-1',
      displayName: 'Halo 使用手册.pdf',
      mediaType: 'application/pdf',
      size: 123456,
      policyName: 'local',
      groupName: 'group-1',
      permalink: '/upload/manual.pdf',
      createdAt: DateTime.now().subtract(const Duration(hours: 1)),
    ),
    HaloAttachment(
      name: 'att-2',
      displayName: '封面图.png',
      mediaType: 'image/png',
      size: 98234,
      policyName: 'local',
      permalink: '/upload/cover.png',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
  ];

  final policies = const [
    HaloAttachmentPolicy(name: 'local', displayName: '本地存储'),
  ];
  final groups = const [
    HaloAttachmentGroup(name: 'group-1', displayName: '文章插图'),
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
    return const HaloCommentStatusCounts(all: 2, approved: 1, pending: 1);
  }

  @override
  Future<List<HaloComment>> fetchRecentComments({int size = 5}) async {
    return comments.take(size).toList(growable: false);
  }

  @override
  Future<HaloCommentPage> fetchComments(CommentQuery query) async {
    var list = comments.where((comment) {
      switch (query.status) {
        case CommentStatusFilter.pending:
          return !comment.approved && !comment.hidden;
        case CommentStatusFilter.approved:
          return comment.approved && !comment.hidden;
        case CommentStatusFilter.hidden:
          return comment.hidden;
        case CommentStatusFilter.all:
          return true;
      }
    }).toList();
    if (query.keyword.isNotEmpty) {
      list = list
          .where(
            (comment) =>
                comment.content.contains(query.keyword) ||
                comment.authorName.contains(query.keyword),
          )
          .toList();
    }
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloCommentPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  }) async {
    if (commentName == 'comment-1') {
      return HaloReplyPage(
        items: [
          HaloReply(
            name: 'reply-1',
            authorName: '站长',
            content: '谢谢你的分享',
            createdAt: DateTime.now().subtract(const Duration(minutes: 10)),
            approved: true,
          ),
        ],
        total: 1,
        page: page,
        size: size,
        hasNext: false,
      );
    }
    return HaloReplyPage(
      items: const [],
      total: 0,
      page: page,
      size: size,
      hasNext: false,
    );
  }

  @override
  Future<void> updateCommentFlags(
    String name, {
    bool? approved,
    bool? hidden,
  }) async {
    final index = comments.indexWhere((item) => item.name == name);
    if (index >= 0) {
      comments[index] = comments[index].copyWith(
        approved: approved,
        hidden: hidden,
      );
    }
  }

  @override
  Future<List<HaloAttachmentPolicy>> fetchStoragePolicies() async => policies;

  @override
  Future<List<HaloAttachmentGroup>> fetchAttachmentGroups() async => groups;

  @override
  Future<HaloAttachmentPage> fetchAttachments(AttachmentQuery query) async {
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, attachments.length);
    return HaloAttachmentPage(
      items: start >= attachments.length
          ? const []
          : attachments.sublist(start, end),
      total: attachments.length,
      page: query.page,
      size: query.size,
      hasNext: end < attachments.length,
    );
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

  final singlePages = <HaloPostSummary>[
    HaloPostSummary(
      name: 'page-1',
      title: '关于本站',
      slug: 'about',
      published: true,
      inProgress: false,
      phase: 'PUBLISHED',
      excerpt: '了解站点与作者。',
      permalink: 'https://example.com/about',
      updateTime: DateTime.now().subtract(const Duration(hours: 3)),
    ),
  ];

  final categories = <HaloCategory>[
    const HaloCategory(
      name: 'category-1',
      displayName: '技术笔记',
      slug: 'tech',
      postCount: 3,
    ),
  ];

  final tags = <HaloTag>[
    const HaloTag(
      name: 'tag-1',
      displayName: 'Halo',
      slug: 'halo',
      color: '#4A86E8',
      postCount: 2,
    ),
  ];

  @override
  Future<List<HaloCategory>> fetchCategories() async => categories;

  @override
  Future<List<HaloTag>> fetchTags() async => tags;

  @override
  Future<HaloPostPage> fetchSinglePages(PostQuery query) async {
    var list = singlePages.where((page) {
      switch (query.status) {
        case PostStatusFilter.recycleBin:
          return page.deleted;
        case PostStatusFilter.draft:
          return !page.published && !page.deleted;
        case PostStatusFilter.all:
          return !page.deleted;
        case PostStatusFilter.published:
        case PostStatusFilter.withUnpublishedChanges:
          return page.published && !page.deleted;
      }
    }).toList();
    if (query.keyword.isNotEmpty) {
      list = list
          .where(
            (page) => page.title.contains(query.keyword) ||
                page.slug.contains(query.keyword),
          )
          .toList();
    }
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloPostPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloPostSummary?> fetchSinglePageByName(String name) async {
    for (final page in singlePages) {
      if (page.name == name) return page;
    }
    return null;
  }

  @override
  Future<HaloPostSummary> createSinglePageDraft({String? title}) async {
    final page = HaloPostSummary(
      name: 'new-page',
      title: title?.trim().isNotEmpty == true ? title!.trim() : '无标题页面',
      slug: 'new-page',
      published: false,
      inProgress: false,
    );
    singlePages.add(page);
    return page;
  }

  @override
  Future<HaloPostContent> fetchSinglePageHeadContent(String name) async {
    return const HaloPostContent(
      raw: '<p></p>',
      content: '<p></p>',
      rawType: 'HTML',
      snapshotName: 'snap-page',
    );
  }

  @override
  Future<HaloPostContent> saveSinglePageContent({
    required String pageName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) async {
    return HaloPostContent(
      raw: htmlContent,
      content: htmlContent,
      rawType: rawType ?? 'HTML',
      snapshotName: 'snap-page',
    );
  }

  @override
  Future<void> publishSinglePage(String name, {String? headSnapshot}) async {}

  @override
  Future<void> unpublishSinglePage(String name) async {}

  @override
  Future<void> recycleSinglePage(String name) async {}

  @override
  Future<void> restoreSinglePage(String name) async {}

  @override
  Future<void> deleteSinglePagePermanently(String name) async {}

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

Future<void> _pumpApp(WidgetTester tester, AppController controller) async {
  await tester.pumpWidget(MiniHaloApp(controller: controller));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));
}

AppController _loggedInController() {
  final controller = AppController(storage: _NoopStorage());
  controller.initializing = false;
  controller.session = const HaloSession(
    siteUrl: 'https://example.com',
    displayName: '站长',
  );
  controller.api = _SmokeApi();
  return controller;
}

void main() {
  testWidgets('已登录外壳在 320 宽度下可渲染仪表盘、主题切换与文章筛选', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _loggedInController();
    addTearDown(controller.dispose);
    await _pumpApp(tester, controller);

    expect(tester.takeException(), isNull);
    expect(find.text('写新文章'), findsOneWidget);
    expect(find.text('1234'), findsOneWidget);
    expect(find.byIcon(Icons.article_outlined), findsOneWidget);
    expect(find.byTooltip('切换主题'), findsNothing);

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
    expect(find.text('新建文章'), findsOneWidget);

    await tester.tap(find.text('筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('筛选与排序'), findsOneWidget);
    expect(find.text('标签'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('标签')).dy,
      greaterThan(tester.getTopLeft(find.text('排序方式')).dy),
    );
  });

  testWidgets('四 Tab 联动：待审核跳转、附件网格/列表与详情面板', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _loggedInController();
    addTearDown(controller.dispose);
    await _pumpApp(tester, controller);

    await tester.tap(find.text('待审核评论'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.takeException(), isNull);
    expect(find.text('写得很清楚，感谢分享！'), findsOneWidget);
    expect(find.text('期待下一篇内容。'), findsNothing);
    expect(find.text('待审核 1'), findsWidgets);

    await tester.tap(find.text('写得很清楚，感谢分享！'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(find.text('评论详情'), findsOneWidget);
    expect(find.textContaining('回复 读者甲'), findsOneWidget);
    expect(find.text('谢谢你的分享'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('comment-reply-reply-1'))).width,
      320,
    );
    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.attach_file_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    expect(tester.takeException(), isNull);
    expect(find.text('Halo 使用手册.pdf'), findsOneWidget);
    expect(find.text('封面图.png'), findsOneWidget);

    await tester.tap(find.text('Halo 使用手册.pdf'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(find.text('附件详情'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('复制 Markdown'),
      220,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.text('复制 Markdown'), findsOneWidget);
    expect(find.text('文章插图'), findsWidgets);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.byIcon(Icons.view_list_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('文章插图 · 本地存储'), findsOneWidget);

    await tester.longPress(find.text('Halo 使用手册.pdf'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('已选择 1 项'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('移动分组'), findsWidgets);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('全选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('已选择 2 项'), findsOneWidget);
    expect(find.text('取消全选'), findsOneWidget);

    await tester.tap(find.byTooltip('退出多选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('退出多选'), findsNothing);
    expect(find.text('上传'), findsOneWidget);

    await tester.tap(find.text('上传'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('上传附件'), findsOneWidget);
    expect(find.text('从相册'), findsOneWidget);
    expect(find.text('拍照上传'), findsOneWidget);
    expect(find.text('选择文件'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('从 URL 转存'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('从 URL 转存'), findsOneWidget);
    await tester.tap(find.text('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    await tester.tap(find.text('筛选'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('筛选附件'), findsOneWidget);
    expect(find.text('存储策略'), findsOneWidget);
    expect(find.text('文件类型'), findsOneWidget);
  });

  testWidgets('仪表盘近期评论可直接打开评论详情', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = _loggedInController();
    addTearDown(controller.dispose);
    await _pumpApp(tester, controller);

    await tester.scrollUntilVisible(
      find.text('近期评论'),
      280,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('写得很清楚，感谢分享！'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('写得很清楚，感谢分享！'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 600));

    expect(tester.takeException(), isNull);
    expect(find.text('评论详情'), findsOneWidget);
    expect(find.textContaining('回复 读者甲'), findsOneWidget);
  });

  testWidgets('仪表盘入口可打开设置、单页面与分类标签页面', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});

    final controller = _loggedInController();
    addTearDown(controller.dispose);
    await _pumpApp(tester, controller);

    await tester.tap(find.byTooltip('设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('账号与站点'), findsOneWidget);
    expect(find.text('外观'), findsNothing);

    Navigator.of(tester.element(find.text('账号与站点'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));

    await tester.scrollUntilVisible(
      find.text('单页面'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('单页面'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(tester.takeException(), isNull);
    expect(find.text('关于本站'), findsOneWidget);

    Navigator.of(tester.element(find.text('关于本站'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));

    await tester.scrollUntilVisible(
      find.text('分类与标签'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('分类与标签'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('技术笔记'), findsOneWidget);

    Navigator.of(tester.element(find.text('技术笔记'))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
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
    expect(find.text('miniHalo'), findsOneWidget);
    expect(find.text('连接到站点'), findsOneWidget);
    expect(find.text('登录已过期，请重新登录'), findsOneWidget);
    expect(find.textContaining('PAT'), findsNothing);
    expect(find.text('Halo 站点地址'), findsOneWidget);
  });

  testWidgets('首次未登录展示 M3E 引导页并可进入连接站点页', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = AppController(storage: _NoopStorage());
    controller.initializing = false;
    addTearDown(controller.dispose);

    await tester.pumpWidget(MiniHaloApp(controller: controller));
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('miniHalo'), findsOneWidget);
    expect(find.text('开始连接'), findsOneWidget);
    expect(find.text('Halo 站点地址'), findsNothing);

    await tester.tap(find.text('开始连接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('Halo 站点地址'), findsOneWidget);
    expect(find.text('连接到站点'), findsOneWidget);
  });
}
