import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/link_list_controller.dart';
import '../../../models/halo_link.dart';
import '../../../models/halo_session.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/m3e_dropdown_field.dart';
import '../../../widgets/state_views.dart';
import '../../attachments/widgets/attachment_picker_sheet.dart';

Future<bool?> showLinkFormSheet(
  BuildContext context, {
  required LinkListController controller,
  required HaloSession session,
  HaloLink? link,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.92,
          child: LinkFormSheet(
            controller: controller,
            session: session,
            link: link,
          ),
        ),
      );
    },
  );
}

class LinkFormSheet extends StatefulWidget {
  const LinkFormSheet({
    super.key,
    required this.controller,
    required this.session,
    this.link,
  });

  final LinkListController controller;
  final HaloSession session;
  final HaloLink? link;

  @override
  State<LinkFormSheet> createState() => _LinkFormSheetState();
}

class _LinkFormSheetState extends State<LinkFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;
  late final TextEditingController _logoController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priorityController;
  late String _groupName;
  bool _saving = false;
  bool _pickingLogo = false;
  String? _error;

  bool get _isEditing => widget.link != null;

  @override
  void initState() {
    super.initState();
    final link = widget.link;
    _nameController = TextEditingController(text: link?.displayName ?? '');
    _urlController = TextEditingController(text: link?.url ?? '');
    _logoController = TextEditingController(text: link?.logo ?? '');
    _descriptionController = TextEditingController(
      text: link?.description ?? '',
    );
    _priorityController = TextEditingController(
      text: '${link?.priority ?? 0}',
    );
    _groupName = link?.groupName ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _logoController.dispose();
    _descriptionController.dispose();
    _priorityController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    if (_pickingLogo || _saving) return;
    setState(() => _pickingLogo = true);
    try {
      final picked = await showAttachmentPickerSheet(
        context,
        api: widget.controller.api,
        session: widget.session,
        multiSelect: false,
        accepts: 'image/*',
        title: '选择友链 Logo',
      );
      if (picked == null || picked.isEmpty || !mounted) return;
      final attachment = picked.first;
      final raw = attachment.permalink ?? attachment.bestThumbnail ?? '';
      final resolved = widget.session.resolveAssetUrl(raw) ?? raw.trim();
      if (resolved.isEmpty) {
        showAppSnack(context, '所选图片缺少可访问的链接', isError: true);
        return;
      }
      setState(() {
        _logoController.text = resolved;
        _error = null;
      });
    } finally {
      if (mounted) setState(() => _pickingLogo = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final url = _urlController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入站点名称');
      return;
    }
    final urlError = HaloLinkDraft.validateUrl(url);
    if (urlError != null) {
      setState(() => _error = urlError);
      return;
    }
    final rawPriority = _priorityController.text.trim();
    final priority = rawPriority.isEmpty ? 0 : int.tryParse(rawPriority);
    if (priority == null) {
      setState(() => _error = '排序权重必须是整数');
      return;
    }
    final draft = HaloLinkDraft(
      displayName: name,
      url: url,
      logo: _logoController.text.trim(),
      description: _descriptionController.text.trim(),
      priority: priority,
      groupName: _groupName.isEmpty ? null : _groupName,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isEditing) {
        await widget.controller.updateLink(widget.link!, draft);
      } else {
        await widget.controller.createLink(draft);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '保存失败：$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final groups = widget.controller.groups;
    final logoValue = _logoController.text.trim();
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isEditing ? '编辑友链' : '添加友链',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '对方的 Logo、简介与分组会展示在友链页面',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              keyboardDismissBehavior:
                  ScrollViewKeyboardDismissBehavior.onDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: logoValue.isEmpty
                            ? Container(
                                width: 56,
                                height: 56,
                                color: colors.secondaryContainer,
                                child: Icon(
                                  Icons.link_rounded,
                                  color: colors.onSecondaryContainer,
                                ),
                              )
                            : HaloImage(
                                url:
                                    widget.session.resolveAssetUrl(logoValue) ??
                                    logoValue,
                                siteUrl: widget.session.siteUrl,
                                width: 56,
                                height: 56,
                                borderRadius: BorderRadius.zero,
                                fallbackIcon: Icons.image_outlined,
                              ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          logoValue.isEmpty
                              ? '还没有设置 Logo，可从附件库选择一张图片'
                              : 'Logo 预览已更新',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _nameController,
                    enabled: !_saving,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: '站点名称',
                      hintText: '例如：Halo 官方博客',
                      prefixIcon: const Icon(Icons.title_rounded),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _urlController,
                    enabled: !_saving,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(
                      labelText: '站点链接',
                      hintText: 'https://example.com',
                      prefixIcon: const Icon(Icons.public_rounded),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _logoController,
                    enabled: !_saving,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Logo 图片地址',
                      hintText: '粘贴图片链接或从附件库选择',
                      prefixIcon: const Icon(Icons.image_outlined),
                      suffixIcon: _logoController.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清空 Logo',
                              onPressed: _saving
                                  ? null
                                  : () => setState(
                                      () => _logoController.clear(),
                                    ),
                              icon: const Icon(Icons.close_rounded),
                            ),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _pickingLogo || _saving ? null : _pickLogo,
                      icon: _pickingLogo
                          ? const AppInlineLoader(size: 16)
                          : const Icon(Icons.perm_media_outlined, size: 18),
                      label: const Text('从附件库选择 Logo'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _descriptionController,
                    enabled: !_saving,
                    minLines: 2,
                    maxLines: 4,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      labelText: '一句话简介',
                      hintText: '介绍一下这个站点',
                      prefixIcon: const Icon(Icons.notes_rounded),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  M3EDropdownField<String>(
                    label: '所属分组',
                    value: _groupName,
                    enabled: !_saving,
                    hintText: '未分组',
                    prefixIcon: const Icon(Icons.folder_outlined, size: 20),
                    options: [
                      const M3EDropdownOption(value: '', label: '未分组'),
                      for (final group in groups)
                        M3EDropdownOption(
                          value: group.name,
                          label: group.displayName,
                        ),
                    ],
                    onChanged: (value) => setState(() => _groupName = value),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _priorityController,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
                    ],
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() => _error = null),
                    onSubmitted: (_) => _save(),
                    decoration: InputDecoration(
                      labelText: '排序权重',
                      helperText: '数值越小越靠前，默认 0',
                      prefixIcon: const Icon(Icons.sort_rounded),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: colors.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: colors.onErrorContainer,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: M3EButton(
                onPressed: _saving ? null : _save,
                label: Text(
                  _saving
                      ? '正在保存…'
                      : _isEditing
                      ? '保存修改'
                      : '添加友链',
                ),
                icon: _saving
                    ? const AppInlineLoader(size: 18)
                    : const Icon(Icons.check_rounded, size: 18),
                style: M3EButtonStyle.filled,
                size: M3EButtonSize.md,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
