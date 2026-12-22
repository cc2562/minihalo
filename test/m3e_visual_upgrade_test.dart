import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/app/app_controller.dart';
import 'package:minihalo/app/app_theme.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/features/attachments/widgets/attachment_grid_tile.dart';
import 'package:minihalo/features/editor/widgets/editor_toolbar.dart';
import 'package:minihalo/main.dart';
import 'package:minihalo/models/editor_bridge_models.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:minihalo/widgets/halo_image.dart';
import 'package:minihalo/widgets/m3e_app_fab.dart';
import 'package:minihalo/widgets/segmented_list.dart';
import 'package:minihalo/widgets/state_views.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_phase3_api.dart';

const _session = HaloSession(siteUrl: 'https://example.com', displayName: '站长');

class _NoopStorage extends AuthStorageService {
  @override
  Future<String?> loadLastPostName() async => null;

  @override
  Future<void> saveLastPostName(String name) async {}

  @override
  Future<void> clearLastPostName() async {}
}

class _VisualApi extends FakePhase3Api {
  _VisualApi({super.comments});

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
  Future<HaloPostPage> fetchPosts(PostQuery query) async {
    return HaloPostPage(
      items: const [
        HaloPostSummary(
          name: 'post-1',
          title: 'Flutter 混合编辑器实践',
          slug: 'hybrid-editor',
          published: true,
          inProgress: false,
          phase: 'PUBLISHED',
          excerpt: '在手机上管理 Halo 博客。',
        ),
      ],
      total: 1,
      page: 1,
      size: query.size,
      hasNext: false,
    );
  }
}

