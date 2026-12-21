import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/attachment_controller.dart';
import '../../models/halo_attachment.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_filter_group.dart';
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
  final Set<String> _selectedNames = <String>{};
  bool _gridView = true;
  bool _selectionMode = false;
  bool _batchBusy = false;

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

  void _enterSelection(HaloAttachment attachment) {
    if (_batchBusy) return;
    setState(() {
      _selectionMode = true;
      _selectedNames.add(attachment.name);
    });
  }

  void _toggleSelection(HaloAttachment attachment) {
    if (_batchBusy) return;
    setState(() {
      if (!_selectedNames.remove(attachment.name)) {
        _selectedNames.add(attachment.name);
      }
      if (_selectedNames.isEmpty) _selectionMode = false;
    });
  }

  void _exitSelection() {
    if (_batchBusy) return;
    setState(() {
      _selectionMode = false;
      _selectedNames.clear();
    });
  }

  void _finishBatch() {
    if (!mounted) return;
    setState(() {
      _batchBusy = false;
      _selectionMode = false;
      _selectedNames.clear();
    });
  }

  List<HaloAttachment> _selectedAttachments(AttachmentController controller) {
    return controller.attachments
        .where((item) => _selectedNames.contains(item.name))
        .toList(growable: false);
  }

  void _toggleSelectAll(AttachmentController controller) {
    if (_batchBusy) return;
    final all = controller.attachments;
    setState(() {
      if (all.isNotEmpty && _selectedNames.length == all.length) {
        _selectedNames.clear();
        _selectionMode = false;
      } else {
        _selectedNames
          ..clear()
          ..addAll(all.map((item) => item.name));
      }
    });
  }

  Future<void> _copySelectedLinks() async {
    final selected = _selectedAttachments(widget.controller);
    final links = <String>[];
    for (final item in selected) {
      final resolved = widget.session.resolveAssetUrl(item.permalink);
      if (resolved != null && resolved.trim().isNotEmpty) {
        links.add(resolved);
      }
    }
    if (links.isEmpty) {
      showAppSnack(context, '所选附件没有可复制的链接', isError: true);
      return;
    }
    await Clipboard.setData(ClipboardData(text: links.join('\n')));
    if (!mounted) return;
    _finishBatch();
    showAppSnack(context, '已复制 ${links.length} 个附件链接');
  }

  Future<void> _moveSelected() async {
    final selected = _selectedAttachments(widget.controller);
    if (selected.isEmpty || _batchBusy) return;
    final groups = widget.controller.groups;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text(
                    '移动 ${selected.length} 个附件到',
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: const Icon(Icons.folder_off_outlined),
                  title: const Text('未分组'),
                  onTap: () => Navigator.of(sheetContext).pop(''),
                ),
                for (final group in groups)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: Icon(Icons.folder_outlined, color: colors.primary),
                    title: Text(group.displayName),
                    onTap: () => Navigator.of(sheetContext).pop(group.name),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    setState(() => _batchBusy = true);
    try {
      final target = choice.isEmpty ? null : choice;
      final result = await widget.controller.moveAttachments(selected, target);
      if (!mounted) return;
      _finishBatch();
      if (result.hasFailures) {
        showAppSnack(
          context,
          '已移动 ${result.succeeded} 个，${result.failed} 个失败：${result.lastError ?? '请稍后重试'}',
          isError: true,
        );
      } else {
        showAppSnack(
          context,
          target == null
              ? '已移动 ${result.succeeded} 个附件到未分组'
              : '已移动 ${result.succeeded} 个附件到“${widget.controller.groupDisplayName(target)}”',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _batchBusy = false);
      showAppSnack(context, '批量移动失败：$e', isError: true);
    }
  }

  Future<void> _deleteSelected() async {
    final selected = _selectedAttachments(widget.controller);
    if (selected.isEmpty || _batchBusy) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除所选的 ${selected.length} 个附件？',
      message: '删除后无法恢复。已引用这些附件的文章图片或文件可能会失效。',
      confirmLabel: '批量删除',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _batchBusy = true);
    try {
      final result = await widget.controller.deleteAttachments(selected);
      if (!mounted) return;
      _finishBatch();
      if (result.hasFailures) {
        showAppSnack(
          context,
          '已删除 ${result.succeeded} 个，${result.failed} 个失败：${result.lastError ?? '请稍后重试'}',
          isError: true,
        );
      } else {
        showAppSnack(context, '已删除 ${result.succeeded} 个附件');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _batchBusy = false);
      showAppSnack(context, '批量删除失败：$e', isError: true);
    }
  }

  Widget _buildSelectionHeader(BuildContext context, int totalCount) {
    final colors = Theme.of(context).colorScheme;
    final allSelected = totalCount > 0 && _selectedNames.length == totalCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: '退出多选',
            onPressed: _batchBusy ? null : _exitSelection,
            icon: const Icon(Icons.close_rounded),
          ),
          Expanded(
            child: Text(
              '已选择 ${_selectedNames.length} 项',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (_batchBusy)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: AppInlineLoader(size: 20),
            ),
          TextButton(
            onPressed: _batchBusy
                ? null
                : () => _toggleSelectAll(widget.controller),
            style: TextButton.styleFrom(foregroundColor: colors.primary),
            child: Text(allSelected ? '取消全选' : '全选'),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionBar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final hasSelection = _selectedNames.isNotEmpty;
    final enabled = hasSelection && !_batchBusy;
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
                Expanded(
                  child: _SelectionAction(
                    icon: Icons.link_rounded,
                    label: '复制链接',
                    onTap: enabled ? _copySelectedLinks : null,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _SelectionAction(
                    icon: Icons.drive_file_move_outline,
                    label: '移动分组',
                    onTap: enabled ? _moveSelected : null,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _SelectionAction(
                    icon: Icons.delete_outline_rounded,
                    label: '删除',
                    destructive: true,
                    onTap: enabled ? _deleteSelected : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
      floatingActionButton: _selectionMode
          ? null
          : M3EAppFab(
              label: '上传',
              icon: Icons.upload_rounded,
              onPressed: _openUpload,
            ),
      bottomNavigationBar: _selectionMode ? _buildSelectionBar(context) : null,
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
                if (_selectionMode)
                  _buildSelectionHeader(context, attachments.length)
                else ...[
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
                          onChanged: (value) =>
                              setState(() => _gridView = value),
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
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 12, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: _AttachmentGroupFilter(
                            controller: controller,
                            query: query,
                          ),
                        ),
                        const SizedBox(width: 6),
                        M3EButton(
                          onPressed: _openGroups,
                          icon: const Icon(
                            Icons.create_new_folder_outlined,
                            size: 18,
                          ),
                          style: M3EButtonStyle.outlined,
                          size: M3EButtonSize.xs,
                          shape: M3EButtonShape.round,
                          tooltip: '管理分组',
                          semanticLabel: '管理分组',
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
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                            child: const Text('重置'),
                          ),
                        ],
                      ),
                    ),
                  if (controller.refreshing) const AppLinearLoader(),
                ],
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
          return AppRefreshIndicator(
            showIndicator: false,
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
          return AppRefreshIndicator(
            showIndicator: false,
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
                      final selected = _selectedNames.contains(attachment.name);
                      return Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: busy
                              ? null
                              : () {
                                  if (_selectionMode) {
                                    _toggleSelection(attachment);
                                  } else {
                                    _openDetail(attachment);
                                  }
                                },
                          onLongPress: busy
                              ? null
                              : () {
                                  if (_selectionMode) {
                                    _toggleSelection(attachment);
                                  } else {
                                    _enterSelection(attachment);
                                  }
                                },
                          child: AttachmentGridTile(
                            attachment: attachment,
                            session: widget.session,
                            selected: selected,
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
    return AppRefreshIndicator(
      showIndicator: false,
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
          final selected = _selectedNames.contains(attachment.name);
          return SegmentedSurface(
            radius: segmentRadiusFor(index, attachments.length),
            selected: selected,
            onTap: busy
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(attachment);
                    } else {
                      _openDetail(attachment);
                    }
                  },
            onLongPress: busy
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(attachment);
                    } else {
                      _enterSelection(attachment);
                    }
                  },
            child: AttachmentListItem(
              attachment: attachment,
              session: widget.session,
              groupLabel: controller.groupDisplayName(attachment.groupName),
              policyLabel: controller.policyDisplayName(attachment.policyName),
              busy: busy,
              selected: selected,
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
            AppInlineLoader(size: 16),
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
    return M3EButtonGroup(
      actions: const [
        M3EButtonGroupAction(
          icon: Icon(Icons.grid_view_rounded, size: 18),
          semanticLabel: '网格视图',
          tooltip: '网格视图',
          minWidth: 36,
        ),
        M3EButtonGroupAction(
          icon: Icon(Icons.view_list_rounded, size: 19),
          semanticLabel: '列表视图',
          tooltip: '列表视图',
          minWidth: 36,
        ),
      ],
      type: M3EButtonGroupType.connected,
      shape: M3EButtonShape.round,
      size: M3EButtonSize.xs,
      style: M3EButtonStyle.tonal,
      density: M3EButtonGroupDensity.regular,
      selectedIndex: grid ? 0 : 1,
      selectionRequired: true,
      onSelectedIndexChanged: (index) {
        if (index == 0) onChanged(true);
        if (index == 1) onChanged(false);
      },
      neighborSquish: false,
      haptic: M3EHapticFeedback.light,
      overflow: M3EButtonGroupOverflow.none,
      semanticLabel: '附件视图切换',
    );
  }
}

class _AttachmentGroupFilter extends StatelessWidget {
  const _AttachmentGroupFilter({required this.controller, required this.query});

  final AttachmentController controller;
  final AttachmentQuery query;

  @override
  Widget build(BuildContext context) {
    final groups = controller.groups;
    var selectedIndex = 0;
    if (query.ungroupedOnly) {
      selectedIndex = 1;
    } else if (query.groupName != null) {
      final index = groups.indexWhere((group) => group.name == query.groupName);
      if (index >= 0) selectedIndex = index + 2;
    }
    return M3EFilterGroup(
      selectedIndex: selectedIndex,
      semanticLabel: '附件分组筛选',
      options: [
        M3EFilterOption(label: '全部', onTap: () => controller.setGroupFilter()),
        M3EFilterOption(
          label: '未分组',
          onTap: () => controller.setGroupFilter(ungroupedOnly: true),
        ),
        for (final group in groups)
          M3EFilterOption(
            label: group.displayName,
            onTap: () => controller.setGroupFilter(groupName: group.name),
          ),
      ],
    );
  }
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final color = !enabled
        ? colors.onSurface.withValues(alpha: 0.3)
        : destructive
        ? colors.error
        : colors.onSurface;
    return PressableSurface(
      enabled: enabled,
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 21, color: color),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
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
