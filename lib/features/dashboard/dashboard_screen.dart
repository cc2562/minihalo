import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/dashboard_controller.dart';
import '../../models/halo_comment.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../models/halo_stats.dart';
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
        const SizedBox(height: 2),
        _WelcomeHero(
          session: session,
          stats: stats,
          themeMode: themeMode,
          savedSitesCount: savedSitesCount,
          onSwitchSiteTap: onOpenSiteSwitcher,
          onThemeTap: onThemeTap,
          onLogoutTap: onLogoutTap,
        ),
        const SizedBox(height: 12),
        _BentoVisitsCard(visits: stats.visits),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 118,
                child: _BentoStatCard(
                  icon: Icons.description_outlined,
                  shape: M3EShapeKind.cookie9Sided,
                  label: '文章',
                  value: formatCompactCount(stats.posts),
                  hint: stats.posts == null ? '等待同步' : '点开看看全部文章',
                  background: colors.secondaryContainer,
                  foreground: colors.onSecondaryContainer,
                  iconBackground: colors.secondary,
                  iconForeground: colors.onSecondary,
                  onTap: onOpenPosts,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 118,
                child: _BentoStatCard(
                  icon: Icons.chat_bubble_outline_rounded,
                  shape: M3EShapeKind.clover4Leaf,
                  label: '评论',
                  value: formatCompactCount(stats.comments),
                  hint: stats.comments == null ? '等待同步' : '回应每一条留言',
                  background: colors.tertiaryContainer,
                  foreground: colors.onTertiaryContainer,
                  iconBackground: colors.tertiary,
                  iconForeground: colors.onTertiary,
                  onTap: onOpenComments,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _PendingReviewCard(
          pending: data.pendingComments,
          onTap: onOpenPendingComments,
        ),
        const SizedBox(height: 14),
        const AppSectionHeader(title: '快捷操作'),
        const SizedBox(height: 6),
        _PrimaryCreateCard(onTap: onCreatePost),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _QuickAction(
                icon: Icons.pages_outlined,
                label: '单页面',
                onTap: onOpenSinglePages,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickAction(
                icon: Icons.sell_outlined,
                label: '分类与标签',
                onTap: onOpenTaxonomy,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _QuickAction(
                icon: Icons.open_in_new_rounded,
                label: '访问站点',
                onTap: onOpenSite,
              ),
            ),
          ],
        ),
        if (data.momentsAvailable || data.linksAvailable) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              if (data.momentsAvailable)
                Expanded(
                  child: _PluginShortcutCard(
                    icon: Icons.bubble_chart_outlined,
                    shape: M3EShapeKind.cookie9Sided,
                    label: '瞬间',
                    subtitle: '记录此刻片段',
                    background: colors.tertiaryContainer,
                    foreground: colors.onTertiaryContainer,
                    iconBackground: colors.tertiary,
                    iconForeground: colors.onTertiary,
                    onTap: onOpenMoments,
                  ),
                ),
              if (data.momentsAvailable && data.linksAvailable)
                const SizedBox(width: 8),
              if (data.linksAvailable)
                Expanded(
                  child: _PluginShortcutCard(
                    icon: Icons.link_rounded,
                    shape: M3EShapeKind.clover4Leaf,
                    label: '友情链接',
                    subtitle: '互链喜欢的站点',
                    background: colors.secondaryContainer,
                    foreground: colors.onSecondaryContainer,
                    iconBackground: colors.secondary,
                    iconForeground: colors.onSecondary,
                    onTap: onOpenLinks,
                  ),
                ),
            ],
          ),
        ],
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

class _WelcomeHero extends StatelessWidget {
  const _WelcomeHero({
    required this.session,
    required this.stats,
    required this.themeMode,
    required this.savedSitesCount,
    required this.onSwitchSiteTap,
    required this.onThemeTap,
    required this.onLogoutTap,
  });

