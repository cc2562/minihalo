import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/post_list_controller.dart';
import '../../../models/halo_post.dart';
import '../../../widgets/m3e_filter_group.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';

class PostFilterSelection {
  const PostFilterSelection({
    required this.categoryName,
    required this.tagNames,
    required this.sort,
  });

  final String? categoryName;
  final Set<String> tagNames;
  final PostSort sort;
}

class PostFilterSheet extends StatefulWidget {
  const PostFilterSheet({
    super.key,
    required this.controller,
    this.onManageTaxonomy,
  });

  final PostListController controller;
  final VoidCallback? onManageTaxonomy;

  @override
  State<PostFilterSheet> createState() => _PostFilterSheetState();
}

class _PostFilterSheetState extends State<PostFilterSheet> {
  String? _categoryName;
  Set<String> _tagNames = <String>{};
  PostSort _sort = PostSort.publishTimeDesc;

  @override
  void initState() {
    super.initState();
    final query = widget.controller.query;
    _categoryName = query.categoryName;
    _tagNames = Set<String>.from(query.tagNames);
    _sort = query.sort;
    if (widget.controller.categories.isEmpty &&
        widget.controller.tags.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final controller = widget.controller;
        if (controller.categories.isEmpty &&
            controller.tags.isEmpty &&
            !controller.taxonomyLoading) {
          controller.loadTaxonomy();
        }
      });
    }
  }

  void _reset() {
    setState(() {
      _categoryName = null;
      _tagNames = <String>{};
      _sort = PostSort.publishTimeDesc;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      PostFilterSelection(
        categoryName: _categoryName,
        tagNames: Set<String>.unmodifiable(_tagNames),
        sort: _sort,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '筛选与排序',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (widget.onManageTaxonomy != null)
                        TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            widget.onManageTaxonomy!.call();
                          },
                          child: const Text('管理'),
                        ),
                      TextButton(onPressed: _reset, child: const Text('重置')),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const _FilterLabel(title: '分类', hint: '包含所选分类的子分类'),
                        const SizedBox(height: 9),
                        M3EFilterGroup(
                          selectedIndex: _categoryName == null
                              ? 0
                              : controller.categories.indexWhere(
                                      (category) =>
                                          category.name == _categoryName,
                                    ) +
                                    1,
                          semanticLabel: '分类筛选',
                          options: [
                            M3EFilterOption(
                              label: '全部分类',
                              onTap: () => setState(() => _categoryName = null),
                            ),
                            for (final category in controller.categories)
                              M3EFilterOption(
                                label: category.displayName,
                                onTap: () => setState(
                                  () => _categoryName = category.name,
                                ),
                              ),
                          ],
                        ),
                        if (controller.taxonomyLoading &&
                            controller.categories.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: AppLinearLoader(),
                          ),
                        const SizedBox(height: 22),
                        const _FilterLabel(title: '排序方式'),
                        const SizedBox(height: 9),
                        M3EFilterGroup(
                          selectedIndex: PostSort.values.indexOf(_sort),
                          semanticLabel: '排序方式',
                          options: [
                            for (final sort in PostSort.values)
                              M3EFilterOption(
                                label: sort.label,
                                onTap: () => setState(() => _sort = sort),
                              ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        const _FilterLabel(
                          title: '标签',
                          hint: '选择多个标签时，只显示同时包含这些标签的文章',
                        ),
                        const SizedBox(height: 9),
                        if (controller.taxonomyError != null &&
                            controller.tags.isEmpty)
                          _TaxonomyRetry(
                            message: controller.taxonomyError!,
                            onRetry: controller.loadTaxonomy,
                          )
                        else if (controller.tags.isEmpty)
                          Text(
                            controller.taxonomyLoading ? '正在加载标签…' : '站点暂时没有标签',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 13,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final tag in controller.tags)
                                FilterChip(
                                  label: Text('#${tag.displayName}'),
                                  selected: _tagNames.contains(tag.name),
                                  showCheckmark: false,
                                  onSelected: (selected) {
                                    setState(() {
                                      if (selected) {
                                        _tagNames.add(tag.name);
                                      } else {
                                        _tagNames.remove(tag.name);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ),
                        if (_categoryName != null || _tagNames.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(
                              '将同时使用分类、标签等条件筛选，标签与“有未发布修改”会在本地完整扫描后分页。',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: m3eButton(
                          label: '清空条件',
                          onPressed: _reset,
                          style: M3EButtonStyle.outlined,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: m3eButton(
                          label: '应用筛选',
                          icon: Icons.check_rounded,
                          onPressed: _apply,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilterLabel extends StatelessWidget {
  const _FilterLabel({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              hint!,
              style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

class _TaxonomyRetry extends StatelessWidget {
  const _TaxonomyRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppErrorView(
      title: '分类与标签加载失败',
      message: message,
      onRetry: onRetry,
      compact: true,
    );
  }
}
