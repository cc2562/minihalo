import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/editor_bridge_controller.dart';
import '../../../models/editor_bridge_models.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';

class NativeEditorToolbar extends StatelessWidget {
  const NativeEditorToolbar({
    super.key,
    required this.controller,
    required this.onEditLink,
    this.onInsertImage,
  });

  final EditorBridgeController controller;
  final Future<void> Function() onEditLink;
  final Future<void> Function()? onInsertImage;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        final state = controller.activeState;
        final enabled = controller.isReady;
        final marks = controller.capabilities.schemaMarks.toSet();
        final showAlign = controller.capabilities.extensionNames.any(
          (name) => name.toLowerCase().contains('align'),
        );
        const divider = _ToolbarDivider();

        return Material(
          color: colors.surfaceContainerHigh,
          elevation: 6,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ContextualBubbleBar(controller: controller),
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: colors.outlineVariant, width: 0.5),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(6, 5, 4, 5),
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
                              label: '撤销',
                              enabled: enabled && state.canUndo,
                              onTap: controller.undo,
                            ),
                            _ToolbarButton(
                              icon: Icons.redo_rounded,
                              label: '重做',
                              enabled: enabled && state.canRedo,
                              onTap: controller.redo,
                            ),
                            divider,
                            _SlashButton(
                              enabled: enabled,
                              onTap: () => _execWithFeedback(
                                context,
                                controller.insertSlash(),
                              ),
                            ),
                            _ToolbarButton(
                              icon: Icons.format_quote_rounded,
                              label: '引用',
                              active: state.blockquote,
                              enabled: enabled,
                              onTap: controller.toggleBlockquote,
                            ),
                            _ToolbarButton(
                              icon: Icons.image_outlined,
                              label: '插入/上传图片',
                              enabled: enabled,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                _dismissKeyboard();
                                final handler = onInsertImage;
                                if (handler != null) {
                                  handler();
                                } else {
                                  _execWithFeedback(
                                    context,
                                    controller.insertImage(),
                                  );
                                }
                              },
                            ),
                            _ToolbarButton(
                              icon: Icons.data_object_rounded,
                              label: '代码块',
                              active: state.codeBlock,
                              enabled: enabled,
                              onTap: controller.toggleCodeBlock,
                            ),
                            divider,
                            _ToolbarButton(
                              icon: Icons.format_bold_rounded,
                              label: '加粗',
                              active: state.bold,
                              enabled: enabled,
                              onTap: controller.toggleBold,
                            ),
                            _ToolbarButton(
                              icon: Icons.format_italic_rounded,
                              label: '斜体',
                              active: state.italic,
                              enabled: enabled,
                              onTap: controller.toggleItalic,
                            ),
                            _ToolbarButton(
                              icon: Icons.format_underlined_rounded,
                              label: '下划线',
                              active: state.underline,
                              enabled: enabled,
                              onTap: controller.toggleUnderline,
                            ),
                            _ToolbarButton(
                              icon: Icons.strikethrough_s_rounded,
                              label: '删除线',
                              active: state.strike,
                              enabled: enabled,
                              onTap: controller.toggleStrike,
                            ),
                            if (marks.contains('highlight'))
                              _ToolbarButton(
                                icon: Icons.highlight_alt_rounded,
                                label: '高亮',
                                active: state.highlight,
                                enabled: enabled,
                                onTap: () => _execWithFeedback(
                                  context,
                                  controller.exec('highlight'),
                                ),
                              ),
                            _ToolbarButton(
                              icon: Icons.code_rounded,
                              label: '行内代码',
                              active: state.code,
                              enabled: enabled,
                              onTap: controller.toggleCode,
                            ),
                            _HeadingButton(
                              level: state.headingLevel,
                              enabled: enabled,
                              onTap: () => _showHeadingSheet(context),
                            ),
                            divider,
                            _ToolbarButton(
                              icon: Icons.format_list_bulleted_rounded,
                              label: '无序列表',
                              active: state.bulletList,
                              enabled: enabled,
                              onTap: controller.toggleBulletList,
                            ),
                            _ToolbarButton(
                              icon: Icons.format_list_numbered_rounded,
                              label: '有序列表',
                              active: state.orderedList,
                              enabled: enabled,
                              onTap: controller.toggleOrderedList,
                            ),
                            _ToolbarButton(
                              icon: Icons.checklist_rounded,
                              label: '任务列表',
                              active: state.taskList,
                              enabled: enabled,
                              onTap: controller.toggleTaskList,
                            ),
                            divider,
                            if (marks.contains('link'))
                              _ToolbarButton(
                                icon: Icons.link_rounded,
                                label: state.linkHref.isNotEmpty
                                    ? '编辑链接'
                                    : '插入链接',
                                active: state.linkHref.isNotEmpty,
                                enabled: enabled,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  onEditLink();
                                },
                              ),
                            if (marks.contains('subscript'))
                              _ToolbarButton(
                                icon: Icons.subscript_rounded,
                                label: '下标',
                                active: state.subscript,
                                enabled: enabled,
                                onTap: () => _execWithFeedback(
                                  context,
                                  controller.exec('subscript'),
                                ),
                              ),
                            if (marks.contains('superscript'))
                              _ToolbarButton(
                                icon: Icons.superscript_rounded,
                                label: '上标',
                                active: state.superscript,
                                enabled: enabled,
                                onTap: () => _execWithFeedback(
                                  context,
                                  controller.exec('superscript'),
                                ),
                              ),
                            if (showAlign)
                              _ToolbarButton(
                                icon: _alignIcon(state.textAlign),
                                label: '对齐方式',
                                active: state.textAlign != 'left',
                                enabled: enabled,
                                onTap: () => _showAlignSheet(context),
                              ),
                            _ToolbarButton(
                              icon: Icons.format_clear_rounded,
                              label: '清除格式',
                              enabled: enabled,
                              onTap: () => _execWithFeedback(
                                context,
                                controller.exec('clearFormatting'),
                              ),
                            ),
                            divider,
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: FilledButton.tonalIcon(
                                onPressed: enabled
                                    ? () => _showBlocksSheet(context)
                                    : null,
                                icon: const Icon(
                                  Icons.widgets_outlined,
                                  size: 17,
                                ),
                                label: Text(
                                  '区块',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 11,
                                    vertical: 8,
                                  ),
                                ),
                              ),
                            ),
                            _ToolbarButton(
                              icon: Icons.horizontal_rule_rounded,
                              label: '分隔线',
                              enabled: enabled,
                              onTap: controller.insertHorizontalRule,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 26,
                      color: colors.outlineVariant,
                    ),
                    _ToolbarButton(
                      icon: Icons.keyboard_hide_rounded,
                      label: '收起键盘',
                      enabled: true,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        FocusManager.instance.primaryFocus?.unfocus();
                        controller.blur();
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  IconData _alignIcon(String align) {
    switch (align) {
      case 'center':
        return Icons.format_align_center_rounded;
      case 'right':
        return Icons.format_align_right_rounded;
      case 'justify':
        return Icons.format_align_justify_rounded;
      default:
        return Icons.format_align_left_rounded;
    }
  }

  Future<void> _execWithFeedback(
    BuildContext context,
    Future<Map<String, dynamic>?> future,
  ) async {
    HapticFeedback.selectionClick();
    final result = await future;
    if (!context.mounted) return;
    if (result == null || result['ok'] != true) {
      showAppSnack(context, '当前编辑器未能执行该操作，可能尚未加载对应扩展。', isError: true);
    }
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    controller.blur();
  }

  void _showHeadingSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    _dismissKeyboard();
    final current = controller.activeState.headingLevel;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '段落层级',
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in const [
                      (0, '正文'),
                      (1, 'H1 一级标题'),
                      (2, 'H2 二级标题'),
                      (3, 'H3 三级标题'),
                      (4, 'H4 四级标题'),
                      (5, 'H5 五级标题'),
                      (6, 'H6 六级标题'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: current == entry.$1,
                        showCheckmark: false,
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          HapticFeedback.selectionClick();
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

  void _showAlignSheet(BuildContext context) {
    HapticFeedback.selectionClick();
    _dismissKeyboard();
    final current = controller.activeState.textAlign;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '文本对齐',
                  style: Theme.of(ctx).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in const [
                      ('left', '左对齐', Icons.format_align_left_rounded),
                      ('center', '居中', Icons.format_align_center_rounded),
                      ('right', '右对齐', Icons.format_align_right_rounded),
                      ('justify', '两端对齐', Icons.format_align_justify_rounded),
                    ])
                      ChoiceChip(
                        avatar: Icon(entry.$3, size: 17),
                        label: Text(entry.$2),
                        selected: current == entry.$1,
                        showCheckmark: false,
                        onSelected: (_) {
                          Navigator.pop(ctx);
                          _execWithFeedback(
                            context,
                            controller.exec('align', {'align': entry.$1}),
                          );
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
    _dismissKeyboard();
    final capabilities = controller.capabilities;
    final items = capabilities.toolbarItems;
    final pluginItems = items
        .where(
          (item) =>
              item.isCustom &&
              (item.source == 'toolbox' ||
                  item.source == 'command' ||
                  item.source == 'schema'),
        )
        .toList(growable: false);
    final builtinItems = items
        .where(
          (item) =>
              !item.isCustom &&
              (item.source == 'toolbox' || item.source == 'command'),
        )
        .toList(growable: false);
    final domButtons = items
        .where((item) => !item.isCustom && item.source == 'toolbar')
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.paddingOf(sheetContext).bottom;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.64,
          minChildSize: 0.38,
          maxChildSize: 0.9,
          builder: (sheetCtx, scrollController) {
            final colors = Theme.of(sheetCtx).colorScheme;
            return ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(16, 0, 16, 20 + bottomInset),
              children: [
                Text(
                  '插入区块',
                  style: Theme.of(sheetCtx).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '已识别 ${capabilities.customNodes.length} 个扩展节点 · '
                  '${pluginItems.length} 个第三方区块 · '
                  '${builtinItems.length} 个内置工具',
                  style: Theme.of(sheetCtx).textTheme.bodySmall
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                if (pluginItems.isEmpty && builtinItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        '暂未探测到可插入区块，可在“更多 → 重新探测编辑器”后重试。',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                  ),
                if (pluginItems.isNotEmpty) ...[
                  _SheetSectionTitle(
                    title: '第三方插件区块',
                    subtitle: '来自站点插件，点击即可插入或打开对应编辑面板',
                    icon: Icons.extension_outlined,
                  ),
                  const SizedBox(height: 6),
                  for (final item in pluginItems)
                    _PluginItemTile(
                      item: item,
                      onTap: () => _triggerItem(sheetContext, item),
                    ),
                ],
                if (builtinItems.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _SheetSectionTitle(
                    title: '内置扩展区块',
                    subtitle: 'Halo 编辑器内置的媒体、图库与布局工具',
                    icon: Icons.widgets_outlined,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in builtinItems)
                        ActionChip(
                          avatar: const Icon(Icons.add_rounded, size: 16),
                          label: Text(item.label),
                          onPressed: () => _triggerItem(sheetContext, item),
                        ),
                    ],
                  ),
                ],
                if (domButtons.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Theme(
                    data: Theme.of(sheetCtx)
                        .copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 8),
                      title: Text(
                        '开发者：Console 操作按钮（${domButtons.length}）',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in domButtons)
                              ActionChip(
                                label: Text(
                                  item.label,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: () =>
                                    _triggerItem(sheetContext, item),
                              ),
                          ],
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

  void _triggerItem(BuildContext sheetContext, PluginToolbarItem item) {
    Navigator.pop(sheetContext);
    HapticFeedback.selectionClick();
    if (item.source == 'schema' && item.nodeName != null) {
      controller.insertPluginNode(item.nodeName!);
    } else {
      controller.triggerDomItem(item.id);
    }
  }
}

class _ContextualBubbleBar extends StatelessWidget {
  const _ContextualBubbleBar({required this.controller});

  final EditorBridgeController controller;

  @override
  Widget build(BuildContext context) {
    final actions = controller.bubbleActions;
    final colors = Theme.of(context).colorScheme;
    final visible = controller.isStripped && actions.isNotEmpty;

    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: !visible
          ? const SizedBox.shrink()
          : Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(
                  top: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.55),
                    width: 0.5,
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Row(
                children: [
                  if (controller.bubbleMenuContext.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        controller.bubbleMenuContext,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          for (var i = 0; i < actions.length; i++) ...[
                            if (i > 0 &&
                                actions[i].danger &&
                                !actions[i - 1].danger)
                              Container(
                                width: 1,
                                height: 20,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                color: colors.outlineVariant.withValues(
                                  alpha: 0.8,
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: _BubbleChip(
                                action: actions[i],
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  controller.triggerBubbleAction(
                                    actions[i].id,
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _BubbleChip extends StatelessWidget {
  const _BubbleChip({required this.action, required this.onTap});

  final BubbleMenuAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bg = action.active
        ? (action.danger ? colors.errorContainer : colors.primaryContainer)
        : null;
    final fg = action.danger
        ? (action.active ? colors.onErrorContainer : colors.error)
        : action.active
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    final hasSvg = action.iconSvg.isNotEmpty;

    return Tooltip(
      message: action.tooltip.isNotEmpty ? action.tooltip : action.label,
      child: PressableSurface(
        semanticLabel: action.tooltip.isNotEmpty ? action.tooltip : action.label,
        onTap: onTap,
        backgroundColor: bg,
        pressedBackgroundColor: action.danger
            ? colors.errorContainer.withValues(alpha: 0.72)
            : colors.secondaryContainer,
        padding: EdgeInsets.symmetric(horizontal: hasSvg ? 9 : 11, vertical: 8),
        borderRadius: BorderRadius.circular(18),
        child: hasSvg
            ? SvgPicture.string(
                action.iconSvg,
                width: 18,
                height: 18,
                colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
                placeholderBuilder: (_) => Text(
                  action.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
                errorBuilder: (_, _, _) => Text(
                  action.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              )
            : Text(
                action.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: action.active || action.danger
                      ? FontWeight.w700
                      : FontWeight.w600,
                  color: fg,
                ),
              ),
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Tooltip(
        message: label,
        child: PressableSurface(
          semanticLabel: label,
          enabled: enabled,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          backgroundColor: active
              ? colors.primaryContainer
              : Colors.transparent,
          pressedBackgroundColor: colors.primaryContainer,
          padding: const EdgeInsets.all(8),
          borderRadius: BorderRadius.circular(14),
          child: Icon(
            icon,
            size: 22,
            color: !enabled
                ? colors.onSurface.withValues(alpha: 0.3)
                : active
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _SlashButton extends StatelessWidget {
  const _SlashButton({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Tooltip(
        message: '快捷命令 /',
        child: PressableSurface(
          semanticLabel: '快捷命令 /',
          enabled: enabled,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          padding: EdgeInsets.zero,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 38,
            height: 38,
            child: Center(
              child: Text(
                '/',
                style: TextStyle(
                  fontSize: 23,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? colors.onSurfaceVariant
                      : colors.onSurface.withValues(alpha: 0.3),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeadingButton extends StatelessWidget {
  const _HeadingButton({
    required this.level,
    required this.enabled,
    required this.onTap,
  });

  final int level;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: '段落层级',
        child: PressableSurface(
          semanticLabel: '段落层级',
          enabled: enabled,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
          borderRadius: BorderRadius.circular(14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                level == 0 ? '正文' : 'H$level',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: enabled
                      ? colors.onSurface
                      : colors.onSurface.withValues(alpha: 0.3),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 17,
                color: enabled
                    ? colors.onSurfaceVariant
                    : colors.onSurface.withValues(alpha: 0.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarDivider extends StatelessWidget {
  const _ToolbarDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 22,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: Theme.of(context).colorScheme.outlineVariant,
    );
  }
}

class _SheetSectionTitle extends StatelessWidget {
  const _SheetSectionTitle({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: colors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PluginItemTile extends StatelessWidget {
  const _PluginItemTile({required this.item, required this.onTap});

  final PluginToolbarItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.dashboard_customize_outlined,
          size: 20,
          color: colors.onSecondaryContainer,
        ),
      ),
      title: Text(
        item.label,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        item.description.isNotEmpty
            ? item.description
            : '${item.source == 'schema' ? '直接插入' : '插件工具'}'
                  '${item.nodeName != null ? ' · ${item.nodeName}' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
      ),
      trailing: const Icon(Icons.add_circle_outline_rounded, size: 21),
      onTap: onTap,
    );
  }
}
