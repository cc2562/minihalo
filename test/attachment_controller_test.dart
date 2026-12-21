import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/controllers/attachment_controller.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/services/halo_api_service.dart';

import 'support/fake_phase2_api.dart';

HaloAttachment _attachment(
  int index, {
  String policy = 'local',
  String? group,
  int? size,
  String? displayName,
}) {
  return HaloAttachment(
    name: 'att-$index',
    displayName: displayName ?? '附件-$index.pdf',
    mediaType: 'application/pdf',
    size: size ?? (index + 1) * 100,
    policyName: policy,
    groupName: group,
    permalink: '/upload/att-$index.pdf',
    createdAt: DateTime(2026, 12, 1).add(Duration(minutes: index)),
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
  test('附件分页与存储策略/分组元数据加载', () async {
    final api = FakePhase2Api(
      attachments: [for (var i = 0; i < 45; i++) _attachment(i)],
      policies: const [
        HaloAttachmentPolicy(name: 'local', displayName: '本地存储'),
      ],
      groups: const [HaloAttachmentGroup(name: 'covers', displayName: '封面')],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);

    await controller.ensureLoaded();
    await _waitFor(() => !controller.metadataLoading);
    expect(controller.policies.single.displayName, '本地存储');
    expect(controller.groups.single.displayName, '封面');
    expect(controller.attachments.length, 20);
    expect(controller.total, 45);
    expect(controller.hasMore, isTrue);

    await controller.loadMore();
    expect(controller.attachments.length, 40);
    await controller.loadMore();
    expect(controller.attachments.length, 45);
    expect(controller.hasMore, isFalse);
  });

  test('策略筛选扫描完整结果集并复用缓存分页', () async {
    final api = FakePhase2Api(
      attachments: [
        for (var i = 0; i < 25; i++) _attachment(i, policy: 's3'),
        for (var i = 25; i < 45; i++) _attachment(i, policy: 'local'),
      ],
      policies: const [
        HaloAttachmentPolicy(name: 's3', displayName: '对象存储'),
        HaloAttachmentPolicy(name: 'local', displayName: '本地存储'),
      ],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    controller.applyAdvancedFilters(
      policyName: 's3',
      groupName: null,
      ungroupedOnly: false,
      type: AttachmentTypeFilter.all,
      sort: AttachmentSort.newest,
    );
    await _waitFor(
      () =>
          !controller.loading &&
          !controller.scanning &&
          controller.total == 25 &&
          controller.attachments.length == 20,
      reason: '策略筛选',
    );
    expect(controller.attachments.first.policyName, 's3');
    final fetchesBeforeMore = api.attachmentFetches;
    await controller.loadMore();
    expect(controller.attachments.length, 25);
    expect(controller.hasMore, isFalse);
    expect(api.attachmentFetches, fetchesBeforeMore);
  });

  test('重命名、移动分组与删除附件会更新列表', () async {
    final first = _attachment(1, group: 'covers');
    final second = _attachment(2, group: 'other');
    final api = FakePhase2Api(
      attachments: [first, second],
      groups: const [
        HaloAttachmentGroup(name: 'covers', displayName: '封面'),
        HaloAttachmentGroup(name: 'other', displayName: '其他'),
      ],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    final renamed = await controller.renameAttachment(first, '新封面.png');
    expect(renamed.displayName, '新封面.png');
    await _waitFor(
      () => controller.attachments.any((item) => item.displayName == '新封面.png'),
      reason: '重命名刷新',
    );

    controller.setGroupFilter(groupName: 'covers');
    await _waitFor(
      () =>
          !controller.loading &&
          controller.query.groupName == 'covers' &&
          controller.attachments.length == 1,
      reason: '分组筛选',
    );
    final moved = await controller.moveAttachment(
      controller.attachments.first,
      'other',
    );
    expect(moved.groupName, 'other');
    expect(controller.attachments, isEmpty);
    await _waitFor(() => !controller.loading && !controller.refreshing);

    controller.setGroupFilter();
    await _waitFor(
      () => !controller.loading && controller.attachments.length == 2,
      reason: '恢复全部',
    );
    final target = controller.attachments.first;
    await controller.deleteAttachment(target);
    expect(
      controller.attachments.any((item) => item.name == target.name),
      isFalse,
    );
    await _waitFor(
      () => !controller.loading && controller.attachments.length == 1,
      reason: '删除后刷新',
    );
  });

  test('新建、重命名与删除分组，删除当前筛选分组后回到全部', () async {
    final api = FakePhase2Api(
      attachments: [_attachment(1)],
      groups: const [
        HaloAttachmentGroup(name: 'existing', displayName: '已有分组'),
      ],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    final created = await controller.createGroup('新分组');
    expect(
      controller.groups.any((group) => group.name == created.name),
      isTrue,
    );
    final renamed = await controller.renameGroup(created, '封面图');
    expect(
      controller.groups
          .firstWhere((group) => group.name == created.name)
          .displayName,
      '封面图',
    );

    controller.setGroupFilter(groupName: renamed.name);
    await _waitFor(
      () => !controller.loading && controller.query.groupName == renamed.name,
    );
    await controller.deleteGroup(renamed);
    expect(
      controller.groups.any((group) => group.name == renamed.name),
      isFalse,
    );
    expect(controller.query.groupName, isNull);
    await _waitFor(() => !controller.loading, reason: '删除分组后恢复列表');
  });

  test('批量移动与批量删除返回成功数量并刷新列表', () async {
    final api = FakePhase2Api(
      attachments: [
        for (var i = 0; i < 5; i++) _attachment(i, group: 'covers'),
      ],
      groups: const [
        HaloAttachmentGroup(name: 'covers', displayName: '封面'),
        HaloAttachmentGroup(name: 'other', displayName: '其他'),
      ],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();
    final targets = api.attachments.take(2).toList(growable: false);

    final moved = await controller.moveAttachments(targets, 'other');
    expect(moved.succeeded, 2);
    expect(moved.failed, 0);
    expect(
      api.attachments
          .where((item) => targets.any((target) => target.name == item.name))
          .every((item) => item.groupName == 'other'),
      isTrue,
    );

    final deleted = await controller.deleteAttachments(targets);
    expect(deleted.succeeded, 2);
    expect(deleted.failed, 0);
    expect(
      controller.attachments.where(
        (item) => targets.any((target) => target.name == item.name),
      ),
      isEmpty,
    );
    await _waitFor(
      () => !controller.loading && !controller.refreshing,
      reason: '批量删除后刷新',
    );
    expect(controller.attachments.length, 3);
  });

  test('上传附件转发流与进度，并调度列表刷新', () async {
    final api = FakePhase2Api(
      attachments: [_attachment(1)],
      policies: const [
        HaloAttachmentPolicy(name: 'local', displayName: '本地存储'),
      ],
      groups: const [HaloAttachmentGroup(name: 'covers', displayName: '封面')],
    );
    final controller = AttachmentController(api: api);
    addTearDown(controller.dispose);
    await controller.ensureLoaded();

    final progress = <String>[];
    final uploaded = await controller.uploadAttachment(
      stream: Stream<List<int>>.fromIterable([
        [1, 2, 3],
        [4],
      ]),
      length: 4,
      fileName: 'cover.png',
      policyName: 'local',
      groupName: 'covers',
      onProgress: (sent, total) => progress.add('$sent/$total'),
    );
    expect(uploaded?.displayName, 'cover.png');
    expect(progress, ['3/4', '4/4']);
    expect(api.uploadedFiles.single.fileName, 'cover.png');
    expect(api.uploadedFiles.single.length, 4);
    expect(api.uploadedFiles.single.group, 'covers');

    controller.scheduleRefreshAfterUpload();
    await _waitFor(
      () => controller.attachments.any((item) => item.name == uploaded!.name),
      reason: '上传后刷新列表',
    );
  });

  test('查询参数只发送 Halo 2.28 支持的字段', () {
    final params = HaloApiService.buildAttachmentListParams(
      const AttachmentQuery(
        keyword: ' cover ',
        policyName: 's3',
        groupName: 'covers',
        type: AttachmentTypeFilter.other,
        sort: AttachmentSort.largest,
        page: 2,
        size: 20,
      ),
    );
    expect(params['keyword'], 'cover');
    expect(params['page'], 2);
    expect(params['size'], 20);
    expect(params.containsKey('policy'), isFalse);
    expect(params.containsKey('group'), isFalse);
    expect(params.containsKey('accepts'), isFalse);

    final image = HaloApiService.buildAttachmentListParams(
      const AttachmentQuery(
        type: AttachmentTypeFilter.image,
        ungroupedOnly: true,
        sort: AttachmentSort.oldest,
      ),
    );
    expect(image['accepts'], 'image/*');
    expect(image['ungrouped'], isTrue);
    expect(image['sort'], 'metadata.creationTimestamp,asc');
  });
}
