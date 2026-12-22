import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/link_list_controller.dart';
import '../../../models/halo_link.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';

Future<void> showLinkGroupSheet(
  BuildContext context, {
  required LinkListController controller,
}) {
  final height = MediaQuery.sizeOf(context).height * 0.72;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SizedBox(
      height: height,
      child: LinkGroupSheet(controller: controller),
    ),
  );
}

class LinkGroupSheet extends StatefulWidget {
  const LinkGroupSheet({super.key, required this.controller});

  final LinkListController controller;

  @override
  State<LinkGroupSheet> createState() => _LinkGroupSheetState();
}

class _LinkGroupSheetState extends State<LinkGroupSheet> {
  final Set<String> _busyNames = <String>{};
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.groups.isEmpty) {
        widget.controller.loadGroups();
      }
    });
  }

  Future<void> _create() async {
    if (_creating) return;
    final result = await showDialog<({String displayName, int priority})>(
      context: context,
      builder: (_) => const _LinkGroupDialog(title: '新建友链分组'),
    );
    if (result == null || !mounted) return;
    setState(() => _creating = true);
    try {
      await widget.controller.createGroup(
        result.displayName,
        priority: result.priority,
      );
      if (mounted) showAppSnack(context, '分组“${result.displayName}”已创建');
    } catch (e) {
      if (mounted) showAppSnack(context, '创建分组失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _edit(HaloLinkGroup group) async {
    if (_busyNames.contains(group.name)) return;
    final result = await showDialog<({String displayName, int priority})>(
      context: context,
      builder: (_) => _LinkGroupDialog(
        title: '编辑友链分组',
        initialName: group.displayName,
        initialPriority: group.priority,
      ),
    );
    if (result == null || !mounted) return;
    if (result.displayName == group.displayName &&
        result.priority == group.priority) {
      return;
    }
    setState(() => _busyNames.add(group.name));
    try {
      await widget.controller.updateGroup(
        group,
        displayName: result.displayName,
        priority: result.priority,
      );
      if (mounted) showAppSnack(context, '分组已更新');
    } catch (e) {
      if (mounted) showAppSnack(context, '更新分组失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _busyNames.remove(group.name));
    }
  }

  Future<void> _delete(HaloLinkGroup group) async {
    if (_busyNames.contains(group.name)) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除分组“${group.displayName}”？',
      message: '删除分组后，组内友链会保留并回到未分组状态。',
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
                            '友链分组',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '排序权重越小越靠前，可在分组筛选中快速切换',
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
                          ? const AppInlineLoader(size: 16)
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
                    ? const AppLoadingView(message: '正在加载友链分组…')
                    : controller.groupError != null && groups.isEmpty
                    ? AppErrorView(
                        title: '分组加载失败',
                        message: controller.groupError!,
                        onRetry: controller.loadGroups,
                        compact: true,
                      )
                    : groups.isEmpty
                    ? const AppEmptyView(
                        icon: Icons.folder_open_rounded,
                        title: '还没有友链分组',
                        message: '按主题建一个分组，让友链页面更清晰。',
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
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          group.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '权重 ${group.priority}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (busy)
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: AppInlineLoader(size: 17),
                                    )
                                  else ...[
                                    IconButton(
                                      tooltip: '编辑分组',
                                      onPressed: () => _edit(group),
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

class _LinkGroupDialog extends StatefulWidget {
  const _LinkGroupDialog({
    required this.title,
    this.initialName = '',
    this.initialPriority = 0,
  });

  final String title;
  final String initialName;
  final int initialPriority;

  @override
  State<_LinkGroupDialog> createState() => _LinkGroupDialogState();
}

class _LinkGroupDialogState extends State<_LinkGroupDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _priorityController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _priorityController = TextEditingController(
      text: '${widget.initialPriority}',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priorityController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请输入分组名称');
      return;
    }
    final rawPriority = _priorityController.text.trim();
    final priority = rawPriority.isEmpty ? 0 : int.tryParse(rawPriority);
    if (priority == null) {
      setState(() => _error = '排序权重必须是整数');
      return;
    }
    Navigator.of(context).pop((displayName: name, priority: priority));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Icon(Icons.folder_outlined, color: colors.primary),
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _nameController,
            autofocus: true,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: '分组名称',
              hintText: '例如：朋友、推荐站点',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _priorityController,
            keyboardType: const TextInputType.numberWithOptions(signed: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^-?\d*')),
            ],
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: '排序权重',
              helperText: '数值越小越靠前',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: TextStyle(color: colors.error, fontSize: 12),
            ),
          ],
        ],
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
