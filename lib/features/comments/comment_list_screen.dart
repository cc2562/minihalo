import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/comment_list_controller.dart';
import '../../models/batch_result.dart';
import '../../models/halo_comment.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/batch_selection_bar.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import 'widgets/comment_detail_sheet.dart';
import 'widgets/comment_list_item.dart';
import 'widgets/comment_reply_sheet.dart';

class CommentOpenRequest {
  const CommentOpenRequest({required this.id, required this.comment});

  final int id;
  final HaloComment comment;
}

enum _CommentAction {
  detail,
  reply,
  approve,
  hide,
  show,
  openLink,
  copyContent,
  delete,
}

class CommentListScreen extends StatefulWidget {
  const CommentListScreen({
    super.key,
    required this.controller,
    required this.session,
    required this.onDataChanged,
    this.openRequest,
  });

  final CommentListController controller;
  final HaloSession session;
  final VoidCallback onDataChanged;
  final ValueNotifier<CommentOpenRequest?>? openRequest;

  @override
  State<CommentListScreen> createState() => _CommentListScreenState();
}

class _CommentListScreenState extends State<CommentListScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final Set<String> _selectedNames = <String>{};
  bool _selectionMode = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    widget.openRequest?.addListener(_handleOpenRequest);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.controller.ensureLoaded();
      _handleOpenRequest();
    });
  }

  @override
  void dispose() {
    widget.openRequest?.removeListener(_handleOpenRequest);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleOpenRequest() {
    final request = widget.openRequest?.value;
    if (request == null) return;
    widget.openRequest!.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openDetail(request.comment);
    });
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

  void _resetFilters() {
    _searchController.clear();
    widget.controller.resetFilters();
  }

  void _enterSelectionMode() {
    if (widget.controller.batchRunning) return;
    setState(() {
      _selectionMode = true;
      _selectedNames.clear();
    });
  }

  void _enterSelection(HaloComment comment) {
    if (widget.controller.batchRunning) return;
    setState(() {
      _selectionMode = true;
      _selectedNames.add(comment.name);
    });
  }

  void _toggleSelection(HaloComment comment) {
    if (widget.controller.batchRunning) return;
    setState(() {
      if (!_selectedNames.remove(comment.name)) {
        _selectedNames.add(comment.name);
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

  void _toggleSelectAll(CommentListController controller) {
    if (controller.batchRunning) return;
    final all = controller.comments;
    setState(() {
      if (all.isNotEmpty && _selectedNames.length == all.length) {
        _selectedNames.clear();
      } else {
        _selectedNames
          ..clear()
          ..addAll(all.map((comment) => comment.name));
      }
    });
  }

  List<HaloComment> _selectedComments(CommentListController controller) {
    return controller.comments
        .where((comment) => _selectedNames.contains(comment.name))
        .toList(growable: false);
  }

  Future<void> _runBatch({
    required String label,
    required Future<BatchOperationResult> Function(List<HaloComment>) action,
    String? confirmTitle,
    String? confirmMessage,
    String confirmLabel = '确认',
    bool destructive = false,
  }) async {
    if (widget.controller.batchRunning) return;
    final selected = _selectedComments(widget.controller);
    if (selected.isEmpty) {
      showAppSnack(context, '请先选择至少一条评论', isError: true);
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

  Future<void> _batchApprove() {
    return _runBatch(
      label: '批量通过',
      action: (items) => widget.controller.batchApprove(items),
    );
  }

  Future<void> _batchHide() {
    return _runBatch(
      label: '批量隐藏',
      action: (items) => widget.controller.batchHide(items),
    );
  }

  Future<void> _batchDelete() {
    final count = _selectedNames.length;
    return _runBatch(
      label: '批量删除',
      confirmTitle: '删除所选的 $count 条评论？',
      confirmMessage: '评论及其所有回复会被永久删除，且无法恢复。',
      confirmLabel: '批量删除',
      destructive: true,
      action: (items) => widget.controller.batchDelete(items),
    );
  }

  Future<void> _openDetail(HaloComment comment) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => CommentDetailSheet(
        controller: widget.controller,
        comment: comment,
        session: widget.session,
        onChanged: widget.onDataChanged,
      ),
    );
  }

  Future<void> _openReply(HaloComment comment) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          CommentReplySheet(controller: widget.controller, comment: comment),
    );
    if (sent == true && mounted) {
      showAppSnack(context, '回复已发送');
      widget.onDataChanged();
    }
  }

  Future<void> _approve(HaloComment comment) async {
    try {
      await widget.controller.approveComment(comment);
      if (!mounted) return;
      showAppSnack(context, '评论已通过审核');
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppSnack(context, '审核失败：$e', isError: true);
    }
  }

  Future<void> _toggleHidden(HaloComment comment) async {
    final hide = !comment.hidden;
    try {
      if (hide) {
        await widget.controller.hideComment(comment);
      } else {
        await widget.controller.showComment(comment);
      }
      if (!mounted) return;
      showAppSnack(context, hide ? '评论已隐藏' : '评论已取消隐藏');
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppSnack(context, '操作失败：$e', isError: true);
    }
  }

  Future<void> _delete(HaloComment comment) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除这条评论？',
      message: '评论及其所有回复会被永久删除，且无法恢复。',
      confirmLabel: '删除评论',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.controller.deleteComment(comment);
      if (!mounted) return;
      showAppSnack(context, '评论已删除');
      widget.onDataChanged();
    } catch (e) {
      if (mounted) showAppSnack(context, '删除失败：$e', isError: true);
    }
  }

  Future<void> _copyContent(HaloComment comment) async {
    await Clipboard.setData(ClipboardData(text: comment.content));
    if (mounted) showAppSnack(context, '评论内容已复制');
  }

  Future<void> _openLink(HaloComment comment) async {
    final raw = comment.permalink?.trim() ?? '';
    if (raw.isEmpty) {
      showAppSnack(context, '这条评论暂时没有可访问的前台链接', isError: true);
      return;
    }
    await openInAppBrowser(
      context,
      url: raw,
      baseUrl: widget.session.siteUrl,
      title: comment.subjectTitle ?? '评论原文',
    );
  }

  Future<void> _openActions(HaloComment comment) async {
    if (widget.controller.isBusy(comment.name)) return;
    final action = await showModalBottomSheet<_CommentAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => _CommentActionsSheet(comment: comment),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _CommentAction.detail:
        await _openDetail(comment);
        return;
      case _CommentAction.reply:
        await _openReply(comment);
        return;
      case _CommentAction.approve:
        await _approve(comment);
        return;
      case _CommentAction.hide:
        await _toggleHidden(comment);
        return;
      case _CommentAction.show:
        await _toggleHidden(comment);
        return;
      case _CommentAction.openLink:
        await _openLink(comment);
        return;
      case _CommentAction.copyContent:
        await _copyContent(comment);
        return;
      case _CommentAction.delete:
        await _delete(comment);
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: _selectionMode ? _buildSelectionBar(context) : null,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final comments = controller.comments;
            final hasAnyFilter =
                query.keyword.isNotEmpty ||
                query.status != CommentStatusFilter.all;
            return Column(
              children: [
                if (_selectionMode)
                  BatchSelectionHeader(
                    selectedCount: _selectedNames.length,
                    totalCount: comments.length,
                    busy: controller.batchRunning,
                    onExit: _exitSelection,
                    onToggleAll: () => _toggleSelectAll(controller),
                    progressLabel: controller.batchRunning
                        ? controller.batchTotal > 0
                              ? '正在批量处理 ${controller.batchDone}/${controller.batchTotal}…'
                              : '正在批量处理…'
                        : null,
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
                    child: Row(
                      children: [
                        Text(
                          '评论',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                        ),
                        const SizedBox(width: 8),
                        if (controller.initialized)
                          Text(
                            '${controller.total} 条',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontSize: 12.5,
                            ),
                          ),
                        const Spacer(),
                        if (controller.counts?.pending != null &&
                            controller.counts!.pending! > 0)
                          AppStatusPill(
                            label: '待审核 ${controller.counts!.pending}',
                            color: Theme.of(context).colorScheme.tertiary,
                          ),
                        IconButton(
                          tooltip: '多选评论',
                          onPressed: comments.isEmpty
                              ? null
                              : _enterSelectionMode,
                          icon: const Icon(Icons.checklist_rounded),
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
                            hintText: '搜索评论内容',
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
                    selectedIndex: CommentStatusFilter.values.indexOf(
                      query.status,
                    ),
                    semanticLabel: '评论状态筛选',
                    options: [
                      for (final status in CommentStatusFilter.values)
                        M3EFilterOption(
                          label:
                              status == CommentStatusFilter.pending &&
                                  controller.counts?.pending != null
                              ? '${status.label} ${controller.counts!.pending}'
                              : status.label,
                          onTap: () => controller.setStatus(status),
                        ),
                    ],
                  ),
                ],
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
                    comments: comments,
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
    return BatchSelectionBar(
      actions: [
        BatchSelectionAction(
          icon: Icons.check_circle_outline_rounded,
          label: '批量通过',
          onTap: enabled ? () => _batchApprove() : null,
        ),
        BatchSelectionAction(
          icon: Icons.visibility_off_outlined,
          label: '批量隐藏',
          onTap: enabled ? () => _batchHide() : null,
        ),
        BatchSelectionAction(
          icon: Icons.delete_outline_rounded,
          label: '批量删除',
          destructive: true,
          onTap: enabled ? () => _batchDelete() : null,
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required List<HaloComment> comments,
    required CommentListController controller,
    required bool hasAnyFilter,
  }) {
    if (controller.loading && comments.isEmpty) {
      return AppLoadingView(
        message: controller.scanning ? '正在扫描全部评论并筛选已隐藏内容…' : '正在加载评论…',
      );
    }
    if (controller.error != null && comments.isEmpty) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }
    if (comments.isEmpty) {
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
                        title: '没有符合条件的评论',
                        message: controller.scanning
                            ? '已扫描全部结果，仍未找到匹配评论。'
                            : '可以尝试更换状态筛选或清空关键词。',
                        actionLabel: '清空筛选',
                        onAction: _resetFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.forum_outlined,
                        title: '还没有评论',
                        message: '评论区还很安静，等第一条留言来敲门。',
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
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 28),
        itemCount: comments.length + 1,
        separatorBuilder: (context, index) =>
            SizedBox(height: index < comments.length - 1 ? 2 : 8),
        itemBuilder: (context, index) {
          if (index == comments.length) {
            return _buildFooter(context, controller);
          }
          final comment = comments[index];
          final busy = controller.isBusy(comment.name);
          final locked = busy || controller.batchRunning;
          final selected = _selectedNames.contains(comment.name);
          return SegmentedSurface(
            radius: segmentRadiusFor(index, comments.length),
            selected: _selectionMode && selected,
            onTap: locked
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(comment);
                    } else {
                      _openDetail(comment);
                    }
                  },
            onLongPress: locked
                ? null
                : () {
                    if (_selectionMode) {
                      _toggleSelection(comment);
                    } else {
                      _enterSelection(comment);
                    }
                  },
            child: CommentListItem(
              comment: comment,
              session: widget.session,
              busy: busy,
              selectionMode: _selectionMode,
              selected: selected,
              onApprove: () => _approve(comment),
              onReply: () => _openReply(comment),
              onMore: () => _openActions(comment),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(BuildContext context, CommentListController controller) {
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
              '正在加载更多评论…',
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
            '已加载全部 ${controller.total} 条评论',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _CommentActionsSheet extends StatelessWidget {
  const _CommentActionsSheet({required this.comment});

  final HaloComment comment;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final actions =
        <
          ({
            _CommentAction action,
            String label,
            IconData icon,
            bool destructive,
          })
        >[
          (
            action: _CommentAction.detail,
            label: '查看详情与回复',
            icon: Icons.forum_outlined,
            destructive: false,
          ),
          (
            action: _CommentAction.reply,
            label: '回复评论',
            icon: Icons.reply_rounded,
            destructive: false,
          ),
          if (!comment.approved && !comment.hidden)
            (
              action: _CommentAction.approve,
              label: '通过审核',
              icon: Icons.check_circle_outline_rounded,
              destructive: false,
            ),
          if (comment.hidden)
            (
              action: _CommentAction.show,
              label: '取消隐藏',
              icon: Icons.visibility_outlined,
              destructive: false,
            )
          else
            (
              action: _CommentAction.hide,
              label: '隐藏评论',
              icon: Icons.visibility_off_outlined,
              destructive: false,
            ),
          if (comment.permalink?.isNotEmpty == true)
            (
              action: _CommentAction.openLink,
              label: '打开原文链接',
              icon: Icons.open_in_new_rounded,
              destructive: false,
            ),
          (
            action: _CommentAction.copyContent,
            label: '复制评论内容',
            icon: Icons.copy_rounded,
            destructive: false,
          ),
          (
            action: _CommentAction.delete,
            label: '删除评论',
            icon: Icons.delete_outline_rounded,
            destructive: true,
          ),
        ];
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
                          comment.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          comment.statusLabel,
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
