import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/attachment_controller.dart';
import '../../models/halo_attachment.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import 'widgets/attachment_detail_sheet.dart';
import 'widgets/attachment_filter_sheet.dart';
import 'widgets/attachment_grid_tile.dart';
import 'widgets/attachment_group_sheet.dart';
import 'widgets/attachment_list_item.dart';
import 'widgets/attachment_upload_sheet.dart';

class AttachmentScreen extends StatefulWidget {
  const AttachmentScreen({
    super.key,
    required this.controller,
    required this.session,
  });

  final AttachmentController controller;
  final HaloSession session;

  @override
  State<AttachmentScreen> createState() => _AttachmentScreenState();
}

class _AttachmentScreenState extends State<AttachmentScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  bool _gridView = true;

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
    if (_scrollController.position.extentAfter < 320) {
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

  void _resetFilters() {
    _searchController.clear();
    widget.controller.resetAllFilters();
  }

  Future<void> _openFilter() async {
    final selection = await showModalBottomSheet<AttachmentFilterSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AttachmentFilterSheet(controller: widget.controller),
    );
    if (selection == null || !mounted) return;
    widget.controller.applyAdvancedFilters(
      policyName: selection.policyName,
      groupName: selection.groupName,
      ungroupedOnly: selection.ungroupedOnly,
      type: selection.type,
      sort: selection.sort,
    );
  }

  Future<void> _openGroups() {
    return showAttachmentGroupSheet(context, controller: widget.controller);
  }

  Future<void> _openUpload() async {
    await showAttachmentUploadSheet(
      context,
      controller: widget.controller,
      initialGroupName: widget.controller.query.groupName,
    );
  }

  Future<void> _openDetail(HaloAttachment attachment) async {
    if (widget.controller.isBusy(attachment.name)) return;
    final deleted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AttachmentDetailSheet(
        controller: widget.controller,
        attachment: attachment,
        session: widget.session,
      ),
    );
    if (deleted == true && mounted) {
      showAppSnack(context, '附件已删除');
    }
  }

  void _removePolicyFilter() {
    final query = widget.controller.query;
    widget.controller.applyAdvancedFilters(
      policyName: null,
      groupName: query.groupName,
      ungroupedOnly: query.ungroupedOnly,
      type: query.type,
      sort: query.sort,
    );
  }

  void _removeTypeFilter() {
    final query = widget.controller.query;
    widget.controller.applyAdvancedFilters(
      policyName: query.policyName,
      groupName: query.groupName,
      ungroupedOnly: query.ungroupedOnly,
      type: AttachmentTypeFilter.all,
      sort: query.sort,
    );
  }

  void _removeSortFilter() {
    final query = widget.controller.query;
    widget.controller.applyAdvancedFilters(
      policyName: query.policyName,
      groupName: query.groupName,
      ungroupedOnly: query.ungroupedOnly,
      type: query.type,
      sort: AttachmentSort.newest,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: M3EExtendedFab(
        label: '上传',
        icon: const Icon(Icons.upload_rounded),
        onPressed: _openUpload,
      ),
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final attachments = controller.attachments;
            final hasAnyFilter =
                query.keyword.isNotEmpty ||
                query.policyName != null ||
                query.groupName != null ||
                query.ungroupedOnly ||
                query.type != AttachmentTypeFilter.all ||
                query.sort != AttachmentSort.newest;
            final showAdvancedChips =
                query.policyName != null ||
                query.type != AttachmentTypeFilter.all ||
                query.sort != AttachmentSort.newest;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                  child: Row(
                    children: [
                      Text(
                        '附件',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                      ),
                      const SizedBox(width: 8),
                      if (controller.initialized)
                        Text(
                          '${controller.total} 个',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      const Spacer(),
                      _ViewToggle(
                        grid: _gridView,
                        onChanged: (value) => setState(() => _gridView = value),
                      ),
                      const SizedBox(width: 6),
                      _AttachmentFilterButton(
                        count: query.enabledFilterCount,
                        onTap: _openFilter,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) {
                      return TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: controller.setKeyword,
                        onSubmitted: controller.submitKeyword,
                        decoration: InputDecoration(
                          hintText: '搜索文件名或显示名称',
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
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      ChoiceChip(
                        label: const Text('全部'),
                        selected:
                            query.groupName == null && !query.ungroupedOnly,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) {
                          if (!selected) return;
                          controller.setGroupFilter();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('未分组'),
                        selected: query.ungroupedOnly,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) {
                          if (!selected) return;
                          controller.setGroupFilter(ungroupedOnly: true);
                        },
                      ),
                      for (final group in controller.groups) ...[
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(group.displayName),
                          selected: query.groupName == group.name,
                          showCheckmark: false,
                          visualDensity: VisualDensity.compact,
                          onSelected: (selected) {
                            if (!selected) return;
                            controller.setGroupFilter(groupName: group.name);
                          },
                        ),
                      ],
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.settings_outlined, size: 16),
                        label: const Text('管理分组'),
                        visualDensity: VisualDensity.compact,
                        onPressed: _openGroups,
                      ),
                    ],
                  ),
                ),
                if (showAdvancedChips)
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(16, 6, 12, 2),
                      children: [
                        if (query.policyName != null)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InputChip(
                              label: Text(
                                '策略：${controller.policyDisplayName(query.policyName)}',
                              ),
                              onDeleted: _removePolicyFilter,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        if (query.type != AttachmentTypeFilter.all)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InputChip(
                              label: Text('类型：${query.type.label}'),
                              onDeleted: _removeTypeFilter,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        if (query.sort != AttachmentSort.newest)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InputChip(
                              label: Text('排序：${query.sort.label}'),
                              onDeleted: _removeSortFilter,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        TextButton(
                          onPressed: controller.resetAdvancedFilters,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('重置'),
                        ),
                      ],
                    ),
                  ),
                if (controller.refreshing)
                  const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: _buildBody(
                    context,
                    attachments: attachments,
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
    required List<HaloAttachment> attachments,
    required AttachmentController controller,
    required bool hasAnyFilter,
  }) {
    if (controller.loading && attachments.isEmpty) {
      return AppLoadingView(
        message: controller.scanning ? '正在读取全部附件并按条件筛选…' : '正在加载附件…',
      );
    }
    if (controller.error != null && attachments.isEmpty) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }
    if (attachments.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: hasAnyFilter
                    ? AppEmptyView(
                        icon: Icons.filter_alt_off_outlined,
                        title: '没有符合条件的附件',
                        message: '可以尝试更换关键词、分组、策略或文件类型。',
                        actionLabel: '清空筛选',
                        onAction: _resetFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.cloud_upload_outlined,
                        title: '还没有附件',
                        message: '上传图片、视频或文件后，就能在文章中直接引用它们。',
                        actionLabel: '上传附件',
                        onAction: _openUpload,
                      ),
              ),
            ),
          );
        },
      );
    }
    if (_gridView) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 600 ? 3 : 2;
          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 0.8,
                    ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final attachment = attachments[index];
                      final busy = controller.isBusy(attachment.name);
                      return Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: busy ? null : () => _openDetail(attachment),
                          child: AttachmentGridTile(
                            attachment: attachment,
                            session: widget.session,
                          ),
                        ),
                      );
                    }, childCount: attachments.length),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
                    child: _buildFooter(context, controller),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
    return RefreshIndicator(
      onRefresh: _handleRefresh,
      child: ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 108),
        itemCount: attachments.length + 1,
        separatorBuilder: (context, index) =>
            SizedBox(height: index < attachments.length - 1 ? 2 : 8),
        itemBuilder: (context, index) {
          if (index == attachments.length) {
            return _buildFooter(context, controller);
          }
          final attachment = attachments[index];
          final busy = controller.isBusy(attachment.name);
          return SegmentedSurface(
            radius: segmentRadiusFor(index, attachments.length),
            selected: false,
            onTap: busy ? null : () => _openDetail(attachment),
            child: AttachmentListItem(
              attachment: attachment,
              session: widget.session,
              groupLabel: controller.groupDisplayName(attachment.groupName),
              policyLabel: controller.policyDisplayName(attachment.policyName),
              busy: busy,
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(BuildContext context, AttachmentController controller) {
    final colors = Theme.of(context).colorScheme;
    if (controller.loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 9),
            Text(
              '正在加载更多附件…',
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
          TextButton(onPressed: controller.loadMore, child: const Text('重试加载')),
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
            '已加载全部 ${controller.total} 个附件',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.grid, required this.onChanged});

  final bool grid;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ViewToggleButton(
            icon: Icons.grid_view_rounded,
            tooltip: '网格视图',
            selected: grid,
            onTap: () => onChanged(true),
          ),
          _ViewToggleButton(
            icon: Icons.view_list_rounded,
            tooltip: '列表视图',
            selected: !grid,
            onTap: () => onChanged(false),
          ),
        ],
      ),
    );
  }
}

class _ViewToggleButton extends StatelessWidget {
  const _ViewToggleButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 34,
          height: 32,
          decoration: BoxDecoration(
            color: selected ? colors.secondaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected
                ? colors.onSecondaryContainer
                : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _AttachmentFilterButton extends StatelessWidget {
  const _AttachmentFilterButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: count > 0 ? colors.secondaryContainer : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 17,
                color: count > 0
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                count > 0 ? '筛选 $count' : '筛选',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: count > 0
                      ? colors.onSecondaryContainer
                      : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
