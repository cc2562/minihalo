import 'dart:async';

import 'package:dio/dio.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import '../models/halo_comment_summary.dart';
import '../models/halo_post.dart';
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
      return config.copyWith(
        username: jsonString(metadata['name']),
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
  Future<List<HaloCommentSummary>> fetchRecentComments({int size = 5}) {
    return _guard(() async {
      final data = await _getMap(
        '/apis/api.console.halo.run/v1alpha1/comments',
        query: {'page': 1, 'size': size},
        fallback: '获取近期评论失败',
      );
      return jsonMapList(data['items'])
          .map(HaloCommentSummary.fromJson)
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
        409 => '文章已在其他地方更新，请刷新后重试',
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
