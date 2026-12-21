import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/features/browser/in_app_browser_screen.dart';
import 'package:minihalo/models/halo_session.dart';

void main() {
  test('内建浏览器地址规范化支持绝对/相对/裸域名并拒绝非网页协议', () {
    expect(
      normalizeBrowserUrl('https://example.com/archives/1'),
      'https://example.com/archives/1',
    );
    expect(
      normalizeBrowserUrl('/archives/1', baseUrl: 'https://example.com'),
      'https://example.com/archives/1',
    );
    expect(
      normalizeBrowserUrl('#comments', baseUrl: 'https://example.com/post'),
      'https://example.com/post#comments',
    );
    expect(normalizeBrowserUrl('example.com/path'), 'https://example.com/path');
    expect(
      normalizeBrowserUrl('//cdn.example.com/a'),
      'https://cdn.example.com/a',
    );

    expect(normalizeBrowserUrl('mailto:hi@example.com'), isNull);
    expect(normalizeBrowserUrl('tel:+8613800000000'), isNull);
    expect(normalizeBrowserUrl('javascript:alert(1)'), isNull);
    expect(normalizeBrowserUrl('intent://scan'), isNull);
    expect(normalizeBrowserUrl(''), isNull);
  });

  test('文章预览使用编辑器同款站内预览地址，而不是公开 permalink', () {
    const session = HaloSession(siteUrl: 'https://example.com');
    expect(
      session.postPreviewUrl('post-1'),
      'https://example.com/preview/posts/post-1',
    );
    expect(
      session.postPreviewUrl('草稿 1'),
      'https://example.com/preview/posts/%E8%8D%89%E7%A8%BF%201',
    );
  });

  test('界面不再使用外部浏览器调用，旧加载指示器已替换为 M3E 组件', () {
    final dartFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in dartFiles) {
      final source = file.readAsStringSync();
      expect(source.contains('launchUrl('), isFalse, reason: file.path);
      expect(source.contains('url_launcher'), isFalse, reason: file.path);
      if (!file.path.endsWith('state_views.dart')) {
        expect(
          source.contains('CircularProgressIndicator'),
          isFalse,
          reason: file.path,
        );
        expect(
          source.contains('LinearProgressIndicator'),
          isFalse,
          reason: file.path,
        );
      }
    }
  });
}
