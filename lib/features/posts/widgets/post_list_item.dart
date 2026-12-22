import 'package:material_ui/material_ui.dart';

import '../../../models/halo_post.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/state_views.dart';

class PostListItem extends StatelessWidget {
  const PostListItem({
    super.key,
    required this.post,
    required this.session,
    required this.busy,
    required this.onMore,
    this.moreTooltip = '文章操作',
    this.selectionMode = false,
    this.selected = false,
  });

  final HaloPostSummary post;
  final HaloSession session;
  final bool busy;
  final VoidCallback onMore;
  final String moreTooltip;
  final bool selectionMode;
  final bool selected;

  Color _statusColor(ColorScheme colors) {
    if (post.deleted) return colors.error;
    if (post.hasUnpublishedChanges) return colors.tertiary;
    if (post.published) return colors.primary;
    return colors.secondary;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final coverUrl = session.resolveAssetUrl(post.cover);
    final chips = <({String label, bool tag})>[
      ...post.categories.map((item) => (label: item.displayName, tag: false)),
      ...post.tags.map((item) => (label: '#${item.displayName}', tag: true)),
    ];
    final visibleChips = chips.take(3).toList(growable: false);
    final hiddenCount = chips.length - visibleChips.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppStatusPill(
                      label: post.statusLabel,
                      color: _statusColor(colors),
                      dense: true,
                    ),
                    if (post.pinned) ...[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.push_pin_rounded,
                        size: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  post.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600, height: 1.32),
                ),
                if (post.excerpt.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    post.excerpt,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.42,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (visibleChips.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      for (final chip in visibleChips)
                        _TagChip(label: chip.label, isTag: chip.tag),
                      if (hiddenCount > 0) _TagChip(label: '+$hiddenCount'),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 3,
                        children: [
                          _MetaItem(
                            icon: Icons.schedule_rounded,
                            text: formatRelativeTime(post.updateTime),
                          ),
                          if (post.visitCount != null)
                            _MetaItem(
                              icon: Icons.visibility_outlined,
                              text: formatCompactCount(post.visitCount),
                            ),
                          if (post.commentCount != null)
                            _MetaItem(
                              icon: Icons.chat_bubble_outline_rounded,
                              text: formatCompactCount(post.commentCount),
                            ),
                          if (busy)
                            const _MetaItem(
                              icon: Icons.sync_rounded,
                              text: '处理中…',
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (selectionMode)
                      Padding(
                        padding: const EdgeInsets.all(7),
                        child: Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 21,
                          color: selected
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      )
                    else if (busy)
                      const Padding(
                        padding: EdgeInsets.all(7),
                        child: AppInlineLoader(size: 18),
                      )
                    else
                      IconButton(
                        tooltip: moreTooltip,
                        onPressed: onMore,
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 34,
                          minHeight: 34,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.more_horiz_rounded, size: 22),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (post.hasCover) ...[
            const SizedBox(width: 11),
            HaloImage(
              url: coverUrl,
              siteUrl: session.siteUrl,
              width: 76,
              height: 76,
              borderRadius: BorderRadius.circular(12),
            ),
          ],
        ],
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({required this.label, this.isTag = false});

  final String label;
  final bool isTag;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: isTag
            ? colors.secondaryContainer.withValues(alpha: 0.7)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          color: isTag ? colors.onSecondaryContainer : colors.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 11.5, color: color)),
      ],
    );
  }
}
