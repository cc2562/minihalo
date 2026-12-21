import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/segmented_list.dart';

class AttachmentDetailSheet extends StatefulWidget {
  const AttachmentDetailSheet({
    super.key,
    required this.controller,
    required this.attachment,
    required this.session,
  });

  final AttachmentController controller;
  final HaloAttachment attachment;
  final HaloSession session;

  @override
  State<AttachmentDetailSheet> createState() => _AttachmentDetailSheetState();
}

class _AttachmentDetailSheetState extends State<AttachmentDetailSheet> {
  late HaloAttachment _attachment;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _attachment = widget.attachment;
  }

  String? get _fullUrl => widget.session.resolveAssetUrl(_attachment.permalink);

  String get _urlForCopy => _fullUrl ?? _attachment.permalink ?? '';

  IconData get _fileIcon {
    if (_attachment.isVideo) return Icons.videocam_outlined;
    if (_attachment.isAudio) return Icons.audiotrack_rounded;
    if (_attachment.mediaType.toLowerCase() == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (_attachment.isDocument) return Icons.description_outlined;
    return Icons.insert_drive_file_outlined;
  }

  Future<void> _copy(String value, String label) async {
    if (value.trim().isEmpty) {
      showAppSnack(context, '没有可复制的链接', isError: true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) showAppSnack(context, '$label已复制');
  }

  String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
  }

  String _markdownText() {
    final url = _urlForCopy;
    final name = _attachment.displayName.replaceAll(']', r'\]');
    return _attachment.isImage ? '![$name]($url)' : '[$name]($url)';
  }

  String _htmlText() {
    final url = _escapeHtml(_urlForCopy);
    final name = _escapeHtml(_attachment.displayName);
    return _attachment.isImage
        ? '<img src="$url" alt="$name">'
        : '<a href="$url">$name</a>';
  }

  Future<void> _openExternal() async {
    final uri = Uri.tryParse(_fullUrl ?? '');
    if (uri == null || _fullUrl == null) {
      showAppSnack(context, '该附件没有可访问的永久链接', isError: true);
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showAppSnack(context, '无法打开链接，请检查是否已安装浏览器。', isError: true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, '无法打开链接，请检查是否已安装浏览器。', isError: true);
      }
    }
  }

  void _openFullscreen() {
    final url = _fullUrl;
    if (url == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FullscreenImagePreview(
          url: url,
          siteUrl: widget.session.siteUrl,
          title: _attachment.displayName,
        ),
      ),
    );
  }

  Future<void> _rename() async {
    if (_busy) return;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: _attachment.displayName),
    );
    if (name == null || name == _attachment.displayName || !mounted) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.renameAttachment(
        _attachment,
        name,
      );
      if (!mounted) return;
      setState(() => _attachment = _mergeUpdated(updated));
      showAppSnack(context, '附件名称已更新');
    } catch (e) {
      if (mounted) showAppSnack(context, '重命名失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _moveGroup() async {
    if (_busy) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        final groups = widget.controller.groups;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    '移动到分组',
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: const Icon(Icons.folder_off_outlined),
                  title: const Text('未分组'),
                  trailing:
                      _attachment.groupName == null ||
                          _attachment.groupName!.isEmpty
                      ? Icon(Icons.check_circle_rounded, color: colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(''),
                ),
                for (final group in groups)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(group.displayName),
                    trailing: _attachment.groupName == group.name
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: colors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(group.name),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    final nextGroup = choice.isEmpty ? null : choice;
    if (nextGroup ==
        (_attachment.groupName?.isEmpty == true
            ? null
            : _attachment.groupName)) {
      return;
    }
    setState(() => _busy = true);
    try {
      final updated = await widget.controller.moveAttachment(
        _attachment,
        nextGroup,
      );
      if (!mounted) return;
      setState(() => _attachment = _mergeUpdated(updated));
      showAppSnack(
        context,
        nextGroup == null
            ? '已移动到未分组'
            : '已移动到“${widget.controller.groupDisplayName(nextGroup)}”',
      );
    } catch (e) {
      if (mounted) showAppSnack(context, '移动分组失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  HaloAttachment _mergeUpdated(HaloAttachment updated) {
    return updated.copyWith(
      displayName: updated.displayName.isEmpty
          ? _attachment.displayName
          : updated.displayName,
      groupName: updated.groupName,
      permalink: updated.permalink ?? _attachment.permalink,
      thumbnails: updated.thumbnails.isEmpty
          ? _attachment.thumbnails
          : updated.thumbnails,
    );
  }

  Future<void> _delete() async {
    if (_busy) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除附件“${_attachment.displayName}”？',
      message: '删除后无法恢复。已引用该附件链接的文章图片或文件可能会失效。',
      confirmLabel: '删除附件',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.controller.deleteAttachment(_attachment);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '删除失败：$e', isError: true);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available =
        media.size.height - media.viewInsets.bottom - media.padding.top - 24;
    final sheetHeight = media.size.height * 0.9 < available
        ? media.size.height * 0.9
        : available.clamp(300.0, double.infinity);
    final colors = Theme.of(context).colorScheme;
    final fullUrl = _fullUrl;
    final imageUrl = widget.session.resolveAssetUrl(
      _attachment.permalink ?? _attachment.bestThumbnail,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '附件详情',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (_busy)
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                  children: [
                    if (_attachment.isImage && imageUrl != null)
                      Stack(
                        children: [
                          GestureDetector(
                            onTap: _openFullscreen,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: double.infinity,
                                height: 230,
                                color: colors.surfaceContainerLow,
                                child: HaloImage(
                                  url: imageUrl,
                                  siteUrl: widget.session.siteUrl,
                                  width: double.infinity,
                                  height: 230,
                                  fit: BoxFit.contain,
                                  borderRadius: BorderRadius.zero,
                                  fallbackIcon: Icons.broken_image_outlined,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.58),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.zoom_out_map_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    '点击全屏预览',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      Container(
                        height: 150,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _fileIcon,
                              size: 48,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${_attachment.extension} · ${_attachment.typeLabel}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (fullUrl != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: m3eButton(
                          label: '在浏览器打开',
                          icon: Icons.open_in_new_rounded,
                          style: M3EButtonStyle.tonal,
                          onPressed: _busy ? null : _openExternal,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Container(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        children: [
                          _MetaRow(
                            label: '显示名称',
                            value: _attachment.displayName,
                            trailing: IconButton(
                              tooltip: '重命名',
                              onPressed: _busy ? null : _rename,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                          ),
                          _MetaRow(
                            label: 'MIME 类型',
                            value: _attachment.mediaType,
                          ),
                          _MetaRow(
                            label: '文件大小',
                            value: formatFileSize(_attachment.size),
                          ),
                          _MetaRow(
                            label: '所属分组',
                            value: widget.controller.groupDisplayName(
                              _attachment.groupName,
                            ),
                            trailing: TextButton(
                              onPressed: _busy ? null : _moveGroup,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('移动分组'),
                            ),
                          ),
                          _MetaRow(
                            label: '存储策略',
                            value: widget.controller.policyDisplayName(
                              _attachment.policyName,
                            ),
                          ),
                          _MetaRow(
                            label: '上传时间',
                            value: formatRelativeTime(_attachment.createdAt),
                          ),
                          _MetaRow(
                            label: '永久链接',
                            value: _attachment.permalink?.isNotEmpty == true
                                ? _attachment.permalink!
                                : '未生成链接',
                            maxLines: 3,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '复制快捷按钮',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.link_rounded, size: 16),
                          label: const Text('复制直链'),
                          onPressed: _urlForCopy.isEmpty
                              ? null
                              : () => _copy(_urlForCopy, '直链'),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.code_rounded, size: 16),
                          label: const Text('复制 Markdown'),
                          onPressed: _urlForCopy.isEmpty
                              ? null
                              : () => _copy(_markdownText(), 'Markdown'),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.html_rounded, size: 16),
                          label: const Text('复制 HTML'),
                          onPressed: _urlForCopy.isEmpty
                              ? null
                              : () => _copy(_htmlText(), 'HTML'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _delete,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                        side: BorderSide(
                          color: colors.error.withValues(alpha: 0.55),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 19),
                      label: const Text('删除附件'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    this.trailing,
    this.maxLines = 2,
  });

  final String label;
  final String value;
  final Widget? trailing;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});

  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = '请输入显示名称');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('重命名附件'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 120,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: '显示名称',
          counterText: '',
          errorText: _error,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('保存')),
      ],
    );
  }
}

class _FullscreenImagePreview extends StatelessWidget {
  const _FullscreenImagePreview({
    required this.url,
    required this.siteUrl,
    required this.title,
  });

  final String url;
  final String siteUrl;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15),
        ),
      ),
      body: SafeArea(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 5,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: HaloImage(
                  url: url,
                  siteUrl: siteUrl,
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  fit: BoxFit.contain,
                  borderRadius: BorderRadius.zero,
                  fallbackIcon: Icons.broken_image_outlined,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
