import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/app/app_controller.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/controllers/single_page_list_controller.dart';
import 'package:minihalo/controllers/taxonomy_controller.dart';
import 'package:minihalo/features/attachments/widgets/attachment_grid_tile.dart';
import 'package:minihalo/features/attachments/widgets/attachment_picker_sheet.dart';
import 'package:minihalo/features/editor/widgets/media_insert_sheet.dart';
import 'package:minihalo/features/settings/settings_screen.dart';
import 'package:minihalo/features/single_pages/single_page_list_screen.dart';
import 'package:minihalo/features/taxonomy/taxonomy_screen.dart';
import 'package:minihalo/models/editor_bridge_models.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_phase3_api.dart';

const _session = HaloSession(siteUrl: 'https://example.com', displayName: '站长');

Widget _m3eApp(Widget home) {
  return M3EMaterialApp(
    data: M3EThemeData.light(seedColor: const Color(0xFF4A86E8)),
    home: home,
  );
}

class _MediaTestBridge extends EditorBridgeController {
  _MediaTestBridge() {
    isReady = true;
    capabilities = const EditorCapabilities(
      layer: EditorBridgeLayer.tiptap,
      hasTiptap: true,
      hasProseMirrorView: true,
      schemaNodes: [
        'doc',
        'paragraph',
        'text',
        'image',
        'stackedGallery',
        'photoWall',
      ],
    );
  }

  List<Map<String, dynamic>>? insertedItems;
  String? insertedMode;

