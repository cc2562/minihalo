import 'package:minihalo/models/halo_link.dart';
import 'package:minihalo/models/halo_moment.dart';
import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_post_settings.dart';
import 'package:minihalo/models/halo_stats.dart';

import 'fake_phase3_api.dart';

class FakePhase4Api extends FakePhase3Api {
  FakePhase4Api({
    super.comments,
    super.replies,
    super.attachments,
    super.policies,
    super.groups,
    super.singlePages,
    super.categories,
    super.tags,
    List<HaloPostSummary>? posts,
    List<HaloMoment>? moments,
    List<HaloLink>? links,
    List<HaloLinkGroup>? linkGroups,
    List<HaloLinkApplication>? linkApplications,
    HaloPostSettings? postSettings,
    this.momentsAvailable = true,
    this.linksAvailable = true,
    this.stats = const HaloDashboardStats(
      posts: 2,
      visits: 42,
      comments: 1,
      approvedComments: 1,
    ),
  }) : posts = List<HaloPostSummary>.of(posts ?? const []),
       moments = List<HaloMoment>.of(moments ?? const []),
       links = List<HaloLink>.of(links ?? const []),
       linkGroups = List<HaloLinkGroup>.of(linkGroups ?? const []),
       linkApplications = List<HaloLinkApplication>.of(
         linkApplications ?? const [],
       ),
       _postSettings =
           postSettings ??
           const HaloPostSettings(title: '示例文章', slug: 'sample-post');

  final List<HaloPostSummary> posts;
  final List<HaloMoment> moments;
  final List<HaloLink> links;
  final List<HaloLinkGroup> linkGroups;
  final List<HaloLinkApplication> linkApplications;
  final HaloDashboardStats stats;
  bool momentsAvailable;
  bool linksAvailable;
  HaloPostSettings _postSettings;
  HaloPostSettings? lastSavedPostSettings;
  HaloMomentDraft? lastMomentDraft;
  HaloLinkDraft? lastLinkDraft;

  final List<MomentQuery> momentQueries = [];
  final List<LinkQuery> linkQueries = [];
  int _momentSeq = 0;
  int _linkSeq = 0;
  int _linkGroupSeq = 0;

  @override
  Future<HaloDashboardStats> fetchStats() async => stats;

  @override
  Future<bool> probeMomentsPlugin() async => momentsAvailable;

  @override
  Future<bool> probeLinksPlugin() async => linksAvailable;

