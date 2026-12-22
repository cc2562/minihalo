import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/controllers/comment_list_controller.dart';
import 'package:minihalo/controllers/dashboard_controller.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/controllers/editor_controller.dart';
import 'package:minihalo/controllers/link_list_controller.dart';
import 'package:minihalo/controllers/moment_list_controller.dart';
import 'package:minihalo/controllers/post_list_controller.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_link.dart';
import 'package:minihalo/models/halo_moment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_post_settings.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_phase4_api.dart';

class _NoopStorage extends AuthStorageService {
  @override
  Future<String?> loadLastPostName() async => null;

  @override
  Future<void> clearLastPostName() async {}
}

class _SyncTestBridge extends EditorBridgeController {
  _SyncTestBridge({
    this.dirty = false,
    this.snapshot,
    this.reloadResult = true,
  }) {
    isReady = true;
  }

  bool dirty;
  EditorSnapshot? snapshot;
  bool reloadResult;
  int reloadCalls = 0;
  String? restoredHtml;
  String? syncedTitle;

  @override
  Future<bool?> currentIsDirty() async => dirty;

  @override
  Future<EditorSnapshot?> captureSnapshot() async => snapshot;

  @override
  Future<bool> reloadAndWait({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    reloadCalls++;
    return reloadResult;
  }

  @override
  Future<Map<String, dynamic>?> setContent(String html) async {
    restoredHtml = html;
    dirty = true;
    return const {'ok': true};
  }

  @override
  Future<Map<String, dynamic>?> setTitle(String title) async {
    syncedTitle = title;
    return const {'ok': true};
  }
}

class _FlakyCommentApi extends FakePhase4Api {
  _FlakyCommentApi({super.comments});

