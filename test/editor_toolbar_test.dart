import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/features/editor/widgets/editor_toolbar.dart';
import 'package:minihalo/models/editor_bridge_models.dart';

EditorBridgeController _readyBridge() {
  return EditorBridgeController()
    ..isReady = true
    ..capabilities = const EditorCapabilities(
      layer: EditorBridgeLayer.tiptap,
      hasTiptap: true,
      hasProseMirrorView: true,
      schemaMarks: [
        'bold',
        'italic',
        'underline',
        'strike',
        'code',
        'highlight',
        'link',
        'subscript',
        'superscript',
      ],
      schemaNodes: ['doc', 'paragraph', 'text'],
      customNodes: ['dpCallout', 'infoCard'],
      extensionNames: ['textAlign', 'link'],
      toolbarItems: [
        PluginToolbarItem(
          id: 'tt_toolbox_dpCallout_0_0',
          label: '提示框',
          source: 'toolbox',
          nodeName: 'dpCallout',
          isCustom: true,
        ),
        PluginToolbarItem(
          id: 'pm_node_infoCard',
          label: '信息卡片',
          source: 'schema',
          nodeName: 'infoCard',
          isCustom: true,
        ),
        PluginToolbarItem(
          id: 'tt_toolbox_audio_0_0',
          label: '音频',
          source: 'toolbox',
          nodeName: 'audio',
        ),
      ],
    )
    ..activeState = const EditorActiveState(
      bold: true,
      linkHref: 'https://example.com',
      changeRevision: 3,
    );
}

Widget _harness(
  EditorBridgeController bridge, {
  Future<void> Function()? onEditLink,
  Future<void> Function()? onInsertImage,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Column(
        children: [
          const Expanded(child: SizedBox.expand()),
          NativeEditorToolbar(
            controller: bridge,
            onEditLink: onEditLink ?? () async {},
            onInsertImage: onInsertImage,
          ),
        ],
      ),
    ),
  );
}

class _BlurTrackingBridge extends EditorBridgeController {
  _BlurTrackingBridge() {
    isReady = true;
    capabilities = const EditorCapabilities(
      layer: EditorBridgeLayer.tiptap,
      hasTiptap: true,
    );
  }

  int blurCalls = 0;

  @override
  Future<void> blur() async {
    blurCalls++;
  }
}

void main() {
  testWidgets('格式工具栏在 320 宽度下可滚动展示并打开分组区块面板', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = _readyBridge();
    addTearDown(bridge.dispose);

    var linkTapped = false;
    await tester.pumpWidget(
      _harness(
        bridge,
        onEditLink: () async {
          linkTapped = true;
        },
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('收起键盘'), findsOneWidget);
    expect(find.byTooltip('高亮'), findsOneWidget);
    expect(find.byTooltip('对齐方式'), findsOneWidget);
    expect(find.byTooltip('编辑链接'), findsOneWidget);
    expect(find.byTooltip('快捷命令 /'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byTooltip('编辑链接'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.byTooltip('编辑链接'));
    await tester.pump();
    expect(linkTapped, isTrue);

    await tester.scrollUntilVisible(
      find.text('区块'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(find.text('区块'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(tester.takeException(), isNull);
    expect(find.text('第三方插件区块'), findsOneWidget);
    expect(find.text('内置扩展区块'), findsOneWidget);
    expect(find.text('提示框'), findsOneWidget);
    expect(find.text('信息卡片'), findsOneWidget);
    expect(find.text('音频'), findsOneWidget);
  });

  testWidgets('点击图片按钮先收起编辑器键盘再打开插入菜单', (tester) async {
    tester.view.physicalSize = const Size(1400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = _BlurTrackingBridge();
    addTearDown(bridge.dispose);
    var insertTapped = false;
    await tester.pumpWidget(
      _harness(
        bridge,
        onEditLink: () async {},
        onInsertImage: () async {
          insertTapped = true;
        },
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('插入/上传图片'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    expect(bridge.blurCalls, 1);
    expect(insertTapped, isTrue);
  });

  testWidgets('工具栏顺序：/ 在引用前，段落层级移到行内代码后', (tester) async {
    tester.view.physicalSize = const Size(1400, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = _readyBridge();
    addTearDown(bridge.dispose);
    await tester.pumpWidget(_harness(bridge));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('/'), findsOneWidget);

    double xOfTooltip(String message) =>
        tester.getCenter(find.byTooltip(message)).dx;

    expect(xOfTooltip('快捷命令 /'), lessThan(xOfTooltip('引用')));
    expect(xOfTooltip('行内代码'), lessThan(xOfTooltip('段落层级')));
    expect(xOfTooltip('段落层级'), lessThan(xOfTooltip('无序列表')));
  });
}
