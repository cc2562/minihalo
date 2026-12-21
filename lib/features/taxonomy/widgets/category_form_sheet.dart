import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/taxonomy_controller.dart';
import '../../../models/halo_session.dart';
import '../../../models/halo_taxonomy.dart';
import '../../../services/halo_api.dart';
import '../../../utils/slug.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';
import 'taxonomy_cover_field.dart';

Future<bool?> showCategoryFormSheet(
  BuildContext context, {
  required HaloApi api,
  required HaloSession session,
  required TaxonomyController controller,
  HaloCategory? category,
  required List<HaloCategory> categories,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => CategoryFormSheet(
      api: api,
      session: session,
      controller: controller,
      category: category,
      categories: categories,
    ),
  );
}

class CategoryFormSheet extends StatefulWidget {
  const CategoryFormSheet({
    super.key,
    required this.api,
    required this.session,
    required this.controller,
    required this.categories,
    this.category,
  });

  final HaloApi api;
  final HaloSession session;
  final TaxonomyController controller;
  final List<HaloCategory> categories;
  final HaloCategory? category;

  @override
  State<CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<CategoryFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _slugController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priorityController;
  String? _parentName;
  String _cover = '';
  bool _hideFromList = false;
  bool _slugTouched = false;
  bool _saving = false;

  bool get _isEditing => widget.category != null;

  @override
  void initState() {
    super.initState();
    final category = widget.category;
    _nameController = TextEditingController(text: category?.displayName ?? '');
    _slugController = TextEditingController(text: category?.slug ?? '');
    _descriptionController = TextEditingController(
      text: category?.description ?? '',
    );
    _priorityController = TextEditingController(
      text: (category?.priority ?? 0).toString(),
    );
    _parentName = category?.parentName;
    _cover = category?.cover ?? '';
    _hideFromList = category?.hideFromList ?? false;
    _slugTouched = category != null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    _descriptionController.dispose();
    _priorityController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final displayName = _nameController.text.trim();
    if (displayName.isEmpty) {
      showAppSnack(context, '请输入分类名称', isError: true);
      return;
    }
    final rawSlug = _slugController.text.trim();
    final slug = rawSlug.isEmpty
        ? normalizeSlug(displayName, fallbackPrefix: 'category')
        : (slugify(rawSlug).isEmpty
              ? normalizeSlug(displayName, fallbackPrefix: 'category')
              : slugify(rawSlug));
    _slugController.text = slug;
    final priority = int.tryParse(_priorityController.text.trim()) ?? 0;
    final input = HaloCategoryInput(
      displayName: displayName,
      slug: slug,
      parentName: _parentName == null || _parentName!.isEmpty
          ? null
          : _parentName,
      description: _descriptionController.text.trim(),
      cover: _cover.trim(),
      priority: priority,
      hideFromList: _hideFromList,
    );
    setState(() => _saving = true);
    final ok = _isEditing
        ? await widget.controller.updateCategory(widget.category!.name, input)
        : await widget.controller.createCategory(input);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    showAppSnack(
      context,
      widget.controller.mutationError ?? '保存分类失败，请稍后重试。',
      isError: true,
    );
  }

  Future<void> _delete() async {
    final category = widget.category;
    if (category == null || _saving) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除分类“${category.displayName}”？',
      message: '不会删除分类下的文章，仅移除分类及文章与分类的关联关系。子分类的父级关联也可能需要重新设置。',
      confirmLabel: '删除分类',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final ok = await widget.controller.deleteCategory(category.name);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    showAppSnack(
      context,
      widget.controller.mutationError ?? '删除分类失败，请稍后重试。',
      isError: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final parentOptions = widget.categories
        .where((item) => item.name != widget.category?.name)
        .toList(growable: false);
    final validParent = parentOptions.any((item) => item.name == _parentName)
        ? _parentName!
        : '';
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEditing ? '编辑分类' : '新建分类',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _nameController,
                enabled: !_saving,
                textInputAction: TextInputAction.next,
                maxLength: 80,
                onChanged: (value) {
                  if (!_isEditing && !_slugTouched) {
                    final next = slugify(value);
                    _slugController.text = next;
                    if (next.isNotEmpty) {
                      _slugController.selection = TextSelection.collapsed(
                        offset: next.length,
                      );
                    }
                  }
                },
                decoration: InputDecoration(
                  labelText: '分类名称',
                  counterText: '',
                  prefixIcon: const Icon(Icons.folder_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _slugController,
                enabled: !_saving,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _slugTouched = true,
                decoration: InputDecoration(
                  labelText: '别名 slug',
                  hintText: '留空会自动生成',
                  prefixIcon: const Icon(Icons.link_rounded),
                  helperText: '用于生成分类归档链接，只能包含小写字母、数字和连字符',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: validParent,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: '父级分类',
                  prefixIcon: const Icon(Icons.account_tree_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('无父级分类')),
                  for (final item in parentOptions)
                    DropdownMenuItem(
                      value: item.name,
                      child: Text(
                        item.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _parentName = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                enabled: !_saving,
                maxLines: 2,
                maxLength: 200,
                decoration: InputDecoration(
                  labelText: '分类描述（可选）',
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _priorityController,
                      enabled: !_saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                      ),
                      decoration: InputDecoration(
                        labelText: '排序权重',
                        helperText: '数值越大越靠前',
                        prefixIcon: const Icon(Icons.sort_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                      ),
                      dense: true,
                      title: const Text('从列表隐藏'),
                      value: _hideFromList,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() => _hideFromList = value),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TaxonomyCoverField(
                cover: _cover,
                session: widget.session,
                api: widget.api,
                onChanged: (value) => setState(() => _cover = value),
              ),
              const SizedBox(height: 18),
              if (_saving) const AppLinearLoader(),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (_isEditing) ...[
                    Expanded(
                      child: m3eButton(
                        label: '删除分类',
                        icon: Icons.delete_outline_rounded,
                        style: M3EButtonStyle.outlined,
                        onPressed: _saving ? null : _delete,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: m3eButton(
                      label: _saving
                          ? '正在保存…'
                          : _isEditing
                          ? '保存修改'
                          : '创建分类',
                      icon: Icons.check_rounded,
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '修改会直接同步到站点，文章筛选中的分类会随之更新。',
                style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
