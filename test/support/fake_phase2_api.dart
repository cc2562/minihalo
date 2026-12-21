import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/services/halo_api.dart';

import 'stub_halo_api.dart';

class FakePhase2Api extends StubHaloApi {
  FakePhase2Api({
    List<HaloComment>? comments,
    Map<String, List<HaloReply>>? replies,
    List<HaloAttachment>? attachments,
    List<HaloAttachmentPolicy>? policies,
    List<HaloAttachmentGroup>? groups,
  }) : comments = List<HaloComment>.of(comments ?? const []),
       replies = {
         for (final entry in (replies ?? const {}).entries)
           entry.key: List<HaloReply>.of(entry.value),
       },
       attachments = List<HaloAttachment>.of(attachments ?? const []),
       policies = List<HaloAttachmentPolicy>.of(policies ?? const []),
       groups = List<HaloAttachmentGroup>.of(groups ?? const []);

  final List<HaloComment> comments;
  final Map<String, List<HaloReply>> replies;
  final List<HaloAttachment> attachments;
  final List<HaloAttachmentPolicy> policies;
  final List<HaloAttachmentGroup> groups;

  final List<CommentQuery> commentQueries = [];
  final List<AttachmentQuery> attachmentQueries = [];
  final List<String> calls = [];
  final List<({String fileName, int length, String policy, String? group})>
  uploadedFiles = [];

  int commentFetches = 0;
  int attachmentFetches = 0;
  int replyFetches = 0;
  int _replySeq = 0;
  int _attachmentSeq = 0;
  int _groupSeq = 0;

  @override
  Future<HaloCommentStatusCounts> fetchCommentStatusCounts() async {
    final approved = comments.where((comment) => comment.approved).length;
    final pending = comments.where((comment) => !comment.approved).length;
    return HaloCommentStatusCounts(
      all: comments.length,
      approved: approved,
      pending: pending,
    );
  }

  @override
  Future<List<HaloComment>> fetchRecentComments({int size = 5}) async {
    return comments.take(size).toList(growable: false);
  }

