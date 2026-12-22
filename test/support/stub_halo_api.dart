import 'package:minihalo/models/halo_attachment.dart';
import 'package:minihalo/models/halo_comment.dart';
import 'package:minihalo/models/halo_link.dart';
import 'package:minihalo/models/halo_moment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_post_settings.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/models/halo_stats.dart';
import 'package:minihalo/models/halo_taxonomy.dart';
import 'package:minihalo/services/halo_api.dart';

/// Full [HaloApi] surface with explicit "not configured" defaults so focused
/// test fakes only need to override the calls they exercise.
class StubHaloApi implements HaloApi {
  @override
  Future<HaloSession> fetchCurrentUser() => throw UnimplementedError();

  @override
  Future<HaloDashboardStats> fetchStats() => throw UnimplementedError();

  @override
  Future<HaloCommentStatusCounts> fetchCommentStatusCounts() =>
      throw UnimplementedError();

  @override
  Future<List<HaloComment>> fetchRecentComments({int size = 5}) =>
      throw UnimplementedError();

  @override
  Future<HaloPostPage> fetchPosts(PostQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSummary?> fetchPostByName(String name) =>
      throw UnimplementedError();

  @override
  Future<List<HaloCategory>> fetchCategories() => throw UnimplementedError();

  @override
  Future<List<HaloTag>> fetchTags() => throw UnimplementedError();

  @override
  Future<HaloCategory> createCategory(HaloCategoryInput input) =>
      throw UnimplementedError();

  @override
  Future<HaloCategory> updateCategory(
    String name,
    HaloCategoryInput input,
  ) => throw UnimplementedError();

  @override
  Future<void> deleteCategory(String name) => throw UnimplementedError();

  @override
  Future<HaloTag> createTag(HaloTagInput input) => throw UnimplementedError();

  @override
  Future<HaloTag> updateTag(String name, HaloTagInput input) =>
      throw UnimplementedError();

  @override
  Future<void> deleteTag(String name) => throw UnimplementedError();

  @override
  Future<HaloPostPage> fetchSinglePages(PostQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSummary?> fetchSinglePageByName(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSummary> createSinglePageDraft({String? title}) =>
      throw UnimplementedError();

  @override
  Future<HaloPostContent> fetchSinglePageHeadContent(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloPostContent> saveSinglePageContent({
    required String pageName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) => throw UnimplementedError();

  @override
  Future<void> publishSinglePage(String name, {String? headSnapshot}) =>
      throw UnimplementedError();

  @override
  Future<void> unpublishSinglePage(String name) => throw UnimplementedError();

  @override
  Future<void> recycleSinglePage(String name) => throw UnimplementedError();

  @override
  Future<void> restoreSinglePage(String name) => throw UnimplementedError();

  @override
  Future<void> deleteSinglePagePermanently(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloPostContent> fetchPostHeadContent(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSummary> createDraft({String? title}) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSettings> fetchPostSettings(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloPostSettings> updatePostSettings(
    String name,
    HaloPostSettings settings,
  ) => throw UnimplementedError();

  @override
  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) => throw UnimplementedError();

  @override
  Future<void> publishPost(String name, {String? headSnapshot}) =>
      throw UnimplementedError();

  @override
  Future<void> unpublishPost(String name) => throw UnimplementedError();

  @override
  Future<void> recyclePost(String name) => throw UnimplementedError();

  @override
  Future<void> restorePost(String name) => throw UnimplementedError();

  @override
  Future<void> deletePostPermanently(String name) => throw UnimplementedError();

  @override
  Future<HaloCommentPage> fetchComments(CommentQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  }) => throw UnimplementedError();

  @override
  Future<HaloReply> createReply(
    String commentName, {
    required String raw,
    String? quoteReply,
  }) => throw UnimplementedError();

  @override
  Future<void> updateCommentFlags(
    String name, {
    bool? approved,
    bool? hidden,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteComment(String name) => throw UnimplementedError();

  @override
  Future<void> updateReplyFlags(String name, {bool? approved, bool? hidden}) =>
      throw UnimplementedError();

  @override
  Future<void> deleteReply(String name) => throw UnimplementedError();

  @override
  Future<List<HaloAttachmentPolicy>> fetchStoragePolicies() =>
      throw UnimplementedError();

  @override
  Future<List<HaloAttachmentGroup>> fetchAttachmentGroups() =>
      throw UnimplementedError();

  @override
  Future<HaloAttachmentPage> fetchAttachments(AttachmentQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloAttachmentGroup> createAttachmentGroup(String displayName) =>
      throw UnimplementedError();

  @override
  Future<HaloAttachmentGroup> renameAttachmentGroup(
    String name,
    String displayName,
  ) => throw UnimplementedError();

  @override
  Future<void> deleteAttachmentGroup(String name) => throw UnimplementedError();

  @override
  Future<HaloAttachment> updateAttachment(
    String name, {
    String? displayName,
    String? groupName,
    bool clearGroup = false,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteAttachment(String name) => throw UnimplementedError();

  @override
  Future<HaloAttachment?> uploadAttachment({
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
    required String policyName,
    String? groupName,
    UploadProgressCallback? onProgress,
  }) => throw UnimplementedError();

  @override
  Future<HaloAttachment?> uploadAttachmentFromUrl({
    required String url,
    String? filename,
    required String policyName,
    String? groupName,
  }) => throw UnimplementedError();

  @override
  Future<bool> probeMomentsPlugin() => throw UnimplementedError();

  @override
  Future<HaloMomentPage> fetchMoments(MomentQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloMoment?> fetchMomentByName(String name) =>
      throw UnimplementedError();

  @override
  Future<HaloMoment> createMoment(HaloMomentDraft draft) =>
      throw UnimplementedError();

  @override
  Future<HaloMoment> updateMoment(String name, HaloMomentDraft draft) =>
      throw UnimplementedError();

  @override
  Future<void> deleteMoment(String name) => throw UnimplementedError();

  @override
  Future<bool> probeLinksPlugin() => throw UnimplementedError();

  @override
  Future<HaloLinkPage> fetchLinks(LinkQuery query) =>
      throw UnimplementedError();

  @override
  Future<HaloLink?> fetchLinkByName(String name) => throw UnimplementedError();

  @override
  Future<HaloLink> createLink(HaloLinkDraft draft) =>
      throw UnimplementedError();

  @override
  Future<HaloLink> updateLink(String name, HaloLinkDraft draft) =>
      throw UnimplementedError();

  @override
  Future<void> deleteLink(String name) => throw UnimplementedError();

  @override
  Future<List<HaloLinkGroup>> fetchLinkGroups() => throw UnimplementedError();

  @override
  Future<HaloLinkGroup> createLinkGroup(
    String displayName, {
    int priority = 0,
  }) => throw UnimplementedError();

  @override
  Future<HaloLinkGroup> updateLinkGroup(
    String name, {
    required String displayName,
    int? priority,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteLinkGroup(String name) => throw UnimplementedError();

  @override
  Future<HaloLinkApplicationPage> fetchLinkApplications({
    String status = 'PENDING',
    int page = 1,
    int size = 20,
  }) => throw UnimplementedError();

  @override
  Future<void> approveLinkApplication(String name) =>
      throw UnimplementedError();

  @override
  Future<void> rejectLinkApplication(String name) =>
      throw UnimplementedError();
}