  final HaloSession session;
  final HaloDashboardStats stats;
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
      width: 50,
      height: 50,
      child: ColoredBox(
        color: colors.primary,
        child: Center(
          child: Text(
            _initialOf(displayName),
            style: TextStyle(
              color: colors.onPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primaryContainer,
            Color.lerp(
              colors.primaryContainer,
              colors.tertiaryContainer,
              0.55,
            )!,
            colors.tertiaryContainer,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -30,
            top: -38,
            child: IgnorePointer(
              child: M3EShapeContainer(
                kind: M3EShapeKind.sunny,
                width: 132,
                height: 132,
                color: colors.onPrimaryContainer.withValues(alpha: 0.07),
              ),
            ),
          ),
          Positioned(
            left: -28,
            bottom: -46,
            child: IgnorePointer(
              child: M3EShapeContainer(
                kind: M3EShapeKind.cookie9Sided,
                width: 108,
                height: 108,
                color: colors.onPrimaryContainer.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            child: Row(
              children: [
                ClipPath(
                  clipper: const M3EShapeClipper(M3EShapeKind.cookie9Sided),
                  child: HaloImage(
                    url: session.resolvedAvatarUrl,
                    siteUrl: session.siteUrl,
                    width: 50,
                    height: 50,
                    borderRadius: BorderRadius.zero,
                    fallback: avatarFallback,
                  ),
                ),
                const SizedBox(width: 10),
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
                          color: colors.onPrimaryContainer,
                          fontSize: 18,
                          height: 1.22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '已记录 ${formatCompactCount(stats.posts)} 篇文章 · 累计 ${formatCompactCount(stats.visits)} 次访问',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onPrimaryContainer.withValues(
                            alpha: 0.78,
                          ),
                          fontSize: 11.5,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: savedSitesCount > 1 ? '切换站点' : '站点管理',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 30,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onSwitchSiteTap,
                      icon: Icon(
                        Icons.domain_rounded,
                        size: 20,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    IconButton(
                      tooltip: '切换主题',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onThemeTap,
                      icon: Icon(
                        themeMode == ThemeMode.dark
                            ? Icons.dark_mode_rounded
                            : themeMode == ThemeMode.light
                            ? Icons.light_mode_rounded
                            : Icons.brightness_auto_rounded,
                        size: 20,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                    IconButton(
                      tooltip: '退出登录',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onLogoutTap,
                      icon: Icon(
                        Icons.logout_rounded,
                        size: 20,
                        color: colors.onPrimaryContainer,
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
    this.variant = M3ECardVariant.filled,
    this.color,
    this.borderRadius,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final M3ECardVariant variant;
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
        variant: widget.variant,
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

class _BentoVisitsCard extends StatelessWidget {
  const _BentoVisitsCard({required this.visits});

  final int? visits;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.onPrimary;
    return _PressScaleCard(
      color: colors.primary,
      borderRadius: BorderRadius.circular(26),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 15,
                        color: foreground.withValues(alpha: 0.86),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '总访问量',
                        style: TextStyle(
                          color: foreground.withValues(alpha: 0.86),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatCompactCount(visits),
                      style: TextStyle(
                        color: foreground,
                        fontSize: 40,
                        height: 1.0,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    visits == null ? '访问数据暂未同步' : '每一次访问，都是有人在认真读你的文字。',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.78),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _ShapeIconBadge(
              kind: M3EShapeKind.sunny,
              size: 46,
              background: foreground.withValues(alpha: 0.16),
              iconColor: foreground,
              icon: Icons.auto_graph_rounded,
            ),
          ],
        ),
      ),
    );
  }
}

class _BentoStatCard extends StatelessWidget {
  const _BentoStatCard({
    required this.icon,
    required this.shape,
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
  final M3EShapeKind shape;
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
    return _PressScaleCard(
      onPressed: onTap,
      color: background,
      borderRadius: BorderRadius.circular(22),
      semanticLabel: '$label $value，$hint',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _ShapeIconBadge(
                  kind: shape,
                  size: 30,
                  background: iconBackground,
                  iconColor: iconForeground,
                  icon: icon,
                ),
                const Spacer(),
                if (onTap != null)
                  Icon(
                    Icons.arrow_outward_rounded,
                    size: 15,
                    color: foreground.withValues(alpha: 0.68),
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
                  fontSize: 36,
                  height: 1.0,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground.withValues(alpha: 0.7),
                    fontSize: 9.5,
                  ),
                ),
              ],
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
      background = colors.primaryContainer;
      foreground = colors.onPrimaryContainer;
      iconBackground = colors.primary;
      iconForeground = colors.onPrimary;
      shape = M3EShapeKind.heart;
      icon = Icons.mark_email_read_outlined;
      hint = '评论区很清爽，暂时没有等待审核的留言';
    } else {
      background = colors.secondaryContainer;
      foreground = colors.onSecondaryContainer;
      iconBackground = colors.secondary;
      iconForeground = colors.onSecondary;
      shape = M3EShapeKind.softBurst;
      icon = Icons.mark_email_unread_outlined;
      hint = '暂时读不到审核数据，稍后再来看看';
    }
    return SizedBox(
      height: 76,
      child: _PressScaleCard(
        onPressed: onTap,
        color: background,
        borderRadius: BorderRadius.circular(24),
        semanticLabel: '待审核评论 ${formatCompactCount(pending)}，$hint',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              _ShapeIconBadge(
                kind: shape,
                size: 40,
                background: iconBackground,
                iconColor: iconForeground,
                icon: icon,
              ),
              const SizedBox(width: 10),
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
                    const SizedBox(height: 3),
                    Text(
                      hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground.withValues(alpha: 0.76),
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
                    fontSize: 36,
                    height: 1.0,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryCreateCard extends StatelessWidget {
  const _PrimaryCreateCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = colors.onPrimary;
    return _PressScaleCard(
      onPressed: onTap,
      color: colors.primary,
      borderRadius: BorderRadius.circular(24),
      semanticLabel: '写新文章，把此刻的想法写成下一篇文章',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: M3EShapeKind.softBurst,
              size: 40,
              background: foreground.withValues(alpha: 0.17),
              iconColor: foreground,
              icon: Icons.edit_note_rounded,
            ),
            const SizedBox(width: 10),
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
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '把此刻的想法，写成下一篇文章',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.82),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_rounded, color: foreground, size: 22),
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
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _PressScaleCard(
      onPressed: onTap,
      variant: M3ECardVariant.outlined,
      borderRadius: BorderRadius.circular(18),
      semanticLabel: label,
      child: SizedBox(
        height: 72,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 21, color: colors.primary),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PluginShortcutCard extends StatelessWidget {
  const _PluginShortcutCard({
    required this.icon,
    required this.shape,
    required this.label,
    required this.subtitle,
    required this.background,
    required this.foreground,
    required this.iconBackground,
    required this.iconForeground,
    required this.onTap,
  });

  final IconData icon;
  final M3EShapeKind shape;
  final String label;
  final String subtitle;
  final Color background;
  final Color foreground;
  final Color iconBackground;
  final Color iconForeground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _PressScaleCard(
      onPressed: onTap,
      color: background,
      borderRadius: BorderRadius.circular(22),
      semanticLabel: label,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 10, 7, 10),
        child: Row(
          children: [
            _ShapeIconBadge(
              kind: shape,
              size: 34,
              background: iconBackground,
              iconColor: iconForeground,
              icon: icon,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground.withValues(alpha: 0.74),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_outward_rounded,
              size: 15,
              color: foreground.withValues(alpha: 0.7),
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
