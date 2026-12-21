import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/controllers/editor_controller.dart';
import 'package:minihalo/controllers/editor_bridge_controller.dart';
import 'package:minihalo/controllers/single_page_list_controller.dart';
import 'package:minihalo/controllers/taxonomy_controller.dart';
import 'package:minihalo/models/editor_target.dart';
import 'package:minihalo/models/editor_bridge_models.dart';
import 'package:minihalo/models/halo_local_draft.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/auth_storage_service.dart';
import 'package:minihalo/services/local_draft_service.dart';
import 'package:minihalo/services/settings_storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_phase3_api.dart';

class _NoopStorage extends AuthStorageService {
  @override
  Future<void> saveLastPostName(String name) async {}
}

class _FakeEditorBridge extends EditorBridgeController {
  _FakeEditorBridge() {
    isReady = true;
    activeState = const EditorActiveState(
      isDirty: true,
      changeRevision: 3,
      postTitle: '测试标题',
    );
  }

  EditorSnapshot? snapshot = const EditorSnapshot(
    html: '<p>新内容</p>',
    rawType: 'HTML',
    changeRevision: 3,
  );
  bool? dirty = true;
  int? revision = 3;
  final List<String> restoredHtml = [];
  bool markedClean = false;

  @override
  Future<EditorSnapshot?> captureSnapshot() async => snapshot;

  @override
  Future<int?> currentChangeRevision() async => revision;

  @override
  Future<bool?> currentIsDirty() async => dirty;

  @override
  Future<void> markClean() async {
    markedClean = true;
    dirty = false;
    activeState = activeState.copyWith(isDirty: false);
    notifyListeners();
  }

  @override
  Future<Map<String, dynamic>?> setContent(String html) async {
    restoredHtml.add(html);
    dirty = true;
    revision = (revision ?? 0) + 1;
    activeState = activeState.copyWith(
      isDirty: true,
      changeRevision: revision,
    );
    notifyListeners();
    return const {'ok': true};
  }

  @override
  Future<Map<String, dynamic>?> openPostSettings() async =>
      const {'ok': true};

  @override
  Future<void> applyStrippedPreference(bool stripped) async {}
}

class _EditorFakeApi extends FakePhase3Api {
  _EditorFakeApi({super.singlePages});

  final List<String> savedPosts = [];
  final List<String> publishedPosts = [];
  bool failPostSave = false;

  @override
  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) async {
    if (failPostSave) throw StateError('network down');
    savedPosts.add(postName);
    return HaloPostContent(
      raw: rawContent ?? htmlContent,
      content: htmlContent,
      rawType: rawType ?? 'HTML',
      snapshotName: 'snapshot-saved',
    );
  }

  @override
  Future<void> publishPost(String name, {String? headSnapshot}) async {
    publishedPosts.add(name);
  }
}

