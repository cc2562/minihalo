import 'package:minihalo/models/halo_post.dart';
import 'package:minihalo/models/halo_taxonomy.dart';

import 'fake_phase2_api.dart';

class FakePhase3Api extends FakePhase2Api {
  FakePhase3Api({
    super.comments,
    super.replies,
    super.attachments,
    super.policies,
    super.groups,
    List<HaloPostSummary>? singlePages,
    List<HaloCategory>? categories,
    List<HaloTag>? tags,
  }) : singlePages = List<HaloPostSummary>.of(singlePages ?? const []),
       categories = List<HaloCategory>.of(categories ?? const []),
       tags = List<HaloTag>.of(tags ?? const []);

  final List<HaloPostSummary> singlePages;
  final List<HaloCategory> categories;
  final List<HaloTag> tags;

  final List<PostQuery> singlePageQueries = [];
  final List<String> mutationCalls = [];
  bool failTaxonomyMutation = false;

  int _singlePageSeq = 0;
  int _categorySeq = 0;
  int _tagSeq = 0;

  @override
  Future<HaloPostPage> fetchSinglePages(PostQuery query) async {
    singlePageQueries.add(query);
    var list = singlePages.where((page) {
      switch (query.status) {
        case PostStatusFilter.recycleBin:
          return page.deleted;
        case PostStatusFilter.published:
        case PostStatusFilter.withUnpublishedChanges:
          return page.published && !page.deleted;
        case PostStatusFilter.draft:
          return !page.published && !page.deleted;
        case PostStatusFilter.all:
          return !page.deleted;
      }
    }).toList();
    if (query.keyword.isNotEmpty) {
      final keyword = query.keyword.toLowerCase();
      list = list
          .where(
            (page) =>
                page.title.toLowerCase().contains(keyword) ||
                page.slug.toLowerCase().contains(keyword) ||
                page.excerpt.toLowerCase().contains(keyword),
          )
          .toList();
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
  Future<HaloPostSummary?> fetchSinglePageByName(String name) async {
    for (final page in singlePages) {
      if (page.name == name) return page;
    }
    return null;
  }

  @override
  Future<HaloPostSummary> createSinglePageDraft({String? title}) async {
    final seq = ++_singlePageSeq;
    final page = HaloPostSummary(
      name: 'singlepage-$seq',
      title: title?.trim().isNotEmpty == true ? title!.trim() : '无标题页面',
      slug: 'page-$seq',
      published: false,
      inProgress: false,
      phase: 'DRAFT',
    );
    singlePages.add(page);
    mutationCalls.add('createSinglePage');
    return page;
  }

  @override
  Future<HaloPostContent> fetchSinglePageHeadContent(String name) async {
    return const HaloPostContent(
      raw: '<p>page</p>',
      content: '<p>page</p>',
      rawType: 'HTML',
      snapshotName: 'snapshot-page',
    );
  }

  @override
  Future<HaloPostContent> saveSinglePageContent({
    required String pageName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) async {
    mutationCalls.add('saveSinglePage:$pageName');
    return HaloPostContent(
      raw: rawContent ?? htmlContent,
      content: htmlContent,
      rawType: rawType ?? 'HTML',
      snapshotName: 'snapshot-page-saved',
    );
  }

  @override
  Future<void> publishSinglePage(String name, {String? headSnapshot}) async {
    mutationCalls.add('publishSinglePage:$name');
    _replacePage(name, (page) => page.copyWith(published: true, phase: 'PUBLISHED'));
  }

  @override
  Future<void> unpublishSinglePage(String name) async {
    mutationCalls.add('unpublishSinglePage:$name');
    _replacePage(name, (page) => page.copyWith(published: false, phase: 'DRAFT'));
  }

  @override
  Future<void> recycleSinglePage(String name) async {
    mutationCalls.add('recycleSinglePage:$name');
    _replacePage(name, (page) => page.copyWith(deleted: true));
  }

  @override
  Future<void> restoreSinglePage(String name) async {
    mutationCalls.add('restoreSinglePage:$name');
    _replacePage(name, (page) => page.copyWith(deleted: false));
  }

  @override
  Future<void> deleteSinglePagePermanently(String name) async {
    mutationCalls.add('deleteSinglePage:$name');
    singlePages.removeWhere((page) => page.name == name);
  }

  void _replacePage(
    String name,
    HaloPostSummary Function(HaloPostSummary page) transform,
  ) {
    final index = singlePages.indexWhere((page) => page.name == name);
    if (index >= 0) singlePages[index] = transform(singlePages[index]);
  }

  @override
  Future<List<HaloCategory>> fetchCategories() async {
    return List<HaloCategory>.of(categories);
  }

  @override
  Future<List<HaloTag>> fetchTags() async {
    return List<HaloTag>.of(tags);
  }

  @override
  Future<HaloCategory> createCategory(HaloCategoryInput input) async {
    if (failTaxonomyMutation) throw StateError('category create failed');
    String nextName() {
      while (true) {
        _categorySeq++;
        final candidate = 'category-$_categorySeq';
        if (!categories.any((item) => item.name == candidate)) return candidate;
      }
    }

    final category = HaloCategory(
      name: nextName(),
      displayName: input.displayName,
      slug: input.slug,
      parentName: input.parentName,
      description: input.description,
      cover: input.cover,
      priority: input.priority,
      hideFromList: input.hideFromList,
      postCount: 0,
    );
    categories.add(category);
    mutationCalls.add('createCategory:${category.name}');
    return category;
  }

  @override
  Future<HaloCategory> updateCategory(
    String name,
    HaloCategoryInput input,
  ) async {
    if (failTaxonomyMutation) throw StateError('category update failed');
    final index = categories.indexWhere((item) => item.name == name);
    if (index < 0) throw StateError('category not found: $name');
    final current = categories[index];
    final updated = HaloCategory(
      name: current.name,
      displayName: input.displayName,
      slug: input.slug,
      parentName: input.parentName,
      description: input.description,
      cover: input.cover,
      priority: input.priority,
      hideFromList: input.hideFromList,
      postCount: current.postCount,
      permalink: current.permalink,
    );
    categories[index] = updated;
    mutationCalls.add('updateCategory:$name');
    return updated;
  }

  @override
  Future<void> deleteCategory(String name) async {
    if (failTaxonomyMutation) throw StateError('category delete failed');
    categories.removeWhere((item) => item.name == name);
    mutationCalls.add('deleteCategory:$name');
  }

  @override
  Future<HaloTag> createTag(HaloTagInput input) async {
    if (failTaxonomyMutation) throw StateError('tag create failed');
    String nextName() {
      while (true) {
        _tagSeq++;
        final candidate = 'tag-$_tagSeq';
        if (!tags.any((item) => item.name == candidate)) return candidate;
      }
    }

    final tag = HaloTag(
      name: nextName(),
      displayName: input.displayName,
      slug: input.slug,
      color: input.color,
      description: input.description,
      cover: input.cover,
      postCount: 0,
    );
    tags.add(tag);
    mutationCalls.add('createTag:${tag.name}');
    return tag;
  }

  @override
  Future<HaloTag> updateTag(String name, HaloTagInput input) async {
    if (failTaxonomyMutation) throw StateError('tag update failed');
    final index = tags.indexWhere((item) => item.name == name);
    if (index < 0) throw StateError('tag not found: $name');
    final current = tags[index];
    final updated = HaloTag(
      name: current.name,
      displayName: input.displayName,
      slug: input.slug,
      color: input.color,
      description: input.description,
      cover: input.cover,
      postCount: current.postCount,
      permalink: current.permalink,
    );
    tags[index] = updated;
    mutationCalls.add('updateTag:$name');
    return updated;
  }

  @override
  Future<void> deleteTag(String name) async {
    if (failTaxonomyMutation) throw StateError('tag delete failed');
    tags.removeWhere((item) => item.name == name);
    mutationCalls.add('deleteTag:$name');
  }
}
