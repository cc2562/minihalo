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
    required this.onOpenMoments,
    required this.onOpenLinks,
    required this.savedSitesCount,
    required this.onOpenSiteSwitcher,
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
  final VoidCallback onOpenMoments;
  final VoidCallback onOpenLinks;
  final int savedSitesCount;
  final VoidCallback onOpenSiteSwitcher;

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
                onOpenMoments: onOpenMoments,
                onOpenLinks: onOpenLinks,
                savedSitesCount: savedSitesCount,
                onOpenSiteSwitcher: onOpenSiteSwitcher,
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
    required this.onOpenMoments,
    required this.onOpenLinks,
    required this.savedSitesCount,
    required this.onOpenSiteSwitcher,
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
  final VoidCallback onOpenMoments;
  final VoidCallback onOpenLinks;
  final int savedSitesCount;
  final VoidCallback onOpenSiteSwitcher;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final stats = data.stats;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      scrollCacheExtent: const ScrollCacheExtent.pixels(900),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '仪表盘',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: colors.onSurfaceVariant,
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
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onPressed: onOpenSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _WelcomeHeader(
          session: session,
          themeMode: themeMode,
          savedSitesCount: savedSitesCount,
          onSwitchSiteTap: onOpenSiteSwitcher,
          onThemeTap: onThemeTap,
          onLogoutTap: onLogoutTap,
        ),
        const SizedBox(height: 16),
        // Single unmistakable M3E hero primary action (largest, highest-contrast element)
        _PrimaryCreateHero(onTap: onCreatePost),
        if (data.continuePost != null) ...[
          const SizedBox(height: 10),
          _ContinueCard(
            post: data.continuePost!,
            onTap: () => onOpenEditor(data.continuePost!),
          ),
        ],
        const SizedBox(height: 16),
        // Expressive multi-shape stat cluster: Arch + Cookie12Sided + Pill
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 6,
              child: _ArchStatCard(
                icon: Icons.description_outlined,
                label: '文章',
                value: formatCompactCount(stats.posts),
                hint: stats.posts == null ? '等待同步' : '查看全部文章',
                background: colors.secondaryContainer,
                foreground: colors.onSecondaryContainer,
                iconBackground: colors.secondary,
                iconForeground: colors.onSecondary,
                onTap: onOpenPosts,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: _CookieVisitsCard(visits: stats.visits),
            ),
          ],
        ).withFixedHeight(154),
        const SizedBox(height: 12),
        _CommentsPillCard(
          comments: stats.comments,
          onTap: onOpenComments,
        ),
        const SizedBox(height: 10),
        _PendingReviewCard(
          pending: data.pendingComments,
          onTap: onOpenPendingComments,
        ),
        const SizedBox(height: 22),
        const AppSectionHeader(title: '快捷入口'),
        const SizedBox(height: 8),
        _UnifiedShortcutsList(
          momentsAvailable: data.momentsAvailable,
          linksAvailable: data.linksAvailable,
          onOpenMoments: onOpenMoments,
          onOpenLinks: onOpenLinks,
          onOpenSinglePages: onOpenSinglePages,
          onOpenTaxonomy: onOpenTaxonomy,
          onOpenSite: onOpenSite,
        ),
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
            text: '第一篇故事还在等你落笔，从一个小想法开始吧。',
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
      ],
    );
  }
}

extension _DashboardRowHeight on Widget {
  Widget withFixedHeight(double height) => SizedBox(height: height, child: this);
}