  @override
  Future<Map<String, dynamic>?> insertMedia(
    List<Map<String, dynamic>> items, {
    String mode = 'single',
  }) async {
    insertedItems = items;
    insertedMode = mode;
    return const {'ok': true};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('单页面列表在 320 宽度展示筛选、操作面板与新建入口', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = FakePhase3Api(
      singlePages: [
        const HaloPostSummary(
          name: 'page-about',
          title: '关于本站',
          slug: 'about',
          published: true,
          inProgress: false,
          phase: 'PUBLISHED',
          permalink: 'https://example.com/about',
          excerpt: '站点介绍',
        ),
        const HaloPostSummary(
          name: 'page-update',
          title: '更新页面',
          slug: 'changelog',
          published: true,
          inProgress: false,
          phase: 'PUBLISHED',
          headSnapshot: 'head-2',
          releaseSnapshot: 'release-1',
        ),
        const HaloPostSummary(
          name: 'page-trash',
          title: '回收站页面',
          slug: 'trash',
          published: false,
          inProgress: false,
          deleted: true,
        ),
      ],
    );
    final controller = SinglePageListController(api: api);
    addTearDown(controller.dispose);
    String? openedName;
    var created = false;

    await tester.pumpWidget(
      _m3eApp(
        SinglePageListScreen(
          controller: controller,
          session: _session,
          onCreatePage: () => created = true,
          onOpenEditor: (page) => openedName = page.name,
          onDataChanged: () {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('单页面'), findsOneWidget);
    expect(find.text('关于本站'), findsOneWidget);
    expect(find.text('更新页面'), findsOneWidget);
    expect(find.text('新建页面'), findsOneWidget);

    await tester.tap(find.text('关于本站'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(openedName, 'page-about');

    await tester.tap(find.text('新建页面'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(created, isTrue);

    await tester.tap(find.byTooltip('页面操作').at(1));
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
    expect(find.text('编辑页面'), findsOneWidget);
    expect(find.text('更新发布'), findsOneWidget);
    expect(find.text('取消发布'), findsOneWidget);
    expect(find.text('预览页面'), findsOneWidget);
    expect(find.text('移入回收站'), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pump(const Duration(milliseconds: 400));

    await tester.scrollUntilVisible(
      find.text('草稿').hitTestable(),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('草稿').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull);
    expect(find.text('没有符合条件的单页面'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('回收站').hitTestable(),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('回收站').hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
    expect(find.text('回收站页面'), findsOneWidget);
  });

  testWidgets('分类与标签页面在 320 宽度切换并创建标签', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = FakePhase3Api(
      categories: const [
        HaloCategory(
          name: 'category-1',
          displayName: '技术笔记',
          slug: 'tech',
          description: '代码与折腾',
          postCount: 3,
        ),
      ],
      tags: const [
        HaloTag(
          name: 'tag-1',
          displayName: 'Halo',
          slug: 'halo',
          color: '#4A86E8',
          postCount: 2,
        ),
      ],
    );
    final controller = TaxonomyController(api: api);
    addTearDown(controller.dispose);
    var changed = false;

    await tester.pumpWidget(
      _m3eApp(
        TaxonomyScreen(
          api: api,
          controller: controller,
          session: _session,
          onChanged: () => changed = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('分类与标签'), findsOneWidget);
    expect(find.text('分类 1'), findsWidgets);
    expect(find.text('技术笔记'), findsOneWidget);
    expect(find.textContaining('3 篇文章'), findsOneWidget);

    await tester.tap(find.text('标签 1').hitTestable().first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.text('Halo'), findsOneWidget);
    expect(find.textContaining('/halo'), findsOneWidget);

    await tester.tap(find.text('新建标签'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
    expect(find.text('标签名称'), findsOneWidget);
    expect(find.text('别名 slug'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '新标签');
    await tester.pump(const Duration(milliseconds: 120));
    await tester.ensureVisible(find.text('创建标签'));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.text('创建标签'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    expect(tester.takeException(), isNull);
    expect(controller.tags.length, 2);
    expect(controller.tags.last.displayName, '新标签');
    expect(controller.tags.last.slug, startsWith('tag-'));
    expect(changed, isTrue);
    expect(find.text('新标签'), findsOneWidget);
  });

  testWidgets('附件选择器在 320 宽度支持图片筛选与多选确认', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = FakePhase3Api(
      attachments: const [
        HaloAttachment(
          name: 'att-1',
          displayName: '封面图.png',
          mediaType: 'image/png',
          size: 2048,
          policyName: 'local',
          permalink: '/upload/cover.png',
        ),
        HaloAttachment(
          name: 'att-2',
          displayName: '海报.jpg',
          mediaType: 'image/jpeg',
          size: 4096,
          policyName: 'local',
          permalink: '/upload/poster.jpg',
        ),
        HaloAttachment(
          name: 'att-3',
          displayName: '手册.pdf',
          mediaType: 'application/pdf',
          size: 8192,
          policyName: 'local',
          permalink: '/upload/manual.pdf',
        ),
      ],
    );
    List<HaloAttachment>? result;

    await tester.pumpWidget(
      _m3eApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showAttachmentPickerSheet(
                    context,
                    api: api,
                    session: _session,
                    multiSelect: true,
                    accepts: 'image/*',
                    title: '选择图片',
                  );
                },
                child: const Text('打开选择器'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开选择器'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('选择图片'), findsOneWidget);
    expect(find.byType(AttachmentGridTile), findsNWidgets(2));
    expect(find.text('手册.pdf'), findsNothing);

    await tester.tap(find.byType(AttachmentGridTile).at(0));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('已选择 1 项'), findsWidgets);
    await tester.tap(find.byType(AttachmentGridTile).at(1));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.text('使用已选 2 项'), findsOneWidget);
    await tester.tap(find.text('使用已选 2 项'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.takeException(), isNull);
    expect(result?.length, 2);
    expect(result?.map((item) => item.name), ['att-1', 'att-2']);
  });

  testWidgets('编辑器插入图片菜单可多选附件并选择照片墙插入', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = FakePhase3Api(
      attachments: const [
        HaloAttachment(
          name: 'att-1',
          displayName: '封面图.png',
          mediaType: 'image/png',
          size: 2048,
          policyName: 'local',
          permalink: '/upload/cover.png',
        ),
        HaloAttachment(
          name: 'att-2',
          displayName: '海报.jpg',
          mediaType: 'image/jpeg',
          size: 4096,
          policyName: 'local',
          permalink: '/upload/poster.jpg',
        ),
      ],
    );
    final bridge = _MediaTestBridge();
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      _m3eApp(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showEditorMediaInsertSheet(
                  context,
                  api: api,
                  session: _session,
                  bridge: bridge,
                ),
                child: const Text('打开图片菜单'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开图片菜单'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.text('插入图片'), findsOneWidget);
    expect(find.text('从附件库选择'), findsOneWidget);
    expect(find.text('从相册上传并插入'), findsOneWidget);
    expect(find.text('拍照上传并插入'), findsOneWidget);
    expect(find.text('空白图片块 / 外链'), findsOneWidget);

    await tester.tap(find.text('从附件库选择'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    expect(tester.takeException(), isNull);
    expect(find.text('从附件库选择图片'), findsOneWidget);

    await tester.tap(find.byType(AttachmentGridTile).at(0));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byType(AttachmentGridTile).at(1));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('使用已选 2 项'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('选择插入方式'), findsOneWidget);
    expect(find.text('插入为堆叠图片'), findsOneWidget);
    expect(find.text('插入为照片墙'), findsOneWidget);

    await tester.tap(find.text('插入为照片墙'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(bridge.insertedMode, 'photoWall');
    expect(bridge.insertedItems?.length, 2);
    expect(
      bridge.insertedItems?.first['url'],
      'https://example.com/upload/cover.png',
    );
    expect(find.text('插入图片'), findsNothing);
  });

  testWidgets('设置页在 320 宽度展示分组并可切换主题与自动保存', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});

    final controller = AppController();
    controller.initializing = false;
    controller.session = _session;
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _m3eApp(SettingsScreen(controller: controller)),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('账号与站点'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('站长'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('深色').hitTestable(),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('深色').hitTestable().first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.themeMode, ThemeMode.dark);

    await tester.scrollUntilVisible(
      find.text('自动保存草稿'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(controller.editorPreferences.autoSaveEnabled, isTrue);
    await tester.tap(find.byType(Switch).first);
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.editorPreferences.autoSaveEnabled, isFalse);

    await tester.scrollUntilVisible(
      find.text('清理 WebView 页面缓存'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('清理 WebView 页面缓存'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('版本 $kMiniHaloVersion'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('版本 $kMiniHaloVersion'), findsOneWidget);
  });

  test('附件选择器根据 accepts 推导初始类型', () {
    expect(attachmentTypeForAccepts('image/*'), AttachmentTypeFilter.image);
    expect(attachmentTypeForAccepts('video/*'), AttachmentTypeFilter.video);
    expect(attachmentTypeForAccepts('audio/*'), AttachmentTypeFilter.audio);
    expect(attachmentTypeForAccepts(null), AttachmentTypeFilter.all);
  });
}
