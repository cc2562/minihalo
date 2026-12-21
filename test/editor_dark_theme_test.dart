import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/features/editor/editor_theme.dart';

void main() {
  test('编辑器启动脚本在深色与浅色下都同步 Halo 的 data-theme', () {
    final dark = buildEditorThemeBootstrapScript(dark: true);
    expect(dark, contains('setAttribute("data-theme", "dark")'));
    expect(dark, contains('colorScheme = "dark"'));
    expect(dark, contains('"minihalo-dark"'));
    expect(dark, contains('"minihalo-stripped"'));

    final light = buildEditorThemeBootstrapScript(dark: false);
    expect(light, contains('setAttribute("data-theme", "light")'));
    expect(light, contains('colorScheme = "light"'));
    expect(light, isNot(contains('minihalo-dark')));
  });

  test('桥接与去壳样式使用 Halo 2.28 的 data-theme 并覆盖编辑主画布', () {
    final script = File('assets/js/halo_editor_bridge.js').readAsStringSync();
    final css = File('assets/css/halo_editor_mobile.css').readAsStringSync();

    expect(script, contains('html.dataset.theme = theme'));
    expect(
      css,
      contains(
        'html.minihalo-stripped:is([data-theme="dark"], .minihalo-dark)',
      ),
    );
    expect(css, contains('.editor-main,'));
    expect(css, contains('.editor-main-content,'));
    expect(css, contains('.dp-pw-editor'));
  });
}
