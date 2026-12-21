import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';

Future<void> showAttachmentGroupSheet(
  BuildContext context, {
  required AttachmentController controller,
}) {
  final height = MediaQuery.sizeOf(context).height * 0.72;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SizedBox(
      height: height,
      child: AttachmentGroupSheet(controller: controller),
    ),
  );
}

class AttachmentGroupSheet extends StatefulWidget {
  const AttachmentGroupSheet({super.key, required this.controller});

  final AttachmentController controller;

  @override
  State<AttachmentGroupSheet> createState() => _AttachmentGroupSheetState();
}

class _AttachmentGroupSheetState extends State<AttachmentGroupSheet> {
  final Set<String> _busyNames = <String>{};
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.groups.isEmpty) {
        widget.controller.loadMetadata();
      }
    });
  }

  Future<void> _create() async {
    if (_creating) return;
    final name = await _promptGroupName(context, title: '新建附件分组');
    if (name == null || !mounted) return;
    setState(() => _creating = true);
    try {
      await widget.controller.createGroup(name);
      if (mounted) showAppSnack(context, '分组“$name”已创建');
    } catch (e) {
      if (mounted) showAppSnack(context, '创建分组失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _rename(HaloAttachmentGroup group) async {
    if (_busyNames.contains(group.name)) return;
    final name = await _promptGroupName(
      context,
      title: '重命名附件分组',
      initial: group.displayName,
    );
    if (name == null || name == group.displayName || !mounted) return;
    setState(() => _busyNames.add(group.name));
    try {
      await widget.controller.renameGroup(group, name);
      if (mounted) showAppSnack(context, '分组已重命名');
    } catch (e) {
      if (mounted) showAppSnack(context, '重命名失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyNames.remove(group.name));
    }
  }

  Future<void> _delete(HaloAttachmentGroup group) async {
    if (_busyNames.contains(group.name)) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除分组“${group.displayName}”？',
      message: '分组删除后，组内附件通常会回到未分组状态，附件本身不会被删除。',
      confirmLabel: '删除分组',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyNames.add(group.name));
    try {
      await widget.controller.deleteGroup(group);
      if (mounted) showAppSnack(context, '分组已删除');
    } catch (e) {
      if (mounted) showAppSnack(context, '删除分组失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyNames.remove(group.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final groups = controller.groups;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '附件分组',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '分组仅用于逻辑归档，不会改变附件存储位置',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _creating ? null : _create,
                      icon: _creating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.create_new_folder_outlined,
                              size: 18,
                            ),
                      label: const Text('新建'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: controller.metadataLoading && groups.isEmpty
                    ? const AppLoadingView(message: '正在加载分组…')
                    : controller.groupError != null && groups.isEmpty
                    ? AppErrorView(
                        title: '分组加载失败',
                        message: controller.groupError!,
                        onRetry: controller.retryMetadata,
                        compact: true,
                      )
                    : groups.isEmpty
                    ? const AppEmptyView(
                        icon: Icons.folder_open_rounded,
                        title: '还没有附件分组',
                        message: '创建分组后，可以按用途整理文章插图、封面和文件。',
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        child: SegmentedList(
                          itemCount: groups.length,
                          itemBuilder: (context, index) {
                            final group = groups[index];
                            final busy = _busyNames.contains(group.name);
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(13, 10, 6, 10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: colors.secondaryContainer,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    child: Icon(
                                      Icons.folder_outlined,
                                      size: 20,
                                      color: colors.onSecondaryContainer,
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      group.displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (busy)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  else ...[
                                    IconButton(
                                      tooltip: '重命名分组',
                                      onPressed: () => _rename(group),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 19,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '删除分组',
                                      onPressed: () => _delete(group),
                                      icon: Icon(
                                        Icons.delete_outline_rounded,
                                        size: 20,
                                        color: colors.error,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<String?> _promptGroupName(
  BuildContext context, {
  required String title,
  String? initial,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _GroupNameDialog(title: title, initial: initial),
  );
}

class _GroupNameDialog extends StatefulWidget {
  const _GroupNameDialog({required this.title, this.initial});

  final String title;
  final String? initial;

  @override
  State<_GroupNameDialog> createState() => _GroupNameDialogState();
}

class _GroupNameDialogState extends State<_GroupNameDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = '请输入分组名称');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: '分组名称',
          hintText: '例如：文章插图',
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
