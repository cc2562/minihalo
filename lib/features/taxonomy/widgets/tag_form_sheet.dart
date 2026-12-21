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

const List<String> kTagColorPresets = [
  '#4A86E8',
  '#2F9E6B',
  '#E09F3E',
  '#D9534F',
  '#8E6CEF',
  '#3A9AD9',
];

Future<bool?> showTagFormSheet(
  BuildContext context, {
  required HaloApi api,
  required HaloSession session,
  required TaxonomyController controller,
  HaloTag? tag,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => TagFormSheet(
      api: api,
      session: session,
      controller: controller,
      tag: tag,
    ),
  );
}

class TagFormSheet extends StatefulWidget {
  const TagFormSheet({
    super.key,
    required this.api,
    required this.session,
    required this.controller,
    this.tag,
  });

  final HaloApi api;
  final HaloSession session;
  final TaxonomyController controller;
  final HaloTag? tag;

  @override
  State<TagFormSheet> createState() => _TagFormSheetState();
}

class _TagFormSheetState extends State<TagFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _slugController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _colorController;
  String _cover = '';
  bool _slugTouched = false;
  bool _saving = false;

  bool get _isEditing => widget.tag != null;

  @override
  void initState() {
    super.initState();
    final tag = widget.tag;
    _nameController = TextEditingController(text: tag?.displayName ?? '');
    _slugController = TextEditingController(text: tag?.slug ?? '');
    _descriptionController = TextEditingController(text: tag?.description ?? '');
    _colorController = TextEditingController(
      text: (tag?.color.trim().isNotEmpty ?? false)
          ? tag!.color
          : kTagColorPresets.first,
    );
    _cover = tag?.cover ?? '';
    _slugTouched = tag != null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _slugController.dispose();
    _descriptionController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  void _selectColor(String color) {
    _colorController.text = color;
    setState(() {});
  }

  Future<void> _save() async {
    if (_saving) return;
    final displayName = _nameController.text.trim();
    if (displayName.isEmpty) {
      showAppSnack(context, '请输入标签名称', isError: true);
      return;
    }
    final rawSlug = _slugController.text.trim();
    final slug = rawSlug.isEmpty
        ? normalizeSlug(displayName, fallbackPrefix: 'tag')
        : (slugify(rawSlug).isEmpty
              ? normalizeSlug(displayName, fallbackPrefix: 'tag')
              : slugify(rawSlug));
    _slugController.text = slug;
    final rawColor = _colorController.text.trim();
    String color = '';
    if (rawColor.isNotEmpty) {
      if (!isValidHexColor(
        rawColor.startsWith('#') ? rawColor : '#$rawColor',
      )) {
        showAppSnack(context, '颜色需为 #RGB 或 #RRGGBB 十六进制格式', isError: true);
        return;
      }
      color = normalizeHexColor(rawColor);
      _colorController.text = color;
    }
    final input = HaloTagInput(
      displayName: displayName,
      slug: slug,
      color: color,
      description: _descriptionController.text.trim(),
      cover: _cover.trim(),
    );
    setState(() => _saving = true);
    final ok = _isEditing
        ? await widget.controller.updateTag(widget.tag!.name, input)
        : await widget.controller.createTag(input);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    showAppSnack(
      context,
      widget.controller.mutationError ?? '保存标签失败，请稍后重试。',
      isError: true,
    );
  }

  Future<void> _delete() async {
    final tag = widget.tag;
    if (tag == null || _saving) return;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除标签“${tag.displayName}”？',
      message: '不会删除关联文章，仅移除文章与标签的关联关系。',
      confirmLabel: '删除标签',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _saving = true);
    final ok = await widget.controller.deleteTag(tag.name);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    showAppSnack(
      context,
      widget.controller.mutationError ?? '删除标签失败，请稍后重试。',
      isError: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final currentColor = normalizeHexColor(
      _colorController.text,
      fallback: kTagColorPresets.first,
    );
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
                      _isEditing ? '编辑标签' : '新建标签',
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
                maxLength: 60,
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
                  labelText: '标签名称',
                  counterText: '',
                  prefixIcon: const Icon(Icons.tag_rounded),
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
                  helperText: '用于生成标签归档链接，只能包含小写字母、数字和连字符',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descriptionController,
                enabled: !_saving,
                maxLines: 2,
                maxLength: 200,
                decoration: InputDecoration(
                  labelText: '标签描述（可选）',
                  counterText: '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '标签颜色',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in kTagColorPresets)
                    _ColorDot(
                      color: color,
                      selected: currentColor == color,
                      onTap: _saving ? null : () => _selectColor(color),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _colorController,
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: '自定义颜色',
                  hintText: '#4A86E8',
                  prefixIcon: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: _parseColor(currentColor),
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.outlineVariant),
                      ),
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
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
                        label: '删除标签',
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
                          : '创建标签',
                      icon: Icons.check_rounded,
                      onPressed: _saving ? null : _save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _parseColor(String hex) {
    final value = hex.replaceFirst('#', '');
    final parsed = int.tryParse(value, radix: 16);
    if (parsed == null) return const Color(0xFF4A86E8);
    return Color(0xFF000000 | parsed);
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final value = color.replaceFirst('#', '');
    final parsed = int.tryParse(value, radix: 16);
    final fill = parsed == null
        ? colors.primary
        : Color(0xFF000000 | parsed);
    return Semantics(
      button: true,
      selected: selected,
      label: '标签颜色 $color',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? colors.onSurface : colors.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          child: selected
              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}
