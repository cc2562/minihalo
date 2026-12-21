import 'package:dio/dio.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import '../models/halo_post.dart';
import '../models/halo_session.dart';

class HaloApiException implements Exception {
  const HaloApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() =>
      statusCode != null ? '[$statusCode] $message' : message;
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

class HaloApiService {
  HaloApiService({required this.config})
    : _dio = Dio(
        BaseOptions(
          baseUrl: config.siteUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 20),
          headers: const {'Accept': 'application/json'},
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (config.authMode == HaloAuthMode.pat) {
            var token = config.pat?.trim() ?? '';
            if (token.toLowerCase().startsWith('bearer ')) {
              token = token.substring(7).trim();
            }
            if (token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          } else {
            final cookies = await CookieManager.instance().getCookies(
              url: WebUri(config.siteUrl),
            );
            if (cookies.isNotEmpty) {
              final cookieHeader = cookies
                  .map((c) => '${c.name}=${c.value}')
                  .join('; ');
              options.headers['Cookie'] = cookieHeader;

              final method = options.method.toUpperCase();
              if (method == 'POST' ||
                  method == 'PUT' ||
                  method == 'PATCH' ||
                  method == 'DELETE') {
                for (final cookie in cookies) {
                  if (cookie.name == 'XSRF-TOKEN') {
                    options.headers['X-XSRF-TOKEN'] = cookie.value;
                    break;
                  }
                }
              }
            }
          }
          handler.next(options);
        },
      ),
    );
  }

  final HaloSiteConfig config;
  final Dio _dio;

  static Future<HaloCookieStatus> inspectCookies(String siteUrl) async {
    final normalized = HaloSiteConfig.normalizeSiteUrl(siteUrl);
    if (normalized.isEmpty) {
      return const HaloCookieStatus(
        cookieNames: [],
        hasXsrfToken: false,
        hasSessionCookie: false,
      );
    }
    final cookies = await CookieManager.instance().getCookies(
      url: WebUri(normalized),
    );
    final names = cookies.map((c) => c.name).toList(growable: false);
    final hasXsrf = names.any((n) => n.toUpperCase() == 'XSRF-TOKEN');
    final hasSession = names.any(
      (n) =>
          n.toUpperCase().contains('SESSION') ||
          n.toLowerCase().contains('halo'),
    );
    return HaloCookieStatus(
      cookieNames: names,
      hasXsrfToken: hasXsrf,
      hasSessionCookie: hasSession,
    );
  }

  Future<HaloSiteConfig> fetchCurrentUser() async {
    final endpoints = <String>[
      '/apis/api.console.halo.run/v1alpha1/users/-',
      '/apis/uc.api.halo.run/v1alpha1/users/-',
    ];
    final errors = <String>[];

    for (final path in endpoints) {
      try {
        final response = await _dio.get<dynamic>(path);
        final rawData = response.data;
        if (rawData is! Map) {
          errors.add('$path 返回了非 JSON 对象 (${rawData.runtimeType})');
          continue;
        }
        final data = Map<String, dynamic>.from(rawData);
        final user = data['user'] is Map
            ? Map<String, dynamic>.from(data['user'] as Map)
            : data;
        final metadata = user['metadata'] is Map
            ? Map<String, dynamic>.from(user['metadata'] as Map)
            : const <String, dynamic>{};
        final spec = user['spec'] is Map
            ? Map<String, dynamic>.from(user['spec'] as Map)
            : const <String, dynamic>{};
        final rolesRaw = data['roles'];
        final roles = rolesRaw is List
            ? rolesRaw
                  .map((e) {
                    if (e is Map) {
                      final rMeta = e['metadata'];
                      if (rMeta is Map) {
                        return rMeta['name']?.toString() ?? '';
                      }
                    }
                    return e.toString();
                  })
                  .where((e) => e.isNotEmpty)
                  .toList(growable: false)
            : const <String>[];

        return config.copyWith(
          username: metadata['name']?.toString(),
          displayName: spec['displayName']?.toString(),
          avatar: spec['avatar']?.toString(),
          roles: roles,
        );
      } on DioException catch (e) {
        final mapped = _mapError(e, fallback: '获取当前用户信息失败');
        errors.add('$path -> $mapped');
        // 401 means invalid/expired token; no need to retry other user endpoints
        if (e.response?.statusCode == 401) {
          throw mapped;
        }
      }
    }

    throw HaloApiException(
      '获取当前用户信息失败：\n${errors.join('\n')}',
    );
  }

  Future<List<HaloPostSummary>> fetchPosts({
    int page = 1,
    int size = 30,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/apis/api.console.halo.run/v1alpha1/posts',
        queryParameters: {'page': page, 'size': size},
      );
      final items = response.data?['items'];
      if (items is! List) return const [];
      return items
          .whereType<Map>()
          .map(
            (item) => HaloPostSummary.fromListedPostJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((post) => post.name.isNotEmpty)
          .toList(growable: false);
    } on DioException catch (e) {
      throw _mapError(e, fallback: '获取文章列表失败');
    }
  }

  Future<HaloPostContent> fetchPostHeadContent(String postName) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/apis/api.console.halo.run/v1alpha1/posts/$postName/head-content',
      );
      return HaloPostContent.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw _mapError(e, fallback: '读取文章正文快照失败');
    }
  }

  Future<HaloPostSummary> createTestDraftPost({
    String? title,
    String? initialHtml,
  }) async {
    final now = DateTime.now();
    final slug = 'minihalo-proto-${now.millisecondsSinceEpoch}';
    final resolvedTitle =
        title ??
        'MiniHalo 原型测试 ${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final html =
        initialHtml ??
        '''
<h2>MiniHalo 混合编辑器原型测试</h2>
<p>这是一篇用于验证 Flutter 原生工具栏与 Halo 2.28.1 WebView Tiptap 编辑器联动的测试草稿。</p>
<blockquote><p>试试将光标移到这段引用中，观察底部原生工具栏是否自动高亮“引用”按钮。</p></blockquote>
<div class="dp-callout" data-dp-callout="true" data-color="#4a86e8" data-icon="info" data-title="Note" style="--dp-callout-color: #4a86e8;"><p>这是一个 Diaspora 提示框区块（<code>dpCallout</code>），可在移动端直接编辑正文与样式设置。</p></div>
<p>继续测试无序列表、加粗、斜体，以及通过底部“＋ 区块”插入更多第三方插件区块。</p>
''';

    try {
      final response = await _dio.post<Map<String, dynamic>>(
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
          'content': {
            'raw': html,
            'content': html,
            'rawType': 'HTML',
          },
        },
      );
      final data = response.data ?? const {};
      return HaloPostSummary.fromListedPostJson(data);
    } on DioException catch (e) {
      throw _mapError(e, fallback: '创建测试草稿失败');
    }
  }

  Future<HaloPostContent> saveDraftContent({
    required String postName,
    required String htmlContent,
    String? rawContent,
    String? rawType,
    String? snapshotName,
  }) async {
    try {
      final current = snapshotName == null
          ? await fetchPostHeadContent(postName)
          : null;
      final effectiveSnapshot = snapshotName ?? current?.snapshotName;
      final effectiveRawType = (rawType != null && rawType.isNotEmpty)
          ? rawType
          : (current?.rawType ?? 'HTML');

      final response = await _dio.put<Map<String, dynamic>>(
        '/apis/api.console.halo.run/v1alpha1/posts/$postName/content',
        data: {
          'raw': rawContent ?? htmlContent,
          'content': htmlContent,
          'rawType': effectiveRawType,
          if (effectiveSnapshot != null && effectiveSnapshot.isNotEmpty)
            'snapshotName': effectiveSnapshot,
        },
      );
      final data = response.data;
      if (data != null && data.isNotEmpty) {
        return HaloPostContent.fromJson(data);
      }
      return await fetchPostHeadContent(postName);
    } on DioException catch (e) {
      throw _mapError(e, fallback: '保存草稿回写 Halo 失败');
    }
  }

  HaloApiException _mapError(DioException e, {required String fallback}) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    String? detail;
    if (data is Map) {
      detail =
          data['detail']?.toString() ??
          data['title']?.toString() ??
          data['message']?.toString();
    } else if (data is String && data.trim().isNotEmpty) {
      detail = data.trim().length > 160
          ? '${data.trim().substring(0, 160)}…'
          : data.trim();
    }
    if (status == 401) {
      return HaloApiException(
        detail ?? '认证已失效或凭证无效（401），请检查令牌是否正确/过期。',
        statusCode: 401,
      );
    }
    if (status == 403) {
      return HaloApiException(
        detail ?? '权限不足或 CSRF 校验未通过（403），请确认 PAT 权限范围包含文章与用户接口。',
        statusCode: 403,
      );
    }
    final typeLabel = e.type.name;
    final msg = detail ?? e.message ?? fallback;
    return HaloApiException(
      status != null ? '$msg ($typeLabel)' : '$msg [$typeLabel]',
      statusCode: status,
    );
  }
}
