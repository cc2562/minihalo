import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minihalo/features/posts/widgets/post_list_item.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/widgets/segmented_list.dart';

void main() {
  testWidgets('分段列表使用外 16 / 内 4 圆角与 2dp 间隙，并在按压时形变', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: SegmentedList(
                itemCount: 3,
                onTap: (_) {},
                itemBuilder: (_, index) => SizedBox(
                  height: 56,
                  child: Center(child: Text('项目 $index')),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    BoxDecoration decorationOf(int index) {
      final containers = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .toList();
      return containers[index].decoration! as BoxDecoration;
    }

    expect(
      decorationOf(0).borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(16),
        topRight: Radius.circular(16),
        bottomLeft: Radius.circular(4),
        bottomRight: Radius.circular(4),
      ),
    );
    expect(decorationOf(1).borderRadius, BorderRadius.circular(4));
    expect(
      decorationOf(2).borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(4),
        topRight: Radius.circular(4),
        bottomLeft: Radius.circular(16),
        bottomRight: Radius.circular(16),
      ),
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is SizedBox && widget.height == 2,
      ),
      findsNWidgets(2),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.text('项目 0')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(decorationOf(0).borderRadius, BorderRadius.circular(16));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('文章条目在 320 宽度与长文本、多标签下不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final post = HaloPostSummary(
      name: 'post-1',
      title: '这是一个非常非常长的文章标题，用来验证窄屏下的换行和省略行为是否稳定',
      slug: 'long-title',
      published: true,
      inProgress: true,
      phase: 'PUBLISHED',
      pinned: true,
      excerpt: '这里是摘要内容，包含足够多的文字来触发两行省略，并验证布局不会出现溢出或裁切。',
      updateTime: DateTime.now().subtract(const Duration(hours: 3)),
      categories: const [
        HaloCategory(name: 'cat-1', displayName: '技术'),
        HaloCategory(name: 'cat-2', displayName: '开发'),
      ],
      tags: const [
        HaloTag(name: 'tag-1', displayName: 'Flutter'),
        HaloTag(name: 'tag-2', displayName: 'Halo'),
        HaloTag(name: 'tag-3', displayName: '移动端'),
        HaloTag(name: 'tag-4', displayName: '更多标签'),
      ],
      visitCount: 123456,
      commentCount: 98,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF4A86E8)),
          useMaterial3: true,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: PostListItem(
              post: post,
              session: const HaloSession(siteUrl: 'https://example.com'),
              busy: false,
              onMore: () {},
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.textContaining('这是一个非常非常长的文章标题'), findsOneWidget);
    expect(find.text('+3'), findsOneWidget);
  });
}