  @override
  Future<HaloPostPage> fetchPosts(PostQuery query) async {
    var list = posts.where((post) {
      switch (query.status) {
        case PostStatusFilter.recycleBin:
          if (!post.deleted) return false;
        case PostStatusFilter.all:
          if (post.deleted) return false;
        case PostStatusFilter.published:
        case PostStatusFilter.withUnpublishedChanges:
          if (post.deleted || !post.published) return false;
        case PostStatusFilter.draft:
          if (post.deleted || post.published) return false;
      }
      if (query.keyword.trim().isNotEmpty) {
        final keyword = query.keyword.trim().toLowerCase();
        if (!post.title.toLowerCase().contains(keyword) &&
            !post.slug.toLowerCase().contains(keyword)) {
          return false;
        }
      }
      return true;
    }).toList();
    if (query.requiresLocalFilter) {
      if (query.tagNames.isNotEmpty) {
        list = list
            .where(
              (post) => query.tagNames.every(
                (name) => post.tags.any((tag) => tag.name == name),
              ),
            )
            .toList();
      }
      if (query.status == PostStatusFilter.withUnpublishedChanges) {
        list = list.where((post) => post.hasUnpublishedChanges).toList();
      }
    }
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloPostPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloPostSummary?> fetchPostByName(String name) async {
    for (final post in posts) {
      if (post.name == name) return post;
    }
    return null;
  }

  @override
  Future<void> publishPost(String name, {String? headSnapshot}) async {
    calls.add('publishPost:$name');
    _replacePost(
      name,
      (post) => post.copyWith(published: true, phase: 'PUBLISHED'),
    );
  }

  @override
  Future<void> unpublishPost(String name) async {
    calls.add('unpublishPost:$name');
    _replacePost(
      name,
      (post) => post.copyWith(published: false, phase: 'DRAFT'),
    );
  }

  @override
  Future<void> recyclePost(String name) async {
    calls.add('recyclePost:$name');
    _replacePost(name, (post) => post.copyWith(deleted: true));
  }

  @override
  Future<void> restorePost(String name) async {
    calls.add('restorePost:$name');
    _replacePost(name, (post) => post.copyWith(deleted: false));
  }

  @override
  Future<void> deletePostPermanently(String name) async {
    calls.add('deletePostPermanently:$name');
    posts.removeWhere((post) => post.name == name);
  }

  void _replacePost(
    String name,
    HaloPostSummary Function(HaloPostSummary post) transform,
  ) {
    final index = posts.indexWhere((post) => post.name == name);
    if (index >= 0) posts[index] = transform(posts[index]);
  }

  @override
  Future<HaloPostSettings> fetchPostSettings(String name) async {
    calls.add('fetchPostSettings:$name');
    return _postSettings;
  }

  @override
  Future<HaloPostSettings> updatePostSettings(
    String name,
    HaloPostSettings settings,
  ) async {
    calls.add('updatePostSettings:$name');
    _postSettings = settings;
    lastSavedPostSettings = settings;
    _replacePost(
      name,
      (post) => post.copyWith(
        title: settings.title,
        pinned: settings.pinned,
        cover: settings.cover,
      ),
    );
    return settings;
  }

  @override
  Future<HaloMomentPage> fetchMoments(MomentQuery query) async {
    momentQueries.add(query);
    var list = moments.where((moment) {
      if (query.visible.isNotEmpty &&
          moment.visible.toUpperCase() != query.visible.toUpperCase()) {
        return false;
      }
      if (query.tag.isNotEmpty && !moment.tags.contains(query.tag)) {
        return false;
      }
      if (query.keyword.trim().isNotEmpty) {
        final keyword = query.keyword.trim().toLowerCase();
        if (!moment.plainContent.toLowerCase().contains(keyword) &&
            !moment.tags.any((tag) => tag.toLowerCase().contains(keyword))) {
          return false;
        }
      }
      return true;
    }).toList();
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloMomentPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloMoment?> fetchMomentByName(String name) async {
    for (final moment in moments) {
      if (moment.name == name) return moment;
    }
    return null;
  }

  @override
  Future<HaloMoment> createMoment(HaloMomentDraft draft) async {
    calls.add('createMoment:${draft.visible}:${draft.tags.join(',')}');
    lastMomentDraft = draft;
    final spec = draft.toSpec();
    final content = spec['content'] as Map<String, dynamic>;
    final moment = HaloMoment(
      name: 'moment-${++_momentSeq}',
      raw: content['raw']?.toString() ?? '',
      html: content['html']?.toString() ?? '',
      media: List<HaloMomentMedium>.of(draft.media),
      visible: draft.visible.toUpperCase(),
      tags: List<String>.of(draft.tags),
      releaseTime: draft.releaseTime ?? DateTime.now(),
      createdAt: DateTime.now(),
      authorName: '站长',
    );
    moments.insert(0, moment);
    return moment;
  }

  @override
  Future<HaloMoment> updateMoment(
    String name,
    HaloMomentDraft draft,
  ) async {
    calls.add('updateMoment:$name:${draft.visible}:${draft.tags.join(',')}');
    lastMomentDraft = draft;
    final index = moments.indexWhere((moment) => moment.name == name);
    if (index < 0) throw StateError('moment not found: $name');
    final current = moments[index];
    final spec = draft.toSpec();
    final content = spec['content'] as Map<String, dynamic>;
    final updated = HaloMoment(
      name: name,
      raw: content['raw']?.toString() ?? '',
      html: content['html']?.toString() ?? '',
      media: List<HaloMomentMedium>.of(draft.media),
      visible: draft.visible.toUpperCase(),
      tags: List<String>.of(draft.tags),
      releaseTime: draft.releaseTime ?? current.releaseTime,
      createdAt: current.createdAt,
      authorName: current.authorName,
      authorAvatar: current.authorAvatar,
      approved: current.approved,
      commentCount: current.commentCount,
      likeCount: current.likeCount,
    );
    moments[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteMoment(String name) async {
    calls.add('deleteMoment:$name');
    moments.removeWhere((moment) => moment.name == name);
  }

  @override
  Future<HaloLinkPage> fetchLinks(LinkQuery query) async {
    linkQueries.add(query);
    var list = links.where((link) {
      final group = query.groupName?.trim() ?? '';
      if (group.isNotEmpty && (link.groupName ?? '') != group) return false;
      final keyword = query.keyword.trim().toLowerCase();
      if (keyword.isEmpty) return true;
      return link.displayName.toLowerCase().contains(keyword) ||
          link.url.toLowerCase().contains(keyword) ||
          link.description.toLowerCase().contains(keyword);
    }).toList()
      ..sort((a, b) {
        final priority = a.priority.compareTo(b.priority);
        if (priority != 0) return priority;
        return a.displayName.compareTo(b.displayName);
      });
    final start = (query.page - 1) * query.size;
    final end = (start + query.size).clamp(0, list.length);
    return HaloLinkPage(
      items: start >= list.length ? const [] : list.sublist(start, end),
      total: list.length,
      page: query.page,
      size: query.size,
      hasNext: end < list.length,
    );
  }

  @override
  Future<HaloLink?> fetchLinkByName(String name) async {
    for (final link in links) {
      if (link.name == name) return link;
    }
    return null;
  }

  @override
  Future<HaloLink> createLink(HaloLinkDraft draft) async {
    calls.add('createLink:${draft.displayName}:${draft.groupName ?? ''}');
    lastLinkDraft = draft;
    final link = HaloLink(
      name: 'link-${++_linkSeq}',
      displayName: draft.displayName.trim(),
      url: draft.url.trim(),
      logo: draft.logo.trim(),
      description: draft.description.trim(),
      priority: draft.priority,
      groupName: draft.groupName?.trim().isEmpty == true
          ? null
          : draft.groupName?.trim(),
      createdAt: DateTime.now(),
    );
    links.add(link);
    return link;
  }

  @override
  Future<HaloLink> updateLink(String name, HaloLinkDraft draft) async {
    calls.add('updateLink:$name:${draft.groupName ?? ''}');
    lastLinkDraft = draft;
    final index = links.indexWhere((link) => link.name == name);
    if (index < 0) throw StateError('link not found: $name');
    final current = links[index];
    final updated = HaloLink(
      name: name,
      displayName: draft.displayName.trim(),
      url: draft.url.trim(),
      logo: draft.logo.trim(),
      description: draft.description.trim(),
      priority: draft.priority,
      groupName: draft.groupName?.trim().isEmpty == true
          ? null
          : draft.groupName?.trim(),
      createdAt: current.createdAt,
    );
    links[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteLink(String name) async {
    calls.add('deleteLink:$name');
    links.removeWhere((link) => link.name == name);
  }

  @override
  Future<List<HaloLinkGroup>> fetchLinkGroups() async {
    return List<HaloLinkGroup>.of(linkGroups)
      ..sort((a, b) => a.priority.compareTo(b.priority));
  }

  @override
  Future<HaloLinkGroup> createLinkGroup(
    String displayName, {
    int priority = 0,
  }) async {
    calls.add('createLinkGroup:$displayName:$priority');
    final group = HaloLinkGroup(
      name: 'link-group-${++_linkGroupSeq}',
      displayName: displayName.trim(),
      priority: priority,
      createdAt: DateTime.now(),
    );
    linkGroups.add(group);
    return group;
  }

  @override
  Future<HaloLinkGroup> updateLinkGroup(
    String name, {
    required String displayName,
    int? priority,
  }) async {
    calls.add('updateLinkGroup:$name:$displayName:${priority ?? ''}');
    final index = linkGroups.indexWhere((group) => group.name == name);
    if (index < 0) throw StateError('group not found: $name');
    final current = linkGroups[index];
    final updated = HaloLinkGroup(
      name: name,
      displayName: displayName.trim(),
      priority: priority ?? current.priority,
      createdAt: current.createdAt,
    );
    linkGroups[index] = updated;
    return updated;
  }

  @override
  Future<HaloLinkApplicationPage> fetchLinkApplications({
    String status = 'PENDING',
    int page = 1,
    int size = 20,
  }) async {
    calls.add('fetchLinkApplications:$status');
    final filtered = linkApplications
        .where(
          (item) =>
              status.isEmpty || item.status.toUpperCase() == status.toUpperCase(),
        )
        .toList(growable: false);
    final start = (page - 1) * size;
    final end = (start + size).clamp(0, filtered.length);
    return HaloLinkApplicationPage(
      items: start >= filtered.length
          ? const []
          : filtered.sublist(start, end),
      total: filtered.length,
      page: page,
      size: size,
      hasNext: end < filtered.length,
    );
  }

  @override
  Future<void> approveLinkApplication(String name) async {
    calls.add('approveLinkApplication:$name');
    final index = linkApplications.indexWhere((item) => item.name == name);
    if (index < 0) throw StateError('application not found: $name');
    final application = linkApplications.removeAt(index);
    if (!links.any((link) => link.url == application.url)) {
      links.add(
        HaloLink(
          name: 'link-${++_linkSeq}',
          displayName: application.displayName,
          url: application.url,
          logo: application.logo,
          description: application.description,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  @override
  Future<void> rejectLinkApplication(String name) async {
    calls.add('rejectLinkApplication:$name');
    linkApplications.removeWhere((item) => item.name == name);
  }

  @override
  Future<void> deleteLinkGroup(String name) async {
    calls.add('deleteLinkGroup:$name');
    linkGroups.removeWhere((group) => group.name == name);
    for (var i = 0; i < links.length; i++) {
      if (links[i].groupName == name) {
        final link = links[i];
        links[i] = HaloLink(
          name: link.name,
          displayName: link.displayName,
          url: link.url,
          logo: link.logo,
          description: link.description,
          priority: link.priority,
          groupName: null,
          createdAt: link.createdAt,
        );
      }
    }
  }
}
