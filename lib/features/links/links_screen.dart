import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/link_list_controller.dart';
import '../../models/halo_link.dart';
import '../../models/halo_session.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/halo_image.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_dropdown_field.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import 'widgets/link_applications_sheet.dart';
import 'widgets/link_form_sheet.dart';
import 'widgets/link_group_sheet.dart';

enum _LinkAction { edit, openSite, copy, move, delete }

class LinksScreen extends StatefulWidget {
  const LinksScreen({
    super.key,
    required this.controller,
    required this.session,
  });

  final LinkListController controller;
  final HaloSession session;

  @override
  State<LinksScreen> createState() => _LinksScreenState();
}

class _LinksScreenState extends State<LinksScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.controller.ensureLoaded();
      widget.controller.loadApplications();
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
    unawaited(widget.controller.loadApplications(refresh: true));
    if (!mounted) return;
    final errors = [
      if (widget.controller.refreshError != null)
        widget.controller.refreshError!,
      if (widget.controller.groupError != null) widget.controller.groupError!,
    ];
    if (errors.isNotEmpty) {
      showAppSnack(
        context,
        '刷新友链失败：${errors.join('；')}',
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

  Future<void> _openApplications() {
    return showLinkApplicationsSheet(
      context,
      controller: widget.controller,
      session: widget.session,
    );
  }

  Future<void> _openForm({HaloLink? link}) async {
    final changed = await showLinkFormSheet(
      context,
      controller: widget.controller,
      session: widget.session,
      link: link,
    );
    if (changed == true && mounted) {
      showAppSnack(context, link == null ? '友链已添加' : '友链已更新');
    }
  }

  Future<void> _copyLink(HaloLink link) async {
    await Clipboard.setData(ClipboardData(text: link.url));
    if (mounted) showAppSnack(context, '链接已复制');
  }

  Future<void> _openLink(HaloLink link) async {
    await openInAppBrowser(
      context,
      url: link.url,
      baseUrl: widget.session.siteUrl,
      title: link.displayName,
    );
  }

  Future<void> _moveGroup(HaloLink link) async {
    if (widget.controller.isBusy(link.name)) return;
    final groups = widget.controller.groups;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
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
                    '移动“${link.displayName}”到',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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
                  trailing: (link.groupName ?? '').isEmpty
                      ? Icon(Icons.check_circle_rounded, color: colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(''),
                ),
                for (final group in groups)
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: Icon(
                      Icons.folder_outlined,
                      color: colors.primary,
                    ),
                    title: Text(group.displayName),
                    trailing: link.groupName == group.name
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: colors.primary,
                          )
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(group.name),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    final nextGroup = choice.isEmpty ? null : choice;
    final currentGroup = (link.groupName ?? '').isEmpty ? null : link.groupName;
    if (nextGroup == currentGroup) return;
    try {
      await widget.controller.moveLink(link, nextGroup);
      if (!mounted) return;
      showAppSnack(
        context,
        nextGroup == null
            ? '已移动到未分组'
            : '已移动到“${widget.controller.groupDisplayName(nextGroup)}”',
      );
    } catch (e) {
      if (mounted) showAppSnack(context, '移动分组失败：$e', isError: true);
    }
  }

  Future<void> _deleteLink(HaloLink link) async {
    if (widget.controller.isBusy(link.name)) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除友链“${link.displayName}”？',
      message: '只会从 Halo 友链管理中移除该条记录，不会影响对方站点。',
      confirmLabel: '删除友链',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.controller.deleteLink(link);
      if (mounted) showAppSnack(context, '友链已删除');
    } catch (e) {
      if (mounted) showAppSnack(context, '删除友链失败：$e', isError: true);
    }
  }

  Future<void> _handleAction(HaloLink link, _LinkAction action) async {
    switch (action) {
      case _LinkAction.edit:
        await _openForm(link: link);
        return;
      case _LinkAction.openSite:
        await _openLink(link);
        return;
      case _LinkAction.copy:
        await _copyLink(link);
        return;
      case _LinkAction.move:
        await _moveGroup(link);
        return;
      case _LinkAction.delete:
        await _deleteLink(link);
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('友情链接'),
        actions: [
          ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final controller = widget.controller;
              if (controller.applicationsUnsupported) {
                return const SizedBox.shrink();
              }
              final count = controller.pendingApplicationsCount;
              return IconButton(
                tooltip: '待通过友链申请',
                onPressed: _openApplications,
                icon: Badge(
                  isLabelVisible: count > 0,
                  label: Text(count > 99 ? '99+' : '$count'),
                  child: const Icon(Icons.how_to_reg_outlined),
                ),
              );
            },
          ),
          IconButton(
            tooltip: '刷新友链',
            onPressed: widget.controller.loading ? null : _handleRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: M3EAppFab(
        label: '添加友链',
        icon: Icons.add_rounded,
        onPressed: () => _openForm(),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final groups = controller.groups;
            final links = controller.links;
            final hasAnyFilter = query.hasFilters;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (context, value, _) {
                      return TextField(
                        controller: _searchController,
                        textInputAction: TextInputAction.search,
                        onChanged: controller.setKeyword,
                        onSubmitted: controller.submitKeyword,
                        decoration: InputDecoration(
                          hintText: '搜索站名、域名或简介',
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: M3EFilterGroup(
                          selectedIndex: (query.groupName ?? '').isEmpty
                              ? 0
                              : groups.indexWhere(
                                      (group) => group.name == query.groupName,
                                    ) +
                                    1,
                          semanticLabel: '友链分组筛选',
                          options: [
                            M3EFilterOption(
                              label: '全部',
                              onTap: () => controller.setGroup(null),
                            ),
                            for (final group in groups)
                              M3EFilterOption(
                                label: group.displayName,
                                onTap: () => controller.setGroup(group.name),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton.filledTonal(
                        tooltip: '管理分组',
                        onPressed: () => showLinkGroupSheet(
                          context,
                          controller: controller,
                        ),
                        icon: const Icon(Icons.folder_outlined),
                      ),
                    ],
                  ),
                ),
                if (controller.refreshing) const AppLinearLoader(),
                Expanded(
                  child: _buildBody(
                    context,
                    links: links,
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
    required List<HaloLink> links,
    required LinkListController controller,
    required bool hasAnyFilter,
  }) {
    if (controller.loading && links.isEmpty) {
      return const AppLoadingView(message: '正在加载友链…');
    }
    if (controller.error != null && links.isEmpty) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }
    if (links.isEmpty) {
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
                        title: '没有符合条件的友链',
                        message: '换个关键词或分组筛选再试试。',
                        actionLabel: '清空筛选',
                        onAction: _resetFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.link_rounded,
                        title: '还没有友链',
                        message: '把喜欢的站点加进来，和同好们互相链接。',
                        actionLabel: '添加友链',
                        onAction: () => _openForm(),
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
      child: ListView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 108),
        children: [
          SegmentedList(
            itemCount: links.length,
            gap: 2,
            onTap: (index) => _openForm(link: links[index]),
            itemBuilder: (context, index) {
              final link = links[index];
              final busy = controller.isBusy(link.name);
              return _LinkTile(
                link: link,
                session: widget.session,
                groupLabel: controller.groupDisplayName(link.groupName),
                busy: busy,
                onAction: (action) => _handleAction(link, action),
              );
            },
          ),
          _buildFooter(context, controller),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context, LinkListController controller) {
    final colors = Theme.of(context).colorScheme;
    if (controller.loadingMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppInlineLoader(size: 16),
            const SizedBox(width: 9),
            Text(
              '正在加载更多友链…',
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
        padding: const EdgeInsets.symmetric(vertical: 10),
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
            '共 ${controller.total} 个友链',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({
    required this.link,
    required this.session,
    required this.groupLabel,
    required this.busy,
    required this.onAction,
  });

  final HaloLink link;
  final HaloSession session;
  final String groupLabel;
  final bool busy;
  final ValueChanged<_LinkAction> onAction;

  String get _initial {
    final name = link.displayName.trim();
    if (name.isEmpty) return '链';
    return String.fromCharCode(name.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final logoUrl = session.resolveAssetUrl(link.logo);
    final logoFallback = Center(
      child: Text(
        _initial,
        style: TextStyle(
          color: colors.onPrimaryContainer,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 4, 11),
      child: Row(
        children: [
          if (busy)
            const SizedBox(
              width: 46,
              height: 46,
              child: Center(child: AppInlineLoader(size: 18)),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: HaloImage(
                url: logoUrl,
                siteUrl: session.siteUrl,
                width: 46,
                height: 46,
                borderRadius: BorderRadius.zero,
                backgroundColor: colors.primaryContainer,
                fallbackIcon: Icons.link_rounded,
                fallback: logoFallback,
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
                        link.displayName,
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
                      label: groupLabel,
                      color: colors.secondary,
                      dense: true,
                    ),
                  ],
                ),
                if (link.description.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    link.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  link.hostLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 2),
          if (busy)
            const SizedBox(width: 44)
          else
            M3EIconMenuButton(
              tooltip: '友链操作',
              icon: Icons.more_horiz_rounded,
              children: [
                M3EMenuEntry(
                  label: '编辑友链',
                  leading: const Icon(Icons.edit_outlined, size: 20),
                  onPressed: () => onAction(_LinkAction.edit),
                ),
                M3EMenuEntry(
                  label: '打开站点',
                  leading: const Icon(Icons.open_in_new_rounded, size: 20),
                  onPressed: () => onAction(_LinkAction.openSite),
                ),
                M3EMenuEntry(
                  label: '复制链接',
                  leading: const Icon(Icons.link_rounded, size: 20),
                  onPressed: () => onAction(_LinkAction.copy),
                ),
                M3EMenuEntry(
                  label: '移动分组',
                  leading: const Icon(Icons.drive_file_move_outlined, size: 20),
                  onPressed: () => onAction(_LinkAction.move),
                ),
                const M3EMenuDivider(),
                M3EMenuEntry(
                  label: '删除友链',
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: colors.error,
                  ),
                  onPressed: () => onAction(_LinkAction.delete),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
