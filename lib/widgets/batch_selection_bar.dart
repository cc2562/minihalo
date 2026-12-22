import 'package:material_ui/material_ui.dart';

import 'state_views.dart';

class BatchSelectionAction {
  const BatchSelectionAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;
}

class BatchSelectionHeader extends StatelessWidget {
  const BatchSelectionHeader({
    super.key,
    required this.selectedCount,
    required this.totalCount,
    required this.busy,
    required this.onExit,
    required this.onToggleAll,
    this.progressLabel,
  });

  final int selectedCount;
  final int totalCount;
  final bool busy;
  final VoidCallback? onExit;
  final VoidCallback onToggleAll;
  final String? progressLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final allSelected = totalCount > 0 && selectedCount == totalCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: '退出多选',
            onPressed: busy ? null : onExit,
            icon: const Icon(Icons.close_rounded),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '已选 $selectedCount 项',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (progressLabel != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      progressLabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: AppInlineLoader(size: 20),
            )
          else
            TextButton(
              onPressed: onToggleAll,
              style: TextButton.styleFrom(foregroundColor: colors.primary),
              child: Text(allSelected ? '取消全选' : '全选'),
            ),
        ],
      ),
    );
  }
}

class BatchSelectionBar extends StatelessWidget {
  const BatchSelectionBar({super.key, required this.actions});

  final List<BatchSelectionAction> actions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      elevation: 6,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.outlineVariant, width: 0.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            child: Row(
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(child: _SelectionActionButton(item: actions[i])),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SelectionActionButton extends StatelessWidget {
  const _SelectionActionButton({required this.item});

  final BatchSelectionAction item;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = item.onTap != null;
    final color = item.destructive ? colors.error : colors.onSurface;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.onTap,
        child: Opacity(
          opacity: enabled ? 1 : 0.4,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.icon, size: 21, color: color),
                const SizedBox(height: 3),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
