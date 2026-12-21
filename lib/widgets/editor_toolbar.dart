import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/editor_bridge_controller.dart';
import '../models/editor_bridge_models.dart';

class NativeEditorToolbar extends StatelessWidget {
  const NativeEditorToolbar({
    super.key,
    required this.controller,
  });

  final EditorBridgeController controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final state = controller.activeState;
    final enabled = controller.isReady;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      elevation: 4,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colorScheme.outlineVariant, width: 0.5),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    _ToolbarButton(
                      icon: Icons.undo_rounded,
                      tooltip: '撤销',
                      enabled: enabled,
                      onTap: () => _run(controller.undo),
                    ),
                    _ToolbarButton(
                      icon: Icons.redo_rounded,
                      tooltip: '重做',
                      enabled: enabled,
                      onTap: () => _run(controller.redo),
                    ),
                    const _DividerDot(),
                    _HeadingChipButton(
                      level: state.headingLevel,
                      enabled: enabled,
                      onTap: () => _showHeadingSheet(context),
                    ),
                    _ToolbarButton(
                      icon: Icons.format_quote_rounded,
                      tooltip: '引用',
                      active: state.blockquote,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleBlockquote),
                    ),
                    const _DividerDot(),
                    _ToolbarButton(
                      icon: Icons.format_bold_rounded,
                      tooltip: '加粗',
                      active: state.bold,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleBold),
                    ),
                    _ToolbarButton(
                      icon: Icons.format_italic_rounded,
                      tooltip: '斜体',
                      active: state.italic,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleItalic),
                    ),
                    _ToolbarButton(
                      icon: Icons.strikethrough_s_rounded,
                      tooltip: '删除线',
                      active: state.strike,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleStrike),
                    ),
                    _ToolbarButton(
                      icon: Icons.code_rounded,
                      tooltip: '行内代码',
                      active: state.code,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleCode),
                    ),
                    const _DividerDot(),
                    _ToolbarButton(
                      icon: Icons.format_list_bulleted_rounded,
                      tooltip: '无序列表',
                      active: state.bulletList,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleBulletList),
                    ),
                    _ToolbarButton(
                      icon: Icons.format_list_numbered_rounded,
                      tooltip: '有序列表',
                      active: state.orderedList,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleOrderedList),
                    ),
                    _ToolbarButton(
                      icon: Icons.check_box_outlined,
                      tooltip: '任务列表',
                      active: state.taskList,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleTaskList),
                    ),
                    _ToolbarButton(
                      icon: Icons.data_object_rounded,
                      tooltip: '代码块',
                      active: state.codeBlock,
                      enabled: enabled,
                      onTap: () => _run(controller.toggleCodeBlock),
                    ),
                    _ToolbarButton(
                      icon: Icons.horizontal_rule_rounded,
                      tooltip: '分隔线',
                      enabled: enabled,
                      onTap: () => _run(controller.insertHorizontalRule),
                    ),
                    const _DividerDot(),
                    FilledButton.tonalIcon(
                      onPressed: enabled ? () => _showBlocksSheet(context) : null,
                      icon: const Icon(Icons.widgets_outlined, size: 17),
                      label: Text(
                        '区块(${controller.capabilities.customNodes.length})',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            _ToolbarButton(
              icon: Icons.keyboard_hide_rounded,
              tooltip: '收起键盘',
              enabled: true,
              onTap: () => _run(controller.blur),
            ),
          ],
        ),
      ),
    );
  }

  void _run(Future<void> Function() action) {
    HapticFeedback.selectionClick();
    action();
  }

  void _showHeadingSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    final current = controller.activeState.headingLevel;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '选择段落层级',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in const [
                      (0, '正文'),
                      (1, 'H1'),
                      (2, 'H2'),
                      (3, 'H3'),
                      (4, 'H4'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: current == entry.$1,
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          controller.toggleHeading(entry.$1);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showBlocksSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    final customNodes = controller.capabilities.customNodes;
    final items = controller.capabilities.toolbarItems;
    final customItems = items
        .where(
          (i) =>
              i.isCustom &&
              (i.source == 'toolbox' ||
                  i.source == 'command' ||
                  i.source == 'schema'),
        )
        .toList(growable: false);
    final coreToolboxItems = items
        .where(
          (i) =>
              !i.isCustom &&
              (i.source == 'toolbox' || i.source == 'command'),
        )
        .toList(growable: false);
    final domButtons = items
        .where((i) => !i.isCustom && i.source == 'toolbar')
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        final bottomInset = MediaQuery.of(ctx).padding.bottom;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.58,
          minChildSize: 0.35,
          maxChildSize: 0.88,
          builder: (sheetCtx, scrollController) {
            return ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(16, 0, 16, 20 + bottomInset),
              children: [
                Text(
                  '插入区块与扩展工具',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '已探测 ${customNodes.length} 个扩展节点 · '
                  '${customItems.length} 个自定义区块 · '
                  '${coreToolboxItems.length} 个内置工具项',
                  style: Theme.of(sheetCtx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (customItems.isEmpty && coreToolboxItems.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('暂未探测到自定义区块，可点击诊断面板重新探测。')),
                  ),
                if (customItems.isNotEmpty) ...[
                  Text(
                    '插件与自定义区块',
                    style: Theme.of(sheetCtx).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  for (final PluginToolbarItem item in customItems)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.extension_outlined,
                        color: Theme.of(sheetCtx).colorScheme.primary,
                      ),
                      title: Text(item.label),
                      subtitle: Text(
                        item.description.isNotEmpty
                            ? item.description
                            : '来源: ${item.source}'
                                  '${item.nodeName != null ? ' · ${item.nodeName}' : ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        if (item.source == 'schema' && item.nodeName != null) {
                          controller.insertPluginNode(item.nodeName!);
                        } else {
                          controller.triggerDomItem(item.id);
                        }
                      },
                    ),
                ],
                if (coreToolboxItems.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    '内置插入项',
                    style: Theme.of(sheetCtx).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in coreToolboxItems)
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 16),
                          label: Text(item.label),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            controller.triggerDomItem(item.id);
                          },
                        ),
                    ],
                  ),
                ],
                if (domButtons.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Theme(
                    data: Theme.of(sheetCtx).copyWith(
                      dividerColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      title: Text(
                        'Console 原生工具栏代理（L3 调试，${domButtons.length}）',
                        style: Theme.of(sheetCtx).textTheme.labelMedium,
                      ),
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final btn in domButtons)
                                ActionChip(
                                  label: Text(btn.label),
                                  onPressed: () {
                                    Navigator.pop(sheetCtx);
                                    controller.triggerDomItem(btn.id);
                                  },
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _HeadingChipButton extends StatelessWidget {
  const _HeadingChipButton({
    required this.level,
    required this.enabled,
    required this.onTap,
  });

  final int level;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = level > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: active ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? cs.primary : cs.outlineVariant,
              width: 0.8,
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                level > 0 ? 'H$level' : '正文',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: !enabled
                      ? cs.onSurface.withValues(alpha: 0.35)
                      : active
                      ? cs.onPrimaryContainer
                      : cs.onSurface,
                ),
              ),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: !enabled
                    ? cs.onSurface.withValues(alpha: 0.35)
                    : active
                    ? cs.onPrimaryContainer
                    : cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 36,
          height: 36,
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: active ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 20,
            color: !enabled
                ? cs.onSurface.withValues(alpha: 0.3)
                : active
                ? cs.onPrimaryContainer
                : cs.onSurface,
          ),
        ),
      ),
    );
  }
}

class _DividerDot extends StatelessWidget {
  const _DividerDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 18,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}