  @override
  Future<HaloCommentPage> fetchComments(CommentQuery query) async {
    commentQueries.add(query);
    commentFetches++;
    var list = comments.where((comment) {
      switch (query.status) {
        case CommentStatusFilter.pending:
          return !comment.approved && !comment.hidden;
        case CommentStatusFilter.approved:
          return comment.approved && !comment.hidden;
        case CommentStatusFilter.hidden:
          return comment.hidden;
        case CommentStatusFilter.all:
          return true;
      }
    }).toList();
    if (query.keyword.isNotEmpty) {
      list = list
          .where(
            (comment) =>
                comment.content.contains(query.keyword) ||
                comment.authorName.contains(query.keyword),
          )
          .toList();
    }
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloCommentPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  }) async {
    replyFetches++;
    final list = replies[commentName] ?? const <HaloReply>[];
    final start = (page - 1) * size;
    final end = (start + size).clamp(0, list.length);
    return HaloReplyPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: page,
      size: size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloReply> createReply(
    String commentName, {
    required String raw,
    String? quoteReply,
  }) async {
    calls.add('createReply:$commentName');
    final reply = HaloReply(
      name: 'reply-${++_replySeq}',
      authorName: '站长',
      content: raw.trim(),
      raw: raw,
      createdAt: DateTime.now(),
      approved: true,
      quoteReply: quoteReply,
    );
    (replies[commentName] ??= <HaloReply>[]).add(reply);
    return reply;
  }

  @override
  Future<void> updateCommentFlags(
    String name, {
    bool? approved,
    bool? hidden,
  }) async {
    calls.add('updateComment:$name:$approved:$hidden');
    final index = comments.indexWhere((comment) => comment.name == name);
    if (index >= 0) {
      comments[index] = comments[index].copyWith(
        approved: approved,
        hidden: hidden,
      );
    }
  }

  @override
  Future<void> deleteComment(String name) async {
    calls.add('deleteComment:$name');
    comments.removeWhere((comment) => comment.name == name);
  }

  @override
  Future<void> updateReplyFlags(
    String name, {
    bool? approved,
    bool? hidden,
  }) async {
    calls.add('updateReply:$name:$approved:$hidden');
    for (final entry in replies.entries) {
      final index = entry.value.indexWhere((reply) => reply.name == name);
      if (index >= 0) {
        entry.value[index] = entry.value[index].copyWith(
          approved: approved,
          hidden: hidden,
        );
      }
    }
  }

  @override
  Future<void> deleteReply(String name) async {
    calls.add('deleteReply:$name');
    for (final list in replies.values) {
      list.removeWhere((reply) => reply.name == name);
    }
  }

  @override
  Future<List<HaloAttachmentPolicy>> fetchStoragePolicies() async {
    return List<HaloAttachmentPolicy>.of(policies);
  }

  @override
  Future<List<HaloAttachmentGroup>> fetchAttachmentGroups() async {
    return List<HaloAttachmentGroup>.of(groups);
  }

  @override
  Future<HaloAttachmentPage> fetchAttachments(AttachmentQuery query) async {
    attachmentQueries.add(query);
    attachmentFetches++;
    var list = attachments.where((item) {
      if (query.policyName != null && item.policyName != query.policyName) {
        return false;
      }
      if (query.groupName != null && item.groupName != query.groupName) {
        return false;
      }
      if (query.ungroupedOnly &&
          item.groupName != null &&
          item.groupName!.isNotEmpty) {
        return false;
      }
      if (query.keyword.isNotEmpty &&
          !item.displayName.contains(query.keyword)) {
        return false;
      }
      switch (query.type) {
        case AttachmentTypeFilter.all:
          return true;
        case AttachmentTypeFilter.image:
          return item.isImage;
        case AttachmentTypeFilter.video:
          return item.isVideo;
        case AttachmentTypeFilter.audio:
          return item.isAudio;
        case AttachmentTypeFilter.document:
          return item.isDocument;
        case AttachmentTypeFilter.other:
          return !item.isImage &&
              !item.isVideo &&
              !item.isAudio &&
              !item.isDocument;
      }
    }).toList();
    switch (query.sort) {
      case AttachmentSort.newest:
        list.sort(
          (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
            a.createdAt ?? DateTime(0),
          ),
        );
      case AttachmentSort.oldest:
        list.sort(
          (a, b) => (a.createdAt ?? DateTime(0)).compareTo(
            b.createdAt ?? DateTime(0),
          ),
        );
      case AttachmentSort.largest:
        list.sort((a, b) => b.size.compareTo(a.size));
      case AttachmentSort.smallest:
        list.sort((a, b) => a.size.compareTo(b.size));
      case AttachmentSort.nameAsc:
        list.sort((a, b) => a.displayName.compareTo(b.displayName));
      case AttachmentSort.nameDesc:
        list.sort((a, b) => b.displayName.compareTo(a.displayName));
    }
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloAttachmentPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloAttachmentGroup> createAttachmentGroup(String displayName) async {
    final group = HaloAttachmentGroup(
      name: 'group-${++_groupSeq}',
      displayName: displayName.trim(),
      createdAt: DateTime.now(),
    );
    groups.add(group);
    calls.add('createGroup:${group.name}');
    return group;
  }

  @override
  Future<HaloAttachmentGroup> renameAttachmentGroup(
    String name,
    String displayName,
  ) async {
    final index = groups.indexWhere((group) => group.name == name);
    if (index < 0) throw StateError('group not found: $name');
    final updated = HaloAttachmentGroup(
      name: groups[index].name,
      displayName: displayName.trim(),
      createdAt: groups[index].createdAt,
    );
    groups[index] = updated;
    calls.add('renameGroup:$name');
    return updated;
  }

  @override
  Future<void> deleteAttachmentGroup(String name) async {
    calls.add('deleteGroup:$name');
    groups.removeWhere((group) => group.name == name);
    for (var i = 0; i < attachments.length; i++) {
      if (attachments[i].groupName == name) {
        attachments[i] = attachments[i].copyWith(groupName: null);
      }
    }
  }

  @override
  Future<HaloAttachment> updateAttachment(
    String name, {
    String? displayName,
    String? groupName,
    bool clearGroup = false,
  }) async {
    final index = attachments.indexWhere((item) => item.name == name);
    if (index < 0) throw StateError('attachment not found: $name');
    final current = attachments[index];
    final updated = current.copyWith(
      displayName: displayName?.trim().isNotEmpty == true
          ? displayName!.trim()
          : current.displayName,
      groupName: clearGroup ? null : (groupName ?? current.groupName),
    );
    attachments[index] = updated;
    calls.add('updateAttachment:$name');
    return updated;
  }

  @override
  Future<void> deleteAttachment(String name) async {
    calls.add('deleteAttachment:$name');
    attachments.removeWhere((item) => item.name == name);
  }

  @override
  Future<HaloAttachment?> uploadAttachment({
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
    required String policyName,
    String? groupName,
    UploadProgressCallback? onProgress,
  }) async {
    var received = 0;
    await for (final chunk in stream) {
      received += chunk.length;
      onProgress?.call(received, length);
    }
    uploadedFiles.add((
      fileName: fileName,
      length: received,
      policy: policyName,
      group: groupName,
    ));
    calls.add('upload:$fileName');
    final attachment = HaloAttachment(
      name: 'upload-${++_attachmentSeq}',
      displayName: fileName,
      mediaType: fileName.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'application/octet-stream',
      size: received,
      policyName: policyName,
      groupName: groupName,
      permalink: '/upload/$fileName',
      createdAt: DateTime.now(),
    );
    attachments.insert(0, attachment);
    return attachment;
  }

  @override
  Future<HaloAttachment?> uploadAttachmentFromUrl({
    required String url,
    String? filename,
    required String policyName,
    String? groupName,
  }) async {
    calls.add('uploadUrl:$url');
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    final display = filename?.trim().isNotEmpty == true
        ? filename!.trim()
        : segments.isNotEmpty
        ? segments.last
        : 'remote-file';
    final attachment = HaloAttachment(
      name: 'remote-${++_attachmentSeq}',
      displayName: display,
      mediaType: display.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'application/octet-stream',
      size: 2048,
      policyName: policyName,
      groupName: groupName,
      permalink: url,
      createdAt: DateTime.now(),
    );
    attachments.insert(0, attachment);
    return attachment;
  }
}
