import '../models/halo_attachment.dart';
import '../models/halo_comment.dart';
import '../models/halo_link.dart';
import '../models/halo_moment.dart';
import '../models/halo_post.dart';
import '../models/halo_post_settings.dart';
import '../models/halo_session.dart';
import '../models/halo_stats.dart';
import '../models/halo_taxonomy.dart';

typedef UploadProgressCallback = void Function(int sent, int total);

abstract class HaloApi {
  Future<HaloSession> fetchCurrentUser();

  Future<HaloDashboardStats> fetchStats();

  Future<HaloCommentStatusCounts> fetchCommentStatusCounts();

  Future<List<HaloComment>> fetchRecentComments({int size = 5});

  Future<HaloPostPage> fetchPosts(PostQuery query);

  Future<HaloPostSummary?> fetchPostByName(String name);

  Future<List<HaloCategory>> fetchCategories();

  Future<List<HaloTag>> fetchTags();

  Future<HaloCategory> createCategory(HaloCategoryInput input);

  Future<HaloCategory> updateCategory(String name, HaloCategoryInput input);

  Future<void> deleteCategory(String name);

  Future<HaloTag> createTag(HaloTagInput input);

  Future<HaloTag> updateTag(String name, HaloTagInput input);

  Future<void> deleteTag(String name);

  // Single pages share the same summary/content shape as posts.

  Future<HaloPostPage> fetchSinglePages(PostQuery query);

  Future<HaloPostSummary?> fetchSinglePageByName(String name);

  Future<HaloPostSummary> createSinglePageDraft({String? title});

  Future<HaloPostContent> fetchSinglePageHeadContent(String name);

  Future<HaloPostContent> saveSinglePageContent({
    required String pageName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  });

  Future<void> publishSinglePage(String name, {String? headSnapshot});

  Future<void> unpublishSinglePage(String name);

  Future<void> recycleSinglePage(String name);

  Future<void> restoreSinglePage(String name);

  Future<void> deleteSinglePagePermanently(String name);

  Future<HaloPostContent> fetchPostHeadContent(String name);

  Future<HaloPostSummary> createDraft({String? title});

  Future<HaloPostSettings> fetchPostSettings(String name);

  Future<HaloPostSettings> updatePostSettings(
    String name,
    HaloPostSettings settings,
  );

  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  });

  Future<void> publishPost(String name, {String? headSnapshot});

  Future<void> unpublishPost(String name);

  Future<void> recyclePost(String name);

  Future<void> restorePost(String name);

  Future<void> deletePostPermanently(String name);

  // Comments and replies.

  Future<HaloCommentPage> fetchComments(CommentQuery query);

  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  });

  Future<HaloReply> createReply(
    String commentName, {
    required String raw,
    String? quoteReply,
  });

  Future<void> updateCommentFlags(String name, {bool? approved, bool? hidden});

  Future<void> deleteComment(String name);

  Future<void> updateReplyFlags(String name, {bool? approved, bool? hidden});

  Future<void> deleteReply(String name);

  // Attachments, groups and storage policies.

  Future<List<HaloAttachmentPolicy>> fetchStoragePolicies();

  Future<List<HaloAttachmentGroup>> fetchAttachmentGroups();

  Future<HaloAttachmentPage> fetchAttachments(AttachmentQuery query);

  Future<HaloAttachmentGroup> createAttachmentGroup(String displayName);

  Future<HaloAttachmentGroup> renameAttachmentGroup(
    String name,
    String displayName,
  );

  Future<void> deleteAttachmentGroup(String name);

  Future<HaloAttachment> updateAttachment(
    String name, {
    String? displayName,
    String? groupName,
    bool clearGroup = false,
  });

  Future<void> deleteAttachment(String name);

  Future<HaloAttachment?> uploadAttachment({
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
    required String policyName,
    String? groupName,
    UploadProgressCallback? onProgress,
  });

  Future<HaloAttachment?> uploadAttachmentFromUrl({
    required String url,
    String? filename,
    required String policyName,
    String? groupName,
  });

  // Moments (plugin-moments, silently hidden when unavailable).

  Future<bool> probeMomentsPlugin();

  Future<HaloMomentPage> fetchMoments(MomentQuery query);

  Future<HaloMoment?> fetchMomentByName(String name);

  Future<HaloMoment> createMoment(HaloMomentDraft draft);

  Future<HaloMoment> updateMoment(String name, HaloMomentDraft draft);

  Future<void> deleteMoment(String name);

  // Links and link groups (plugin-links, silently hidden when unavailable).

  Future<bool> probeLinksPlugin();

  Future<HaloLinkPage> fetchLinks(LinkQuery query);

  Future<HaloLink?> fetchLinkByName(String name);

  Future<HaloLink> createLink(HaloLinkDraft draft);

  Future<HaloLink> updateLink(String name, HaloLinkDraft draft);

  Future<void> deleteLink(String name);

  Future<List<HaloLinkGroup>> fetchLinkGroups();

  Future<HaloLinkGroup> createLinkGroup(
    String displayName, {
    int priority = 0,
  });

  Future<HaloLinkGroup> updateLinkGroup(
    String name, {
    required String displayName,
    int? priority,
  });

  Future<void> deleteLinkGroup(String name);

  Future<HaloLinkApplicationPage> fetchLinkApplications({
    String status = 'PENDING',
    int page = 1,
    int size = 20,
  });

  Future<void> approveLinkApplication(String name);

  Future<void> rejectLinkApplication(String name);
}
