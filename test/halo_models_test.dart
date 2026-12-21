import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/models/halo_comment_summary.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/halo_api_service.dart';

void main() {
  group('Halo 响应解析', () {
    test('解析仪表盘统计与缺失字段', () {
      final stats = HaloDashboardStats.fromJson({
        'posts': 12,
        'visits': 3456,
        'comments': 18,
        'approvedComments': 15,
        'upvotes': 7,
        'users': 2,
      });
      expect(stats.posts, 12);
      expect(stats.visits, 3456);
      expect(stats.approvedComments, 15);

      final partial = HaloDashboardStats.fromJson({'posts': '8'});
      expect(partial.posts, 8);
      expect(partial.visits, isNull);

      final counts = HaloCommentStatusCounts.fromJson({
        'all': 18,
        'approved': 15,
        'pending': 3,
      });
      expect(counts.pending, 3);
    });

    test('解析 ListedPost 的解析后分类、标签、统计与状态', () {
      final post = HaloPostSummary.fromListedPostJson({
        'post': {
          'metadata': {
            'name': 'post-1',
            'labels': {'content.halo.run/deleted': 'false'},
            'creationTimestamp': '2026-12-01T08:00:00Z',
          },
          'spec': {
            'title': '第一篇',
            'slug': 'first',
            'cover': '/upload/cover.png',
            'pinned': true,
            'headSnapshot': 'snap-9',
            'categories': ['cat-1'],
            'tags': ['tag-1'],
            'excerpt': {'raw': '<p>一段 <strong>摘要</strong></p>'},
            'publishTime': '2026-12-02T10:00:00Z',
            'publish': true,
          },
          'status': {
            'phase': 'PUBLISHED',
            'inProgress': true,
            'lastModifyTime': '2026-12-03T12:30:00Z',
            'permalink': 'https://example.com/archives/1',
          },
        },
        'categories': [
          {
            'metadata': {'name': 'cat-1'},
            'spec': {'displayName': '技术', 'slug': 'tech'},
          },
        ],
        'tags': [
          {
            'metadata': {'name': 'tag-1'},
            'spec': {'displayName': 'Flutter', 'slug': 'flutter'},
          },
        ],
        'stats': {'visit': 321, 'totalComment': 9},
        'owner': {
          'spec': {'displayName': '站长'},
        },
      });
      expect(post.name, 'post-1');
      expect(post.title, '第一篇');
      expect(post.published, isTrue);
      expect(post.inProgress, isTrue);
      expect(post.hasUnpublishedChanges, isTrue);
      expect(post.statusLabel, '有未发布修改');
      expect(post.headSnapshot, 'snap-9');
      expect(post.cover, '/upload/cover.png');
      expect(post.excerpt, '一段 摘要');
      expect(post.pinned, isTrue);
      expect(post.categories.single.displayName, '技术');
      expect(post.tags.single.displayName, 'Flutter');
      expect(post.visitCount, 321);
      expect(post.commentCount, 9);
      expect(post.ownerName, '站长');
      expect(post.permalink, 'https://example.com/archives/1');
    });

    test('兼容直接 Post 与回收站，并在缺少解析对象时回退分类标签映射', () {
      final post = HaloPostSummary.fromListedPostJson(
        {
          'metadata': {'name': 'post-2'},
          'spec': {
            'title': '回收站文章',
            'slug': 'trash',
            'deleted': true,
            'publish': false,
            'categories': ['cat-2'],
            'tags': ['tag-2'],
          },
          'status': {'phase': 'DRAFT'},
        },
        categoryFallback: {
          'cat-2': const HaloCategory(name: 'cat-2', displayName: '生活'),
        },
        tagFallback: {'tag-2': const HaloTag(name: 'tag-2', displayName: '随笔')},
      );
      expect(post.deleted, isTrue);
      expect(post.statusLabel, '回收站');
      expect(post.title, '回收站文章');
      expect(post.categories.single.displayName, '生活');
      expect(post.tags.single.displayName, '随笔');
      expect(post.visitCount, isNull);
    });

    test('分页对象计算 hasNext 并忽略无标识条目', () {
      final page = HaloPostPage.fromJson(
        {
          'items': [
            {
              'post': {
                'metadata': {'name': 'a'},
                'spec': {'title': 'A'},
                'status': {'phase': 'DRAFT'},
              },
            },
            {
              'post': {
                'spec': {'title': '无标识'},
              },
            },
          ],
          'total': 41,
          'page': 2,
          'size': 20,
        },
        requestedPage: 2,
        requestedSize: 20,
      );
      expect(page.items.length, 1);
      expect(page.total, 41);
      expect(page.hasNext, isTrue);
    });

    test('解析评论摘要与状态', () {
      final pending = HaloCommentSummary.fromJson({
        'comment': {
          'metadata': {
            'name': 'comment-1',
            'creationTimestamp': '2026-12-10T08:00:00Z',
          },
          'spec': {
            'raw': '写得很清楚，感谢分享！',
            'approved': false,
            'owner': {'displayName': '读者'},
          },
        },
        'owner': {
          'displayName': '读者甲',
          'annotations': {'avatar': '/upload/avatar.png'},
        },
        'subject': {
          'metadata': {'name': 'post-1'},
          'spec': {'title': '第一篇'},
        },
      });
      expect(pending.authorName, '读者甲');
      expect(pending.content, '写得很清楚，感谢分享！');
      expect(pending.subjectTitle, '第一篇');
      expect(pending.approved, isFalse);
      expect(pending.statusLabel, '待审核');
      expect(pending.createdAt, isNotNull);
    });

    test('读取正文快照名称与分类标签', () {
      final content = HaloPostContent.fromJson({
        'raw': '<p>hello</p>',
        'content': '<p>hello</p>',
        'rawType': 'HTML',
        'snapshotName': 'snap-1',
      });
      expect(content.snapshotName, 'snap-1');
      expect(content.rawType, 'HTML');

      final category = HaloCategory.fromJson({
        'metadata': {'name': 'cat'},
        'spec': {'displayName': '分类', 'slug': 'cat'},
      });
      expect(category.displayName, '分类');
    });
  });

  group('文章列表查询参数', () {
    test('服务端仅接收其支持的筛选字段', () {
      final params = HaloApiService.buildPostListParams(
        const PostQuery(
          keyword: ' flutter ',
          status: PostStatusFilter.published,
          categoryName: 'tech',
          tagNames: {'flutter'},
          sort: PostSort.creationTimeDesc,
          page: 2,
          size: 20,
        ),
      );
      expect(params['keyword'], 'flutter');
      expect(params['publishPhase'], 'PUBLISHED');
      expect(params['categoryWithChildren'], 'tech');
      expect(params['sort'], 'metadata.creationTimestamp,desc');
      expect(params['labelSelector'], 'content.halo.run/deleted=false');
      expect(params['page'], 2);
      expect(params.containsKey('tag'), isFalse);
      expect(params.containsKey('inProgress'), isFalse);
    });

    test('标签筛选要求本地扫描且不伪造服务端参数', () {
      const query = PostQuery(
        status: PostStatusFilter.withUnpublishedChanges,
        tagNames: {'flutter'},
      );
      expect(query.requiresLocalFilter, isTrue);
      final server = query.withoutUnsupportedFilters();
      expect(server.tagNames, isEmpty);
      expect(server.status, PostStatusFilter.published);
      final params = HaloApiService.buildPostListParams(server);
      expect(params['publishPhase'], 'PUBLISHED');
      expect(params['labelSelector'], 'content.halo.run/deleted=false');
    });

    test('回收站使用 deleted=true 且不发送 publishPhase', () {
      final params = HaloApiService.buildPostListParams(
        const PostQuery(status: PostStatusFilter.recycleBin),
      );
      expect(params['labelSelector'], 'content.halo.run/deleted=true');
      expect(params.containsKey('publishPhase'), isFalse);
    });
  });
}
