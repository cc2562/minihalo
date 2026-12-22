import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/widgets/m3e_dropdown_field.dart';

Widget _m3eApp(Widget home) {
  return M3EMaterialApp(
    data: M3EThemeData.light(seedColor: const Color(0xFF4A86E8)),
    home: home,
  );
}

void main() {
  testWidgets('M3E 下拉菜单字段展示当前值并可通过菜单切换选项', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var value = 'a';
    await tester.pumpWidget(
      _m3eApp(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  M3EDropdownField<String>(
                    label: '父级分类',
                    value: value,
                    options: const [
                      M3EDropdownOption(value: 'a', label: '选项 A'),
                      M3EDropdownOption(value: 'b', label: '选项 B'),
                      M3EDropdownOption(value: 'c', label: '选项 C'),
                    ],
                    onChanged: (next) => setState(() => value = next),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    expect(find.byType(M3EDropdownMenu<String>), findsOneWidget);
    expect(find.text('父级分类'), findsOneWidget);
    expect(find.text('选项 A'), findsOneWidget);

    await tester.tap(find.text('选项 A'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('选项 B'), findsWidgets);

    await tester.tap(find.text('选项 B').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(value, 'b');
    expect(find.text('选项 B'), findsOneWidget);
  });

  testWidgets('M3E 图标按钮打开垂直菜单并执行操作后收起', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var tapped = false;
    await tester.pumpWidget(
      _m3eApp(
        Scaffold(
          body: Center(
            child: M3EIconMenuButton(
              tooltip: '更多管理',
              children: [
                M3EMenuEntry(
                  label: '单页面管理',
                  leading: const Icon(Icons.pages_outlined, size: 20),
                  onPressed: () => tapped = true,
                ),
                M3EMenuEntry(
                  label: '分类与标签',
                  leading: const Icon(Icons.sell_outlined, size: 20),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byIcon(Icons.more_vert_rounded));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('单页面管理'), findsOneWidget);
    expect(find.text('分类与标签'), findsOneWidget);

    await tester.tap(find.text('单页面管理'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tapped, isTrue);
    expect(find.text('单页面管理'), findsNothing);
  });

  test('应用源码不再使用框架默认 PopupMenuButton 或 DropdownButton', () {
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in files) {
      final source = file.readAsStringSync();
      expect(
        source.contains('PopupMenuButton'),
        isFalse,
        reason: '${file.path} still uses PopupMenuButton',
      );
      expect(
        source.contains('DropdownButton'),
        isFalse,
        reason: '${file.path} still uses DropdownButton',
      );
    }
  });
}
