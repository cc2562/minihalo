import 'package:material_ui/material_ui.dart';

import '../../controllers/moment_list_controller.dart';
import '../../controllers/taxonomy_controller.dart';
import '../../models/halo_moment.dart';
import '../../models/halo_session.dart';
import '../../services/halo_api.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import 'widgets/moment_card.dart';
import 'widgets/moment_composer_sheet.dart';

class MomentListScreen extends StatefulWidget {
  const MomentListScreen({
    super.key,
    required this.controller,
    required this.api,
    required this.session,
    this.taxonomy,
  });

  final MomentListController controller;
  final HaloApi api;
  final HaloSession session;
  final TaxonomyController? taxonomy;

  @override
  State<MomentListScreen> createState() => _MomentListScreenState();
}

class _MomentListScreenState extends State<MomentListScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.controller.ensureLoaded();
      widget.taxonomy?.ensureLoaded();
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
        '刷新瞬间失败：${widget.controller.refreshError}',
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

  List<String> _knownTags() {
    final tags = <String>{...widget.controller.availableTags};
    final taxonomy = widget.taxonomy;
    if (taxonomy != null) {
      tags.addAll(
        taxonomy.tags
            .map((tag) => tag.displayName.trim())
            .where((tag) => tag.isNotEmpty),
      );
    }
    final currentTag = widget.controller.query.tag.trim();
    if (currentTag.isNotEmpty) tags.add(currentTag);
    final list = tags.toList()..sort();
    return list.take(10).toList(growable: false);
  }

  Future<void> _openComposer({HaloMoment? moment}) async {
    final tags = <String>{};
    for (final tag in _knownTags()) {
      tags.add(tag);
    }
    if (moment != null) tags.addAll(moment.tags);
    final changed = await showMomentComposerSheet(
      context,
      api: widget.api,
      controller: widget.controller,
      session: widget.session,
      moment: moment,
      availableTags: tags.toList()..sort(),
    );
    if (changed == true && mounted) {
      showAppSnack(context, moment == null ? '瞬间已发布' : '瞬间已更新');
    }
  }

  Future<void> _toggleVisibility(HaloMoment moment) async {
    final next = moment.isPublic ? 'PRIVATE' : 'PUBLIC';
    try {
      await widget.controller.setVisibility(moment, next);
      if (!mounted) return;
      showAppSnack(context, next == 'PUBLIC' ? '已设为公开' : '已设为私有');
    } catch (e) {
      if (mounted) showAppSnack(context, '切换可见性失败：$e', isError: true);
    }
  }

  Future<void> _deleteMoment(HaloMoment moment) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除这条瞬间？',
      message: '瞬间会被永久删除，正文与媒体引用都无法恢复。',
      confirmLabel: '删除瞬间',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    try {
      await widget.controller.deleteMoment(moment);
      if (mounted) showAppSnack(context, '瞬间已删除');
    } catch (e) {
      if (mounted) showAppSnack(context, '删除瞬间失败：$e', isError: true);
    }
  }

  Future<void> _openLink(String url) async {
    await openInAppBrowser(
      context,
      url: url,
      baseUrl: widget.session.siteUrl,
      title: '链接',
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenable = widget.taxonomy == null
        ? widget.controller
        : Listenable.merge([widget.controller, widget.taxonomy!]);
    return Scaffold(
      appBar: AppBar(
        title: const Text('瞬间'),
        actions: [
          IconButton(
            tooltip: '刷新瞬间',
            onPressed: widget.controller.loading ? null : _handleRefresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: M3EAppFab(
        label: '发瞬间',
        icon: Icons.add_rounded,
        onPressed: () => _openComposer(),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListenableBuilder(
          listenable: listenable,
          builder: (context, _) {
            final controller = widget.controller;
            final query = controller.query;
            final moments = controller.moments;
            final tags = _knownTags();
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
                          hintText: '搜索瞬间内容或标签',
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
                  selectedIndex: switch (query.visible) {
                    'PUBLIC' => 1,
                    'PRIVATE' => 2,
                    _ => 0,
                  },
                  semanticLabel: '瞬间可见性筛选',
                  options: [
                    M3EFilterOption(
                      label: '全部',
                      onTap: () => controller.setVisible(''),
                    ),
                    M3EFilterOption(
                      label: '公开',
                      onTap: () => controller.setVisible('PUBLIC'),
                    ),
                    M3EFilterOption(
                      label: '私有',
                      onTap: () => controller.setVisible('PRIVATE'),
                    ),
                  ],
                ),
                if (tags.isNotEmpty || query.tag.isNotEmpty)
                  M3EFilterGroup(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    selectedIndex: query.tag.isEmpty
                        ? 0
                        : tags.indexOf(query.tag) + 1,
                    semanticLabel: '瞬间标签筛选',
                    options: [
                      M3EFilterOption(
                        label: '全部标签',
                        onTap: () => controller.setTag(''),
                      ),
                      for (final tag in tags)
                        M3EFilterOption(
                          label: '#$tag',
                          onTap: () => controller.setTag(tag),
                        ),
                    ],
                  ),
                if (controller.refreshing) const AppLinearLoader(),
                Expanded(
                  child: _buildBody(
                    context,
                    moments: moments,
                    controller: controller,
                    hasAnyFilter: hasAnyFilter,
                    tags: tags,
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
    required List<HaloMoment> moments,
    required MomentListController controller,
    required bool hasAnyFilter,
    required List<String> tags,
  }) {
    if (controller.loading && moments.isEmpty) {
      return const AppLoadingView(message: '正在加载瞬间…');
    }
    if (controller.error != null && moments.isEmpty) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.refresh,
      );
    }
    if (moments.isEmpty) {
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
                        title: '没有符合条件的瞬间',
                        message: '换个关键词、标签或可见性筛选再试试。',
                        actionLabel: '清空筛选',
                        onAction: _resetFilters,
                      )
                    : AppEmptyView(
                        icon: Icons.bubble_chart_outlined,
                        title: '还没有瞬间',
                        message: '记录一个此刻的片段，让时间流从今天开始。',
                        actionLabel: '发瞬间',
                        onAction: () => _openComposer(),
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
        itemCount: moments.length + 1,
        separatorBuilder: (context, index) => SizedBox(
          height: index < moments.length - 1 ? 10 : 8,
        ),
        itemBuilder: (context, index) {
          if (index == moments.length) {
            return _buildFooter(context, controller);
          }
          final moment = moments[index];
          final busy = controller.isBusy(moment.name);
          return MomentCard(
            moment: moment,
            session: widget.session,
            busy: busy,
            onEdit: () => _openComposer(moment: moment),
            onDelete: () => _deleteMoment(moment),
            onToggleVisibility: () => _toggleVisibility(moment),
            onOpenLink: _openLink,
            onTagTap: (tag) => controller.setTag(
              controller.query.tag == tag ? '' : tag,
            ),
          );
        },
      ),
    );
  }

  Widget _buildFooter(BuildContext context, MomentListController controller) {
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
              '正在加载更多瞬间…',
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
            '已加载全部 ${controller.total} 条瞬间',
            style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
