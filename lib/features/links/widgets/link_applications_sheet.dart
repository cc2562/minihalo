import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/link_list_controller.dart';
import '../../../models/halo_link.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/state_views.dart';

Future<void> showLinkApplicationsSheet(
  BuildContext context, {
  required LinkListController controller,
  required HaloSession session,
}) {
  controller.loadApplications(refresh: true);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.84,
      child: LinkApplicationsSheet(
        controller: controller,
        session: session,
      ),
    ),
  );
}

class LinkApplicationsSheet extends StatefulWidget {
  const LinkApplicationsSheet({
    super.key,
    required this.controller,
    required this.session,
  });

  final LinkListController controller;
  final HaloSession session;

  @override
  State<LinkApplicationsSheet> createState() => _LinkApplicationsSheetState();
}

class _LinkApplicationsSheetState extends State<LinkApplicationsSheet> {
  Future<void> _approve(HaloLinkApplication application) async {
    if (widget.controller.isApplicationBusy(application.name)) return;
    try {
      await widget.controller.approveApplication(application);
      if (!mounted) return;
      showAppSnack(context, '已通过“${application.displayName}”的友链申请，并已添加到友链');
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '通过友链申请失败：$e', isError: true);
      }
    }
  }

  Future<void> _reject(HaloLinkApplication application) async {
    if (widget.controller.isApplicationBusy(application.name)) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '拒绝该友链申请？',
      message: '将拒绝“${application.displayName}”提交的友链申请，申请状态会标记为已拒绝。',
      confirmLabel: '拒绝申请',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.controller.rejectApplication(application);
      if (!mounted) return;
      showAppSnack(context, '已拒绝“${application.displayName}”的友链申请');
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '拒绝友链申请失败：$e', isError: true);
      }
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
          final applications = controller.applications;
          final subtitle = controller.applicationsLoading && applications.isEmpty
              ? '正在同步申请列表…'
              : controller.applicationsTotal > 0
              ? '共 ${controller.applicationsTotal} 条待通过'
              : '审核访客提交的友链申请';
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '待通过友链申请',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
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
                    IconButton(
                      tooltip: '刷新申请',
                      onPressed: controller.applicationsLoading
                          ? null
                          : () => controller.loadApplications(refresh: true),
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              if (controller.applicationsLoading && applications.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: AppLinearLoader(),
                ),
              Expanded(
                child: _buildBody(context, controller, applications),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    LinkListController controller,
    List<HaloLinkApplication> applications,
  ) {
    if (controller.applicationsLoading && applications.isEmpty) {
      return const AppLoadingView(message: '正在加载友链申请…');
    }
    if (controller.applicationsUnsupported) {
      return const AppEmptyView(
        icon: Icons.extension_off_outlined,
        title: '当前友链插件不支持申请审核',
        message: '请升级 Halo 的友情链接插件后再查看友链申请。',
      );
    }
    if (controller.applicationsError != null && applications.isEmpty) {
      return AppErrorView(
        title: '加载友链申请失败',
        message: controller.applicationsError!,
        onRetry: () => controller.loadApplications(refresh: true),
      );
    }
    if (applications.isEmpty) {
      return AppRefreshIndicator(
        showIndicator: false,
        onRefresh: () => controller.loadApplications(refresh: true),
        child: const SingleChildScrollView(
          physics: AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: 380,
            child: AppEmptyView(
              icon: Icons.how_to_reg_outlined,
              title: '没有待通过的友链申请',
              message: '访客通过主题表单或评论提交的友链申请会显示在这里。',
            ),
          ),
        ),
      );
    }
    return AppRefreshIndicator(
      showIndicator: false,
      onRefresh: () => controller.loadApplications(refresh: true),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
        itemCount: applications.length + (controller.applicationsHasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index >= applications.length) {
            return Center(
              child: controller.applicationsLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: AppInlineLoader(size: 20),
                    )
                  : TextButton(
                      onPressed: controller.loadMoreApplications,
                      child: const Text('加载更多申请'),
                    ),
            );
          }
          final application = applications[index];
          return _ApplicationCard(
            application: application,
            session: widget.session,
            busy: controller.isApplicationBusy(application.name),
            onApprove: () => _approve(application),
            onReject: () => _reject(application),
          );
        },
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.session,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  final HaloLinkApplication application;
  final HaloSession session;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final logoUrl = session.resolveAssetUrl(application.logo);
    final initial = application.displayName.trim().isEmpty
        ? '友'
        : String.fromCharCode(
            application.displayName.trim().runes.first,
          ).toUpperCase();
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: HaloImage(
                    url: logoUrl,
                    siteUrl: session.siteUrl,
                    width: 44,
                    height: 44,
                    borderRadius: BorderRadius.zero,
                    backgroundColor: colors.primaryContainer,
                    fallbackIcon: Icons.link_rounded,
                    fallback: Center(
                      child: Text(
                        initial,
                        style: TextStyle(
                          color: colors.onPrimaryContainer,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              application.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AppStatusPill(
                            label: application.statusLabel,
                            color: colors.tertiary,
                            dense: true,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        application.hostLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (application.description.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          application.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.42,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AppStatusPill(
                  label: application.originLabel,
                  color: colors.secondary,
                  dense: true,
                  icon: application.originType == 'COMMENT'
                      ? Icons.forum_outlined
                      : Icons.description_outlined,
                ),
                if (application.createdAt != null)
                  Text(
                    formatRelativeTime(application.createdAt),
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (application.email.isNotEmpty)
                  Text(
                    application.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (application.backlink.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '反链：${application.backlink}',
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
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy ? null : onReject,
                    child: const Text('拒绝'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: busy ? null : onApprove,
                    child: busy
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 2),
                            child: AppInlineLoader(
                              size: 17,
                              color: Colors.white,
                            ),
                          )
                        : const Text('通过'),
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
