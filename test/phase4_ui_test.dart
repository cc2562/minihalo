import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/app/app_controller.dart';
import 'package:minihalo/controllers/comment_list_controller.dart';
import 'package:minihalo/controllers/editor_controller.dart';
import 'package:minihalo/controllers/link_list_controller.dart';
import 'package:minihalo/controllers/moment_list_controller.dart';
import 'package:minihalo/controllers/post_list_controller.dart';
import 'package:minihalo/features/attachments/widgets/attachment_grid_tile.dart';
import 'package:minihalo/features/comments/comment_list_screen.dart';
import 'package:minihalo/features/editor/widgets/post_settings_sheet.dart';
import 'package:minihalo/features/links/links_screen.dart';
import 'package:minihalo/features/moments/moment_list_screen.dart';
import 'package:minihalo/features/moments/widgets/moment_card.dart';
import 'package:minihalo/features/moments/widgets/moment_composer_sheet.dart';
import 'package:minihalo/features/posts/post_list_screen.dart';
import 'package:minihalo/features/settings/settings_screen.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_link.dart';
import 'package:minihalo/models/halo_moment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_post_settings.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_site_account.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_phase4_api.dart';

const _session = HaloSession(
  siteUrl: 'https://example.com',
  username: 'admin',
  displayName: '站长',
);

class _NoopStorage extends AuthStorageService {
  @override
  Future<String?> loadLastPostName() async => null;

  @override
  Future<void> clearLastPostName() async {}
}

class _DelayedTagApi extends FakePhase4Api {
  _DelayedTagApi({
    super.posts,
    super.categories,
    super.tags,
    super.attachments,
    super.postSettings,
  });

  @override
  Future<HaloTag> createTag(HaloTagInput input) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return super.createTag(input);
  }
}

Widget _m3eApp(Widget home) {
  return M3EMaterialApp(
    data: M3EThemeData.light(seedColor: const Color(0xFF4A86E8)),
    home: home,
  );
}

