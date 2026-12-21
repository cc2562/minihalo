import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/features/editor/widgets/editor_toolbar.dart';
import 'package:minihalo/models/editor_bridge_models.dart';

void main() {
  testWidgets('格式工具栏在 320 宽度下可滚动展示并打开分组区块面板', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final bridge = EditorBridgeController()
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
    addTearDown(bridge.dispose);

    var linkTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Expanded(child: SizedBox.expand()),
              NativeEditorToolbar(
                controller: bridge,
                onEditLink: () async {
                  linkTapped = true;
                },
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('收起键盘'), findsOneWidget);
    expect(find.byTooltip('高亮'), findsOneWidget);
    expect(find.byTooltip('对齐方式'), findsOneWidget);
    expect(find.byTooltip('编辑链接'), findsOneWidget);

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
}
