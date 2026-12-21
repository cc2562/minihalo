import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/controllers/comment_list_controller.dart';
import 'package:minihalo/models/halo_comment.dart';

import 'support/fake_phase2_api.dart';

HaloComment _comment(int index, {bool approved = true, bool hidden = false}) {
  return HaloComment(
    name: 'comment-$index',
    authorName: '读者$index',
    content: '评论内容 $index',
    subjectTitle: '文章 $index',
    createdAt: DateTime(2026, 12, 1).add(Duration(minutes: index)),
    approved: approved,
    hidden: hidden,
    replyCount: index % 3,
  );
}

Future<void> _waitFor(bool Function() predicate, {String? reason}) async {
  final stopwatch = Stopwatch()..start();
  while (!predicate()) {
    if (stopwatch.elapsed > const Duration(seconds: 3)) {
      fail('等待条件超时${reason == null ? '' : '：$reason'}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('评论分页加载并显示待审核计数', () async {
    final api = FakePhase2Api(
      comments: [
        for (var i = 0; i < 45; i++) _comment(i, approved: i % 4 != 0),
      ],
    );
    final controller = CommentListController(api: api);
    addTearDown(controller.dispose);

    await controller.ensureLoaded();
    expect(controller.comments.length, 20);
    expect(controller.total, 45);
    expect(controller.hasMore, isTrue);
    await _waitFor(() => controller.counts != null);
    expect(controller.pendingCount, 12);

    await controller.loadMore();
    expect(controller.comments.length, 40);
    await controller.loadMore();
    expect(controller.comments.length, 45);
    expect(controller.hasMore, isFalse);
    expect(api.commentQueries.map((query) => query.page).toList(), [1, 2, 3]);
  });

  test('待审核列表通过评论后移除并刷新计数', () async {
    final pending = _comment(1, approved: false);
    final api = FakePhase2Api(comments: [pending, _comment(2, approved: true)]);
    final controller = CommentListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    await _waitFor(() => controller.counts != null);

    controller.setStatus(CommentStatusFilter.pending);
    await _waitFor(
      () =>
          !controller.loading &&
          controller.query.status == CommentStatusFilter.pending &&
          controller.comments.length == 1,
      reason: '待审核筛选加载',
    );
    expect(controller.comments.single.name, pending.name);
    expect(api.commentQueries.last.status, CommentStatusFilter.pending);

    await controller.approveComment(pending);
    expect(controller.comments, isEmpty);
    expect(api.comments.first.approved, isTrue);
    await _waitFor(
      () => controller.pendingCount == 0 && !controller.loading,
      reason: '计数刷新',
    );
    expect(controller.pendingCount, 0);
  });

  test('已隐藏筛选扫描完整结果集，后续分页复用本地缓存', () async {
    final api = FakePhase2Api(
      comments: [
        for (var i = 0; i < 23; i++) _comment(i, hidden: true),
        for (var i = 23; i < 28; i++) _comment(i),
      ],
    );
    final controller = CommentListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    controller.setStatus(CommentStatusFilter.hidden);
    await _waitFor(
      () =>
          !controller.loading &&
          !controller.scanning &&
          controller.query.status == CommentStatusFilter.hidden &&
          controller.total == 23 &&
          controller.comments.length == 20,
      reason: '已隐藏扫描',
    );
    expect(api.commentQueries.last.status, CommentStatusFilter.hidden);
    expect(api.commentQueries.last.size, 100000);
    final fetchesBeforeMore = api.commentFetches;

    await controller.loadMore();
    expect(controller.comments.length, 23);
    expect(controller.hasMore, isFalse);
    expect(api.commentFetches, fetchesBeforeMore);
    expect(controller.comments.every((comment) => comment.hidden), isTrue);
  });

  test('关键词输入防抖 350ms', () async {
    final api = FakePhase2Api(
      comments: [for (var i = 0; i < 10; i++) _comment(i)],
    );
    final controller = CommentListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    final calls = api.commentFetches;

    controller.setKeyword('评');
    controller.setKeyword('评论 1');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(api.commentFetches, calls);
    await _waitFor(
      () => api.commentFetches == calls + 1 && !controller.loading,
      reason: '防抖后的查询',
    );
    expect(api.commentQueries.last.keyword, '评论 1');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(api.commentFetches, calls + 1);
  });

  test('创建、隐藏与删除回复会更新数据并触发刷新回调', () async {
    final comment = _comment(1);
    final api = FakePhase2Api(comments: [comment], replies: {comment.name: []});
    final controller = CommentListController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    final reply = await controller.createReply(
      comment.name,
      '感谢反馈',
      quoteReply: null,
    );
    expect(reply.content, '感谢反馈');
    expect(api.replies[comment.name]!.single.name, reply.name);

    await controller.hideReply(reply, hidden: true);
    expect(api.replies[comment.name]!.single.hidden, isTrue);

    final page = await controller.fetchReplies(comment.name);
    expect(page.items.single.hidden, isTrue);

    await controller.deleteReply(reply);
    expect(api.replies[comment.name], isEmpty);
    expect(api.calls, contains('createReply:comment-1'));
  });
}
