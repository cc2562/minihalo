import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/single_page_list_controller.dart';
import '../../models/editor_target.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import '../posts/widgets/post_list_item.dart';

enum _PageListAction {
  edit,
  publish,
  unpublish,
  preview,
  copyLink,
  recycle,
  restore,
  deletePermanently,
}

class SinglePageListScreen extends StatefulWidget {
  const SinglePageListScreen({
    super.key,
    required this.controller,
    required this.session,
    required this.onCreatePage,
    required this.onOpenEditor,
    required this.onDataChanged,
  });

  final SinglePageListController controller;
  final HaloSession session;
  final VoidCallback onCreatePage;
  final ValueChanged<HaloPostSummary> onOpenEditor;
  final VoidCallback onDataChanged;

  @override
  State<SinglePageListScreen> createState() => _SinglePageListScreenState();
}

class _SinglePageListScreenState extends State<SinglePageListScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.ensureLoaded();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 280) {
      widget.controller.loadMore();
    }
  }

  Future<void> _handleRefresh() async {
    await widget.controller.refresh();
    if (!mounted) return;
    if (widget.controller.refreshError != null) {
      showAppSnack(
        context,
        '刷新失败：${widget.controller.refreshError}',
        isError: true,
      );
    }
  }

  void _clearSearch() {
    _searchController.clear();
    widget.controller.clearKeyword();
  }

  void _resetAllFilters() {
    _searchController.clear();
    widget.controller.resetAllFilters();
  }

  Future<void> _openPageActions(HaloPostSummary page) async {
    if (widget.controller.isBusy(page.name)) return;
    final action = await showModalBottomSheet<_PageListAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _PageActionsSheet(
        page: page,
        inRecycleBin:
            widget.controller.query.status == PostStatusFilter.recycleBin,
      ),
    );
    if (action == null || !mounted) return;
    await _handleAction(page, action);
  }

  Future<void> _handleAction(
    HaloPostSummary page,
    _PageListAction action,
  ) async {
    switch (action) {
      case _PageListAction.edit:
        widget.onOpenEditor(page);
        return;
      case _PageListAction.preview:
        await openInAppBrowser(
          context,
          url: EditorTargetType.singlePage.previewUrl(
            widget.session.siteUrl,
            page.name,
          ),
          title: page.title,
        );
        return;
      case _PageListAction.copyLink:
        final link = page.permalink?.trim() ?? '';
        if (link.isEmpty) return;
        await Clipboard.setData(ClipboardData(text: link));
        if (mounted) showAppSnack(context, '页面链接已复制');
        return;
      case _PageListAction.publish:
        final updating = page.published;
        final confirmed = await showAppConfirmDialog(
          context,
          title: updating ? '更新发布页面？' : '发布这个页面？',
          message: updating
              ? '将把页面当前内容更新到站点前台。'
              : '发布后，页面会出现在站点前台（受可见性设置影响）。',
          confirmLabel: updating ? '更新发布' : '发布',
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          () => widget.controller.publish(page),
          success: updating ? '页面已更新发布' : '页面已发布',
        );
        return;
      case _PageListAction.unpublish:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '取消发布页面？',
          message: '取消发布后页面会回到草稿状态，前台将无法访问。',
          confirmLabel: '取消发布',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          () => widget.controller.unpublish(page),
          success: '已取消发布，页面已回到草稿',
        );
        return;
      case _PageListAction.recycle:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '将页面移入回收站？',
          message: '页面会从当前列表移除，稍后仍可在回收站中恢复。',
          confirmLabel: '移入回收站',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          () => widget.controller.recycle(page),
          success: '页面已移入回收站',
        );
        return;
      case _PageListAction.restore:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '恢复这个页面？',
          message: '页面会离开回收站，恢复到正常单页面列表。',
          confirmLabel: '恢复',
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          () => widget.controller.restore(page),
          success: '页面已恢复',
        );
        return;
      case _PageListAction.deletePermanently:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '彻底删除页面？',
          message: '将永久删除《${page.title}》及其内容快照。\n\n此操作不可恢复，也无法从回收站找回。',
          confirmLabel: '永久删除',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          () => widget.controller.deletePermanently(page),
          success: '页面已彻底删除',
        );
        return;
    }
  }

  Future<void> _runMutation(
    Future<void> Function() action, {
    required String success,
  }) async {
    try {
      await action();
      if (!mounted) return;
      showAppSnack(context, success);
      widget.onDataChanged();
    } catch (e) {
      if (!mounted) return;
      showAppSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('单页面'),
        actions: [
          IconButton(
            tooltip: '刷新单页面',
            onPressed: widget.controller.refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: M3EAppFab(
        label: '新建页面',
        icon: Icons.add_rounded,
        onPressed: widget.onCreatePage,
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final pages = controller.pages;
            final hasAnyFilter =
                query.keyword.isNotEmpty ||
                query.status != PostStatusFilter.all;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Row(
                    children: [
                      if (controller.initialized)
                        Text(
                          '共 ${controller.total} 个页面',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      const Spacer(),
                      if (controller.isLocalScanMode)
                        Text(
                          '正在本地扫描筛选',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) {
                      return TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: controller.setKeyword,
                        onSubmitted: controller.submitKeyword,
                        decoration: InputDecoration(
                          hintText: '搜索页面标题、别名或摘要',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: value.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '清空搜索',
                                  onPressed: _clearSearch,
                                  icon: const Icon(Icons.close_rounded),
                                ),
                          filled: true,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                M3EFilterGroup(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  selectedIndex: PostStatusFilter.values.indexOf(query.status),
                  semanticLabel: '单页面状态筛选',
                  options: [
                    for (final status in PostStatusFilter.values)
                      M3EFilterOption(
                        label: status.label,
                        onTap: () => controller.setStatus(status),
                      ),
                  ],
                ),
                if (controller.refreshing) const AppLinearLoader(),
                Expanded(
                  child: _buildBody(
                    context,
                    pages: pages,
                    controller: controller,
                    hasAnyFilter: hasAnyFilter,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required List<HaloPostSummary> pages,
    required SinglePageListController controller,
    required bool hasAnyFilter,
  }) {
    if (controller.loading && pages.isEmpty) {
      return AppLoadingView(
        message: controller.scanning ? '正在扫描有未发布修改的页面…' : '正在加载单页面…',
      );
    }
    if (controller.error != null && pages.isEmpty) {
      return AppErrorView(message: controller.error!, onRetry: controller.refresh);
    }
    if (pages.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return AppRefreshIndicator(
            showIndicator: false,
            onRefresh: _handleRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: hasAnyFilter
                    ? AppEmptyView(
                        icon: Icons.search_off_rounded,
                        title: '没有符合条件的单页面',
                        message: '试试更换关键词，或清除状态筛选条件。',
                        actionLabel: '清空筛选',
                        onAction: _resetAllFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.pages_outlined,
                        title: '还没有单页面',
                        message: '创建一个“关于”或“友链”页面吧，让访客更了解你。',
                        actionLabel: '新建页面',
                        onAction: widget.onCreatePage,
                      ),
              ),
            ),
          );
        },
      );
    }
    return AppRefreshIndicator(
      showIndicator: false,
      onRefresh: _handleRefresh,
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 108),
        itemCount: pages.length + 1,
        separatorBuilder: (context, index) =>
            SizedBox(height: index < pages.length - 1 ? 2 : 10),
        itemBuilder: (context, index) {
          if (index == pages.length) return _buildFooter(context, controller);
          final page = pages[index];
          final busy = controller.isBusy(page.name);
          return SegmentedSurface(
            radius: segmentRadiusFor(index, pages.length),
            selected: false,
            onTap: busy ? null : () => widget.onOpenEditor(page),
            onLongPress: busy ? null : () => _openPageActions(page),
            child: PostListItem(
              post: page,
              session: widget.session,
              busy: busy,
              moreTooltip: '页面操作',
              onMore: () => _openPageActions(page),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    SinglePageListController controller,
  ) {
    final colors = Theme.of(context).colorScheme;
    if (controller.loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppInlineLoader(size: 16),
            const SizedBox(width: 9),
            Text(
              '正在加载更多单页面…',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12.5),
            ),
          ],
        ),
      );
    }
    if (controller.loadMoreError != null) {
      return Column(
        children: [
          Text(
            '加载更多失败：${controller.loadMoreError}',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.error, fontSize: 12),
          ),
          TextButton(
            onPressed: controller.loadMore,
            child: const Text('重试加载'),
          ),
        ],
      );
    }
    if (controller.hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            '继续上滑加载更多',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.done_all_rounded,
            size: 15,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            '已加载全部 ${controller.total} 个页面',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _PageActionsSheet extends StatelessWidget {
  const _PageActionsSheet({required this.page, required this.inRecycleBin});

  final HaloPostSummary page;
  final bool inRecycleBin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final actions =
        <
          ({
            _PageListAction action,
            String label,
            IconData icon,
            bool destructive,
          })
        >[];
    if (!inRecycleBin) {
      actions.add((
        action: _PageListAction.edit,
        label: '编辑页面',
        icon: Icons.edit_outlined,
        destructive: false,
      ));
      if (!page.published || page.hasUnpublishedChanges) {
        actions.add((
          action: _PageListAction.publish,
          label: page.published ? '更新发布' : '发布',
          icon: Icons.publish_rounded,
          destructive: false,
        ));
      }
      if (page.published) {
        actions.add((
          action: _PageListAction.unpublish,
          label: '取消发布',
          icon: Icons.unpublished_rounded,
          destructive: false,
        ));
      }
      actions.add((
        action: _PageListAction.preview,
        label: '预览页面',
        icon: Icons.open_in_new_rounded,
        destructive: false,
      ));
      if (page.permalink?.isNotEmpty == true) {
        actions.add((
          action: _PageListAction.copyLink,
          label: '复制页面链接',
          icon: Icons.link_rounded,
          destructive: false,
        ));
      }
      actions.add((
        action: _PageListAction.recycle,
        label: '移入回收站',
        icon: Icons.delete_sweep_outlined,
        destructive: true,
      ));
    } else {
      actions.add((
        action: _PageListAction.restore,
        label: '恢复页面',
        icon: Icons.restore_rounded,
        destructive: false,
      ));
      actions.add((
        action: _PageListAction.deletePermanently,
        label: '彻底删除',
        icon: Icons.delete_forever_rounded,
        destructive: true,
      ));
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    page.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${page.statusLabel} · 单页面',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            SegmentedList(
              itemCount: actions.length,
              onTap: (index) =>
                  Navigator.of(context).pop(actions[index].action),
              itemBuilder: (context, index) {
                final item = actions[index];
                final color = item.destructive ? colors.error : null;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 21, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(color: color, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
