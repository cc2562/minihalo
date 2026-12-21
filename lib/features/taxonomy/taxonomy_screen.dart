import 'package:material_ui/material_ui.dart';

import '../../controllers/taxonomy_controller.dart';
import '../../models/halo_session.dart';
import '../../models/halo_taxonomy.dart';
import '../../services/halo_api.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/halo_image.dart';
import '../../widgets/m3e_app_fab.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import 'widgets/category_form_sheet.dart';
import 'widgets/tag_form_sheet.dart';

class TaxonomyScreen extends StatefulWidget {
  const TaxonomyScreen({
    super.key,
    required this.api,
    required this.controller,
    required this.session,
    required this.onChanged,
  });

  final HaloApi api;
  final TaxonomyController controller;
  final HaloSession session;
  final VoidCallback onChanged;

  @override
  State<TaxonomyScreen> createState() => _TaxonomyScreenState();
}

class _TaxonomyScreenState extends State<TaxonomyScreen> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.controller.ensureLoaded();
    });
  }

  Future<void> _refresh() async {
    await widget.controller.refresh();
    if (!mounted) return;
    if (widget.controller.error != null) {
      showAppSnack(
        context,
        '刷新分类与标签失败：${widget.controller.error}',
        isError: true,
      );
    }
  }

  Future<void> _createCurrent() async {
    if (widget.controller.mutating) return;
    final changed = _tabIndex == 0
        ? await showCategoryFormSheet(
            context,
            api: widget.api,
            session: widget.session,
            controller: widget.controller,
            categories: widget.controller.categories,
          )
        : await showTagFormSheet(
            context,
            api: widget.api,
            session: widget.session,
            controller: widget.controller,
          );
    if (changed == true && mounted) {
      showAppSnack(context, _tabIndex == 0 ? '分类已更新' : '标签已更新');
      widget.onChanged();
    }
  }

  Future<void> _editCategory(HaloCategory category) async {
    if (widget.controller.mutating) return;
    final changed = await showCategoryFormSheet(
      context,
      api: widget.api,
      session: widget.session,
      controller: widget.controller,
      category: category,
      categories: widget.controller.categories,
    );
    if (changed == true && mounted) {
      showAppSnack(context, '分类已更新');
      widget.onChanged();
    }
  }

  Future<void> _editTag(HaloTag tag) async {
    if (widget.controller.mutating) return;
    final changed = await showTagFormSheet(
      context,
      api: widget.api,
      session: widget.session,
      controller: widget.controller,
      tag: tag,
    );
    if (changed == true && mounted) {
      showAppSnack(context, '标签已更新');
      widget.onChanged();
    }
  }

  String _categoryName(String? name) {
    if (name == null || name.isEmpty) return '';
    for (final item in widget.controller.categories) {
      if (item.name == name) return item.displayName;
    }
    return name;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('分类与标签'),
        actions: [
          IconButton(
            tooltip: '刷新分类与标签',
            onPressed: widget.controller.loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: M3EAppFab(
        label: _tabIndex == 0 ? '新建分类' : '新建标签',
        icon: Icons.add_rounded,
        onPressed: _createCurrent,
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return Column(
              children: [
                M3EFilterGroup(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  selectedIndex: _tabIndex,
                  semanticLabel: '分类与标签切换',
                  options: [
                    M3EFilterOption(
                      label: controller.initialized
                          ? '分类 ${controller.categories.length}'
                          : '分类',
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                    M3EFilterOption(
                      label: controller.initialized
                          ? '标签 ${controller.tags.length}'
                          : '标签',
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                  ],
                ),
                if (controller.mutating || controller.loading && controller.initialized)
                  const AppLinearLoader(),
                Expanded(child: _buildBody(context, controller)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TaxonomyController controller) {
    if (controller.loading && !controller.initialized) {
      return const AppLoadingView(message: '正在加载分类与标签…');
    }
    if (controller.error != null && !controller.initialized) {
      return AppErrorView(
        message: controller.error!,
        onRetry: controller.load,
      );
    }
    if (_tabIndex == 0) {
      final items = controller.categories;
      if (items.isEmpty) {
        return AppEmptyView(
          icon: Icons.folder_outlined,
          title: '还没有分类',
          message: '创建分类后，可以在文章编辑和筛选中使用分类整理内容。',
          actionLabel: '新建分类',
          onAction: _createCurrent,
        );
      }
      return AppRefreshIndicator(
        showIndicator: false,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 108),
          children: [
            if (controller.refreshing)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: AppLinearLoader(),
              ),
            SegmentedList(
              itemCount: items.length,
              onTap: controller.mutating
                  ? null
                  : (index) => _editCategory(items[index]),
              itemBuilder: (context, index) {
                final category = items[index];
                return _TaxonomyTile(
                  title: category.displayName,
                  slug: category.slug,
                  description: category.description,
                  postCount: category.postCount,
                  cover: category.cover,
                  session: widget.session,
                  icon: Icons.folder_outlined,
                  subtitlePrefix: category.parentName?.isNotEmpty == true
                      ? '父级：${_categoryName(category.parentName)}'
                      : null,
                );
              },
            ),
          ],
        ),
      );
    }
    final items = controller.tags;
    if (items.isEmpty) {
      return AppEmptyView(
        icon: Icons.sell_outlined,
        title: '还没有标签',
        message: '创建带颜色的标签，为文章添加更细粒度的主题标记。',
        actionLabel: '新建标签',
        onAction: _createCurrent,
      );
    }
    return AppRefreshIndicator(
      showIndicator: false,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 108),
        children: [
          if (controller.refreshing)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: AppLinearLoader(),
            ),
          SegmentedList(
            itemCount: items.length,
            onTap: controller.mutating
                ? null
                : (index) => _editTag(items[index]),
            itemBuilder: (context, index) {
              final tag = items[index];
              return _TaxonomyTile(
                title: tag.displayName,
                slug: tag.slug,
                description: tag.description,
                postCount: tag.postCount,
                cover: tag.cover,
                session: widget.session,
                icon: Icons.sell_outlined,
                accentColor: _parseColor(tag.color),
              );
            },
          ),
        ],
      ),
    );
  }

  Color? _parseColor(String hex) {
    final value = hex.trim().replaceFirst('#', '');
    if (value.isEmpty) return null;
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return null;
    if (value.length == 3) {
      final expanded = '${value[0]}${value[0]}${value[1]}${value[1]}${value[2]}${value[2]}';
      final full = int.tryParse(expanded, radix: 16);
      if (full != null) return Color(0xFF000000 | full);
    }
    return Color(0xFF000000 | parsed);
  }
}

class _TaxonomyTile extends StatelessWidget {
  const _TaxonomyTile({
    required this.title,
    required this.slug,
    required this.description,
    required this.postCount,
    required this.cover,
    required this.session,
    required this.icon,
    this.accentColor,
    this.subtitlePrefix,
  });

  final String title;
  final String slug;
  final String description;
  final int? postCount;
  final String cover;
  final HaloSession session;
  final IconData icon;
  final Color? accentColor;
  final String? subtitlePrefix;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final resolvedCover = session.resolveAssetUrl(cover);
    final tint = accentColor ?? colors.primary;
    final subtitleParts = <String>[
      if (slug.isNotEmpty) '/$slug',
      if (postCount != null) '$postCount 篇文章',
      if (subtitlePrefix?.isNotEmpty == true) subtitlePrefix!,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 12, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (cover.trim().isNotEmpty)
            HaloImage(
              url: resolvedCover,
              siteUrl: session.siteUrl,
              width: 44,
              height: 44,
              borderRadius: BorderRadius.circular(10),
              fallbackIcon: icon,
            )
          else
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.14),
                shape: accentColor != null ? BoxShape.circle : BoxShape.rectangle,
                borderRadius: accentColor != null
                    ? null
                    : BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: tint),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitleParts.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (description.trim().isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    description.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            Icons.edit_outlined,
            size: 19,
            color: colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}
