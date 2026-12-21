import '../models/halo_comment_summary.dart';
import '../models/halo_session.dart';
import '../models/halo_stats.dart';
import '../models/halo_post.dart';
import '../models/halo_taxonomy.dart';

abstract class HaloApi {
  Future<HaloSession> fetchCurrentUser();

  Future<HaloDashboardStats> fetchStats();

  Future<HaloCommentStatusCounts> fetchCommentStatusCounts();

  Future<List<HaloCommentSummary>> fetchRecentComments({int size = 5});

  Future<HaloPostPage> fetchPosts(PostQuery query);

  Future<HaloPostSummary?> fetchPostByName(String name);

  Future<List<HaloCategory>> fetchCategories();

  Future<List<HaloTag>> fetchTags();

  Future<HaloPostContent> fetchPostHeadContent(String name);

  Future<HaloPostSummary> createDraft({String? title});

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
}