class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({
    required this.session,
    required this.themeMode,
    required this.savedSitesCount,
    required this.onSwitchSiteTap,
    required this.onThemeTap,
    required this.onLogoutTap,
  });

  final HaloSession session;
  final ThemeMode themeMode;
  final int savedSitesCount;
  final VoidCallback onSwitchSiteTap;
  final VoidCallback onThemeTap;
  final VoidCallback onLogoutTap;

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return '早上好';
    if (hour >= 12 && hour < 18) return '下午好';
    return '晚上好';
  }

  String _initialOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'H';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final displayName = session.preferredName;
    final avatarFallback = SizedBox(
      width: 56,
      height: 56,
      child: ColoredBox(
        color: colors.secondaryContainer,
        child: Center(
          child: Text(
            _initialOf(displayName),
            style: TextStyle(
              color: colors.onSecondaryContainer,
              fontSize: 23,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
    // Clean, gradient-free, open M3E header directly on scaffold surface
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          ClipPath(
            clipper: const M3EShapeClipper(M3EShapeKind.cookie9Sided),
            child: HaloImage(
              url: session.resolvedAvatarUrl,
              siteUrl: session.siteUrl,
              width: 56,
              height: 56,
              borderRadius: BorderRadius.zero,
              fallback: avatarFallback,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$_greeting，$displayName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 21,
                    height: 1.2,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  session.hostLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.3,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: savedSitesCount > 1 ? '切换站点' : '站点管理',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 34),
            padding: EdgeInsets.zero,
            onPressed: onSwitchSiteTap,
            icon: Icon(
              Icons.domain_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ),
          IconButton(
            tooltip: '退出登录',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 34),
            padding: EdgeInsets.zero,
            onPressed: onLogoutTap,
            icon: Icon(
              Icons.logout_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShapeIconBadge extends StatelessWidget {
  const _ShapeIconBadge({
    required this.kind,
    required this.size,
    required this.background,
    required this.iconColor,
    required this.icon,
  });

  final M3EShapeKind kind;
  final double size;
  final Color background;
  final Color iconColor;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return M3EShapeContainer(
      kind: kind,
      width: size,
      height: size,
      color: background,
      child: Center(
        child: Icon(icon, size: size * 0.48, color: iconColor),
      ),
    );
  }
}

class _PressScaleCard extends StatefulWidget {
  const _PressScaleCard({
    required this.child,
    this.onPressed,
    this.color,
    this.borderRadius,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final Color? color;
  final BorderRadius? borderRadius;
  final String? semanticLabel;

  @override
  State<_PressScaleCard> createState() => _PressScaleCardState();
}

class _PressScaleCardState extends State<_PressScaleCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.975 : 1,
      duration: const Duration(milliseconds: 150),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: M3ECard(
        variant: M3ECardVariant.filled,
        color: widget.color,
        borderRadius: widget.borderRadius ?? BorderRadius.circular(24),
        padding: EdgeInsets.zero,
        onPressed: widget.onPressed,
        haptic: widget.onPressed == null
            ? M3EHapticFeedback.none
            : M3EHapticFeedback.light,
        semanticLabel: widget.semanticLabel,
        onStateChanged: (state) {
          if (_pressed != state.pressed) {
            setState(() => _pressed = state.pressed);
          }
        },
        child: widget.child,
      ),
    );
  }
}

class _ArchStatCard extends StatelessWidget {
  const _ArchStatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.hint,
    required this.background,
    required this.foreground,
    required this.iconBackground,
    required this.iconForeground,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String hint;
  final Color background;
  final Color foreground;
  final Color iconBackground;
  final Color iconForeground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Expressive arch-inspired silhouette contrasting with neighboring scalloped shape
    return _PressScaleCard(
      onPressed: onTap,
      color: background,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(44),
        bottom: Radius.circular(20),
      ),
      semanticLabel: '$label $value，$hint',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _ShapeIconBadge(
                  kind: M3EShapeKind.cookie4Sided,
                  size: 36,
                  background: iconBackground,
                  iconColor: iconForeground,
                  icon: icon,
                ),
                const Spacer(),
                if (onTap != null)
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 18,
                    color: foreground.withValues(alpha: 0.72),
                  ),
              ],
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  color: foreground,
                  fontSize: 44,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              hint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground.withValues(alpha: 0.72),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CookieVisitsCard extends StatefulWidget {
  const _CookieVisitsCard({required this.visits});

  final int? visits;

  @override
  State<_CookieVisitsCard> createState() => _CookieVisitsCardState();
}

class _CookieVisitsCardState extends State<_CookieVisitsCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.onTertiaryContainer;
    // Actual M3E cookie12Sided scalloped container shape (distinct from adjacent arch card)
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1,
      duration: const Duration(milliseconds: 160),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipPath(
            clipper: const M3EShapeClipper(M3EShapeKind.cookie12Sided),
            child: Material(
              color: colors.tertiaryContainer,
              child: InkWell(
                onTapDown: (_) => setState(() => _pressed = true),
                onTapUp: (_) => setState(() => _pressed = false),
                onTapCancel: () => setState(() => _pressed = false),
                onTap: () {},
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 18,
                        color: foreground.withValues(alpha: 0.8),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          formatCompactCount(widget.visits),
                          style: TextStyle(
                            color: foreground,
                            fontSize: 34,
                            height: 1.0,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.9,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '总访问量',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: foreground.withValues(alpha: 0.84),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CommentsPillCard extends StatelessWidget {
  const _CommentsPillCard({required this.comments, required this.onTap});

  final int? comments;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.onSurface;
    // Calm Stadium Pill card balancing the expressive Arch + Cookie row above
    return _PressScaleCard(
      onPressed: onTap,
      color: colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(999),
      semanticLabel: '评论 ${formatCompactCount(comments)}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: M3EShapeKind.clover4Leaf,
              size: 40,
              background: colors.secondaryContainer,
              iconColor: colors.onSecondaryContainer,
              icon: Icons.chat_bubble_outline_rounded,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '评论',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    comments == null ? '等待同步' : '查看并回应每一条留言',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatCompactCount(comments),
              style: TextStyle(
                color: foreground,
                fontSize: 28,
                height: 1.0,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_outward_rounded,
              size: 16,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingReviewCard extends StatelessWidget {
  const _PendingReviewCard({required this.pending, required this.onTap});

  final int? pending;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasPending = pending != null && pending! > 0;
    final isClear = pending == 0;
    final Color background;
    final Color foreground;
    final Color iconBackground;
    final Color iconForeground;
    final M3EShapeKind shape;
    final IconData icon;
    final String hint;
    if (hasPending) {
      background = colors.errorContainer;
      foreground = colors.onErrorContainer;
      iconBackground = colors.error;
      iconForeground = colors.onError;
      shape = M3EShapeKind.burst;
      icon = Icons.mark_email_unread_outlined;
      hint = '有 ${formatCompactCount(pending)} 条留言，正等着你的回应';
    } else if (isClear) {
      background = colors.surfaceContainerLow;
      foreground = colors.onSurface;
      iconBackground = colors.primaryContainer;
      iconForeground = colors.onPrimaryContainer;
      shape = M3EShapeKind.heart;
      icon = Icons.mark_email_read_outlined;
      hint = '评论区很清爽，暂时没有等待审核的留言';
    } else {
      background = colors.surfaceContainerLow;
      foreground = colors.onSurface;
      iconBackground = colors.secondaryContainer;
      iconForeground = colors.onSecondaryContainer;
      shape = M3EShapeKind.softBurst;
      icon = Icons.mark_email_unread_outlined;
      hint = '暂时读不到审核数据，稍后再来看看';
    }
    return _PressScaleCard(
      onPressed: onTap,
      color: background,
      borderRadius: BorderRadius.circular(999),
      semanticLabel: '待审核评论 ${formatCompactCount(pending)}，$hint',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: shape,
              size: 40,
              background: iconBackground,
              iconColor: iconForeground,
              icon: icon,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '待审核评论',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.72),
                      fontSize: 11,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                formatCompactCount(pending),
                style: TextStyle(
                  color: foreground,
                  fontSize: 28,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

class _PrimaryCreateHero extends StatelessWidget {
  const _PrimaryCreateHero({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.onPrimary;
    // Per Google M3E research ("4x faster to spot"): make the #1 action unmistakably
    // larger, rounder (full pill), and the sole solid primary surface on the screen.
    return _PressScaleCard(
      onPressed: onTap,
      color: colors.primary,
      borderRadius: BorderRadius.circular(999),
      semanticLabel: '写新文章，把此刻的想法写成下一篇文章',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: M3EShapeKind.softBurst,
              size: 46,
              background: foreground.withValues(alpha: 0.18),
              iconColor: foreground,
              icon: Icons.edit_note_rounded,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '写新文章',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 19,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '把此刻的想法，写成下一篇文章',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.84),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: foreground.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_forward_rounded,
                color: foreground,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnifiedShortcutsList extends StatelessWidget {
  const _UnifiedShortcutsList({
    required this.momentsAvailable,
    required this.linksAvailable,
    required this.onOpenMoments,
    required this.onOpenLinks,
    required this.onOpenSinglePages,
    required this.onOpenTaxonomy,
    required this.onOpenSite,
  });

  final bool momentsAvailable;
  final bool linksAvailable;
  final VoidCallback onOpenMoments;
  final VoidCallback onOpenLinks;
  final VoidCallback onOpenSinglePages;
  final VoidCallback onOpenTaxonomy;
  final VoidCallback onOpenSite;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final entries = <({
      IconData icon,
      M3EShapeKind shape,
      String title,
      String subtitle,
      Color bg,
      Color fg,
      VoidCallback onTap,
    })>[
      if (momentsAvailable)
        (
          icon: Icons.bubble_chart_outlined,
          shape: M3EShapeKind.cookie9Sided,
          title: '瞬间',
          subtitle: '记录此刻片段',
          bg: colors.tertiaryContainer,
          fg: colors.onTertiaryContainer,
          onTap: onOpenMoments,
        ),
      if (linksAvailable)
        (
          icon: Icons.link_rounded,
          shape: M3EShapeKind.clover4Leaf,
          title: '友情链接',
          subtitle: '管理互链站点',
          bg: colors.secondaryContainer,
          fg: colors.onSecondaryContainer,
          onTap: onOpenLinks,
        ),
      (
        icon: Icons.pages_outlined,
        shape: M3EShapeKind.square,
        title: '单页面',
        subtitle: '关于、归档等独立页面',
        bg: colors.surfaceContainerHighest,
        fg: colors.onSurfaceVariant,
        onTap: onOpenSinglePages,
      ),
      (
        icon: Icons.sell_outlined,
        shape: M3EShapeKind.cookie4Sided,
        title: '分类与标签',
        subtitle: '整理文章结构与标签',
        bg: colors.surfaceContainerHighest,
        fg: colors.onSurfaceVariant,
        onTap: onOpenTaxonomy,
      ),
      (
        icon: Icons.open_in_new_rounded,
        shape: M3EShapeKind.circle,
        title: '访问站点',
        subtitle: '在内建浏览器打开前台',
        bg: colors.surfaceContainerHighest,
        fg: colors.onSurfaceVariant,
        onTap: onOpenSite,
      ),
    ];

    return SegmentedList(
      itemCount: entries.length,
      onTap: (i) => entries[i].onTap(),
      itemBuilder: (context, index) {
        final item = entries[index];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              _ShapeIconBadge(
                kind: item.shape,
                size: 36,
                background: item.bg,
                iconColor: item.fg,
                icon: item.icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        );
      },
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
    final foreground = colors.onSecondaryContainer;
    return _PressScaleCard(
      onPressed: onTap,
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(22),
      semanticLabel: '继续编辑 ${post.title}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: M3EShapeKind.cookie4Sided,
              size: 40,
              background: colors.secondary,
              iconColor: colors.onSecondary,
              icon: Icons.edit_rounded,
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
                      color: foreground.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, size: 20, color: foreground),
          ],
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          M3EShapeContainer(
            kind: M3EShapeKind.cookie4Sided,
            width: 42,
            height: 42,
            color: colors.primaryContainer,
            child: Center(
              child: Icon(icon, size: 21, color: colors.onPrimaryContainer),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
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