void _useNarrowViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('瞬间列表与发布面板在 320 宽度可完成发布', (tester) async {
    _useNarrowViewport(tester);
    final api = FakePhase4Api(
      moments: [
        HaloMoment(
          name: 'moment-1',
          raw: '<p>今天天气真好～ https://example.com</p>',
          html: '<p>今天天气真好～ https://example.com</p>',
          visible: 'PUBLIC',
          tags: const ['日常'],
          releaseTime: DateTime.now().subtract(const Duration(minutes: 5)),
          media: const [
            HaloMomentMedium(type: 'PHOTO', url: 'https://example.com/a.jpg'),
          ],
        ),
      ],
    );
    final controller = MomentListController(api: api);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _m3eApp(
        MomentListScreen(
          controller: controller,
          api: api,
          session: _session,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('瞬间'), findsOneWidget);
    expect(find.byType(MomentCard), findsOneWidget);
    expect(find.textContaining('今天天气真好'), findsOneWidget);
    expect(find.text('#日常'), findsWidgets);
    expect(find.text('公开'), findsWidgets);

    await tester.tap(find.text('发瞬间'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('发布瞬间'), findsOneWidget);
    expect(find.text('添加媒体'), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(MomentComposerSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), '新的瞬间内容');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(fields.at(1), '测试');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byTooltip('添加标签'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('#测试'), findsOneWidget);

    await tester.tap(find.text('发布瞬间'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(tester.takeException(), isNull);
    expect(api.calls, contains('createMoment:PUBLIC:测试'));
    expect(api.lastMomentDraft?.rawText, '新的瞬间内容');
    expect(api.moments.first.plainContent, '新的瞬间内容');
    expect(find.byType(MomentCard), findsNWidgets(2));
  });

  testWidgets('友链管理在 320 宽度支持操作菜单与移动分组', (tester) async {
    _useNarrowViewport(tester);
    final api = FakePhase4Api(
      linkGroups: const [
        HaloLinkGroup(name: 'friends', displayName: '朋友', priority: 0),
      ],
      links: const [
        HaloLink(
          name: 'link-1',
          displayName: '站点 A',
          url: 'https://a.example.com',
          description: '一位朋友',
          logo: '/logo.png',
          groupName: 'friends',
        ),
      ],
    );
    final controller = LinkListController(api: api);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _m3eApp(LinksScreen(controller: controller, session: _session)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('友情链接'), findsOneWidget);
    expect(find.text('站点 A'), findsOneWidget);
    expect(find.text('朋友'), findsWidgets);
    expect(find.text('添加友链'), findsOneWidget);

    // 点击友链直接进入编辑表单，而不是跳转到目标站点。
    await tester.tap(find.text('站点 A'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('编辑友链'), findsOneWidget);
    expect(find.text('保存修改'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('友链操作'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('编辑友链'), findsOneWidget);
    expect(find.text('打开站点'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('移动分组'), findsOneWidget);
    expect(find.text('删除友链'), findsOneWidget);

    await tester.tap(find.text('移动分组'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(tester.takeException(), isNull);
    expect(find.text('未分组'), findsOneWidget);
    await tester.tap(find.text('未分组'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(api.links.single.groupName, isNull);

    await tester.tap(find.text('添加友链'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('添加友链'), findsWidgets);
    expect(find.text('从附件库选择 Logo'), findsOneWidget);
    expect(find.text('排序权重'), findsOneWidget);
  });

  testWidgets('原生文章设置加载并保存标题/别名且保留分类标签', (tester) async {
    _useNarrowViewport(tester);
    final api = _DelayedTagApi(
      posts: [
        const HaloPostSummary(
          name: 'post-1',
          title: '旧标题',
          slug: 'old-slug',
          published: false,
          inProgress: false,
          phase: 'DRAFT',
        ),
      ],
      categories: const [
        HaloCategory(name: 'cat-1', displayName: '技术笔记', slug: 'tech'),
        HaloCategory(name: 'cat-2', displayName: '生活', slug: 'life'),
      ],
      tags: const [
        HaloTag(name: 'tag-1', displayName: 'Halo', slug: 'halo'),
        HaloTag(name: 'tag-2', displayName: '生活', slug: 'life'),
      ],
      attachments: const [
        HaloAttachment(
          name: 'cover-1',
          displayName: '封面.png',
          mediaType: 'image/png',
          size: 2048,
          policyName: 'local',
          permalink: '/upload/cover.png',
        ),
      ],
      postSettings: const HaloPostSettings(
        title: '示例文章',
        slug: 'sample',
        categoryNames: {'cat-1'},
        tagNames: {'tag-1'},
        excerptAutoGenerate: true,
        visible: 'PUBLIC',
        pinned: false,
        allowComment: true,
      ),
    );
    final editor = EditorController(
      api: api,
      session: _session,
      storage: _NoopStorage(),
      post: api.posts.first,
      onSessionExpired: () {},
    );
    addTearDown(editor.dispose);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      _m3eApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () =>
                    showPostSettingsSheet(context, controller: editor),
                child: const Text('打开文章设置'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开文章设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(find.text('文章设置'), findsOneWidget);
    expect(find.text('打开 Halo 完整设置（含插件扩展项）'), findsOneWidget);
    expect(find.text('自动生成摘要'), findsOneWidget);
    expect(find.text('封面图片地址'), findsNothing);
    expect(find.text('从附件库选择封面'), findsNothing);
    expect(
      tester.getTopLeft(find.text('打开 Halo 完整设置（含插件扩展项）')).dy,
      greaterThan(tester.getTopLeft(find.text('保存设置')).dy),
    );
    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.text('打开 Halo 完整设置（含插件扩展项）'),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('选择封面图'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('选择封面图'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(find.text('上传'), findsOneWidget);
    expect(find.text('媒体库'), findsOneWidget);
    expect(find.text('拍照'), findsOneWidget);
    await tester.tap(find.text('媒体库'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('选择文章封面'), findsOneWidget);
    await tester.tap(find.byType(AttachmentGridTile).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(find.text('更换封面图'), findsOneWidget);

    final tagField = find.byKey(const ValueKey('post-settings-tag-input'));
    await tester.ensureVisible(tagField);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(tagField, '新');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('创建标签“新”'), findsOneWidget);
    await tester.tap(find.text('创建标签“新”'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(
      tester.widget<TextField>(tagField).controller?.text,
      '正在创建标签',
    );
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      tester.widget<TextField>(tagField).controller?.text,
      isEmpty,
    );
    expect(find.text('#新'), findsOneWidget);
    expect(
      tester.widget<TextField>(tagField).focusNode?.hasFocus,
      isTrue,
    );

    await tester.enterText(tagField, '生');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('#生活'), findsOneWidget);
    await tester.tap(find.text('#生活'));
    await tester.pump(const Duration(milliseconds: 450));

    // 输入框里还有未选中的标签时，点击保存也要提交为标签。
    await tester.enterText(tagField, '待提交');
    await tester.pump(const Duration(milliseconds: 250));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '新标题');
    await tester.enterText(fields.at(1), 'new-slug');
    await tester.pump(const Duration(milliseconds: 150));
    await tester.tap(find.text('保存设置'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(api.calls, contains('updatePostSettings:post-1'));
    final saved = api.lastSavedPostSettings;
    expect(saved, isNotNull);
    expect(saved!.title, '新标题');
    expect(saved.slug, 'new-slug');
    expect(saved.cover, 'https://example.com/upload/cover.png');
    final createdTag = api.tags.firstWhere(
      (tag) => tag.displayName == '新',
    );
    final pendingTag = api.tags.firstWhere(
      (tag) => tag.displayName == '待提交',
    );
    expect(saved.tagNames, {
      'tag-1',
      'tag-2',
      createdTag.name,
      pendingTag.name,
    });
    expect(editor.post.title, '新标题');
  });

  testWidgets('评论与文章长按进入多选并执行批量操作与回收站清空入口', (tester) async {
    _useNarrowViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final api = FakePhase4Api(
      comments: [
        const HaloComment(
          name: 'comment-1',
          authorName: '读者甲',
          content: '第一条评论',
        ),
        const HaloComment(
          name: 'comment-2',
          authorName: '读者乙',
          content: '第二条评论',
          approved: true,
        ),
      ],
      posts: [
        const HaloPostSummary(
          name: 'post-1',
          title: '文章一',
          slug: 'one',
          published: false,
          inProgress: false,
          phase: 'DRAFT',
        ),
        const HaloPostSummary(
          name: 'post-2',
          title: '回收站文章',
          slug: 'two',
          published: true,
          inProgress: false,
          phase: 'PUBLISHED',
          deleted: true,
        ),
      ],
    );

    final commentController = CommentListController(api: api);
    addTearDown(commentController.dispose);
    await tester.pumpWidget(
      _m3eApp(
        CommentListScreen(
          controller: commentController,
          session: _session,
          onDataChanged: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('多选评论'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 0 项'), findsOneWidget);
    await tester.tap(find.text('第一条评论'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(find.text('批量通过'), findsOneWidget);
    expect(find.text('批量隐藏'), findsOneWidget);
    expect(find.text('批量删除'), findsOneWidget);
    await tester.tap(find.text('批量通过'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(api.comments.first.approved, isTrue);
    expect(find.text('已选 0 项'), findsNothing);

    final postController = PostListController(api: api);
    addTearDown(postController.dispose);
    await tester.pumpWidget(
      _m3eApp(
        PostListScreen(
          controller: postController,
          session: _session,
          onCreatePost: () {},
          onOpenEditor: (_) {},
          onDataChanged: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    await tester.longPress(find.text('文章一'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(find.text('批量发布'), findsOneWidget);
    expect(find.text('取消发布'), findsOneWidget);
    expect(find.text('移入回收站'), findsOneWidget);
    await tester.tap(find.text('批量发布'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(api.posts.firstWhere((post) => post.name == 'post-1').published, isTrue);

    postController.setStatus(PostStatusFilter.recycleBin);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('回收站文章'), findsOneWidget);
    expect(find.byTooltip('清空回收站'), findsOneWidget);

    await tester.longPress(find.text('回收站文章'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(find.text('批量恢复'), findsOneWidget);
    expect(find.text('彻底删除'), findsOneWidget);
  });

  testWidgets('友情链接可查看并审核待通过的友链申请', (tester) async {
    _useNarrowViewport(tester);
    final api = FakePhase4Api(
      links: const [],
      linkApplications: [
        HaloLinkApplication(
          name: 'application-1',
          displayName: '新朋友',
          url: 'https://friend.example.com',
          description: '想交换友链',
          email: 'friend@example.com',
          status: 'PENDING',
          originType: 'FORM',
          createdAt: DateTime.now().subtract(const Duration(minutes: 8)),
        ),
      ],
    );
    final controller = LinkListController(api: api);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _m3eApp(LinksScreen(controller: controller, session: _session)),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('待通过友链申请'), findsOneWidget);

    await tester.tap(find.byTooltip('待通过友链申请'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('待通过友链申请'), findsOneWidget);
    expect(find.text('新朋友'), findsOneWidget);
    expect(find.text('想交换友链'), findsOneWidget);
    expect(find.text('表单申请'), findsOneWidget);
    expect(find.text('通过'), findsOneWidget);
    expect(find.text('拒绝'), findsOneWidget);

    await tester.tap(find.text('通过'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    expect(api.calls, contains('approveLinkApplication:application-1'));
    expect(api.linkApplications, isEmpty);
    expect(
      api.links.any((link) => link.displayName == '新朋友'),
      isTrue,
    );
    expect(find.text('没有待通过的友链申请'), findsOneWidget);
  });

  testWidgets('设置页与站点切换面板展示当前站点和已保存站点', (tester) async {
    _useNarrowViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    controller.initializing = false;
    controller.session = _session;
    addTearDown(controller.dispose);
    final siteA = SavedHaloSite.migrateLegacy(
      siteUrl: 'https://a.example.com',
      username: 'admin',
      displayName: '站长 A',
    );
    final siteB = SavedHaloSite.migrateLegacy(
      siteUrl: 'https://b.example.com',
      username: 'bob',
      displayName: '站长 B',
    );
    controller.siteManager.sites = [siteA, siteB];
    controller.siteManager.activeSiteId = siteA.id;

    await tester.pumpWidget(
      _m3eApp(SettingsScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('账号与站点'), findsOneWidget);
    expect(find.text('站点管理'), findsOneWidget);
    expect(find.text('站点切换与管理'), findsNothing);
    expect(find.text('当前站点'), findsNothing);
    expect(find.text('添加新站点'), findsNothing);

    await tester.tap(find.text('站点管理'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('切换站点'), findsOneWidget);
    expect(find.text('a.example.com'), findsOneWidget);
    expect(find.text('b.example.com'), findsOneWidget);
    expect(find.text('当前'), findsOneWidget);
    expect(find.text('添加新站点'), findsOneWidget);
    expect(find.byTooltip('站点操作'), findsNWidgets(2));
  });
}
