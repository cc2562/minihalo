import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import '../models/halo_attachment.dart';
import '../models/halo_comment.dart';
import '../models/halo_link.dart';
import '../models/halo_moment.dart';
import '../models/halo_post.dart';
import '../models/halo_post_settings.dart';
import '../models/halo_session.dart';
import '../models/halo_stats.dart';
import '../models/halo_taxonomy.dart';
import '../utils/json_parse.dart';
import 'halo_api.dart';

class HaloApiException implements Exception {
  const HaloApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode == null ? message : '$message（HTTP $statusCode）';
}

class HaloCookieStatus {
  const HaloCookieStatus({
    required this.cookieNames,
    required this.hasXsrfToken,
    required this.hasSessionCookie,
  });

  final List<String> cookieNames;
  final bool hasXsrfToken;
  final bool hasSessionCookie;
}

class HaloApiService implements HaloApi {
  HaloApiService({required this.config, this.onUnauthorized})
    : _dio = Dio(
        BaseOptions(
          baseUrl: config.siteUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 25),
          headers: const {'Accept': 'application/json'},
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final cookies = await _readCookies();
          if (cookies.isNotEmpty) {
            options.headers['Cookie'] = cookies
                .map((cookie) => '${cookie.name}=${cookie.value}')
                .join('; ');
            final method = options.method.toUpperCase();
            if (method == 'POST' ||
                method == 'PUT' ||
                method == 'PATCH' ||
                method == 'DELETE') {
              for (final cookie in cookies) {
                if (cookie.name.toUpperCase() == 'XSRF-TOKEN') {
                  options.headers['X-XSRF-TOKEN'] = cookie.value;
                  break;
                }
              }
            }
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 && onUnauthorized != null) {
            unawaited(Future<void>.microtask(onUnauthorized!));
          }
          handler.next(error);
        },
      ),
    );
  }

  final HaloSession config;
  final Future<void> Function()? onUnauthorized;
  final Dio _dio;

  static Future<HaloCookieStatus> inspectCookies(String siteUrl) async {
    final normalized = HaloSession.normalizeSiteUrl(siteUrl);
    if (normalized.isEmpty) {
      return const HaloCookieStatus(
        cookieNames: [],
        hasXsrfToken: false,
        hasSessionCookie: false,
      );
    }
    try {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri(normalized),
      );
      final names = cookies
          .map((cookie) => cookie.name)
          .toList(growable: false);
      final upper = names.map((name) => name.toUpperCase()).toList();
      return HaloCookieStatus(
        cookieNames: names,
        hasXsrfToken: upper.contains('XSRF-TOKEN'),
        hasSessionCookie: upper.any(
          (name) => name.contains('SESSION') || name.contains('HALO'),
        ),
      );
    } catch (_) {
      return const HaloCookieStatus(
        cookieNames: [],
        hasXsrfToken: false,
        hasSessionCookie: false,
      );
    }
  }

  Future<List<Cookie>> _readCookies() async {
    try {
      return await CookieManager.instance().getCookies(
        url: WebUri(config.siteUrl),
      );
    } catch (_) {
      return const [];
    }
  }

  Future<T> _guard<T>(Future<T> Function() action, String fallback) async {
    try {
      return await action();
    } on HaloApiException {
      rethrow;
    } on DioException catch (error) {
      throw mapDioException(error, fallback: fallback);
    }
  }

  Future<Map<String, dynamic>> _getMap(
    String path, {
    Map<String, dynamic>? query,
    String fallback = '请求失败',
  }) async {
    final response = await _dio.get<dynamic>(path, queryParameters: query);
    final data = response.data;
    if (data is Map) return jsonMap(data);
    throw HaloApiException('$fallback：服务器返回了无法识别的数据');
  }

  @override
  Future<HaloSession> fetchCurrentUser() {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/users/-',
        fallback: '获取当前用户信息失败',
      );
      final user = data['user'] is Map ? jsonMap(data['user']) : data;
      final metadata = jsonMap(user['metadata']);
      final spec = jsonMap(user['spec']);
      final roles = <String>{};
      for (final source in [data['roles'], user['roles'], spec['roles']]) {
        if (source is! List) continue;
        for (final item in source) {
          if (item is Map) {
            final name = jsonString(jsonMap(item['metadata'])['name']);
            if (name != null) roles.add(name);
          } else {
            final name = jsonString(item);
            if (name != null) roles.add(name);
          }
        }
      }
      final username = jsonString(metadata['name']);
      if (username == null || username.toLowerCase() == 'anonymoususer') {
        throw const HaloApiException('登录已过期，请重新登录', statusCode: 401);
      }
      return config.copyWith(
        username: username,
        displayName: jsonString(spec['displayName']),
        avatar: jsonString(spec['avatar']),
        roles: roles.toList(growable: false),
      );
    }, '获取当前用户信息失败');
  }

  @override
  Future<HaloDashboardStats> fetchStats() {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/stats',
        fallback: '获取站点统计失败',
      );
      return HaloDashboardStats.fromJson(data);
    }, '获取站点统计失败');
  }

  @override
  Future<HaloCommentStatusCounts> fetchCommentStatusCounts() {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/comments/stats',
        fallback: '获取评论统计失败',
      );
      return HaloCommentStatusCounts.fromJson(data);
    }, '获取评论统计失败');
  }

  @override
  Future<List<HaloComment>> fetchRecentComments({int size = 5}) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/comments',
        query: {'page': 1, 'size': size},
        fallback: '获取近期评论失败',
      );
      return jsonMapList(data['items'])
          .map(HaloComment.fromListedJson)
          .where((comment) => comment.name.isNotEmpty)
          .toList(growable: false);
    }, '获取近期评论失败');
  }

  Future<List<Map<String, dynamic>>> _fetchAllPages(String path) async {
    const size = 100;
    final items = <Map<String, dynamic>>[];
    for (var page = 1; page <= 100; page++) {
      final data = await _getMap(
        path,
        query: {'page': page, 'size': size},
        fallback: '获取列表失败',
      );
      final pageItems = jsonMapList(data['items']);
      items.addAll(pageItems);
      final total = jsonInt(data['total']);
      final explicitNext = data['hasNext'];
      final hasNext = explicitNext is bool
          ? explicitNext
          : total != null
          ? page * size < total
          : pageItems.length >= size;
      if (!hasNext || pageItems.isEmpty) break;
    }
    return items;
  }

  @override
  Future<List<HaloCategory>> fetchCategories() {
    return _guard(() async {
      final items = await _fetchAllPages(
        '/apis/content.halo.run/v1alpha1/categories',
      );
      return items
          .map(HaloCategory.fromJson)
          .where((category) => category.name.isNotEmpty)
          .toList(growable: false);
    }, '获取分类失败');
  }

  @override
  Future<List<HaloTag>> fetchTags() {
    return _guard(() async {
      final items = await _fetchAllPages(
        '/apis/content.halo.run/v1alpha1/tags',
      );
      return items
          .map(HaloTag.fromJson)
          .where((tag) => tag.name.isNotEmpty)
          .toList(growable: false);
    }, '获取标签失败');
  }

  static String _uniqueResourceName(String prefix) {
    return '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
  }

  @override
  Future<HaloCategory> createCategory(HaloCategoryInput input) {
    return _guard(() async {
      final displayName = input.displayName.trim();
      final slug = input.slug.trim();
      if (displayName.isEmpty) throw const HaloApiException('分类名称不能为空');
      if (slug.isEmpty) throw const HaloApiException('分类别名不能为空');
      final parent = input.parentName?.trim() ?? '';
      final payload = <String, dynamic>{
        'apiVersion': 'content.halo.run/v1alpha1',
        'kind': 'Category',
        'metadata': {'name': _uniqueResourceName('category')},
        'spec': {
          'displayName': displayName,
          'slug': slug,
          'description': input.description.trim(),
          'cover': input.cover.trim(),
          'priority': input.priority,
          'hideFromList': input.hideFromList,
          if (parent.isNotEmpty) 'parent': parent,
        },
      };
      final response = await _dio.post<dynamic>(
        '/apis/content.halo.run/v1alpha1/categories',
        data: payload,
      );
      final body = response.data;
      if (body is Map) return HaloCategory.fromJson(jsonMap(body));
      throw const HaloApiException('分类已创建，但服务器返回了无法识别的数据');
    }, '新建分类失败');
  }

  @override
  Future<HaloCategory> updateCategory(String name, HaloCategoryInput input) {
    return _guard(() async {
      final displayName = input.displayName.trim();
      final slug = input.slug.trim();
      if (displayName.isEmpty) throw const HaloApiException('分类名称不能为空');
      if (slug.isEmpty) throw const HaloApiException('分类别名不能为空');
      final path = '/apis/content.halo.run/v1alpha1/categories/$name';
      final data = await _getMap(path, fallback: '读取分类失败');
      final spec = Map<String, dynamic>.from(jsonMap(data['spec']));
      spec['displayName'] = displayName;
      spec['slug'] = slug;
      spec['description'] = input.description.trim();
      spec['cover'] = input.cover.trim();
      spec['priority'] = input.priority;
      spec['hideFromList'] = input.hideFromList;
      final parent = input.parentName?.trim() ?? '';
      if (parent.isEmpty) {
        spec.remove('parent');
      } else if (parent != name) {
        spec['parent'] = parent;
      }
      final updated = Map<String, dynamic>.from(data)..['spec'] = spec;
      final response = await _dio.put<dynamic>(path, data: updated);
      final body = response.data;
      return HaloCategory.fromJson(body is Map ? jsonMap(body) : updated);
    }, '更新分类失败');
  }

  @override
  Future<void> deleteCategory(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/content.halo.run/v1alpha1/categories/$name',
      );
    }, '删除分类失败');
  }

  @override
  Future<HaloTag> createTag(HaloTagInput input) {
    return _guard(() async {
      final displayName = input.displayName.trim();
      final slug = input.slug.trim();
      if (displayName.isEmpty) throw const HaloApiException('标签名称不能为空');
      if (slug.isEmpty) throw const HaloApiException('标签别名不能为空');
      final color = input.color.trim();
      final payload = <String, dynamic>{
        'apiVersion': 'content.halo.run/v1alpha1',
        'kind': 'Tag',
        'metadata': {'name': _uniqueResourceName('tag')},
        'spec': {
          'displayName': displayName,
          'slug': slug,
          'description': input.description.trim(),
          'cover': input.cover.trim(),
          if (color.isNotEmpty) 'color': color,
        },
      };
      final response = await _dio.post<dynamic>(
        '/apis/content.halo.run/v1alpha1/tags',
        data: payload,
      );
      final body = response.data;
      if (body is Map) return HaloTag.fromJson(jsonMap(body));
      throw const HaloApiException('标签已创建，但服务器返回了无法识别的数据');
    }, '新建标签失败');
  }

  @override
  Future<HaloTag> updateTag(String name, HaloTagInput input) {
    return _guard(() async {
      final displayName = input.displayName.trim();
      final slug = input.slug.trim();
      if (displayName.isEmpty) throw const HaloApiException('标签名称不能为空');
      if (slug.isEmpty) throw const HaloApiException('标签别名不能为空');
      final path = '/apis/content.halo.run/v1alpha1/tags/$name';
      final data = await _getMap(path, fallback: '读取标签失败');
      final spec = Map<String, dynamic>.from(jsonMap(data['spec']));
      spec['displayName'] = displayName;
      spec['slug'] = slug;
      spec['description'] = input.description.trim();
      spec['cover'] = input.cover.trim();
      final color = input.color.trim();
      if (color.isEmpty) {
        spec.remove('color');
      } else {
        spec['color'] = color;
      }
      final updated = Map<String, dynamic>.from(data)..['spec'] = spec;
      final response = await _dio.put<dynamic>(path, data: updated);
      final body = response.data;
      return HaloTag.fromJson(body is Map ? jsonMap(body) : updated);
    }, '更新标签失败');
  }

  @override
  Future<void> deleteTag(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>('/apis/content.halo.run/v1alpha1/tags/$name');
    }, '删除标签失败');
  }

  static Map<String, dynamic> buildPostListParams(PostQuery query) {
    final isRecycle = query.status == PostStatusFilter.recycleBin;
    final params = <String, dynamic>{
      'page': query.page,
      'size': query.size,
      'sort': query.sort.queryValue,
      'labelSelector': isRecycle
          ? 'content.halo.run/deleted=true'
          : 'content.halo.run/deleted=false',
    };
    final keyword = query.keyword.trim();
    if (keyword.isNotEmpty) params['keyword'] = keyword;
    if (query.categoryName?.isNotEmpty == true) {
      params['categoryWithChildren'] = query.categoryName;
    }
    switch (query.status) {
      case PostStatusFilter.published:
      case PostStatusFilter.withUnpublishedChanges:
        params['publishPhase'] = 'PUBLISHED';
      case PostStatusFilter.draft:
        params['publishPhase'] = 'DRAFT';
      case PostStatusFilter.all:
      case PostStatusFilter.recycleBin:
        break;
    }
    return params;
  }

  @override
  Future<HaloPostPage> fetchPosts(PostQuery query) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/posts',
        query: buildPostListParams(query),
        fallback: '获取文章列表失败',
      );
      return HaloPostPage.fromJson(
        data,
        requestedPage: query.page,
        requestedSize: query.size,
      );
    }, '获取文章列表失败');
  }

  @override
  Future<HaloPostSummary?> fetchPostByName(String name) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/posts',
        query: {'page': 1, 'size': 5, 'fieldSelector': 'metadata.name==$name'},
        fallback: '获取文章信息失败',
      );
      final page = HaloPostPage.fromJson(
        data,
        requestedPage: 1,
        requestedSize: 5,
      );
      for (final post in page.items) {
        if (post.name == name) return post;
      }
      return null;
    }, '获取文章信息失败');
  }

  @override
  Future<HaloPostContent> fetchPostHeadContent(String name) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/posts/$name/head-content',
        fallback: '读取文章正文快照失败',
      );
      return HaloPostContent.fromJson(data);
    }, '读取文章正文快照失败');
  }

  @override
  Future<HaloPostSummary> createDraft({String? title}) {
    return _guard(() async {
      final now = DateTime.now();
      final resolvedTitle = title?.trim().isNotEmpty == true
          ? title!.trim()
          : '无标题文章';
      final slug = 'post-${now.millisecondsSinceEpoch}';
      final html = '<p></p>';
      final response = await _dio.post<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts',
        data: {
          'post': {
            'metadata': {'generateName': 'post-'},
            'spec': {
              'title': resolvedTitle,
              'slug': slug,
              'cover': '',
              'deleted': false,
              'publish': false,
              'pinned': false,
              'allowComment': true,
              'visible': 'PUBLIC',
              'categories': <String>[],
              'tags': <String>[],
              'excerpt': {'autoGenerate': true, 'raw': ''},
            },
          },
          'content': {'raw': html, 'content': html, 'rawType': 'HTML'},
        },
      );
      final data = response.data;
      if (data is! Map) {
        throw const HaloApiException('创建草稿成功，但服务器返回了无法识别的数据');
      }
      final parsed = HaloPostSummary.fromListedPostJson(jsonMap(data));
      if (parsed.name.isEmpty) {
        throw const HaloApiException('创建草稿成功，但服务器未返回文章标识');
      }
      return parsed;
    }, '创建草稿失败');
  }

  @override
  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) {
    return _guard(() async {
      final current = snapshotName == null
          ? await fetchPostHeadContent(postName)
          : null;
      final effectiveSnapshot = snapshotName ?? current?.snapshotName;
      final effectiveRawType = (rawType != null && rawType.isNotEmpty)
          ? rawType
          : (current?.rawType ?? 'HTML');
      final response = await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts/$postName/content',
        data: {
          'raw': rawContent ?? htmlContent,
          'content': htmlContent,
          'rawType': effectiveRawType,
          if (effectiveSnapshot != null && effectiveSnapshot.isNotEmpty)
            'snapshotName': effectiveSnapshot,
        },
      );
      final saved = response.data;
      if (saved is Map && saved.isNotEmpty) {
        return HaloPostContent.fromJson(jsonMap(saved));
      }
      return await fetchPostHeadContent(postName);
    }, '保存草稿失败');
  }

  @override
  Future<void> publishPost(String name, {String? headSnapshot}) {
    return _guard(() async {
      await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts/$name/publish',
        queryParameters: headSnapshot?.isNotEmpty == true
            ? {'headSnapshot': headSnapshot}
            : null,
      );
    }, '发布文章失败');
  }

  @override
  Future<void> unpublishPost(String name) {
    return _guard(() async {
      await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts/$name/unpublish',
      );
    }, '取消发布失败');
  }

  @override
  Future<void> recyclePost(String name) {
    return _guard(() async {
      await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts/$name/recycle',
      );
    }, '移入回收站失败');
  }

  @override
  Future<void> restorePost(String name) {
    return _guard(() async {
      final post = await _getMap(
        '/apis/content.halo.run/v1alpha1/posts/$name',
        fallback: '读取回收站文章失败',
      );
      final content = await fetchPostHeadContent(name);
      final updatedPost = Map<String, dynamic>.from(post);
      final spec = Map<String, dynamic>.from(jsonMap(post['spec']));
      spec['deleted'] = false;
      updatedPost['spec'] = spec;
      await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/posts/$name',
        data: {
          'post': updatedPost,
          'content': {
            'raw': content.raw,
            'content': content.content,
            'rawType': content.rawType,
          },
        },
      );
    }, '恢复文章失败');
  }

  @override
  Future<void> deletePostPermanently(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>('/apis/content.halo.run/v1alpha1/posts/$name');
    }, '彻底删除文章失败');
  }

  static Map<String, dynamic> buildSinglePageListParams(PostQuery query) {
    final labels = <String>[
      query.status == PostStatusFilter.recycleBin
          ? 'content.halo.run/deleted=true'
          : 'content.halo.run/deleted=false',
    ];
    switch (query.status) {
      case PostStatusFilter.published:
      case PostStatusFilter.withUnpublishedChanges:
        labels.add('content.halo.run/published=true');
      case PostStatusFilter.draft:
        labels.add('content.halo.run/published=false');
      case PostStatusFilter.all:
      case PostStatusFilter.recycleBin:
        break;
    }
    final params = <String, dynamic>{
      'page': query.page,
      'size': query.size,
      'sort': query.sort.queryValue,
      'labelSelector': labels,
    };
    final keyword = query.keyword.trim();
    if (keyword.isNotEmpty) params['keyword'] = keyword;
    return params;
  }

  @override
  Future<HaloPostPage> fetchSinglePages(PostQuery query) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/singlepages',
        query: buildSinglePageListParams(query),
        fallback: '获取单页面列表失败',
      );
      return HaloPostPage.fromJson(
        data,
        requestedPage: query.page,
        requestedSize: query.size,
      );
    }, '获取单页面列表失败');
  }

  @override
  Future<HaloPostSummary?> fetchSinglePageByName(String name) {
    return _guard(() async {
      try {
        final response = await _dio.get<dynamic>(
          '/apis/content.halo.run/v1alpha1/singlepages/$name',
        );
        final body = response.data;
        if (body is Map && body.isNotEmpty) {
          final parsed = HaloPostSummary.fromListedPostJson(jsonMap(body));
          return parsed.name.isEmpty ? null : parsed;
        }
        return null;
      } on DioException catch (error) {
        if (error.response?.statusCode == 404) return null;
        rethrow;
      }
    }, '读取单页面信息失败');
  }

  @override
  Future<HaloPostSummary> createSinglePageDraft({String? title}) {
    return _guard(() async {
      final suffix = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
      final resolvedTitle = title?.trim().isNotEmpty == true
          ? title!.trim()
          : '无标题页面';
      final html = '<p></p>';
      final response = await _dio.post<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/singlepages',
        data: {
          'page': {
            'apiVersion': 'content.halo.run/v1alpha1',
            'kind': 'SinglePage',
            'metadata': {'name': 'singlepage-$suffix'},
            'spec': {
              'title': resolvedTitle,
              'slug': 'page-$suffix',
              'cover': '',
              'deleted': false,
              'publish': false,
              'pinned': false,
              'allowComment': true,
              'visible': 'PUBLIC',
              'priority': 0,
              'excerpt': {'autoGenerate': true, 'raw': ''},
              'htmlMetas': <dynamic>[],
            },
          },
          'content': {'raw': html, 'content': html, 'rawType': 'HTML'},
        },
      );
      final body = response.data;
      if (body is! Map) {
        throw const HaloApiException('创建页面草稿成功，但服务器返回了无法识别的数据');
      }
      final parsed = HaloPostSummary.fromListedPostJson(jsonMap(body));
      if (parsed.name.isEmpty) {
        throw const HaloApiException('创建页面草稿成功，但服务器未返回页面标识');
      }
      return parsed;
    }, '创建页面草稿失败');
  }

  @override
  Future<HaloPostContent> fetchSinglePageHeadContent(String name) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/singlepages/$name/head-content',
        fallback: '读取页面正文快照失败',
      );
      return HaloPostContent.fromJson(data);
    }, '读取页面正文快照失败');
  }

  @override
  Future<HaloPostContent> saveSinglePageContent({
    required String pageName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) {
    return _guard(() async {
      final current = snapshotName == null
          ? await fetchSinglePageHeadContent(pageName)
          : null;
      final effectiveSnapshot = snapshotName ?? current?.snapshotName;
      final effectiveRawType = (rawType != null && rawType.isNotEmpty)
          ? rawType
          : (current?.rawType ?? 'HTML');
      final response = await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/singlepages/$pageName/content',
        data: {
          'raw': rawContent ?? htmlContent,
          'content': htmlContent,
          'rawType': effectiveRawType,
          if (effectiveSnapshot != null && effectiveSnapshot.isNotEmpty)
            'snapshotName': effectiveSnapshot,
        },
      );
      final saved = response.data;
      if (saved is Map && saved.isNotEmpty) {
        return HaloPostContent.fromJson(jsonMap(saved));
      }
      return await fetchSinglePageHeadContent(pageName);
    }, '保存页面草稿失败');
  }

  @override
  Future<void> publishSinglePage(String name, {String? headSnapshot}) {
    return _guard(() async {
      await _dio.put<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/singlepages/$name/publish',
      );
    }, '发布页面失败');
  }

  Future<Map<String, dynamic>> _updateSinglePageResource(
    String name,
    void Function(Map<String, dynamic> spec) mutate,
  ) async {
    final path = '/apis/content.halo.run/v1alpha1/singlepages/$name';
    final data = await _getMap(path, fallback: '读取单页面信息失败');
    final spec = Map<String, dynamic>.from(jsonMap(data['spec']));
    mutate(spec);
    final updated = Map<String, dynamic>.from(data)..['spec'] = spec;
    await _dio.put<dynamic>(path, data: updated);
    return updated;
  }

  @override
  Future<void> unpublishSinglePage(String name) {
    return _guard(() async {
      await _updateSinglePageResource(
        name,
        (spec) => spec['publish'] = false,
      );
    }, '取消发布页面失败');
  }

  @override
  Future<void> recycleSinglePage(String name) {
    return _guard(() async {
      await _updateSinglePageResource(name, (spec) => spec['deleted'] = true);
    }, '移入回收站失败');
  }

  @override
  Future<void> restoreSinglePage(String name) {
    return _guard(() async {
      await _updateSinglePageResource(name, (spec) => spec['deleted'] = false);
    }, '恢复页面失败');
  }

  @override
  Future<void> deleteSinglePagePermanently(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/content.halo.run/v1alpha1/singlepages/$name',
      );
    }, '彻底删除页面失败');
  }

  static String renderPlainTextHtml(String raw) {
    final escaped = raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;')
        .replaceAll('\r\n', '\n')
        .replaceAll('\n', '<br>');
    return '<p>$escaped</p>';
  }

  static Map<String, dynamic> buildCommentListParams(CommentQuery query) {
    final params = <String, dynamic>{
      'page': query.page,
      'size': query.size,
      'sort': 'metadata.creationTimestamp,desc',
    };
    final keyword = query.keyword.trim();
    if (keyword.isNotEmpty) params['keyword'] = keyword;
    switch (query.status) {
      case CommentStatusFilter.pending:
        params['approved'] = 'false';
      case CommentStatusFilter.approved:
        params['approved'] = 'true';
      case CommentStatusFilter.all:
      case CommentStatusFilter.hidden:
        break;
    }
    return params;
  }

  @override
  Future<HaloCommentPage> fetchComments(CommentQuery query) {
    return _guard(() async {
      if (query.status == CommentStatusFilter.hidden) {
        return _scanHiddenComments(query);
      }
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/comments',
        query: buildCommentListParams(query),
        fallback: '获取评论列表失败',
      );
      return HaloCommentPage.fromJson(
        data,
        requestedPage: query.page,
        requestedSize: query.size,
      );
    }, '获取评论列表失败');
  }

  Future<HaloCommentPage> _scanHiddenComments(CommentQuery query) async {
    final all = <HaloComment>[];
    var page = 1;
    var completed = false;
    while (page <= 100) {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/comments',
        query: buildCommentListParams(
          CommentQuery(
            keyword: query.keyword,
            status: CommentStatusFilter.all,
            page: page,
            size: 50,
          ),
        ),
        fallback: '获取评论列表失败',
      );
      final parsed = HaloCommentPage.fromJson(
        data,
        requestedPage: page,
        requestedSize: 50,
      );
      all.addAll(parsed.items);
      if (!parsed.hasNext || parsed.items.isEmpty) {
        completed = true;
        break;
      }
      page++;
    }
    if (!completed) {
      throw const HaloApiException('评论数量过多，无法完成“已隐藏”筛选，请先使用关键词缩小范围。');
    }
    final filtered = all
        .where((comment) => comment.hidden)
        .toList(growable: false);
    final start = (query.page - 1) * query.size;
    if (start >= filtered.length) {
      return HaloCommentPage(
        items: const [],
        total: filtered.length,
        page: query.page,
        size: query.size,
        hasNext: false,
      );
    }
    final end = math.min(start + query.size, filtered.length);
    return HaloCommentPage(
      items: filtered.sublist(start, end),
      total: filtered.length,
      page: query.page,
      size: query.size,
      hasNext: end < filtered.length,
    );
  }

  @override
  Future<HaloReplyPage> fetchReplies(
    String commentName, {
    int page = 1,
    int size = 50,
  }) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/replies',
        query: {
          'commentName': commentName,
          'page': page,
          'size': size,
          'sort': 'metadata.creationTimestamp,asc',
        },
        fallback: '获取回复列表失败',
      );
      return HaloReplyPage.fromJson(
        data,
        requestedPage: page,
        requestedSize: size,
      );
    }, '获取回复列表失败');
  }

  @override
  Future<HaloReply> createReply(
    String commentName, {
    required String raw,
    String? quoteReply,
  }) {
    return _guard(() async {
      final text = raw.trim();
      if (text.isEmpty) {
        throw const HaloApiException('回复内容不能为空');
      }
      final response = await _dio.post<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/comments/$commentName/reply',
        data: {
          'raw': text,
          'content': renderPlainTextHtml(text),
          'allowNotification': true,
          if (quoteReply != null && quoteReply.isNotEmpty)
            'quoteReply': quoteReply,
        },
      );
      final data = response.data;
      if (data is Map) {
        return HaloReply.fromListedJson(jsonMap(data));
      }
      throw const HaloApiException('回复已发送，但服务器返回了无法识别的数据');
    }, '发送回复失败');
  }

  Future<void> _updateContentFlags(
    String path, {
    bool? approved,
    bool? hidden,
  }) async {
    if (approved == null && hidden == null) return;
    final resource = await _getMap(path, fallback: '读取内容详情失败');
    final spec = Map<String, dynamic>.from(jsonMap(resource['spec']));
    if (approved != null) {
      spec['approved'] = approved;
      if (approved) {
        spec['approvedTime'] ??= DateTime.now().toUtc().toIso8601String();
      }
    }
    if (hidden != null) spec['hidden'] = hidden;
    final updated = Map<String, dynamic>.from(resource)..['spec'] = spec;
    await _dio.put<dynamic>(path, data: updated);
  }

  @override
  Future<void> updateCommentFlags(String name, {bool? approved, bool? hidden}) {
    return _guard(
      () => _updateContentFlags(
        '/apis/content.halo.run/v1alpha1/comments/$name',
        approved: approved,
        hidden: hidden,
      ),
      '更新评论状态失败',
    );
  }

  @override
  Future<void> deleteComment(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/content.halo.run/v1alpha1/comments/$name',
      );
    }, '删除评论失败');
  }

  @override
  Future<void> updateReplyFlags(String name, {bool? approved, bool? hidden}) {
    return _guard(
      () => _updateContentFlags(
        '/apis/content.halo.run/v1alpha1/replies/$name',
        approved: approved,
        hidden: hidden,
      ),
      '更新回复状态失败',
    );
  }

  @override
  Future<void> deleteReply(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/content.halo.run/v1alpha1/replies/$name',
      );
    }, '删除回复失败');
  }

  static Map<String, dynamic> buildAttachmentListParams(AttachmentQuery query) {
    final params = <String, dynamic>{
      'page': query.page,
      'size': query.size,
      'sort': query.sort.serverSort ?? 'metadata.creationTimestamp,desc',
    };
    final keyword = query.keyword.trim();
    if (keyword.isNotEmpty) params['keyword'] = keyword;
    if (query.ungroupedOnly && query.groupName == null) {
      params['ungrouped'] = true;
    }
    switch (query.type) {
      case AttachmentTypeFilter.image:
        params['accepts'] = 'image/*';
      case AttachmentTypeFilter.video:
        params['accepts'] = 'video/*';
      case AttachmentTypeFilter.audio:
        params['accepts'] = 'audio/*';
      case AttachmentTypeFilter.document:
        params['accepts'] = 'application/*';
      case AttachmentTypeFilter.all:
      case AttachmentTypeFilter.other:
        break;
    }
    return params;
  }

  @override
  Future<HaloAttachmentPage> fetchAttachments(AttachmentQuery query) {
    return _guard(() async {
      if (!query.requiresLocalScan) {
        final data = await _getMap(
          '/apis/api.console.halo.run/v1alpha1/attachments',
          query: buildAttachmentListParams(query),
          fallback: '获取附件列表失败',
        );
        return HaloAttachmentPage.fromJson(
          data,
          requestedPage: query.page,
          requestedSize: query.size,
        );
      }
      return _scanAttachments(query);
    }, '获取附件列表失败');
  }

  Future<HaloAttachmentPage> _scanAttachments(AttachmentQuery query) async {
    final base = query.toServerQuery(page: 1, size: 50);
    final all = <HaloAttachment>[];
    var page = 1;
    var completed = false;
    while (page <= 100) {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/attachments',
        query: buildAttachmentListParams(base.copyWith(page: page, size: 50)),
        fallback: '获取附件列表失败',
      );
      final parsed = HaloAttachmentPage.fromJson(
        data,
        requestedPage: page,
        requestedSize: 50,
      );
      all.addAll(parsed.items);
      if (!parsed.hasNext || parsed.items.isEmpty) {
        completed = true;
        break;
      }
      page++;
    }
    if (!completed) {
      throw const HaloApiException('附件数量过多，无法完成当前筛选，请先使用关键词缩小范围。');
    }
    final filtered = all
        .where((attachment) => _matchesAttachment(attachment, query))
        .toList(growable: false);
    final sorted = List<HaloAttachment>.from(filtered);
    _sortAttachments(sorted, query.sort);
    final start = (query.page - 1) * query.size;
    if (start >= sorted.length) {
      return HaloAttachmentPage(
        items: const [],
        total: sorted.length,
        page: query.page,
        size: query.size,
        hasNext: false,
      );
    }
    final end = math.min(start + query.size, sorted.length);
    return HaloAttachmentPage(
      items: sorted.sublist(start, end),
      total: sorted.length,
      page: query.page,
      size: query.size,
      hasNext: end < sorted.length,
    );
  }

  bool _matchesAttachment(HaloAttachment attachment, AttachmentQuery query) {
    if (query.policyName != null && attachment.policyName != query.policyName) {
      return false;
    }
    if (query.groupName != null && attachment.groupName != query.groupName) {
      return false;
    }
    if (query.ungroupedOnly &&
        attachment.groupName != null &&
        attachment.groupName!.isNotEmpty) {
      return false;
    }
    switch (query.type) {
      case AttachmentTypeFilter.all:
        return true;
      case AttachmentTypeFilter.image:
        return attachment.isImage;
      case AttachmentTypeFilter.video:
        return attachment.isVideo;
      case AttachmentTypeFilter.audio:
        return attachment.isAudio;
      case AttachmentTypeFilter.document:
        return attachment.isDocument;
      case AttachmentTypeFilter.other:
        return !attachment.isImage &&
            !attachment.isVideo &&
            !attachment.isAudio &&
            !attachment.isDocument;
    }
  }

  void _sortAttachments(List<HaloAttachment> items, AttachmentSort sort) {
    int byDate(HaloAttachment a, HaloAttachment b) {
      final left = a.createdAt;
      final right = b.createdAt;
      if (left == null && right == null) return 0;
      if (left == null) return 1;
      if (right == null) return -1;
      return left.compareTo(right);
    }

    int compare(HaloAttachment a, HaloAttachment b) {
      switch (sort) {
        case AttachmentSort.newest:
          return byDate(b, a);
        case AttachmentSort.oldest:
          return byDate(a, b);
        case AttachmentSort.largest:
          return b.size.compareTo(a.size);
        case AttachmentSort.smallest:
          return a.size.compareTo(b.size);
        case AttachmentSort.nameAsc:
          return a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
        case AttachmentSort.nameDesc:
          return b.displayName.toLowerCase().compareTo(
            a.displayName.toLowerCase(),
          );
      }
    }

    items.sort(compare);
  }

  @override
  Future<List<HaloAttachmentPolicy>> fetchStoragePolicies() {
    return _guard(() async {
      final items = await _fetchAllPages(
        '/apis/storage.halo.run/v1alpha1/policies',
      );
      return items
          .map(HaloAttachmentPolicy.fromJson)
          .where((policy) => policy.name.isNotEmpty)
          .toList(growable: false);
    }, '获取存储策略失败');
  }

  @override
  Future<List<HaloAttachmentGroup>> fetchAttachmentGroups() {
    return _guard(() async {
      final items = await _fetchAllPages(
        '/apis/storage.halo.run/v1alpha1/groups',
      );
      final groups = items
          .map(HaloAttachmentGroup.fromJson)
          .where((group) => group.name.isNotEmpty)
          .toList();
      groups.sort((a, b) {
        final left = a.createdAt;
        final right = b.createdAt;
        if (left != null && right != null) {
          final compared = left.compareTo(right);
          if (compared != 0) return compared;
        }
        return a.displayName.toLowerCase().compareTo(
          b.displayName.toLowerCase(),
        );
      });
      return groups;
    }, '获取附件分组失败');
  }

  @override
  Future<HaloAttachmentGroup> createAttachmentGroup(String displayName) {
    return _guard(() async {
      final name = displayName.trim();
      if (name.isEmpty) throw const HaloApiException('分组名称不能为空');
      final response = await _dio.post<dynamic>(
        '/apis/storage.halo.run/v1alpha1/groups',
        data: {
          'apiVersion': 'storage.halo.run/v1alpha1',
          'kind': 'Group',
          'metadata': {'generateName': 'attachment-group-'},
          'spec': {'displayName': name},
        },
      );
      final data = response.data;
      if (data is Map) return HaloAttachmentGroup.fromJson(jsonMap(data));
      throw const HaloApiException('分组已创建，但服务器返回了无法识别的数据');
    }, '新建附件分组失败');
  }

  @override
  Future<HaloAttachmentGroup> renameAttachmentGroup(
    String name,
    String displayName,
  ) {
    return _guard(() async {
      final nextName = displayName.trim();
      if (nextName.isEmpty) throw const HaloApiException('分组名称不能为空');
      final path = '/apis/storage.halo.run/v1alpha1/groups/$name';
      final data = await _getMap(path, fallback: '读取附件分组失败');
      final spec = Map<String, dynamic>.from(jsonMap(data['spec']));
      spec['displayName'] = nextName;
      final updated = Map<String, dynamic>.from(data)..['spec'] = spec;
      final response = await _dio.put<dynamic>(path, data: updated);
      final body = response.data;
      return HaloAttachmentGroup.fromJson(
        body is Map ? jsonMap(body) : updated,
      );
    }, '重命名附件分组失败');
  }

  @override
  Future<void> deleteAttachmentGroup(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/storage.halo.run/v1alpha1/groups/$name',
      );
    }, '删除附件分组失败');
  }

  @override
  Future<HaloAttachment> updateAttachment(
    String name, {
    String? displayName,
    String? groupName,
    bool clearGroup = false,
  }) {
    return _guard(() async {
      final path = '/apis/storage.halo.run/v1alpha1/attachments/$name';
      final data = await _getMap(path, fallback: '读取附件详情失败');
      final spec = Map<String, dynamic>.from(jsonMap(data['spec']));
      final trimmedName = displayName?.trim();
      if (trimmedName != null && trimmedName.isNotEmpty) {
        spec['displayName'] = trimmedName;
      }
      if (clearGroup) {
        spec.remove('groupName');
      } else if (groupName != null && groupName.isNotEmpty) {
        spec['groupName'] = groupName;
      }
      final updated = Map<String, dynamic>.from(data)..['spec'] = spec;
      final response = await _dio.put<dynamic>(path, data: updated);
      final body = response.data;
      return HaloAttachment.fromJson(body is Map ? jsonMap(body) : updated);
    }, '更新附件失败');
  }

  @override
  Future<void> deleteAttachment(String name) {
    return _guard(() async {
      await _dio.delete<dynamic>(
        '/apis/storage.halo.run/v1alpha1/attachments/$name',
      );
    }, '删除附件失败');
  }

  HaloAttachment? _parseAttachmentOrNull(Object? data) {
    if (data is Map) {
      final map = jsonMap(data);
      if (map.isEmpty) return null;
      final attachment = HaloAttachment.fromJson(map);
      return attachment.name.isEmpty ? null : attachment;
    }
    return null;
  }

  @override
  Future<HaloAttachment?> uploadAttachment({
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
    required String policyName,
    String? groupName,
    UploadProgressCallback? onProgress,
  }) {
    return _guard(() async {
      final file = MultipartFile.fromStream(
        () => stream,
        length,
        filename: fileName,
      );
      final form = FormData.fromMap({
        'file': file,
        'policyName': policyName,
        if (groupName != null && groupName.isNotEmpty) 'groupName': groupName,
      });
      final response = await _dio.post<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/attachments/upload',
        data: form,
        onSendProgress: onProgress,
        options: Options(
          sendTimeout: const Duration(minutes: 5),
          receiveTimeout: const Duration(minutes: 5),
        ),
      );
      return _parseAttachmentOrNull(response.data);
    }, '上传附件失败');
  }

  @override
  Future<HaloAttachment?> uploadAttachmentFromUrl({
    required String url,
    String? filename,
    required String policyName,
    String? groupName,
  }) {
    return _guard(() async {
      final target = url.trim();
      if (target.isEmpty) throw const HaloApiException('请输入远程文件链接');
      final response = await _dio.post<dynamic>(
        '/apis/api.console.halo.run/v1alpha1/attachments/-/upload-from-url',
        data: {
          'url': target,
          if (filename != null && filename.trim().isNotEmpty)
            'filename': filename.trim(),
          'policyName': policyName,
          if (groupName != null && groupName.isNotEmpty) 'groupName': groupName,
        },
        options: Options(receiveTimeout: const Duration(minutes: 2)),
      );
      return _parseAttachmentOrNull(response.data);
    }, 'URL 转存失败');
  }

  @override
  Future<HaloPostSettings> fetchPostSettings(String name) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/content.halo.run/v1alpha1/posts/$name',
        fallback: '读取文章设置失败',
      );
      return HaloPostSettings.fromSpec(jsonMap(data['spec']));
    }, '读取文章设置失败');
  }

  @override
  Future<HaloPostSettings> updatePostSettings(
    String name,
    HaloPostSettings settings,
  ) {
    return _guard(() async {
      final title = settings.title.trim();
      final slug = settings.slug.trim();
      if (title.isEmpty) throw const HaloApiException('文章标题不能为空');
      if (slug.isEmpty) throw const HaloApiException('文章别名不能为空');
      const visibleValues = {'PUBLIC', 'INTERNAL', 'PRIVATE'};
      if (!visibleValues.contains(settings.visible.toUpperCase())) {
        throw const HaloApiException('文章可见性设置无效');
      }
      final path = '/apis/content.halo.run/v1alpha1/posts/$name';
      final data = await _getMap(path, fallback: '读取文章失败');
      final updated = settings.applyToResource(data);
      final response = await _dio.put<dynamic>(path, data: updated);
      final body = response.data;
      final saved = body is Map ? jsonMap(body) : updated;
      return HaloPostSettings.fromSpec(jsonMap(saved['spec']));
    }, '保存文章设置失败');
  }

  static const _momentConsoleBase =
      '/apis/console.api.moment.halo.run/v1alpha1/moments';
  static const _momentCrdBase = '/apis/moment.halo.run/v1alpha1/moments';
  static const _linkCoreBase = '/apis/core.halo.run/v1alpha1/links';
  static const _linkAltBase = '/apis/api.link.halo.run/v1alpha1/links';
  static const _linkGroupCoreBase = '/apis/core.halo.run/v1alpha1/linkgroups';
  static const _linkGroupAltBase =
      '/apis/api.link.halo.run/v1alpha1/linkgroups';
  static const _linkApplicationConsoleBase =
      '/apis/console.api.link.halo.run/v1alpha1/linkapplications';

  Future<bool> _probePath(String path) async {
    try {
      await _dio.get<dynamic>(
        path,
        queryParameters: const {'page': 1, 'size': 1},
      );
      return true;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 404 || status == 405) return false;
      if (status == 403) return true;
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _getMapWithFallback(
    List<String> paths, {
    String fallback = '请求失败',
  }) async {
    DioException? lastError;
    for (final path in paths) {
      try {
        final response = await _dio.get<dynamic>(path);
        final data = response.data;
        if (data is Map) return jsonMap(data);
        throw HaloApiException('$fallback：服务器返回了无法识别的数据');
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) continue;
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
    throw HaloApiException(fallback);
  }

  Future<Map<String, dynamic>> _postWithFallback(
    List<String> paths,
    Map<String, dynamic> data,
  ) async {
    DioException? lastError;
    for (final path in paths) {
      try {
        final response = await _dio.post<dynamic>(path, data: data);
        final body = response.data;
        return body is Map ? jsonMap(body) : const <String, dynamic>{};
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) continue;
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
    throw const HaloApiException('请求失败');
  }

  Future<Map<String, dynamic>> _putWithFallback(
    List<String> paths,
    Map<String, dynamic> data,
  ) async {
    DioException? lastError;
    for (final path in paths) {
      try {
        final response = await _dio.put<dynamic>(path, data: data);
        final body = response.data;
        return body is Map ? jsonMap(body) : data;
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) continue;
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
    throw const HaloApiException('请求失败');
  }

  Future<void> _deleteWithFallback(List<String> paths) async {
    DioException? lastError;
    for (final path in paths) {
      try {
        await _dio.delete<dynamic>(path);
        return;
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) continue;
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
  }

  Future<List<Map<String, dynamic>>> _fetchAllPagesWithFallback(
    List<String> bases, {
    String fallback = '获取列表失败',
  }) async {
    const size = 100;
    DioException? lastError;
    for (final base in bases) {
      try {
        final items = <Map<String, dynamic>>[];
        for (var page = 1; page <= 100; page++) {
          final data = await _getMap(
            base,
            query: {'page': page, 'size': size},
            fallback: fallback,
          );
          final pageItems = jsonMapList(data['items']);
          items.addAll(pageItems);
          final total = jsonInt(data['total']);
          final explicitNext = data['hasNext'];
          final hasNext = explicitNext is bool
              ? explicitNext
              : total != null
              ? page * size < total
              : pageItems.length >= size;
          if (!hasNext || pageItems.isEmpty) break;
        }
        return items;
      } on DioException catch (error) {
        lastError = error;
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) continue;
        rethrow;
      }
    }
    if (lastError != null) throw lastError;
    throw HaloApiException(fallback);
  }

  @override
  Future<bool> probeMomentsPlugin() {
    return _guard(
      () => _probePath(_momentConsoleBase),
      '探测瞬间插件失败',
    );
  }

  @override
  Future<HaloMomentPage> fetchMoments(MomentQuery query) {
    return _guard(() async {
      final data = await _getMap(
        _momentConsoleBase,
        query: query.toQueryParameters(),
        fallback: '获取瞬间列表失败',
      );
      return HaloMomentPage.fromJson(
        data,
        requestedPage: query.page,
        requestedSize: query.size,
      );
    }, '获取瞬间列表失败');
  }

  @override
  Future<HaloMoment?> fetchMomentByName(String name) {
    return _guard(() async {
      try {
        final data = await _getMapWithFallback(
          [
            '$_momentCrdBase/$name',
            '$_momentConsoleBase/$name',
          ],
          fallback: '读取瞬间详情失败',
        );
        final parsed = HaloMoment.fromJson(data);
        return parsed.name.isEmpty ? null : parsed;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) return null;
        rethrow;
      }
    }, '读取瞬间详情失败');
  }

  @override
  Future<HaloMoment> createMoment(HaloMomentDraft draft) {
    return _guard(() async {
      final text = draft.rawText.trim();
      if (text.isEmpty && draft.media.isEmpty) {
        throw const HaloApiException('请输入瞬间内容或添加图片');
      }
      final body = await _postWithFallback(
        [_momentConsoleBase, _momentCrdBase],
        draft.toCreatePayload(),
      );
      final parsed = HaloMoment.fromJson(body);
      if (parsed.name.isEmpty) {
        throw const HaloApiException('瞬间已发布，但服务器返回了无法识别的数据');
      }
      return parsed;
    }, '发布瞬间失败');
  }

  @override
  Future<HaloMoment> updateMoment(String name, HaloMomentDraft draft) {
    return _guard(() async {
      final text = draft.rawText.trim();
      if (text.isEmpty && draft.media.isEmpty) {
        throw const HaloApiException('请输入瞬间内容或添加图片');
      }
      final resource = await _getMapWithFallback(
        ['$_momentCrdBase/$name', '$_momentConsoleBase/$name'],
        fallback: '读取瞬间详情失败',
      );
      final spec = Map<String, dynamic>.from(jsonMap(resource['spec']))
        ..addAll(draft.toSpec());
      final updated = Map<String, dynamic>.from(resource)..['spec'] = spec;
      final body = await _putWithFallback(
        ['$_momentConsoleBase/$name', '$_momentCrdBase/$name'],
        updated,
      );
      return HaloMoment.fromJson(body.isEmpty ? updated : body);
    }, '更新瞬间失败');
  }

  @override
  Future<void> deleteMoment(String name) {
    return _guard(
      () => _deleteWithFallback([
        '$_momentCrdBase/$name',
        '$_momentConsoleBase/$name',
      ]),
      '删除瞬间失败',
    );
  }

  @override
  Future<bool> probeLinksPlugin() {
    return _guard(() async {
      if (await _probePath(_linkCoreBase)) return true;
      try {
        return await _probePath(_linkAltBase);
      } on DioException {
        return false;
      }
    }, '探测友链插件失败');
  }

  @override
  Future<HaloLinkPage> fetchLinks(LinkQuery query) {
    return _guard(() async {
      final items = await _fetchAllPagesWithFallback(
        [_linkCoreBase, _linkAltBase],
        fallback: '获取友链列表失败',
      );
      final keyword = query.keyword.trim().toLowerCase();
      final group = query.groupName?.trim() ?? '';
      final filtered = items
          .map(HaloLink.fromJson)
          .where((link) => link.name.isNotEmpty)
          .where((link) {
            if (group.isNotEmpty && (link.groupName ?? '') != group) {
              return false;
            }
            if (keyword.isEmpty) return true;
            return link.displayName.toLowerCase().contains(keyword) ||
                link.url.toLowerCase().contains(keyword) ||
                link.description.toLowerCase().contains(keyword) ||
                link.hostLabel.toLowerCase().contains(keyword);
          })
          .toList()
        ..sort((a, b) {
          final priority = a.priority.compareTo(b.priority);
          if (priority != 0) return priority;
          return a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
        });
      final start = (query.page - 1) * query.size;
      if (start >= filtered.length) {
        return HaloLinkPage(
          items: const [],
          total: filtered.length,
          page: query.page,
          size: query.size,
          hasNext: false,
        );
      }
      final end = math.min(start + query.size, filtered.length);
      return HaloLinkPage(
        items: filtered.sublist(start, end),
        total: filtered.length,
        page: query.page,
        size: query.size,
        hasNext: end < filtered.length,
      );
    }, '获取友链列表失败');
  }

  @override
  Future<HaloLink?> fetchLinkByName(String name) {
    return _guard(() async {
      try {
        final data = await _getMapWithFallback(
          ['$_linkCoreBase/$name', '$_linkAltBase/$name'],
          fallback: '读取友链详情失败',
        );
        final parsed = HaloLink.fromJson(data);
        return parsed.name.isEmpty ? null : parsed;
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        if (status == 404 || status == 405) return null;
        rethrow;
      }
    }, '读取友链详情失败');
  }

  Map<String, dynamic> _mergeLinkSpec(
    Map<String, dynamic> resource,
    HaloLinkDraft draft,
  ) {
    final spec = Map<String, dynamic>.from(jsonMap(resource['spec']));
    spec.addAll(draft.toSpec());
    final group = draft.groupName?.trim() ?? '';
    if (group.isEmpty) {
      spec.remove('groupName');
    } else {
      spec['groupName'] = group;
    }
    return Map<String, dynamic>.from(resource)..['spec'] = spec;
  }

  @override
  Future<HaloLink> createLink(HaloLinkDraft draft) {
    return _guard(() async {
      if (draft.displayName.trim().isEmpty) {
        throw const HaloApiException('站点名称不能为空');
      }
      final urlError = HaloLinkDraft.validateUrl(draft.url);
      if (urlError != null) throw HaloApiException(urlError);
      final body = await _postWithFallback(
        [_linkCoreBase, _linkAltBase],
        draft.toCreatePayload(),
      );
      final parsed = HaloLink.fromJson(body);
      if (parsed.name.isEmpty) {
        throw const HaloApiException('友链已创建，但服务器返回了无法识别的数据');
      }
      return parsed;
    }, '新建友链失败');
  }

  @override
  Future<HaloLink> updateLink(String name, HaloLinkDraft draft) {
    return _guard(() async {
      if (draft.displayName.trim().isEmpty) {
        throw const HaloApiException('站点名称不能为空');
      }
      final urlError = HaloLinkDraft.validateUrl(draft.url);
      if (urlError != null) throw HaloApiException(urlError);
      final resource = await _getMapWithFallback(
        ['$_linkCoreBase/$name', '$_linkAltBase/$name'],
        fallback: '读取友链详情失败',
      );
      final updated = _mergeLinkSpec(resource, draft);
      final body = await _putWithFallback(
        ['$_linkCoreBase/$name', '$_linkAltBase/$name'],
        updated,
      );
      return HaloLink.fromJson(body.isEmpty ? updated : body);
    }, '更新友链失败');
  }

  @override
  Future<void> deleteLink(String name) {
    return _guard(
      () => _deleteWithFallback(['$_linkCoreBase/$name', '$_linkAltBase/$name']),
      '删除友链失败',
    );
  }

  @override
  Future<List<HaloLinkGroup>> fetchLinkGroups() {
    return _guard(() async {
      final items = await _fetchAllPagesWithFallback(
        [_linkGroupCoreBase, _linkGroupAltBase],
        fallback: '获取友链分组失败',
      );
      final groups = items
          .map(HaloLinkGroup.fromJson)
          .where((group) => group.name.isNotEmpty)
          .toList()
        ..sort((a, b) {
          final priority = a.priority.compareTo(b.priority);
          if (priority != 0) return priority;
          return a.displayName.toLowerCase().compareTo(
            b.displayName.toLowerCase(),
          );
        });
      return groups;
    }, '获取友链分组失败');
  }

  @override
  Future<HaloLinkGroup> createLinkGroup(
    String displayName, {
    int priority = 0,
  }) {
    return _guard(() async {
      final name = displayName.trim();
      if (name.isEmpty) throw const HaloApiException('分组名称不能为空');
      final body = await _postWithFallback(
        [_linkGroupCoreBase, _linkGroupAltBase],
        {
          'apiVersion': 'core.halo.run/v1alpha1',
          'kind': 'LinkGroup',
          'metadata': {'generateName': 'link-group-'},
          'spec': {'displayName': name, 'priority': priority},
        },
      );
      final parsed = HaloLinkGroup.fromJson(body);
      if (parsed.name.isEmpty) {
        throw const HaloApiException('分组已创建，但服务器返回了无法识别的数据');
      }
      return parsed;
    }, '新建友链分组失败');
  }

  @override
  Future<HaloLinkGroup> updateLinkGroup(
    String name, {
    required String displayName,
    int? priority,
  }) {
    return _guard(() async {
      final nextName = displayName.trim();
      if (nextName.isEmpty) throw const HaloApiException('分组名称不能为空');
      final resource = await _getMapWithFallback(
        ['$_linkGroupCoreBase/$name', '$_linkGroupAltBase/$name'],
        fallback: '读取友链分组失败',
      );
      final spec = Map<String, dynamic>.from(jsonMap(resource['spec']));
      spec['displayName'] = nextName;
      if (priority != null) spec['priority'] = priority;
      final updated = Map<String, dynamic>.from(resource)..['spec'] = spec;
      final body = await _putWithFallback(
        ['$_linkGroupCoreBase/$name', '$_linkGroupAltBase/$name'],
        updated,
      );
      return HaloLinkGroup.fromJson(body.isEmpty ? updated : body);
    }, '更新友链分组失败');
  }

  @override
  Future<void> deleteLinkGroup(String name) {
    return _guard(
      () => _deleteWithFallback([
        '$_linkGroupCoreBase/$name',
        '$_linkGroupAltBase/$name',
      ]),
      '删除友链分组失败',
    );
  }

  @override
  Future<HaloLinkApplicationPage> fetchLinkApplications({
    String status = 'PENDING',
    int page = 1,
    int size = 20,
  }) {
    return _guard(() async {
      final query = <String, dynamic>{
        'page': page,
        'size': size,
        if (status.trim().isNotEmpty) 'status': status.trim().toUpperCase(),
      };
      final data = await _getMap(
        _linkApplicationConsoleBase,
        query: query,
        fallback: '获取友链申请失败',
      );
      return HaloLinkApplicationPage.fromJson(
        data,
        requestedPage: page,
        requestedSize: size,
      );
    }, '获取友链申请失败');
  }

  @override
  Future<void> approveLinkApplication(String name) {
    return _guard(() async {
      await _dio.post<dynamic>(
        '$_linkApplicationConsoleBase/$name/approve',
        data: const <String, dynamic>{},
      );
    }, '通过友链申请失败');
  }

  @override
  Future<void> rejectLinkApplication(String name) {
    return _guard(() async {
      await _dio.post<dynamic>(
        '$_linkApplicationConsoleBase/$name/reject',
        data: const <String, dynamic>{},
      );
    }, '拒绝友链申请失败');
  }

  static HaloApiException mapDioException(
    DioException error, {
    required String fallback,
  }) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    String? detail;
    if (data is Map) {
      detail =
          jsonString(data['detail']) ??
          jsonString(data['title']) ??
          jsonString(data['message']);
    } else if (data is String) {
      final value = data.trim();
      if (value.isNotEmpty) {
        detail = value.length > 160 ? '${value.substring(0, 160)}…' : value;
      }
    }

    if (status != null) {
      final message = switch (status) {
        401 => '登录已过期，请重新登录',
        403 => '当前账号没有此操作权限',
        404 => '请求的内容不存在或已被删除',
        409 => '内容已在其他地方更新，请刷新后重试',
        >= 500 => 'Halo 服务暂时不可用，请稍后重试',
        _ => detail ?? '$fallback（状态码 $status）',
      };
      return HaloApiException(message, statusCode: status);
    }

    final message = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => '请求超时，请检查网络后重试',
      DioExceptionType.connectionError => '无法连接站点，请检查网络和站点地址',
      DioExceptionType.badCertificate => '站点证书校验失败',
      DioExceptionType.cancel => '请求已取消',
      _ => detail ?? fallback,
    };
    return HaloApiException(message);
  }
}
