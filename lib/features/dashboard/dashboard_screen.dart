import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/dashboard_controller.dart';
import '../../models/halo_comment.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/halo_image.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.session,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onLogout,
    required this.onOpenPosts,
    required this.onCreatePost,
    required this.onOpenEditor,
    required this.onOpenComments,
    required this.onOpenPendingComments,
    required this.onOpenRecentComment,
    required this.onOpenSinglePages,
    required this.onOpenTaxonomy,
    required this.onOpenSettings,
  });

  final DashboardController controller;
  final HaloSession session;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final VoidCallback onLogout;
  final VoidCallback onOpenPosts;
  final VoidCallback onCreatePost;
  final ValueChanged<HaloPostSummary> onOpenEditor;
  final VoidCallback onOpenComments;
  final VoidCallback onOpenPendingComments;
  final ValueChanged<HaloComment> onOpenRecentComment;
  final VoidCallback onOpenSinglePages;
  final VoidCallback onOpenTaxonomy;
  final VoidCallback onOpenSettings;

  Future<void> _refresh(BuildContext context) async {
    await controller.refresh();
    if (!context.mounted) return;
    if (controller.refreshError != null) {
      showAppSnack(context, '刷新失败：${controller.refreshError}', isError: true);
    }
  }

  Future<void> _openSite(BuildContext context) {
    return openInAppBrowser(
      context,
      url: session.siteUrl,
      title: session.hostLabel,
    );
  }

  void _showThemeSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    '外观主题',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                _ThemeOption(
                  icon: Icons.brightness_auto_rounded,
                  label: '跟随系统',
                  selected: themeMode == ThemeMode.system,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onThemeModeChanged(ThemeMode.system);
                  },
                ),
                _ThemeOption(
                  icon: Icons.light_mode_rounded,
                  label: '浅色',
                  selected: themeMode == ThemeMode.light,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onThemeModeChanged(ThemeMode.light);
                  },
                ),
                _ThemeOption(
                  icon: Icons.dark_mode_rounded,
                  label: '深色',
                  selected: themeMode == ThemeMode.dark,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onThemeModeChanged(ThemeMode.dark);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '退出登录？',
      message: '退出后会清除本机的登录会话，下次需要重新登录站点。',
      confirmLabel: '退出登录',
      destructive: true,
    );
    if (confirmed) onLogout();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final data = controller.data;
            if (data == null && controller.loading) {
              return const AppLoadingView(message: '正在读取站点数据…');
            }
            if (data == null && controller.error != null) {
              return AppErrorView(
                message: controller.error!,
                onRetry: controller.load,
              );
            }
            if (data == null) {
              return AppErrorView(
                message: '暂时没有可显示的站点数据。',
                onRetry: controller.load,
              );
            }
            return AppRefreshIndicator(
              onRefresh: () => _refresh(context),
              child: _DashboardContent(
                data: data,
                session: session,
                themeMode: themeMode,
                refreshing: controller.refreshing,
                onRefresh: () => _refresh(context),
                onThemeTap: () => _showThemeSheet(context),
                onLogoutTap: () => _confirmLogout(context),
                onOpenPosts: onOpenPosts,
                onCreatePost: onCreatePost,
                onOpenSite: () => _openSite(context),
                onOpenEditor: onOpenEditor,
                onOpenComments: onOpenComments,
                onOpenPendingComments: onOpenPendingComments,
                onOpenRecentComment: onOpenRecentComment,
                onOpenSinglePages: onOpenSinglePages,
                onOpenTaxonomy: onOpenTaxonomy,
                onOpenSettings: onOpenSettings,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.data,
    required this.session,
    required this.themeMode,
    required this.refreshing,
    required this.onRefresh,
    required this.onThemeTap,
    required this.onLogoutTap,
    required this.onOpenPosts,
    required this.onCreatePost,
    required this.onOpenSite,
    required this.onOpenEditor,
    required this.onOpenComments,
    required this.onOpenPendingComments,
    required this.onOpenRecentComment,
    required this.onOpenSinglePages,
    required this.onOpenTaxonomy,
    required this.onOpenSettings,
  });

  final DashboardData data;
  final HaloSession session;
  final ThemeMode themeMode;
  final bool refreshing;
  final VoidCallback onRefresh;
  final VoidCallback onThemeTap;
  final VoidCallback onLogoutTap;
  final VoidCallback onOpenPosts;
  final VoidCallback onCreatePost;
  final VoidCallback onOpenSite;
  final ValueChanged<HaloPostSummary> onOpenEditor;
  final VoidCallback onOpenComments;
  final VoidCallback onOpenPendingComments;
  final ValueChanged<HaloComment> onOpenRecentComment;
  final VoidCallback onOpenSinglePages;
  final VoidCallback onOpenTaxonomy;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stats = data.stats;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '仪表盘',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (refreshing)
              const Padding(
                padding: EdgeInsets.only(right: 2),
                child: AppInlineLoader(size: 18),
              ),
            IconButton(
              tooltip: '设置',
              onPressed: onOpenSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _ProfileCard(
          session: session,
          themeMode: themeMode,
          onThemeTap: onThemeTap,
          onLogoutTap: onLogoutTap,
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _StatCard(
                    icon: Icons.description_outlined,
                    label: '文章',
                    value: formatCompactCount(stats.posts),
                    hint: '查看全部文章',
                    onTap: onOpenPosts,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _StatCard(
                    icon: Icons.visibility_outlined,
                    label: '总访问量',
                    value: formatCompactCount(stats.visits),
                    hint: '站点累计访问',
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _StatCard(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: '评论',
                    value: formatCompactCount(stats.comments),
                    hint: '查看评论管理',
                    onTap: onOpenComments,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _StatCard(
                    icon: Icons.mark_email_unread_outlined,
                    label: '待审核评论',
                    value: formatCompactCount(data.pendingComments),
                    hint: data.pendingComments == null ? '暂无权限或无数据' : '等待处理的评论',
                    accent:
                        data.pendingComments != null &&
                        data.pendingComments! > 0,
                    onTap: onOpenPendingComments,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        const AppSectionHeader(title: '快捷操作'),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: width,
                  child: _QuickAction(
                    icon: Icons.edit_note_rounded,
                    label: '写新文章',
                    filled: true,
                    onTap: onCreatePost,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _QuickAction(
                    icon: Icons.pages_outlined,
                    label: '单页面',
                    onTap: onOpenSinglePages,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _QuickAction(
                    icon: Icons.sell_outlined,
                    label: '分类与标签',
                    onTap: onOpenTaxonomy,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _QuickAction(
                    icon: Icons.open_in_new_rounded,
                    label: '访问站点',
                    onTap: onOpenSite,
                  ),
                ),
              ],
            );
          },
        ),
        if (data.continuePost != null) ...[
          const SizedBox(height: 10),
          _ContinueCard(
            post: data.continuePost!,
            onTap: () => onOpenEditor(data.continuePost!),
          ),
        ],
        const SizedBox(height: 22),
        AppSectionHeader(
          title: '最近文章',
          subtitle: '按创建时间展示最新 5 篇',
          actionLabel: '查看全部',
          onAction: onOpenPosts,
        ),
        const SizedBox(height: 8),
        if (data.recentPosts.isEmpty)
          _InlinePlaceholder(
            icon: Icons.article_outlined,
            text: '还没有文章，写下第一篇内容吧。',
          )
        else
          SegmentedList(
            itemCount: data.recentPosts.length,
            onTap: (index) => onOpenEditor(data.recentPosts[index]),
            itemBuilder: (context, index) => _RecentPostTile(
              post: data.recentPosts[index],
              session: session,
            ),
          ),
        if (data.recentComments.isNotEmpty) ...[
          const SizedBox(height: 22),
          AppSectionHeader(
            title: '近期评论',
            subtitle: '最新 5 条评论动态',
            actionLabel: '查看全部',
            onAction: onOpenComments,
          ),
          const SizedBox(height: 8),
          SegmentedList(
            itemCount: data.recentComments.length,
            onTap: (index) => onOpenRecentComment(data.recentComments[index]),
            itemBuilder: (context, index) => _RecentCommentTile(
              comment: data.recentComments[index],
              session: session,
            ),
          ),
        ],
        const SizedBox(height: 18),
        Center(
          child: Text(
            '已连接 ${session.hostLabel}',
            style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.session,
    required this.themeMode,
    required this.onThemeTap,
    required this.onLogoutTap,
  });

  final HaloSession session;
  final ThemeMode themeMode;
  final VoidCallback onThemeTap;
  final VoidCallback onLogoutTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
        child: Row(
          children: [
            HaloImage(
              url: session.resolvedAvatarUrl,
              siteUrl: session.siteUrl,
              width: 52,
              height: 52,
              borderRadius: BorderRadius.circular(26),
              fallbackIcon: Icons.person_rounded,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    session.preferredName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    session.hostLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFF32A852),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          '已连接 Halo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: '切换主题',
              onPressed: onThemeTap,
              icon: Icon(
                themeMode == ThemeMode.dark
                    ? Icons.dark_mode_rounded
                    : themeMode == ThemeMode.light
                    ? Icons.light_mode_rounded
                    : Icons.brightness_auto_rounded,
              ),
            ),
            IconButton(
              tooltip: '退出登录',
              onPressed: onLogoutTap,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.hint,
    this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final String hint;
  final VoidCallback? onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tint = accent ? colors.tertiary : colors.primary;
    return M3ECard(
      variant: M3ECardVariant.filled,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      haptic: M3EHapticFeedback.light,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: tint),
                ),
                const Spacer(),
                if (onTap != null)
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 15,
                    color: colors.onSurfaceVariant,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return M3ECard(
      variant: filled ? M3ECardVariant.filled : M3ECardVariant.outlined,
      borderRadius: BorderRadius.circular(16),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 21, color: filled ? colors.primary : null),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.post, required this.onTap});

  final HaloPostSummary post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.onSecondaryContainer.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.edit_rounded,
                  size: 20,
                  color: colors.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '继续编辑',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: colors.onSecondaryContainer.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      post.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.arrow_forward_rounded,
                size: 20,
                color: colors.onSecondaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentPostTile extends StatelessWidget {
  const _RecentPostTile({required this.post, required this.session});

  final HaloPostSummary post;
  final HaloSession session;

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
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      child: Row(
        children: [
          if (post.hasCover) ...[
            HaloImage(
              url: coverUrl,
              siteUrl: session.siteUrl,
              width: 46,
              height: 46,
              borderRadius: BorderRadius.circular(10),
            ),
            const SizedBox(width: 11),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  post.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    AppStatusPill(
                      label: post.statusLabel,
                      color: _statusColor(colors),
                      dense: true,
                    ),
                    const SizedBox(width: 7),
                    if (post.pinned) ...[
                      Icon(
                        Icons.push_pin_outlined,
                        size: 12,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 3),
                    ],
                    Expanded(
                      child: Text(
                        formatRelativeTime(post.updateTime),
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
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _RecentCommentTile extends StatelessWidget {
  const _RecentCommentTile({required this.comment, required this.session});

  final HaloComment comment;
  final HaloSession session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatarUrl = session.resolveAssetUrl(comment.authorAvatar);
    final color = comment.hidden
        ? colors.error
        : comment.approved
        ? colors.primary
        : colors.tertiary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HaloImage(
            url: avatarUrl,
            siteUrl: session.siteUrl,
            width: 34,
            height: 34,
            borderRadius: BorderRadius.circular(17),
            fallbackIcon: Icons.person_outline_rounded,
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
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppStatusPill(
                      label: comment.statusLabel,
                      color: color,
                      dense: true,
                    ),
                    const Spacer(),
                    Text(
                      formatRelativeTime(comment.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  comment.content,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: colors.onSurface.withValues(alpha: 0.86),
                  ),
                ),
                if (comment.subjectTitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '评论于《${comment.subjectTitle}》',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InlinePlaceholder extends StatelessWidget {
  const _InlinePlaceholder({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      leading: Icon(icon),
      title: Text(label),
      trailing: selected
          ? Icon(Icons.check_circle_rounded, color: colors.primary)
          : Icon(Icons.circle_outlined, color: colors.outlineVariant),
      onTap: onTap,
    );
  }
}
