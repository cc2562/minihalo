import 'package:flutter_test/flutter_test.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/widgets/m3e_filter_group.dart';

void main() {
  testWidgets('connected 筛选组保持完整标签宽度并可横向滚动选择', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var selected = 0;
    await tester.pumpWidget(
      M3EMaterialApp(
        data: M3EThemeData.light(seedColor: const Color(0xFF4A86E8)),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: M3EFilterGroup(
                    selectedIndex: selected,
                    options: [
                      for (final (index, label) in const [
                        '全部',
                        '已发布',
                        '草稿',
                        '有未发布修改',
                        '回收站',
                      ].indexed)
                        M3EFilterOption(
                          label: label,
                          onTap: () => setState(() => selected = index),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    final groupSize = tester.getSize(
      find
          .descendant(
            of: find.byType(M3EFilterGroup),
            matching: find.byType(M3EButtonGroup),
          )
          .first,
    );
    expect(groupSize.width, greaterThan(288));
    expect(tester.getSize(find.text('有未发布修改').first).width, greaterThan(70));

    await tester.scrollUntilVisible(
      find.text('回收站').hitTestable(),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('回收站').hitTestable());
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(selected, 4);
  });
}
