import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../widgets/segmented_list.dart';

class LinkEditResult {
  const LinkEditResult({required this.text, required this.href});

  final String text;

  /// Empty string means "remove the link".
  final String href;
}

Future<LinkEditResult?> showLinkEditorSheet(
  BuildContext context, {
  required String selectionText,
  required String currentHref,
}) {
  return showModalBottomSheet<LinkEditResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LinkEditorSheet(
      selectionText: selectionText,
      currentHref: currentHref,
    ),
  );
}

String normalizeLinkHref(String input) {
  var value = input.trim();
  if (value.isEmpty) return '';
  if (value.startsWith('//')) return 'https:$value';
  if (value.startsWith('/') || value.startsWith('#')) return value;
  final lower = value.toLowerCase();
  for (final scheme in ['http://', 'https://', 'mailto:', 'tel:']) {
    if (lower.startsWith(scheme)) return value;
  }
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(value)) {
    // Reject script/data and other unsafe schemes, keep the raw value so
    // validation can show a useful error instead of silently accepting it.
    return value;
  }
  value = value.replaceFirst(RegExp(r'^/+'), '');
  if (value.isEmpty) return '';
  return 'https://$value';
}

bool isValidLinkHref(String normalized) {
  if (normalized.isEmpty || RegExp(r'\s').hasMatch(normalized)) return false;
  if (normalized.startsWith('/') || normalized.startsWith('#')) return true;
  final uri = Uri.tryParse(normalized);
  if (uri == null) return false;
  switch (uri.scheme.toLowerCase()) {
    case 'http':
    case 'https':
      return uri.host.isNotEmpty && !uri.host.contains(' ');
    case 'mailto':
      return uri.path.isNotEmpty && uri.path.contains('@');
    case 'tel':
      return uri.path.replaceAll(RegExp(r'[^0-9+]'), '').isNotEmpty;
    default:
      return false;
  }
}

class _LinkEditorSheet extends StatefulWidget {
  const _LinkEditorSheet({
    required this.selectionText,
    required this.currentHref,
  });

  final String selectionText;
  final String currentHref;

  @override
  State<_LinkEditorSheet> createState() => _LinkEditorSheetState();
}

class _LinkEditorSheetState extends State<_LinkEditorSheet> {
  late final TextEditingController _textController;
  late final TextEditingController _hrefController;
  String? _error;

  bool get _hasSelection => widget.selectionText.isNotEmpty;
  bool get _hasExistingLink => widget.currentHref.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.selectionText);
    _hrefController = TextEditingController(text: widget.currentHref);
  }

  @override
  void dispose() {
    _textController.dispose();
    _hrefController.dispose();
    super.dispose();
  }

  void _submit() {
    final href = normalizeLinkHref(_hrefController.text);
    final text = _textController.text.trim();
    if (!isValidLinkHref(href)) {
      setState(() {
        _error = href.isEmpty ? '请输入链接地址' : '请输入有效的网址，例如 https://example.com';
      });
      return;
    }
    if (text.isEmpty && !_hasSelection && !_hasExistingLink) {
      setState(() => _error = '没有选中文字时，请填写要显示并添加链接的文字。');
      return;
    }
    Navigator.of(context).pop(LinkEditResult(text: text, href: href));
  }

  void _remove() {
    Navigator.of(context)
        .pop(LinkEditResult(text: _textController.text.trim(), href: ''));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _hasExistingLink ? '编辑链接' : '插入链接',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                _hasSelection
                    ? '修改文字会替换当前选中的内容；只改地址会保留原文字。'
                    : _hasExistingLink
                    ? '光标位于链接内，留空文字可只更新或移除链接地址。'
                    : '未选中文字时，请输入链接文字和地址。',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _textController,
                maxLines: 2,
                minLines: 1,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  labelText: '链接文字',
                  hintText: '例如：阅读全文',
                  helperText: _hasSelection
                      ? '默认使用当前选中的文字'
                      : _hasExistingLink
                      ? '留空则更新已有链接的地址'
                      : '未选中文字时必填',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _hrefController,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: '链接地址',
                  hintText: 'https://example.com',
                  prefixIcon: const Icon(Icons.link_rounded),
                  errorText: _error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_hasExistingLink) ...[
                    IconButton.outlined(
                      tooltip: '移除链接',
                      onPressed: _remove,
                      icon: Icon(Icons.link_off_rounded, color: colors.error),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: m3eButton(
                      label: '取消',
                      onPressed: () => Navigator.of(context).pop(),
                      style: M3EButtonStyle.outlined,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: m3eButton(
                      label: _hasExistingLink ? '保存链接' : '插入链接',
                      icon: Icons.check_rounded,
                      onPressed: _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
