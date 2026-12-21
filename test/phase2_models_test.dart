import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/services/halo_api_service.dart';

void main() {
  group('评论与回复解析', () {
    test('解析 ListedComment 的 owner、来源、状态与回复计数', () {
      final comment = HaloComment.fromListedJson({
        'comment': {
          'metadata': {
            'name': 'comment-1',
            'creationTimestamp': '2026-12-10T08:00:00Z',
          },
          'spec': {
            'raw': '写得很清楚，感谢分享！',
            'approved': false,
            'hidden': false,
            'top': true,
            'priority': 5,
            'subjectRef': {
              'kind': 'Post',
              'name': 'post-1',
              'group': 'content.halo.run',
            },
            'owner': {
              'kind': 'Email',
              'name': 'reader@example.com',
              'annotations': {'website': 'https://reader.example.com'},
            },
          },
          'status': {'replyCount': 7, 'pendingReplyCount': 2},
        },
        'owner': {
          'displayName': '读者甲',
          'avatar': '/upload/avatar.png',
          'email': 'reader@example.com',
        },
        'subject': {
          'metadata': {'name': 'post-1'},
          'spec': {'title': '第一篇'},
        },
        'permalink': 'https://example.com/archives/1#comment-1',
      });
      expect(comment.name, 'comment-1');
      expect(comment.authorName, '读者甲');
      expect(comment.authorAvatar, '/upload/avatar.png');
      expect(comment.authorEmail, 'reader@example.com');
      expect(comment.authorWebsite, 'https://reader.example.com');
      expect(comment.content, '写得很清楚，感谢分享！');
      expect(comment.subjectTitle, '第一篇');
      expect(comment.subjectKind, 'Post');
      expect(comment.approved, isFalse);
      expect(comment.hidden, isFalse);
      expect(comment.statusLabel, '待审核');
      expect(comment.replyCount, 7);
      expect(comment.pendingReplyCount, 2);
      expect(comment.top, isTrue);
      expect(comment.priority, 5);
      expect(comment.needsReview, isTrue);
    });

    test('解析隐藏评论和 ListedReply', () {
      final hidden = HaloComment.fromListedJson({
        'comment': {
          'metadata': {'name': 'hidden-1'},
          'spec': {'raw': '隐藏内容', 'approved': true, 'hidden': true},
        },
      });
      expect(hidden.statusLabel, '已隐藏');

      final reply = HaloReply.fromListedJson({
        'reply': {
          'metadata': {
            'name': 'reply-1',
            'creationTimestamp': '2026-12-11T09:00:00Z',
          },
          'spec': {
            'raw': '谢谢反馈',
            'approved': false,
            'hidden': false,
            'quoteReply': 'reply-0',
          },
        },
        'owner': {'displayName': '站长', 'avatar': '/upload/admin.png'},
        'permalink': 'https://example.com/archives/1#reply-1',
      });
      expect(reply.name, 'reply-1');
      expect(reply.authorName, '站长');
      expect(reply.content, '谢谢反馈');
      expect(reply.quoteReply, 'reply-0');
      expect(reply.approved, isFalse);
      expect(reply.statusLabel, '待审核');
      expect(reply.copyWith(hidden: true).statusLabel, '已隐藏');
    });

    test('评论列表查询只使用服务端支持的筛选参数', () {
      final pending = HaloApiService.buildCommentListParams(
        const CommentQuery(
          status: CommentStatusFilter.pending,
          keyword: ' 博客 ',
        ),
      );
      expect(pending['approved'], 'false');
      expect(pending['keyword'], '博客');
      expect(pending.containsKey('hidden'), isFalse);
      expect(pending['sort'], 'metadata.creationTimestamp,desc');

      final hidden = HaloApiService.buildCommentListParams(
        const CommentQuery(status: CommentStatusFilter.hidden),
      );
      expect(hidden.containsKey('hidden'), isFalse);
      expect(hidden.containsKey('approved'), isFalse);
      expect(
        const CommentQuery(status: CommentStatusFilter.hidden)
            .requiresLocalScan,
        isTrue,
      );
    });
  });

  group('附件解析与查询', () {
    test('解析附件 spec、status 缩略图与分组字段', () {
      final attachment = HaloAttachment.fromJson({
        'metadata': {
          'name': 'att-1',
          'creationTimestamp': '2026-12-12T10:00:00Z',
        },
        'spec': {
          'displayName': 'cover.png',
          'mediaType': 'image/png',
          'size': 204800,
          'policyName': 'local',
          'groupName': 'covers',
          'ownerName': 'admin',
          'tags': ['封面', '首页'],
        },
        'status': {
          'permalink': '/upload/cover.png',
          'thumbnails': {
            'L': '/upload/cover-L.png',
            'S': '/upload/cover-S.png',
          },
        },
      });
      expect(attachment.name, 'att-1');
      expect(attachment.displayName, 'cover.png');
      expect(attachment.isImage, isTrue);
      expect(attachment.size, 204800);
      expect(attachment.extension, 'PNG');
      expect(attachment.bestThumbnail, '/upload/cover-S.png');
      expect(attachment.groupName, 'covers');
      expect(attachment.tags, ['封面', '首页']);

      final cleared = attachment.copyWith(groupName: null);
      expect(cleared.groupName, isNull);
      expect(cleared.permalink, '/upload/cover.png');
      final moved = attachment.copyWith(groupName: 'other');
      expect(moved.groupName, 'other');
    });

    test('附件类型分组与本地扫描条件', () {
      const policyFilter = AttachmentQuery(policyName: 's3');
      expect(policyFilter.requiresLocalScan, isTrue);
      expect(policyFilter.copyWith(page: 2).toServerQuery().policyName, isNull);
      expect(policyFilter.toServerQuery().sort, AttachmentSort.newest);

      const groupFilter = AttachmentQuery(groupName: 'covers');
      expect(groupFilter.requiresLocalScan, isTrue);
      expect(groupFilter.toServerQuery(page: 1).page, 1);
      expect(groupFilter.toServerQuery().ungroupedOnly, isFalse);

      const ungroupedImages = AttachmentQuery(
        ungroupedOnly: true,
        type: AttachmentTypeFilter.image,
      );
      expect(ungroupedImages.requiresLocalScan, isFalse);
      final params = HaloApiService.buildAttachmentListParams(ungroupedImages);
      expect(params['ungrouped'], isTrue);
      expect(params['accepts'], 'image/*');
      expect(params['sort'], 'metadata.creationTimestamp,desc');

      const otherTypes = AttachmentQuery(type: AttachmentTypeFilter.other);
      expect(otherTypes.requiresLocalScan, isTrue);
      final otherParams = HaloApiService.buildAttachmentListParams(
        otherTypes.toServerQuery(),
      );
      expect(otherParams.containsKey('accepts'), isFalse);

      const localSort = AttachmentQuery(sort: AttachmentSort.nameAsc);
      expect(localSort.requiresLocalScan, isTrue);
      expect(
        HaloApiService.buildAttachmentListParams(
          localSort.toServerQuery(),
        )['sort'],
        'metadata.creationTimestamp,desc',
      );
    });

    test('纯文本回复内容会转义 HTML 并保留换行', () {
      final html = HaloApiService.renderPlainTextHtml(
        '你好 <b>世界</b>\n第二行 & "引用"',
      );
      expect(html, startsWith('<p>'));
      expect(html, contains('&lt;b&gt;世界&lt;/b&gt;'));
      expect(html, contains('<br>'));
      expect(html, contains('&amp;'));
      expect(html, contains('&quot;'));
      expect(html, isNot(contains('<b>')));
    });
  });
}
