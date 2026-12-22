import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/models/batch_result.dart';
import 'package:minihalo/models/halo_link.dart';
import 'package:minihalo/models/halo_moment.dart';
import 'package:minihalo/models/halo_post_settings.dart';
import 'package:minihalo/models/halo_site_account.dart';

void main() {
  group('Moment 模型', () {
    test('从 Console 包装响应解析内容、媒体、标签与统计', () {
      final moment = HaloMoment.fromJson({
        'moment': {
          'metadata': {
            'name': 'moment-1',
            'creationTimestamp': '2026-12-22T04:00:00Z',
          },
          'spec': {
            'content': {
              'raw': '<p>你好 &amp; <a href="https://x.test">链接</a></p>',
              'html': '<p>你好 &amp; <a href="https://x.test">链接</a></p>',
              'medium': [
                {'type': 'PHOTO', 'url': 'https://x.test/a.jpg'},
                {'type': 'VIDEO', 'url': 'https://x.test/b.mp4'},
              ],
            },
            'visible': 'PRIVATE',
            'tags': ['日常', '旅行'],
            'releaseTime': '2026-12-22T04:00:00Z',
          },
        },
        'owner': {
          'spec': {'displayName': '站长', 'avatar': '/avatar.png'},
        },
        'stats': {'totalComment': 3, 'upvote': 5},
      });

      expect(moment.name, 'moment-1');
      expect(moment.visible, 'PRIVATE');
      expect(moment.visibilityLabel, '私有');
      expect(moment.isPublic, isFalse);
      expect(moment.tags, ['日常', '旅行']);
      expect(moment.media.length, 2);
      expect(moment.media.first.isPhoto, isTrue);
      expect(moment.media.last.isVideo, isTrue);
      expect(moment.plainContent, contains('你好 &'));
      expect(moment.authorName, '站长');
      expect(moment.authorAvatar, '/avatar.png');
      expect(moment.commentCount, 3);
      expect(moment.likeCount, 5);
      expect(
        moment.releaseTime?.toUtc(),
        DateTime.utc(2026, 12, 22, 4),
      );
    });

    test('直接 CRD JSON 也能容错解析，缺少 html 时回退到 raw', () {
      final moment = HaloMoment.fromJson({
        'metadata': {'name': 'moment-2'},
        'spec': {
          'content': {
            'raw': '<p>纯文本 &lt;3</p>',
            'medium': const [],
          },
          'visible': 'public',
          'tags': ['随笔', ''],
        },
      });

      expect(moment.name, 'moment-2');
      expect(moment.visible, 'PUBLIC');
      expect(moment.isPublic, isTrue);
      expect(moment.plainContent, '纯文本 <3');
      expect(moment.tags, ['随笔']);
      expect(moment.media, isEmpty);
    });

    test('纯文本转 HTML 正确转义并按段落/换行包装', () {
      final html = HaloMomentDraft.renderPlainTextHtml(
        '第一行 & <script>alert("x")</script>\n第二行\n\n第二段',
      );
      expect(html, isNot(contains('<script>')));
      expect(html, contains('&lt;script&gt;'));
      expect(html, contains('&amp;'));
      expect(html, contains('&quot;x&quot;'));
      expect(html, contains('<br>'));
      expect('<p>'.allMatches(html).length, 2);
      expect(HaloMomentDraft.renderPlainTextHtml('   '), '<p></p>');
    });

    test('发布 Payload 使用 generateName 与 UTC releaseTime', () {
      final draft = HaloMomentDraft(
        rawText: '今天天气真好～',
        media: const [
          HaloMomentMedium(type: 'PHOTO', url: 'https://x.test/a.jpg'),
        ],
        visible: 'private',
        tags: ['日常', '日常', ' 摄影 '],
        releaseTime: DateTime.utc(2026, 12, 22, 4),
      );
      final payload = draft.toCreatePayload();
      expect(payload['apiVersion'], 'moment.halo.run/v1alpha1');
      expect(payload['kind'], 'Moment');
      expect((payload['metadata'] as Map)['generateName'], 'moment-');
      final spec = payload['spec'] as Map<String, dynamic>;
      expect(spec['visible'], 'PRIVATE');
      expect(spec['tags'], ['日常', '摄影']);
      expect(spec['releaseTime'], '2026-12-22T04:00:00.000Z');
      final content = spec['content'] as Map<String, dynamic>;
      expect(content['raw'], '<p>今天天气真好～</p>');
      expect(content['html'], '<p>今天天气真好～</p>');
      expect((content['medium'] as List).first, {
        'type': 'PHOTO',
        'url': 'https://x.test/a.jpg',
      });
    });

    test('MomentQuery 只透传非空筛选参数', () {
      const empty = MomentQuery(page: 2, size: 10);
      expect(empty.toQueryParameters(), {
        'page': 2,
        'size': 10,
        'sort': 'metadata.creationTimestamp,desc',
      });
      const filtered = MomentQuery(
        keyword: ' 旅行 ',
        tag: '日常',
        visible: 'private',
        page: 1,
        size: 20,
      );
      expect(filtered.toQueryParameters(), {
        'page': 1,
        'size': 20,
        'sort': 'metadata.creationTimestamp,desc',
        'keyword': '旅行',
        'tag': '日常',
        'visible': 'PRIVATE',
      });
    });
  });

  group('Link 模型', () {
    test('解析 Link 与分组', () {
      final link = HaloLink.fromJson({
        'metadata': {
          'name': 'link-1',
          'creationTimestamp': '2026-12-01T00:00:00Z',
        },
        'spec': {
          'displayName': 'Halo 博客',
          'url': 'https://example.com',
          'logo': '/logo.png',
          'description': '一句话简介',
          'priority': 2,
          'groupName': 'friends',
        },
      });
      expect(link.name, 'link-1');
      expect(link.displayName, 'Halo 博客');
      expect(link.hostLabel, 'example.com');
      expect(link.priority, 2);
      expect(link.groupName, 'friends');
      expect(link.hasLogo, isTrue);

      final group = HaloLinkGroup.fromJson({
        'metadata': {'name': 'friends'},
        'spec': {'displayName': '朋友', 'priority': 1},
      });
      expect(group.name, 'friends');
      expect(group.displayName, '朋友');
      expect(group.priority, 1);
    });

    test('URL 校验与新增 Payload', () {
      expect(HaloLinkDraft.validateUrl(''), isNotNull);
      expect(HaloLinkDraft.validateUrl('ftp://example.com'), isNotNull);
      expect(HaloLinkDraft.validateUrl('example.com'), isNotNull);
      expect(HaloLinkDraft.validateUrl('https://example.com/a'), isNull);
      expect(HaloLinkDraft.validateUrl('http://localhost:8090'), isNull);

      const draft = HaloLinkDraft(
        displayName: ' 站点 ',
        url: ' https://example.com ',
        logo: '/logo.png',
        description: ' 简介 ',
        priority: 3,
        groupName: 'friends',
      );
      final payload = draft.toCreatePayload();
      expect(payload['apiVersion'], 'core.halo.run/v1alpha1');
      expect(payload['kind'], 'Link');
      expect((payload['metadata'] as Map)['generateName'], 'link-');
      expect(payload['spec'], {
        'displayName': '站点',
        'url': 'https://example.com',
        'logo': '/logo.png',
        'description': '简介',
        'priority': 3,
        'groupName': 'friends',
      });
    });
  });

  group('SavedHaloSite 多站点模型', () {
    test('旧版单站点信息可无感迁移并保留继续编辑文章', () {
      final site = SavedHaloSite.migrateLegacy(
        siteUrl: 'https://Example.com/',
        username: 'admin',
        displayName: '站长',
        avatar: '/avatar.png',
        roles: const ['admin', 'author'],
        lastPostName: 'post-1',
      );
      expect(site.siteUrl, 'https://example.com');
      expect(site.id, SavedHaloSite.idFor('https://example.com'));
      expect(site.username, 'admin');
      expect(site.displayName, '站长');
      expect(site.roles, ['admin', 'author']);
      expect(site.lastPostName, 'post-1');
      final session = site.toSession();
      expect(session.siteUrl, 'https://example.com');
      expect(session.preferredName, '站长');
    });

    test('序列化往返与稳定 ID', () {
      final id = SavedHaloSite.idFor('https://a.example.com');
      expect(id, SavedHaloSite.idFor('https://a.example.com/'));
      expect(id, isNot(SavedHaloSite.idFor('https://b.example.com')));
      final site = SavedHaloSite(
        id: id,
        siteUrl: 'https://a.example.com',
        username: 'alice',
        displayName: 'Alice',
        lastUsedAt: DateTime.utc(2026, 12, 22, 4),
        lastPostName: 'post-9',
      );
      final parsed = SavedHaloSite.tryParse(site.toJson())!;
      expect(parsed.id, site.id);
      expect(parsed.siteUrl, site.siteUrl);
      expect(parsed.username, 'alice');
      expect(parsed.displayName, 'Alice');
      expect(parsed.lastPostName, 'post-9');
      expect(parsed.lastUsedAt?.toUtc(), DateTime.utc(2026, 12, 22, 4));
      expect(SavedHaloSite.tryParse({'siteUrl': ''}), isNull);
    });
  });

  group('HaloPostSettings 序列化', () {
    test('publishTime 转为严格 ISO-8601 UTC，绝不输出空字符串', () {
      final local = DateTime(2026, 12, 31, 20, 30);
      final encoded = HaloPostSettings.encodePublishTime(local);
      expect(encoded, isNotNull);
      expect(encoded, endsWith('Z'));
      expect(DateTime.parse(encoded!).toUtc(), local.toUtc());
      expect(HaloPostSettings.encodePublishTime(null), isNull);
    });

    test('applyToResource 先保留完整资源再覆盖高频字段', () {
      final resource = <String, dynamic>{
        'apiVersion': 'content.halo.run/v1alpha1',
        'kind': 'Post',
        'metadata': {
          'name': 'post-1',
          'version': 7,
          'annotations': {'plugin.example.com/keep': 'yes'},
        },
        'spec': {
          'title': '旧标题',
          'slug': 'old-slug',
          'pinned': false,
          'allowComment': true,
          'visible': 'PUBLIC',
          'publishTime': '2025-01-01T00:00:00.000Z',
          'categories': ['cat-old'],
          'tags': ['tag-old'],
          'excerpt': {'autoGenerate': true, 'raw': '旧摘要'},
          'unknownPluginField': {'nested': true},
        },
      };
      final settings = HaloPostSettings(
        title: '新标题',
        slug: 'new-slug',
        cover: '/cover.png',
        categoryNames: const {'cat-1', 'cat-2'},
        tagNames: const {'tag-1'},
        excerptAutoGenerate: false,
        excerptRaw: '自定义摘要',
        pinned: true,
        allowComment: false,
        visible: 'private',
        publishTime: DateTime.utc(2026, 12, 31, 12),
      );
      final updated = settings.applyToResource(resource);
      final metadata = updated['metadata'] as Map<String, dynamic>;
      expect(metadata['version'], 7);
      expect(metadata['annotations'], {'plugin.example.com/keep': 'yes'});
      final spec = updated['spec'] as Map<String, dynamic>;
      expect(spec['unknownPluginField'], {'nested': true});
      expect(spec['title'], '新标题');
      expect(spec['slug'], 'new-slug');
      expect(spec['cover'], '/cover.png');
      expect(spec['pinned'], isTrue);
      expect(spec['allowComment'], isFalse);
      expect(spec['visible'], 'PRIVATE');
      expect(spec['publishTime'], '2026-12-31T12:00:00.000Z');
      expect(spec['categories'], ['cat-1', 'cat-2']);
      expect(spec['tags'], ['tag-1']);
      expect(spec['excerpt'], {'autoGenerate': false, 'raw': '自定义摘要'});

      final cleared = HaloPostSettings(
        title: '新标题',
        slug: 'new-slug',
        publishTime: null,
      ).applyToResource(resource);
      final clearedSpec = cleared['spec'] as Map<String, dynamic>;
      expect(clearedSpec.containsKey('publishTime'), isFalse);
      expect(clearedSpec['publishTime'], isNot(''));
    });

    test('fromSpec 解析回表单字段', () {
      final settings = HaloPostSettings.fromSpec({
        'title': '标题',
        'slug': 'slug',
        'cover': '/cover.png',
        'pinned': true,
        'allowComment': false,
        'visible': 'internal',
        'publishTime': '2026-12-31T12:00:00.000Z',
        'categories': ['cat-1'],
        'tags': ['tag-1', 'tag-2'],
        'excerpt': {'autoGenerate': false, 'raw': '自定义摘要'},
      });
      expect(settings.title, '标题');
      expect(settings.slug, 'slug');
      expect(settings.cover, '/cover.png');
      expect(settings.pinned, isTrue);
      expect(settings.allowComment, isFalse);
      expect(settings.visible, 'INTERNAL');
      expect(settings.categoryNames, {'cat-1'});
      expect(settings.tagNames, {'tag-1', 'tag-2'});
      expect(settings.excerptAutoGenerate, isFalse);
      expect(settings.excerptRaw, '自定义摘要');
      expect(
        settings.publishTime?.toUtc(),
        DateTime.utc(2026, 12, 31, 12),
      );
    });
  });

  test('批量操作结果汇总文案', () {
    expect(const BatchOperationResult(succeeded: 8).summaryLine, '成功 8 项');
    expect(const BatchOperationResult(succeeded: 8, failed: 1).summaryLine, '成功 8 项，失败 1 项');
    expect(const BatchOperationResult(failed: 2).summaryLine, '失败 2 项');
    expect(const BatchOperationResult(succeeded: 2, failed: 1).total, 3);
    expect(const BatchOperationResult(succeeded: 2, failed: 1).hasFailures, isTrue);
  });
}
