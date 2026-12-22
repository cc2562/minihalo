import 'package:material_ui/material_ui.dart';

import '../../../models/halo_comment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';

class CommentListItem extends StatelessWidget {
  const CommentListItem({
    super.key,
    required this.comment,
    required this.session,
    required this.busy,
    required this.onApprove,
    required this.onReply,
    required this.onMore,
    this.selectionMode = false,
    this.selected = false,
  });

  final HaloComment comment;
  final HaloSession session;
  final bool busy;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onApprove;
  final VoidCallback onReply;
  final VoidCallback onMore;

  Color _statusColor(ColorScheme colors) {
    if (comment.hidden) return colors.error;
    if (!comment.approved) return colors.tertiary;
    return colors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatarUrl = session.resolveAssetUrl(comment.authorAvatar);
    final initial = _firstGlyph(comment.authorName);
    final showApprove = !comment.approved && !comment.hidden;
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 12, 10, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HaloImage(
            url: avatarUrl,
            siteUrl: session.siteUrl,
            width: 40,
            height: 40,
            borderRadius: BorderRadius.circular(20),
            backgroundColor: colors.secondaryContainer,
            fallback: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        comment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppStatusPill(
                      label: comment.statusLabel,
                      color: _statusColor(colors),
                      dense: true,
                    ),
                    const Spacer(),
                    Text(
                      formatRelativeTime(comment.createdAt),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  comment.content,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 9,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (comment.subjectTitle?.isNotEmpty == true)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.article_outlined,
                            size: 12.5,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 165),
                            child: Text(
                              '《${comment.subjectTitle}》',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    if (comment.replyCount > 0)
                      _CountBadge(
                        icon: Icons.forum_outlined,
                        label: '${comment.replyCount} 条回复',
                        color: colors.onSurfaceVariant,
                      ),
                    if (comment.pendingReplyCount > 0)
                      _CountBadge(
                        icon: Icons.mark_chat_unread_outlined,
                        label: '${comment.pendingReplyCount} 条待审回复',
                        color: colors.tertiary,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (selectionMode)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 21,
                        color: selected
                            ? colors.primary
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Row(
                    children: [
                      if (showApprove) ...[
                        _InlineAction(
                          icon: Icons.check_circle_outline_rounded,
                          label: '通过',
                          onTap: busy ? null : onApprove,
                          highlighted: true,
                        ),
                        const SizedBox(width: 6),
                      ],
                      _InlineAction(
                        icon: Icons.reply_rounded,
                        label: '回复',
                        onTap: busy ? null : onReply,
                      ),
                      const Spacer(),
                      if (busy)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10),
                          child: AppInlineLoader(size: 17),
                        )
                      else
                        IconButton(
                          tooltip: '更多操作',
                          onPressed: onMore,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 34,
                            minHeight: 34,
                          ),
                          padding: EdgeInsets.zero,
                          icon: const Icon(
                            Icons.more_horiz_rounded,
                            size: 22,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _firstGlyph(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '访';
    return String.fromCharCode(trimmed.runes.first);
  }
}

class _InlineAction extends StatelessWidget {
  const _InlineAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PressableSurface(
      enabled: onTap != null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      borderRadius: BorderRadius.circular(10),
      backgroundColor: highlighted
          ? colors.primaryContainer.withValues(alpha: 0.75)
          : colors.surfaceContainerHighest,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: onTap == null
                ? colors.onSurface.withValues(alpha: 0.3)
                : highlighted
                ? colors.onPrimaryContainer
                : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: onTap == null
                  ? colors.onSurface.withValues(alpha: 0.3)
                  : highlighted
                  ? colors.onPrimaryContainer
                  : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 3),
        Text(label, style: TextStyle(fontSize: 11.5, color: color)),
      ],
    );
  }
}
