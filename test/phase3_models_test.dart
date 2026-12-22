import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/models/editor_target.dart';
import 'package:minihalo/models/halo_local_draft.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/halo_api_service.dart';
import 'package:minihalo/services/local_draft_service.dart';
import 'package:minihalo/services/settings_storage_service.dart';
import 'package:minihalo/utils/slug.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('阶段三：单页面与分类标签解析', () {
    test('单页面列表查询按状态写入 deleted/published 标签选择器', () {
      List<String> labelsOf(PostStatusFilter status) {
        final params = HaloApiService.buildSinglePageListParams(
          PostQuery(status: status, keyword: ' 关于 ', sort: PostSort.creationTimeDesc),
        );
        if (params['keyword'] != '关于') fail('keyword should be trimmed');
        if (params['sort'] != 'metadata.creationTimestamp,desc') {
          fail('sort should be forwarded');
        }
        final raw = params['labelSelector'];
        if (raw is! List<String>) {
          fail('labelSelector should be a repeated string list');
        }
        return raw;
      }

      expect(
        labelsOf(PostStatusFilter.all),
        containsAll(['content.halo.run/deleted=false']),
      );
      expect(
        labelsOf(PostStatusFilter.published),
        containsAll([
          'content.halo.run/deleted=false',
          'content.halo.run/published=true',
        ]),
      );
      expect(
        labelsOf(PostStatusFilter.draft),
        containsAll([
          'content.halo.run/deleted=false',
          'content.halo.run/published=false',
        ]),
      );
      expect(
        labelsOf(PostStatusFilter.withUnpublishedChanges),
        containsAll([
          'content.halo.run/deleted=false',
          'content.halo.run/published=true',
        ]),
      );
      expect(
        labelsOf(PostStatusFilter.recycleBin),
        containsAll(['content.halo.run/deleted=true']),
      );
    });

    test('解析 ListedSinglePage 的 page 包装、统计与未发布修改状态', () {
      final page = HaloPostSummary.fromListedPostJson({
        'page': {
          'metadata': {
            'name': 'page-1',
            'creationTimestamp': '2026-12-20T08:00:00Z',
            'labels': {
              'content.halo.run/deleted': 'false',
              'content.halo.run/published': 'true',
            },
          },
          'spec': {
            'title': '关于本站',
            'slug': 'about',
            'headSnapshot': 'snapshot-head',
            'releaseSnapshot': 'snapshot-release',
            'pinned': false,
            'excerpt': {'autoGenerate': true, 'raw': '站点介绍'},
          },
          'status': {
            'phase': 'PUBLISHED',
            'permalink': '/about',
          },
        },
        'stats': {'visit': 42, 'totalComment': 3},
      });

      expect(page.name, 'page-1');
      expect(page.title, '关于本站');
      expect(page.slug, 'about');
      expect(page.published, isTrue);
      expect(page.deleted, isFalse);
      expect(page.headSnapshot, 'snapshot-head');
      expect(page.releaseSnapshot, 'snapshot-release');
      expect(page.hasUnpublishedChanges, isTrue);
      expect(page.permalink, '/about');
      expect(page.visitCount, 42);
      expect(page.commentCount, 3);
      expect(page.excerpt, '站点介绍');

      final synced = page.copyWith(releaseSnapshot: 'snapshot-head');
      expect(synced.hasUnpublishedChanges, isFalse);

      final recycled = HaloPostSummary.fromListedPostJson({
        'page': {
          'metadata': {
            'name': 'page-2',
            'labels': {'content.halo.run/deleted': 'true'},
          },
          'spec': {'title': '回收页面', 'slug': 'trash', 'deleted': true},
        },
      });
      expect(recycled.deleted, isTrue);
      expect(recycled.statusLabel, '回收站');
    });

    test('解析分类与标签扩展字段', () {
      final category = HaloCategory.fromJson({
        'metadata': {'name': 'category-1'},
        'spec': {
          'displayName': '技术笔记',
          'slug': 'tech',
          'parent': 'category-parent',
          'description': '写代码',
          'cover': '/upload/category.png',
          'priority': 5,
          'hideFromList': true,
        },
        'status': {'postCount': 8, 'permalink': '/categories/tech'},
      });
      expect(category.parentName, 'category-parent');
      expect(category.description, '写代码');
      expect(category.cover, '/upload/category.png');
      expect(category.priority, 5);
      expect(category.hideFromList, isTrue);
      expect(category.postCount, 8);
      expect(category.hasCover, isTrue);

      final tag = HaloTag.fromJson({
        'metadata': {'name': 'tag-1'},
        'spec': {
          'displayName': 'Halo',
          'slug': 'halo',
          'color': '#4A86E8',
          'description': '博客系统',
          'cover': '/upload/tag.png',
        },
        'status': {'postCount': 12},
      });
      expect(tag.color, '#4A86E8');
      expect(tag.description, '博客系统');
      expect(tag.cover, '/upload/tag.png');
      expect(tag.postCount, 12);
    });

    test('编辑器目标映射出文章与单页面编辑/预览地址', () {
      expect(
        EditorTargetType.post.editorUrl('https://example.com', 'post-1'),
        'https://example.com/console/posts/editor?name=post-1',
      );
      expect(
        EditorTargetType.singlePage.editorUrl('https://example.com', 'page 1'),
        'https://example.com/console/single-pages/editor?name=page%201',
      );
      expect(
        EditorTargetType.singlePage.previewUrl('https://example.com', 'page-1'),
        'https://example.com/preview/singlepages/page-1',
      );
      expect(
        EditorTargetType.singlePage.editorPathSegment,
        '/single-pages/editor',
      );
    });
  });

  group('阶段三：slug 与本地草稿存储', () {
    test('slug 规范化支持英文、符号与中文兜底', () {
      expect(slugify('  Hello World!  '), 'hello-world');
      expect(slugify("Flutter's Guide"), 'flutters-guide');
      expect(slugify('技术笔记'), '');
      final generated = normalizeSlug('技术笔记', fallbackPrefix: 'category');
      expect(generated, startsWith('category-'));
      expect(generated.length, greaterThan('category-'.length));

      expect(isValidHexColor('#4A86E8'), isTrue);
      expect(isValidHexColor('#abc'), isTrue);
      expect(isValidHexColor('4A86E8'), isFalse);
      expect(normalizeHexColor('4a86e8'), '#4A86E8');
      expect(normalizeHexColor('#abc'), '#AABBCC');
      expect(normalizeHexColor('not-color'), '#4A86E8');
    });

    test('本地草稿按站点/目标/名称隔离并可清理已同步与过期备份', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final service = LocalDraftService(preferences: prefs);
      final now = DateTime.now();
      final fresh = LocalDraftBackup(
        siteUrl: 'https://example.com',
        targetType: EditorTargetType.post,
        name: 'post-1',
        title: '文章一',
        html: '<p>草稿</p>',
        savedAt: now,
      );
      final synced = fresh.copyWith(
        name: 'post-2',
        html: '<p>已同步</p>',
        synced: true,
      );
      final expired = fresh.copyWith(
        name: 'post-3',
        html: '<p>过期</p>',
        savedAt: now.subtract(const Duration(days: 10)),
      );
      final otherTarget = fresh.copyWith(name: 'page-1');
      await service.save(fresh);
      await service.save(synced);
      await service.save(expired);
      await service.save(
        LocalDraftBackup(
          siteUrl: otherTarget.siteUrl,
          targetType: EditorTargetType.singlePage,
          name: otherTarget.name,
          title: otherTarget.title,
          html: otherTarget.html,
          savedAt: now,
        ),
      );

      expect(await service.count(), 4);
      final loaded = await service.load(
        siteUrl: 'https://example.com',
        targetType: EditorTargetType.post,
        name: 'post-1',
      );
      expect(loaded?.html, '<p>草稿</p>');
      expect(loaded?.title, '文章一');
      expect(
        await service.load(
          siteUrl: 'https://example.com',
          targetType: EditorTargetType.singlePage,
          name: 'post-1',
        ),
        isNull,
      );
      expect(
        await service.load(
          siteUrl: 'https://other.example.com',
          targetType: EditorTargetType.post,
          name: 'post-1',
        ),
        isNull,
      );

      final removed = await service.clearSyncedAndExpired(now: now);
      expect(removed, 2);
      expect(await service.count(), 2);
      expect(
        await service.load(
          siteUrl: 'https://example.com',
          targetType: EditorTargetType.post,
          name: 'post-1',
        ),
        isNotNull,
      );
      await service.clearAll();
      expect(await service.count(), 0);
    });

    test('编辑器偏好默认值、持久化与备份计数模型', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = SettingsStorageService();
      final defaults = await storage.load();
      expect(defaults.autoSaveEnabled, isTrue);
      expect(defaults.autoSaveIntervalSeconds, 15);
      expect(defaults.strippedByDefault, isTrue);
      expect(defaults.developerDiagnostics, isFalse);
      expect(defaults.autoSaveInterval, const Duration(seconds: 15));

      await storage.save(
        defaults.copyWith(
          autoSaveEnabled: false,
          autoSaveIntervalSeconds: 30,
          strippedByDefault: false,
          developerDiagnostics: true,
        ),
      );
      final restored = await SettingsStorageService().load();
      expect(restored.autoSaveEnabled, isFalse);
      expect(restored.autoSaveIntervalSeconds, 30);
      expect(restored.strippedByDefault, isFalse);
      expect(restored.developerDiagnostics, isTrue);
    });
  });

  test('编辑器桥接脚本包含媒体直插、内容恢复与单页面设置入口', () {
    final js = File('assets/js/halo_editor_bridge.js').readAsStringSync();
    expect(js.contains("command === 'insertMedia'"), isTrue);
    expect(js.contains('stackedGallery'), isTrue);
    expect(js.contains('photoWall'), isTrue);
    expect(js.contains("command === 'setContent'"), isTrue);
    expect(js.contains('/页面设置/'), isTrue);
  });
}