Future<void> _waitFor(bool Function() predicate) async {
  for (var i = 0; i < 100; i++) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('condition was not met in time');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late LocalDraftService drafts;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    drafts = LocalDraftService(preferences: prefs);
  });

  HaloPostSummary post({
    String name = 'post-1',
    bool published = false,
    String? headSnapshot,
    String? releaseSnapshot,
    bool deleted = false,
  }) {
    return HaloPostSummary(
      name: name,
      title: '标题 $name',
      slug: name,
      published: published,
      inProgress: false,
      phase: published ? 'PUBLISHED' : 'DRAFT',
      deleted: deleted,
      headSnapshot: headSnapshot,
      releaseSnapshot: releaseSnapshot,
    );
  }

  group('单页面列表控制器', () {
    test('加载、搜索与“有未发布修改”本地扫描筛选', () async {
      final api = FakePhase3Api(
        singlePages: [
          post(name: 'page-about', published: true),
          post(name: 'page-contact'),
          post(
            name: 'page-update',
            published: true,
            headSnapshot: 'head-2',
            releaseSnapshot: 'release-1',
          ),
        ],
      );
      final controller = SinglePageListController(api: api);
      addTearDown(controller.dispose);

      await controller.ensureLoaded();
      expect(controller.pages.map((item) => item.name), [
        'page-about',
        'page-contact',
        'page-update',
      ]);
      expect(controller.total, 3);

      controller.setStatus(PostStatusFilter.draft);
      await _waitFor(
        () => !controller.loading && controller.query.status == PostStatusFilter.draft,
      );
      expect(controller.pages.map((item) => item.name), ['page-contact']);

      controller.setStatus(PostStatusFilter.withUnpublishedChanges);
      await _waitFor(
        () =>
            !controller.loading &&
            !controller.scanning &&
            controller.query.status == PostStatusFilter.withUnpublishedChanges,
      );
      expect(controller.pages.map((item) => item.name), ['page-update']);
      expect(controller.query.requiresLocalFilter, isTrue);

      controller.setKeyword('contact');
      controller.submitKeyword('contact');
      await _waitFor(
        () =>
            !controller.loading &&
            controller.query.status == PostStatusFilter.withUnpublishedChanges,
      );
      expect(controller.pages, isEmpty);

      controller.resetAllFilters();
      await _waitFor(
        () =>
            !controller.loading &&
            controller.query.status == PostStatusFilter.all &&
            controller.pages.isNotEmpty,
      );
      expect(controller.pages.length, 3);
    });

    test('单页面发布、取消发布、回收、恢复与彻底删除调用对应 API', () async {
      final api = FakePhase3Api(
        singlePages: [
          post(name: 'page-1', published: true),
          post(name: 'page-2'),
        ],
      );
      final controller = SinglePageListController(api: api);
      addTearDown(controller.dispose);
      await controller.ensureLoaded();
      controller.setStatus(PostStatusFilter.published);
      await _waitFor(
        () => !controller.loading && controller.query.status == PostStatusFilter.published,
      );

      final published = controller.pages.firstWhere((p) => p.name == 'page-1');
      await controller.unpublish(published);
      await _waitFor(() => !controller.isBusy('page-1') && !controller.loading);
      expect(api.mutationCalls, contains('unpublishSinglePage:page-1'));
      expect(controller.pages.any((p) => p.name == 'page-1'), isFalse);

      controller.setStatus(PostStatusFilter.draft);
      await _waitFor(
        () => !controller.loading && controller.query.status == PostStatusFilter.draft,
      );
      final draft = controller.pages.firstWhere((p) => p.name == 'page-2');
      await controller.publish(draft);
      await _waitFor(() => !controller.isBusy('page-2') && !controller.loading);
      expect(api.mutationCalls, contains('publishSinglePage:page-2'));

      controller.setStatus(PostStatusFilter.recycleBin);
      await _waitFor(
        () =>
            !controller.loading &&
            controller.query.status == PostStatusFilter.recycleBin,
      );
      expect(controller.pages, isEmpty);

      controller.setStatus(PostStatusFilter.all);
      await _waitFor(
        () => !controller.loading && controller.query.status == PostStatusFilter.all,
      );
      final page = controller.pages.firstWhere((p) => p.name == 'page-2');
      api.singlePages.add(post(name: 'page-trash', deleted: true));
      await controller.recycle(page);
      await _waitFor(() => !controller.isBusy('page-2') && !controller.loading);
      expect(api.mutationCalls, contains('recycleSinglePage:page-2'));

      controller.setStatus(PostStatusFilter.recycleBin);
      await _waitFor(
        () =>
            !controller.loading &&
            controller.query.status == PostStatusFilter.recycleBin &&
            controller.pages.isNotEmpty,
      );
      final recycled = controller.pages.firstWhere((p) => p.name == 'page-2');
      await controller.restore(recycled);
      await _waitFor(() => !controller.isBusy('page-2') && !controller.loading);
      expect(api.mutationCalls, contains('restoreSinglePage:page-2'));

      await controller.refresh();
      await _waitFor(
        () =>
            !controller.loading &&
            controller.query.status == PostStatusFilter.recycleBin &&
            controller.pages.any((p) => p.name == 'page-trash'),
      );
      final trash = controller.pages.firstWhere((p) => p.name == 'page-trash');
      await controller.deletePermanently(trash);
      await _waitFor(
        () => !controller.isBusy('page-trash') && !controller.loading,
      );
      expect(api.mutationCalls, contains('deleteSinglePage:page-trash'));
    });
  });

  group('分类与标签控制器', () {
    test('加载、创建、更新、删除分类与标签并保留本地状态', () async {
      final api = FakePhase3Api(
        categories: [
          const HaloCategory(name: 'category-1', displayName: '技术', slug: 'tech'),
        ],
        tags: [
          const HaloTag(name: 'tag-1', displayName: 'Halo', slug: 'halo'),
        ],
      );
      final controller = TaxonomyController(api: api);
      addTearDown(controller.dispose);
      await controller.ensureLoaded();
      expect(controller.initialized, isTrue);
      expect(controller.categories.single.displayName, '技术');
      expect(controller.tags.single.displayName, 'Halo');

      expect(
        await controller.createCategory(
          const HaloCategoryInput(displayName: '随笔', slug: 'essay', priority: 2),
        ),
        isTrue,
      );
      expect(controller.categories.length, 2);
      final created = controller.categories.last;
      expect(created.name, 'category-2');

      expect(
        await controller.updateCategory(
          created.name,
          const HaloCategoryInput(displayName: '生活随笔', slug: 'life'),
        ),
        isTrue,
      );
      expect(
        controller.categories.firstWhere((c) => c.name == created.name).displayName,
        '生活随笔',
      );

      expect(
        await controller.createTag(
          const HaloTagInput(displayName: 'Flutter', slug: 'flutter', color: '#4A86E8'),
        ),
        isTrue,
      );
      expect(controller.tags.length, 2);
      final tag = controller.tags.last;
      expect(tag.color, '#4A86E8');

      expect(
        await controller.updateTag(
          tag.name,
          const HaloTagInput(displayName: 'Flutter 3', slug: 'flutter-3', color: '#112233'),
        ),
        isTrue,
      );
      expect(controller.tags.last.displayName, 'Flutter 3');

      expect(await controller.deleteTag(tag.name), isTrue);
      expect(controller.tags.length, 1);
      expect(await controller.deleteCategory(created.name), isTrue);
      expect(controller.categories.length, 1);
      expect(api.mutationCalls, contains('deleteCategory:category-2'));
      expect(api.mutationCalls, contains('deleteTag:tag-2'));
    });

    test('变更失败时设置 mutationError 并返回 false', () async {
      final api = FakePhase3Api()..failTaxonomyMutation = true;
      final controller = TaxonomyController(api: api);
      addTearDown(controller.dispose);
      await controller.ensureLoaded();
      final ok = await controller.createTag(
        const HaloTagInput(displayName: '失败', slug: 'fail'),
      );
      expect(ok, isFalse);
      expect(controller.mutationError, contains('tag create failed'));
      expect(controller.mutating, isFalse);
    });
  });

  group('编辑器控制器字段与防丢', () {
    test('本地备份写入、云端保存清理、旧备份恢复', () async {
      final api = _EditorFakeApi();
      final bridge = _FakeEditorBridge();
      final controller = EditorController(
        api: api,
        session: const HaloSession(siteUrl: 'https://example.com'),
        storage: _NoopStorage(),
        post: post(published: true),
        onSessionExpired: () {},
        localDrafts: drafts,
        bridge: bridge,
        preferences: const EditorPreferences(autoSaveEnabled: false),
      );
      addTearDown(controller.dispose);

      await controller.flushLocalBackup();
      final backup = await drafts.load(
        siteUrl: 'https://example.com',
        targetType: EditorTargetType.post,
        name: 'post-1',
      );
      expect(backup, isNotNull);
      expect(backup!.html, '<p>新内容</p>');
      expect(backup.title, '测试标题');

      expect(await controller.saveDraft(), isTrue);
      expect(api.savedPosts, ['post-1']);
      expect(bridge.markedClean, isTrue);
      expect(
        await drafts.load(
          siteUrl: 'https://example.com',
          targetType: EditorTargetType.post,
          name: 'post-1',
        ),
        isNull,
      );

      final restored = LocalDraftBackup(
        siteUrl: 'https://example.com',
        targetType: EditorTargetType.post,
        name: 'post-1',
        title: '旧标题',
        html: '<p>恢复内容</p>',
        savedAt: DateTime.now(),
      );
      await drafts.save(restored);
      final loadedBackup = await controller.loadLocalBackup();
      expect(loadedBackup?.html, '<p>恢复内容</p>');
      expect(await controller.restoreLocalBackup(loadedBackup!), isTrue);
      expect(bridge.restoredHtml, ['<p>恢复内容</p>']);
      expect(controller.pendingLocalBackup?.html, '<p>恢复内容</p>');
      expect(controller.didMutate, isTrue);
    });

    test('自动保存失败保留本地备份并记录轻量提示', () async {
      final api = _EditorFakeApi()..failPostSave = true;
      final bridge = _FakeEditorBridge();
      final controller = EditorController(
        api: api,
        session: const HaloSession(siteUrl: 'https://example.com'),
        storage: _NoopStorage(),
        post: post(),
        onSessionExpired: () {},
        localDrafts: drafts,
        bridge: bridge,
        preferences: const EditorPreferences(autoSaveEnabled: true),
      );
      addTearDown(controller.dispose);

      await controller.flushLocalBackup();
      expect(await controller.saveDraft(autoSave: true), isFalse);
      expect(controller.lastAutoSaveNotice, contains('自动保存失败'));
      expect(controller.autoSaveNoticeRevision, 1);
      expect(
        await drafts.load(
          siteUrl: 'https://example.com',
          targetType: EditorTargetType.post,
          name: 'post-1',
        ),
        isNotNull,
      );
    });

    test('单页面目标使用单页面保存与发布接口', () async {
      final api = _EditorFakeApi(
        singlePages: [
          post(name: 'page-1'),
        ],
      );
      final bridge = _FakeEditorBridge();
      final controller = EditorController(
        api: api,
        session: const HaloSession(siteUrl: 'https://example.com'),
        storage: _NoopStorage(),
        post: api.singlePages.single,
        onSessionExpired: () {},
        target: EditorTargetType.singlePage,
        localDrafts: drafts,
        bridge: bridge,
        preferences: const EditorPreferences(autoSaveEnabled: false),
      );
      addTearDown(controller.dispose);

      expect(await controller.saveDraft(), isTrue);
      expect(api.mutationCalls, contains('saveSinglePage:page-1'));

      expect(await controller.publish(), isTrue);
      expect(api.mutationCalls, contains('publishSinglePage:page-1'));
      expect(controller.post.published, isTrue);
    });
  });
}
