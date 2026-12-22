import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/post_list_controller.dart';
import '../../models/batch_result.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/batch_selection_bar.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_dropdown_field.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import 'widgets/post_filter_sheet.dart';
import 'widgets/post_list_item.dart';

enum _PostAction {
  edit,
  publish,
  unpublish,
  preview,
  copyLink,
  recycle,
  restore,
  deletePermanently,
}

class PostListScreen extends StatefulWidget {
  const PostListScreen({
    super.key,
    required this.controller,
    required this.session,
    required this.onCreatePost,
    required this.onOpenEditor,
    required this.onDataChanged,
    this.onOpenSinglePages,
    this.onOpenTaxonomy,
  });

  final PostListController controller;
  final HaloSession session;
  final VoidCallback onCreatePost;
  final ValueChanged<HaloPostSummary> onOpenEditor;
  final VoidCallback onDataChanged;
  final VoidCallback? onOpenSinglePages;
  final VoidCallback? onOpenTaxonomy;

  @override
  State<PostListScreen> createState() => _PostListScreenState();
}

class _PostListScreenState extends State<PostListScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final Set<String> _selectedNames = <String>{};
  bool _selectionMode = false;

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

  Future<void> _openFilterSheet() async {
    final selection = await showModalBottomSheet<PostFilterSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => PostFilterSheet(
        controller: widget.controller,
        onManageTaxonomy: widget.onOpenTaxonomy,
      ),
    );
    if (selection == null || !mounted) return;
    widget.controller.applyAdvancedFilters(
      categoryName: selection.categoryName,
      tagNames: selection.tagNames,
      sort: selection.sort,
    );
  }

  Future<void> _openPostActions(HaloPostSummary post) async {
    if (widget.controller.isBusy(post.name)) return;
    final action = await showModalBottomSheet<_PostAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _PostActionsSheet(
        post: post,
        inRecycleBin:
            widget.controller.query.status == PostStatusFilter.recycleBin,
      ),
    );
    if (action == null || !mounted) return;
    await _handleAction(post, action);
  }

  Future<void> _handleAction(HaloPostSummary post, _PostAction action) async {
    switch (action) {
      case _PostAction.edit:
        widget.onOpenEditor(post);
        return;
      case _PostAction.preview:
        await _openPreview(post);
        return;
      case _PostAction.copyLink:
        final link = post.permalink?.trim() ?? '';
        if (link.isEmpty) return;
        await Clipboard.setData(ClipboardData(text: link));
        if (mounted) showAppSnack(context, '文章链接已复制');
        return;
      case _PostAction.publish:
        final updating = post.published;
        final confirmed = await showAppConfirmDialog(
          context,
          title: updating ? '更新发布文章？' : '发布这篇文章？',
          message: updating
              ? '将把文章当前内容更新到站点前台。'
              : '发布后，文章会出现在站点前台（受文章可见性设置影响）。',
          confirmLabel: updating ? '更新发布' : '发布',
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          post,
          () => widget.controller.publish(post),
          success: updating ? '文章已更新发布' : '文章已发布',
        );
        return;
      case _PostAction.unpublish:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '取消发布？',
          message: '取消发布后文章会回到草稿状态，前台将无法访问。',
          confirmLabel: '取消发布',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          post,
          () => widget.controller.unpublish(post),
          success: '已取消发布，文章已回到草稿',
        );
        return;
      case _PostAction.recycle:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '移入回收站？',
          message: '文章会从当前列表移除，稍后仍可在回收站中恢复。',
          confirmLabel: '移入回收站',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          post,
          () => widget.controller.recycle(post),
          success: '文章已移入回收站',
        );
        return;
      case _PostAction.restore:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '恢复这篇文章？',
          message: '文章会离开回收站，恢复到正常文章列表。',
          confirmLabel: '恢复',
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          post,
          () => widget.controller.restore(post),
          success: '文章已恢复',
        );
        return;
      case _PostAction.deletePermanently:
        final confirmed = await showAppConfirmDialog(
          context,
          title: '彻底删除文章？',
          message: '将永久删除《${post.title}》及其内容快照。\n\n此操作不可恢复，也无法从回收站找回。',
          confirmLabel: '永久删除',
          destructive: true,
        );
        if (!confirmed || !mounted) return;
        await _runMutation(
          post,
          () => widget.controller.deletePermanently(post),
          success: '文章已彻底删除',
        );
        return;
    }
  }

  Future<void> _runMutation(
    HaloPostSummary post,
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

  Future<void> _openPreview(HaloPostSummary post) async {
    await openInAppBrowser(
      context,
      url: widget.session.postPreviewUrl(post.name),
      title: post.title,
    );
  }

  bool get _inRecycleBin =>
      widget.controller.query.status == PostStatusFilter.recycleBin;

  void _enterSelectionMode() {
    if (widget.controller.batchRunning) return;
    setState(() {
      _selectionMode = true;
      _selectedNames.clear();
    });
  }

  void _enterSelection(HaloPostSummary post) {
    if (widget.controller.batchRunning) return;
    setState(() {
      _selectionMode = true;
      _selectedNames.add(post.name);
    });
  }

  void _toggleSelection(HaloPostSummary post) {
    if (widget.controller.batchRunning) return;
    setState(() {
      if (!_selectedNames.remove(post.name)) {
        _selectedNames.add(post.name);
      }
    });
  }

  void _exitSelection() {
    if (widget.controller.batchRunning) return;
    setState(() {
      _selectionMode = false;
      _selectedNames.clear();
    });
  }

  void _toggleSelectAll(PostListController controller) {
    if (controller.batchRunning) return;
    final all = controller.posts;
    setState(() {
      if (all.isNotEmpty && _selectedNames.length == all.length) {
        _selectedNames.clear();
      } else {
        _selectedNames
          ..clear()
          ..addAll(all.map((post) => post.name));
      }
    });
  }

  List<HaloPostSummary> _selectedPosts(PostListController controller) {
    return controller.posts
        .where((post) => _selectedNames.contains(post.name))
        .toList(growable: false);
  }

  Future<void> _runPostBatch({
    required String label,
    required Future<BatchOperationResult> Function(List<HaloPostSummary>)
    action,
    String? confirmTitle,
    String? confirmMessage,
    String confirmLabel = '确认',
    bool destructive = false,
  }) async {
    if (widget.controller.batchRunning) return;
    final selected = _selectedPosts(widget.controller);
    if (selected.isEmpty) {
      showAppSnack(context, '请先选择至少一篇文章', isError: true);
      return;
    }
    if (confirmTitle != null) {
      final confirmed = await showAppConfirmDialog(
        context,
        title: confirmTitle,
        message: confirmMessage ?? '',
        confirmLabel: confirmLabel,
        destructive: destructive,
      );
      if (!confirmed || !mounted) return;
    }
    final result = await action(selected);
    if (!mounted) return;
    setState(() {
      _selectionMode = false;
      _selectedNames.clear();
    });
    if (result.succeeded > 0) widget.onDataChanged();
    final detail = result.hasFailures && result.lastError != null
        ? '（${result.lastError}）'
        : '';
    showAppSnack(
      context,
      '$label：${result.summaryLine}$detail',
      isError: result.hasFailures,
    );
  }

  Future<void> _batchPublish() {
    return _runPostBatch(
      label: '批量发布',
      action: (posts) => widget.controller.batchPublish(posts),
    );
  }

  Future<void> _batchUnpublish() {
    final count = _selectedNames.length;
    return _runPostBatch(
      label: '批量取消发布',
      confirmTitle: '取消发布所选的 $count 篇文章？',
      confirmMessage: '取消发布后文章会回到草稿状态，前台将无法访问。',
      confirmLabel: '取消发布',
      destructive: true,
      action: (posts) => widget.controller.batchUnpublish(posts),
    );
  }

  Future<void> _batchRecycle() {
    final count = _selectedNames.length;
    return _runPostBatch(
      label: '批量移入回收站',
      confirmTitle: '将所选的 $count 篇文章移入回收站？',
      confirmMessage: '文章会从当前列表移除，稍后仍可在回收站中恢复。',
      confirmLabel: '移入回收站',
      destructive: true,
      action: (posts) => widget.controller.batchRecycle(posts),
    );
  }

  Future<void> _batchRestore() {
    return _runPostBatch(
      label: '批量恢复',
      action: (posts) => widget.controller.batchRestore(posts),
    );
  }

  Future<void> _batchDeletePermanently() {
    final count = _selectedNames.length;
    return _runPostBatch(
      label: '批量彻底删除',
      confirmTitle: '彻底删除所选的 $count 篇文章？',
      confirmMessage: '文章及其内容快照会被永久删除，此操作不可恢复，也无法从回收站找回。',
      confirmLabel: '彻底删除',
      destructive: true,
      action: (posts) => widget.controller.batchDeletePermanently(posts),
    );
  }

  Future<void> _clearRecycleBin() async {
    if (widget.controller.batchRunning) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '清空回收站？',
      message: '将彻底删除回收站中的全部文章及其内容快照，此操作不可恢复。\n\n正在加载当前回收站列表后执行。',
      confirmLabel: '清空回收站',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      final result = await widget.controller.clearRecycleBin();
      if (!mounted) return;
      if (result.total == 0) {
        showAppSnack(context, '回收站为空，无需清空');
        return;
      }
      if (result.succeeded > 0) widget.onDataChanged();
      final detail = result.hasFailures && result.lastError != null
          ? '（${result.lastError}）'
          : '';
      showAppSnack(
        context,
        '清空回收站：${result.summaryLine}$detail',
        isError: result.hasFailures,
      );
    } catch (e) {
      if (mounted) showAppSnack(context, '清空回收站失败：$e', isError: true);
    }
  }

  String _categoryName(String? name) {
    if (name == null) return '';
    for (final category in widget.controller.categories) {
      if (category.name == name) return category.displayName;
    }
    return name;
  }

  String _tagName(String name) {
    for (final tag in widget.controller.tags) {
      if (tag.name == name) return tag.displayName;
    }
    return name;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: _selectionMode
          ? null
          : M3EAppFab(
              label: '新建文章',
              icon: Icons.add_rounded,
              onPressed: widget.onCreatePost,
            ),
      bottomNavigationBar: _selectionMode ? _buildSelectionBar(context) : null,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final posts = controller.posts;
            final hasAnyFilter =
                query.keyword.isNotEmpty ||
                query.status != PostStatusFilter.all ||
                query.hasAdvancedFilters;
            return Column(
              children: [
                if (_selectionMode)
                  BatchSelectionHeader(
                    selectedCount: _selectedNames.length,
                    totalCount: posts.length,
                    busy: controller.batchRunning,
                    onExit: _exitSelection,
                    onToggleAll: () => _toggleSelectAll(controller),
                    progressLabel: controller.batchRunning
                        ? controller.batchTotal > 0
                              ? '正在批量处理 ${controller.batchDone}/${controller.batchTotal}…'
                              : '正在读取回收站文章…'
                        : null,
                  )
                else
                  Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                  child: Row(
                    children: [
                      Text(
                        '文章',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                            ),
                      ),
                      const SizedBox(width: 8),
                      if (controller.initialized)
                        Text(
                          '${controller.total} 篇',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      const Spacer(),
                      _FilterButton(
                        count: query.enabledFilterCount,
                        onTap: _openFilterSheet,
                      ),
                      IconButton(
                        tooltip: '多选文章',
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(
                          minWidth: 36,
                          minHeight: 36,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: posts.isEmpty || controller.batchRunning
                            ? null
                            : _enterSelectionMode,
                        icon: const Icon(
                          Icons.checklist_rounded,
                          size: 22,
                        ),
                      ),
                      if (_inRecycleBin)
                        IconButton(
                          tooltip: '清空回收站',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 36,
                            minHeight: 36,
                          ),
                          padding: EdgeInsets.zero,
                          onPressed: posts.isEmpty || controller.batchRunning
                              ? null
                              : _clearRecycleBin,
                          icon: Icon(
                            Icons.delete_sweep_rounded,
                            size: 22,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (widget.onOpenSinglePages != null ||
                          widget.onOpenTaxonomy != null)
                        M3EIconMenuButton(
                          tooltip: '更多管理',
                          children: [
                            if (widget.onOpenSinglePages != null)
                              M3EMenuEntry(
                                label: '单页面管理',
                                leading: const Icon(
                                  Icons.pages_outlined,
                                  size: 20,
                                ),
                                onPressed: widget.onOpenSinglePages!,
                              ),
                            if (widget.onOpenTaxonomy != null)
                              M3EMenuEntry(
                                label: '分类与标签',
                                leading: const Icon(
                                  Icons.sell_outlined,
                                  size: 20,
                                ),
                                onPressed: widget.onOpenTaxonomy!,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (!_selectionMode)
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
                          hintText: '搜索标题、别名或摘要',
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
                if (!_selectionMode)
                  M3EFilterGroup(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  selectedIndex: PostStatusFilter.values.indexOf(query.status),
                  semanticLabel: '文章状态筛选',
                  options: [
                    for (final status in PostStatusFilter.values)
                      M3EFilterOption(
                        label: status.label,
                        onTap: () => controller.setStatus(status),
                      ),
                  ],
                ),
                if (!_selectionMode && query.hasAdvancedFilters)
                  _ActiveFilters(
                    categoryName: _categoryName(query.categoryName),
                    tags: {
                      for (final name in query.tagNames) name: _tagName(name),
                    },
                    sortLabel: query.sort != PostSort.publishTimeDesc
                        ? '排序：${query.sort.label}'
                        : null,
                    onRemoveCategory: () => controller.applyAdvancedFilters(
                      categoryName: null,
                      tagNames: query.tagNames,
                      sort: query.sort,
                    ),
                    onRemoveTag: (name) {
                      final tags = Set<String>.from(query.tagNames);
                      tags.remove(name);
                      controller.applyAdvancedFilters(
                        categoryName: query.categoryName,
                        tagNames: tags,
                        sort: query.sort,
                      );
                    },
                    onRemoveSort: () => controller.applyAdvancedFilters(
                      categoryName: query.categoryName,
                      tagNames: query.tagNames,
                      sort: PostSort.publishTimeDesc,
                    ),
                    onReset: controller.resetAdvancedFilters,
                  ),
                if (controller.refreshing || controller.batchRunning)
                  AppLinearLoader(
                    value:
                        controller.batchRunning && controller.batchTotal > 0
                        ? controller.batchDone / controller.batchTotal
                        : null,
                  ),
                Expanded(
                  child: _buildBody(
                    context,
                    posts: posts,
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

  Widget _buildSelectionBar(BuildContext context) {
    final controller = widget.controller;
    final enabled =
        _selectedNames.isNotEmpty && !controller.batchRunning;
    if (_inRecycleBin) {
      return BatchSelectionBar(
        actions: [
          BatchSelectionAction(
            icon: Icons.restore_rounded,
            label: '批量恢复',
            onTap: enabled ? () => _batchRestore() : null,
          ),
          BatchSelectionAction(
            icon: Icons.delete_forever_outlined,
            label: '彻底删除',
            destructive: true,
            onTap: enabled ? () => _batchDeletePermanently() : null,
          ),
        ],
      );
    }
    return BatchSelectionBar(
      actions: [
        BatchSelectionAction(
          icon: Icons.publish_rounded,
          label: '批量发布',
          onTap: enabled ? () => _batchPublish() : null,
        ),
        BatchSelectionAction(
          icon: Icons.unpublished_rounded,
          label: '取消发布',
          onTap: enabled ? () => _batchUnpublish() : null,
        ),
        BatchSelectionAction(
          icon: Icons.delete_sweep_outlined,
          label: '移入回收站',
          destructive: true,
          onTap: enabled ? () => _batchRecycle() : null,
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required List<HaloPostSummary> posts,
    required PostListController controller,
    required bool hasAnyFilter,
  }) {
    if (controller.loading && posts.isEmpty) {
      return AppLoadingView(
        message: controller.scanning ? '正在读取全部文章并按条件筛选…' : '正在加载文章…',
      );
    }
    if (controller.error != null && posts.isEmpty) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }
    if (posts.isEmpty) {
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
                        title: '没有符合条件的文章',
                        message: controller.isLocalScanMode
                            ? '已扫描全部结果，仍未找到匹配文章。可以尝试减少标签或更换筛选状态。'
                            : '试试更换关键词，或清除部分筛选条件。',
                        actionLabel: '清空筛选',
                        onAction: _resetAllFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.article_outlined,
                        title: '还没有文章',
                        message: '把此刻的灵感写下来吧，一篇草稿就是好的开始。',
                        actionLabel: '写新文章',
                        onAction: widget.onCreatePost,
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
        itemCount: posts.length + 1,
        separatorBuilder: (context, index) =>
            SizedBox(height: index < posts.length - 1 ? 2 : 10),
        itemBuilder: (context, index) {
          if (index == posts.length) return _buildFooter(context, controller);
          final post = posts[index];
          final busy = controller.isBusy(post.name);
          final locked = busy || controller.batchRunning;
          final selected = _selectedNames.contains(post.name);
          return SegmentedSurface(
            radius: segmentRadiusFor(index, posts.length),
            selected: _selectionMode && selected,
            onTap: locked
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(post);
                    } else {
                      widget.onOpenEditor(post);
                    }
                  },
            onLongPress: locked
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(post);
                    } else {
                      _enterSelection(post);
                    }
                  },
            child: PostListItem(
              post: post,
              session: widget.session,
              busy: busy,
              selectionMode: _selectionMode,
              selected: selected,
              onMore: () => _openPostActions(post),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(BuildContext context, PostListController controller) {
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
              '正在加载更多…',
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
            controller.isLocalScanMode ? '筛选结果已全部扫描，继续上滑加载更多' : '继续上滑加载更多',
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
            '已加载全部 ${controller.total} 篇文章',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onTap});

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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 18,
                color: count > 0
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Text(
                count > 0 ? '筛选 $count' : '筛选',
                style: TextStyle(
                  fontSize: 12.5,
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

class _ActiveFilters extends StatelessWidget {
  const _ActiveFilters({
    required this.categoryName,
    required this.tags,
    required this.sortLabel,
    required this.onRemoveCategory,
    required this.onRemoveTag,
    required this.onRemoveSort,
    required this.onReset,
  });

  final String categoryName;
  final Map<String, String> tags;
  final String? sortLabel;
  final VoidCallback onRemoveCategory;
  final ValueChanged<String> onRemoveTag;
  final VoidCallback onRemoveSort;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 2),
        children: [
          if (categoryName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text('分类：$categoryName'),
                onDeleted: onRemoveCategory,
                visualDensity: VisualDensity.compact,
              ),
            ),
          for (final tag in tags.entries)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text('#${tag.value}'),
                onDeleted: () => onRemoveTag(tag.key),
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (sortLabel != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InputChip(
                label: Text(sortLabel!),
                onDeleted: onRemoveSort,
                visualDensity: VisualDensity.compact,
              ),
            ),
          TextButton(
            onPressed: onReset,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('重置'),
          ),
        ],
      ),
    );
  }
}

class _PostActionsSheet extends StatelessWidget {
  const _PostActionsSheet({required this.post, required this.inRecycleBin});

  final HaloPostSummary post;
  final bool inRecycleBin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final actions =
        <
          ({_PostAction action, String label, IconData icon, bool destructive})
        >[];
    if (!inRecycleBin) {
      actions.add((
        action: _PostAction.edit,
        label: '编辑文章',
        icon: Icons.edit_outlined,
        destructive: false,
      ));
      if (!post.published || post.hasUnpublishedChanges) {
        actions.add((
          action: _PostAction.publish,
          label: post.published ? '更新发布' : '发布',
          icon: Icons.publish_rounded,
          destructive: false,
        ));
      }
      if (post.published) {
        actions.add((
          action: _PostAction.unpublish,
          label: '取消发布',
          icon: Icons.unpublished_rounded,
          destructive: false,
        ));
      }
      actions.add((
        action: _PostAction.preview,
        label: '预览文章',
        icon: Icons.open_in_new_rounded,
        destructive: false,
      ));
      if (post.permalink?.isNotEmpty == true) {
        actions.add((
          action: _PostAction.copyLink,
          label: '复制文章链接',
          icon: Icons.link_rounded,
          destructive: false,
        ));
      }
      actions.add((
        action: _PostAction.recycle,
        label: '移入回收站',
        icon: Icons.delete_sweep_outlined,
        destructive: true,
      ));
    } else {
      actions.add((
        action: _PostAction.restore,
        label: '恢复文章',
        icon: Icons.restore_rounded,
        destructive: false,
      ));
      actions.add((
        action: _PostAction.deletePermanently,
        label: '彻底删除',
        icon: Icons.delete_forever_outlined,
        destructive: true,
      ));
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          post.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          post.statusLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            for (final item in actions)
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: Icon(
                  item.icon,
                  color: item.destructive ? colors.error : null,
                ),
                title: Text(
                  item.label,
                  style: item.destructive
                      ? TextStyle(color: colors.error)
                      : null,
                ),
                onTap: () => Navigator.of(context).pop(item.action),
              ),
          ],
        ),
      ),
    );
  }
}