Future<void> _pumpDashboard(
  WidgetTester tester,
  _VisualApi api,
) async {
  SharedPreferences.setMockInitialValues({});
  final controller = AppController(storage: _NoopStorage());
  controller.initializing = false;
  controller.session = _session;
  controller.api = api;
  addTearDown(controller.dispose);
  await tester.pumpWidget(MiniHaloApp(controller: controller));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('主题使用高饱和 vibrant 配色并保留品牌蓝', () {
    final light = buildMiniHaloColorScheme(Brightness.light);
    final expected = M3EColorScheme.fromColorScheme(
      ColorScheme.fromSeed(
        seedColor: kMiniHaloSeedColor,
        brightness: Brightness.light,
        dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
      ),
    ).harmonized();
    expect(light.primary, expected.primary);
    expect(light.primary, isNot(M3EColorScheme.fromSeed(kMiniHaloSeedColor).primary));
    final dark = buildMiniHaloColorScheme(Brightness.dark);
    expect(dark.brightness, Brightness.dark);
    expect(buildMiniHaloThemeData().colorScheme.primary, light.primary);
    final mainSource = File('lib/main.dart').readAsStringSync();
    expect(
      mainSource.contains('dynamicColoring: colorPrefs.useDynamicColor'),
      isTrue,
    );
    expect(mainSource.contains('autoTheming: false'), isTrue);
    expect(mainSource.contains('initialTheme: Brightness.light'), isTrue);
  });

  testWidgets('仪表盘在 320 宽度渲染温暖问候、Bento 卡片与主色创建卡', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpDashboard(tester, _VisualApi());
    expect(tester.takeException(), isNull);

    expect(find.textContaining('好，站长'), findsOneWidget);
    expect(find.textContaining('已记录 7 篇文章'), findsNothing);
    expect(find.textContaining('累计 1234 次访问'), findsNothing);
    expect(find.textContaining('已连接'), findsNothing);
    expect(find.text('站'), findsOneWidget);
    expect(find.byType(M3EShapeContainer), findsWidgets);
    expect(
      tester
          .widgetList<ClipPath>(find.byType(ClipPath))
          .any(
            (clip) =>
                clip.clipper is M3EShapeClipper &&
                (clip.clipper as M3EShapeClipper).kind ==
                    M3EShapeKind.cookie9Sided,
          ),
      isTrue,
    );
    expect(find.text('1234'), findsOneWidget);
    expect(find.text('写新文章'), findsOneWidget);

    final scheme = Theme.of(tester.element(find.text('写新文章'))).colorScheme;
    expect(
      tester
          .widgetList<M3ECard>(find.byType(M3ECard))
          .any((card) => card.color == scheme.primary),
      isTrue,
    );
    expect(
      find.textContaining('评论区很清爽'),
      findsOneWidget,
    );
    expect(find.text('待审核评论'), findsOneWidget);
    expect(find.text('总访问量'), findsOneWidget);
  });

  testWidgets('待审核评论大于 0 时使用高亮错误容器', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpDashboard(
      tester,
      _VisualApi(
        comments: [
          HaloComment(
            name: 'comment-1',
            authorName: '读者甲',
            content: '期待更新',
            createdAt: DateTime.now(),
            approved: false,
          ),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
    final scheme = Theme.of(tester.element(find.text('待审核评论'))).colorScheme;
    expect(
      tester
          .widgetList<M3ECard>(find.byType(M3ECard))
          .any((card) => card.color == scheme.errorContainer),
      isTrue,
    );
    expect(find.textContaining('正等着你的回应'), findsOneWidget);
  });

  testWidgets('附件网格缩略图满铺 cover，文件类型角标为深色胶囊', (tester) async {
    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 120,
              height: 170,
              child: AttachmentGridTile(
                attachment: const HaloAttachment(
                  name: 'att-1',
                  displayName: '封面图.png',
                  mediaType: 'image/png',
                  size: 2048,
                  policyName: 'local',
                  permalink: 'https://example.com/upload/cover.png',
                ),
                session: _session,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    final image = tester.widget<HaloImage>(find.byType(HaloImage));
    expect(image.fit, BoxFit.cover);
    expect(tester.getSize(find.byType(HaloImage)).width, 120);
    expect(tester.getSize(find.byType(HaloImage)).height, greaterThan(80));
    expect(find.text('PNG'), findsOneWidget);
    final badgeContainers = tester.widgetList<Container>(
      find.ancestor(of: find.text('PNG'), matching: find.byType(Container)),
    );
    expect(
      badgeContainers.any((container) {
        final decoration = container.decoration;
        return decoration is BoxDecoration &&
            decoration.borderRadius == BorderRadius.circular(999);
      }),
      isTrue,
    );
  });

  testWidgets('共享 FAB 使用高对比主色填充', (tester) async {
    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          floatingActionButton: M3EAppFab(
            label: '上传',
            icon: Icons.upload_rounded,
            onPressed: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<M3EExtendedFab>(find.byType(M3EExtendedFab)).color,
      M3EFabColor.primaryFilled,
    );
  });

  testWidgets('上下文操作条使用无框胶囊按钮、主色激活态与错误色危险操作', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = EditorBridgeController()
      ..isReady = true
      ..bubbleMenuContext = '段落'
      ..bubbleActions = const [
        BubbleMenuAction(id: 'copy', label: '复制', active: true),
        BubbleMenuAction(id: 'delete', label: '删除', danger: true),
      ];
    addTearDown(bridge.dispose);

    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox.expand()),
              NativeEditorToolbar(
                controller: bridge,
                onEditLink: () async {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    final scheme = Theme.of(tester.element(find.text('复制'))).colorScheme;
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    final copySurface = tester.widget<PressableSurface>(
      find.ancestor(
        of: find.text('复制'),
        matching: find.byType(PressableSurface),
      ).first,
    );
    expect(copySurface.backgroundColor, scheme.primaryContainer);
    expect(
      tester.widget<Text>(find.text('复制')).style?.color,
      scheme.onPrimaryContainer,
    );
    expect(tester.widget<Text>(find.text('删除')).style?.color, scheme.error);
  });

  testWidgets('空状态与错误状态使用 M3E 几何形状底托图标', (tester) async {
    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          body: AppEmptyView(
            icon: Icons.article_outlined,
            title: '还没有文章',
            message: '把此刻的灵感写下来吧。',
            actionLabel: '写新文章',
            onAction: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.byType(M3EShapeContainer), findsOneWidget);
    expect(find.text('还没有文章'), findsOneWidget);

    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          body: AppErrorView(
            message: '网络暂时开小差了',
            onRetry: () {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(find.byType(M3EShapeContainer), findsOneWidget);
  });

  testWidgets('分段列表按压动效包含弹簧缩放层', (tester) async {
    await tester.pumpWidget(
      M3EMaterialApp(
        data: buildMiniHaloThemeData(),
        home: Scaffold(
          body: SegmentedList(
            itemCount: 2,
            onTap: (_) {},
            itemBuilder: (_, index) => SizedBox(
              height: 52,
              child: Center(child: Text('项目 $index')),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.byType(AnimatedScale), findsNWidgets(2));
  });

  test('浅色与深色编辑器标题输入框均无硬边框，且保留极淡聚焦底色', () {
    final css = File('assets/css/halo_editor_mobile.css').readAsStringSync();
    expect(css.contains('.editor-title-input'), isTrue);
    expect(css.contains('background-color: transparent !important;'), isTrue);
    expect(css.contains('rgba(0, 0, 0, 0.025)'), isTrue);
    expect(css.contains('rgba(255, 255, 255, 0.035)'), isTrue);
    expect('{'.allMatches(css).length, '}'.allMatches(css).length);
  });
}
