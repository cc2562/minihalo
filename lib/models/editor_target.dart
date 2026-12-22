enum EditorTargetType {
  post(
    label: '文章',
    singularLabel: '文章',
    segment: 'posts',
    editorSegment: 'posts',
    previewSegment: 'posts',
  ),
  singlePage(
    label: '单页面',
    singularLabel: '页面',
    segment: 'singlepages',
    editorSegment: 'single-pages',
    previewSegment: 'singlepages',
  );

  const EditorTargetType({
    required this.label,
    required this.singularLabel,
    required this.segment,
    required this.editorSegment,
    required this.previewSegment,
  });

  final String label;
  final String singularLabel;
  final String segment;
  final String editorSegment;
  final String previewSegment;

  bool get isPost => this == EditorTargetType.post;

  String editorUrl(String siteUrl, String name) =>
      '$siteUrl/console/$editorSegment/editor?name=${Uri.encodeComponent(name)}';

  String previewUrl(String siteUrl, String name) =>
      '$siteUrl/preview/$previewSegment/${Uri.encodeComponent(name)}';

  String get editorPathSegment => '/$editorSegment/editor';

  String get previewActionLabel => isPost ? '预览文章' : '预览页面';

  String get settingsTooltip => isPost ? '文章设置' : '页面设置';

  String get publishActionLabel => isPost ? '发布文章' : '发布页面';
}