  @override
  Future<void> updateCommentFlags(
    String name, {
    bool? approved,
    bool? hidden,
  }) async {
    if (name == 'comment-2') throw StateError('boom');
    return super.updateCommentFlags(name, approved: approved, hidden: hidden);
  }
}

Future<void> _settle() => Future<void>.delayed(
  const Duration(milliseconds: 30),
);

void main() {
  group('MomentListController', () {
    test('加载、筛选、发布、编辑、切换可见性与删除', () async {
      final api = FakePhase4Api(
        moments: [
          const HaloMoment(
            name: 'm1',
            raw: '<p>公开日常</p>',
            visible: 'PUBLIC',
            tags: ['日常'],
          ),
          const HaloMoment(
            name: 'm2',
            raw: '<p>私密旅行</p>',
            visible: 'PRIVATE',
            tags: ['旅行'],
          ),
        ],
      );
      final controller = MomentListController(api: api);
      addTearDown(controller.dispose);

      await controller.ensureLoaded();
      expect(controller.moments.length, 2);
      expect(controller.total, 2);
      expect(controller.availableTags, {'日常', '旅行'});

      controller.setVisible('PRIVATE');
      await _settle();
      expect(controller.query.visible, 'PRIVATE');
      expect(controller.moments.single.name, 'm2');

      controller.setVisible('');
      await _settle();
      controller.setTag('日常');
      await _settle();
      expect(controller.moments.single.name, 'm1');

      controller.resetFilters();
      await _settle();
      expect(controller.query.hasFilters, isFalse);

      await controller.createMoment(
        const HaloMomentDraft(
          rawText: '新的瞬间',
          visible: 'PUBLIC',
          tags: ['日常'],
          media: [
            HaloMomentMedium(type: 'PHOTO', url: 'https://x.test/a.jpg'),
          ],
        ),
      );
      expect(api.calls, contains('createMoment:PUBLIC:日常'));
      expect(controller.moments.first.plainContent, '新的瞬间');
      expect(api.lastMomentDraft?.media.length, 1);

      final created = controller.moments.first;
      await controller.updateMoment(
        created,
        const HaloMomentDraft(rawText: '修改后的瞬间', visible: 'PRIVATE'),
      );
      expect(controller.moments.first.plainContent, '修改后的瞬间');
      expect(controller.moments.first.visible, 'PRIVATE');

      await controller.setVisibility(controller.moments.first, 'PUBLIC');
      await _settle();
      expect(controller.moments.first.visible, 'PUBLIC');

      await controller.deleteMoment(controller.moments.first);
      expect(
        controller.moments.any((moment) => moment.name == created.name),
        isFalse,
      );
      expect(api.calls, contains('deleteMoment:${created.name}'));
    });
  });

  group('LinkListController', () {
    test('加载分组、筛选、友链与分组完整增删改和移动分组', () async {
      final api = FakePhase4Api(
        links: const [
          HaloLink(
            name: 'link-a',
            displayName: '站点 A',
            url: 'https://a.example.com',
            groupName: 'friends',
            priority: 2,
          ),
          HaloLink(
            name: 'link-b',
            displayName: '站点 B',
            url: 'https://b.example.com',
            priority: 0,
          ),
          HaloLink(
            name: 'link-c',
            displayName: '站点 C',
            url: 'https://c.example.com',
            groupName: 'tech',
            priority: 1,
          ),
        ],
        linkGroups: const [
          HaloLinkGroup(name: 'tech', displayName: '技术', priority: 0),
          HaloLinkGroup(name: 'friends', displayName: '朋友', priority: 1),
        ],
      );
      final controller = LinkListController(api: api);
      addTearDown(controller.dispose);

      await controller.ensureLoaded();
      expect(controller.links.map((link) => link.name), [
        'link-b',
        'link-c',
        'link-a',
      ]);
      expect(controller.groups.map((group) => group.name), ['tech', 'friends']);
      expect(controller.groupDisplayName('friends'), '朋友');
      expect(controller.groupDisplayName(null), '未分组');

      controller.setGroup('friends');
      await _settle();
      expect(controller.links.single.name, 'link-a');
      controller.setGroup(null);
      await _settle();

      controller.submitKeyword('站点 C');
      await _settle();
      expect(controller.links.single.name, 'link-c');
      controller.resetFilters();
      await _settle();
      expect(controller.query.hasFilters, isFalse);

      await controller.createLink(
        const HaloLinkDraft(
          displayName: '新站点',
          url: 'https://new.example.com',
          description: '简介',
          priority: 1,
          groupName: 'friends',
        ),
      );
      final created = controller.links.firstWhere(
        (link) => link.displayName == '新站点',
      );
      expect(created.groupName, 'friends');

      await controller.updateLink(
        created,
        const HaloLinkDraft(
          displayName: '新站点已更新',
          url: 'https://new.example.com',
          description: '新简介',
          priority: 5,
          groupName: 'friends',
        ),
      );
      expect(
        controller.links.any((link) => link.displayName == '新站点已更新'),
        isTrue,
      );

      await controller.moveLink(created, 'tech');
      await _settle();
      expect(
        api.links.firstWhere((link) => link.name == created.name).groupName,
        'tech',
      );

      await controller.deleteLink(created);
      await _settle();
      expect(api.links.any((link) => link.name == created.name), isFalse);

      await controller.createGroup('摄影', priority: 2);
      expect(controller.groups.any((group) => group.displayName == '摄影'), isTrue);
      final createdGroup = controller.groups.firstWhere(
        (group) => group.displayName == '摄影',
      );
      await controller.updateGroup(
        createdGroup,
        displayName: '摄影伙伴',
        priority: 0,
      );
      expect(
        controller.groups.firstWhere((group) => group.name == createdGroup.name).displayName,
        '摄影伙伴',
      );
      controller.setGroup('tech');
      await _settle();
      await controller.deleteGroup(
        controller.groups.firstWhere((group) => group.name == 'tech'),
      );
      await _settle();
      expect(controller.query.groupName, isNull);
      expect(controller.groups.any((group) => group.name == 'tech'), isFalse);
    });

    test('加载并审核待通过的友链申请', () async {
      final api = FakePhase4Api(
        linkApplications: [
          HaloLinkApplication(
            name: 'app-1',
            displayName: '朋友 A',
            url: 'https://a-friend.example.com',
            description: '交换友链',
            status: 'PENDING',
          ),
          HaloLinkApplication(
            name: 'app-2',
            displayName: '朋友 B',
            url: 'https://b-friend.example.com',
            status: 'PENDING',
          ),
          const HaloLinkApplication(
            name: 'app-3',
            displayName: '已通过',
            url: 'https://approved.example.com',
            status: 'APPROVED',
          ),
        ],
      );
      final controller = LinkListController(api: api);
      addTearDown(controller.dispose);

      await controller.ensureLoaded();
      await controller.loadApplications();
      expect(controller.applications.map((item) => item.name), [
        'app-1',
        'app-2',
      ]);
      expect(controller.pendingApplicationsCount, 2);
      expect(api.calls, contains('fetchLinkApplications:PENDING'));

      await controller.approveApplication(controller.applications.first);
      expect(api.calls, contains('approveLinkApplication:app-1'));
      expect(controller.applications.map((item) => item.name), ['app-2']);
      expect(
        api.links.any((link) => link.displayName == '朋友 A'),
        isTrue,
      );
      await _settle();
      expect(controller.links.any((link) => link.name.startsWith('link-')), isTrue);

      await controller.rejectApplication(controller.applications.single);
      expect(api.calls, contains('rejectLinkApplication:app-2'));
      expect(controller.applications, isEmpty);
      expect(controller.pendingApplicationsCount, 0);
    });
  });

  group('批量操作控制器', () {
    test('评论批量通过、隐藏、删除并汇总部分失败', () async {
      final api = FakePhase4Api(
        comments: [
          _comment('comment-1'),
          _comment('comment-2'),
          _comment('comment-3'),
        ],
      );
      final controller = CommentListController(api: api);
      addTearDown(controller.dispose);
      await controller.ensureLoaded();
      expect(controller.comments.length, 3);

      final flaky = _FlakyCommentApi(
        comments: [_comment('comment-1'), _comment('comment-2')],
      );
      final flakyController = CommentListController(api: flaky);
      addTearDown(flakyController.dispose);
      await flakyController.ensureLoaded();
      final partial = await flakyController.batchApprove(
        flakyController.comments,
      );
      expect(partial.succeeded, 1);
      expect(partial.failed, 1);
      expect(partial.lastError, contains('boom'));
      expect(partial.summaryLine, '成功 1 项，失败 1 项');

      final approved = await controller.batchApprove(
        controller.comments.take(2),
      );
      expect(approved.succeeded, 2);
      expect(approved.failed, 0);
      expect(
        api.comments.where((comment) => comment.approved).map((c) => c.name),
        ['comment-1', 'comment-2'],
      );

      final hidden = await controller.batchHide(
        controller.comments.take(2),
      );
      expect(hidden.succeeded, 2);
      expect(
        api.comments.where((comment) => comment.hidden).length,
        2,
      );

      final deleted = await controller.batchDelete([
        controller.comments.first,
      ]);
      expect(deleted.succeeded, 1);
      expect(api.comments.length, 2);
      expect(controller.batchRunning, isFalse);
    });

    test('文章批量发布、取消发布、回收、恢复、彻底删除与清空回收站', () async {
      final api = FakePhase4Api(
        posts: [
          _post('post-1', published: false),
          _post('post-2', published: true),
          _post('post-3', published: true),
          _post('post-4', published: true, deleted: true),
          _post('post-5', published: true, deleted: true),
        ],
      );
      final controller = PostListController(api: api);
      addTearDown(controller.dispose);
      await controller.ensureLoaded();
      expect(controller.posts.map((post) => post.name), [
        'post-1',
        'post-2',
        'post-3',
      ]);

      final published = await controller.batchPublish([
        controller.posts.first,
      ]);
      expect(published.succeeded, 1);
      expect(api.posts.first.published, isTrue);
      expect(api.calls, contains('publishPost:post-1'));

      final unpublished = await controller.batchUnpublish([
        controller.posts.firstWhere((post) => post.name == 'post-2'),
      ]);
      expect(unpublished.succeeded, 1);
      expect(
        api.posts.firstWhere((post) => post.name == 'post-2').published,
        isFalse,
      );

      final recycled = await controller.batchRecycle([
        controller.posts.firstWhere((post) => post.name == 'post-3'),
      ]);
      expect(recycled.succeeded, 1);
      expect(controller.posts.any((post) => post.name == 'post-3'), isFalse);

      controller.setStatus(PostStatusFilter.recycleBin);
      await _settle();
      expect(
        controller.posts.map((post) => post.name).toSet(),
        {'post-3', 'post-4', 'post-5'},
      );

      final restored = await controller.batchRestore([
        controller.posts.firstWhere((post) => post.name == 'post-3'),
      ]);
      expect(restored.succeeded, 1);
      await _settle();
      expect(
        controller.posts.map((post) => post.name).toSet(),
        {'post-4', 'post-5'},
      );

      final cleared = await controller.clearRecycleBin();
      expect(cleared.succeeded, 2);
      expect(cleared.failed, 0);
      expect(api.posts.any((post) => post.deleted), isFalse);
      expect(api.calls, contains('deletePostPermanently:post-4'));
      expect(api.calls, contains('deletePostPermanently:post-5'));
      await _settle();
      expect(controller.posts, isEmpty);
    });
  });

  test('保存原生文章设置后重载 WebView 同步状态并恢复未保存正文', () async {
    SharedPreferences.setMockInitialValues({});
    final api = FakePhase4Api(
      posts: const [
        HaloPostSummary(
          name: 'post-1',
          title: '旧标题',
          slug: 'old-slug',
          published: false,
          inProgress: false,
          phase: 'DRAFT',
        ),
      ],
      postSettings: const HaloPostSettings(title: '旧标题', slug: 'old-slug'),
    );
    final bridge = _SyncTestBridge(
      dirty: true,
      snapshot: const EditorSnapshot(
        html: '<p>未保存的正文</p>',
        rawType: 'HTML',
        changeRevision: 7,
      ),
    );
    final controller = EditorController(
      api: api,
      session: const HaloSession(siteUrl: 'https://example.com'),
      storage: _NoopStorage(),
      post: api.posts.first,
      onSessionExpired: () {},
      bridge: bridge,
    );
    addTearDown(controller.dispose);

    await controller.savePostSettings(
      const HaloPostSettings(
        title: '新标题',
        slug: 'new-slug',
        cover: '/cover.png',
        categoryNames: {'cat-1'},
        tagNames: {'tag-1', 'tag-2'},
      ),
    );
    expect(api.lastSavedPostSettings?.tagNames, {'tag-1', 'tag-2'});
    expect(api.lastSavedPostSettings?.cover, '/cover.png');
    expect(bridge.reloadCalls, 1);
    expect(bridge.restoredHtml, '<p>未保存的正文</p>');
    expect(bridge.syncedTitle, isNull);
    expect(controller.post.title, '新标题');

    final fallbackBridge = _SyncTestBridge(reloadResult: false);
    final fallbackController = EditorController(
      api: api,
      session: const HaloSession(siteUrl: 'https://example.com'),
      storage: _NoopStorage(),
      post: api.posts.first,
      onSessionExpired: () {},
      bridge: fallbackBridge,
    );
    addTearDown(fallbackController.dispose);
    await fallbackController.savePostSettings(
      const HaloPostSettings(title: '回退标题', slug: 'new-slug'),
    );
    expect(fallbackBridge.reloadCalls, 1);
    expect(fallbackBridge.restoredHtml, isNull);
    expect(fallbackBridge.syncedTitle, '回退标题');
  });

  test('全局探测缓存插件可用性并在刷新时重试', () async {
    final api = FakePhase4Api(
      momentsAvailable: false,
      linksAvailable: false,
    );
    final controller = DashboardController(
      api: api,
      storage: _NoopStorage(),
    );
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.data?.momentsAvailable, isFalse);
    expect(controller.data?.linksAvailable, isFalse);

    api.momentsAvailable = true;
    api.linksAvailable = true;
    await controller.refresh();
    expect(controller.data?.momentsAvailable, isTrue);
    expect(controller.data?.linksAvailable, isTrue);
  });
}

HaloComment _comment(String name) => HaloComment(
  name: name,
  authorName: '读者',
  content: '评论 $name',
);

HaloPostSummary _post(
  String name, {
  required bool published,
  bool deleted = false,
}) => HaloPostSummary(
  name: name,
  title: '文章 $name',
  slug: name,
  published: published,
  inProgress: false,
  phase: published ? 'PUBLISHED' : 'DRAFT',
  deleted: deleted,
);
