import 'dart:async';

import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../controllers/editor_controller.dart';
import '../../../controllers/taxonomy_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../models/halo_post_settings.dart';
import '../../../models/halo_taxonomy.dart';
import '../../../utils/slug.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/m3e_filter_group.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';
import '../../attachments/widgets/attachment_picker_sheet.dart';
import '../../attachments/widgets/attachment_upload_sheet.dart';
import '../../taxonomy/taxonomy_screen.dart';

enum PostSettingsSheetResult { saved, openHalo }

Future<PostSettingsSheetResult?> showPostSettingsSheet(
  BuildContext context, {
  required EditorController controller,
}) {
  return showModalBottomSheet<PostSettingsSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.94,
          child: PostSettingsSheet(controller: controller),
        ),
      );
    },
  );
}

class PostSettingsSheet extends StatefulWidget {
  const PostSettingsSheet({super.key, required this.controller});

  final EditorController controller;

  @override
  State<PostSettingsSheet> createState() => _PostSettingsSheetState();
}

class _PostSettingsSheetState extends State<PostSettingsSheet> {
  final _titleController = TextEditingController();
  final _slugController = TextEditingController();
  final _coverController = TextEditingController();
  final _excerptController = TextEditingController();
  final _tagInputController = TextEditingController();
  final _tagFocusNode = FocusNode();
  late final AttachmentController _coverUploadController;

  bool _loading = true;
  String? _loadError;
  bool _initialized = false;
  bool _saving = false;
  bool _pickingCover = false;
  bool _creatingTag = false;
  String? _saveError;

  bool _excerptAutoGenerate = true;
  bool _pinned = false;
  bool _allowComment = true;
  String _visible = 'PUBLIC';
  DateTime? _publishTime;
  final Set<String> _categoryNames = <String>{};
  final Set<String> _tagNames = <String>{};
  List<HaloCategory> _categories = const [];
  List<HaloTag> _tags = const [];

  @override
  void initState() {
    super.initState();
    _coverUploadController = AttachmentController(
      api: widget.controller.api,
    );
    _loadAll();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _slugController.dispose();
    _coverController.dispose();
    _excerptController.dispose();
    _tagInputController.dispose();
    _tagFocusNode.dispose();
    _coverUploadController.dispose();
    super.dispose();
  }

  Future<List<HaloCategory>> _safeCategories() async {
    try {
      return await widget.controller.api.fetchCategories();
    } catch (_) {
      return const [];
    }
  }

  Future<List<HaloTag>> _safeTags() async {
    try {
      return await widget.controller.api.fetchTags();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.controller.loadPostSettings(),
        _safeCategories(),
        _safeTags(),
      ]);
      if (!mounted) return;
      final settings = results[0] as HaloPostSettings;
      _applySettings(settings);
      setState(() {
        _categories = results[1] as List<HaloCategory>;
        _tags = results[2] as List<HaloTag>;
        _initialized = true;
        _loading = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    }
  }

  void _applySettings(HaloPostSettings settings) {
    _titleController.text = settings.title;
    _slugController.text = settings.slug;
    _coverController.text = settings.cover;
    _excerptController.text = settings.excerptRaw;
    _excerptAutoGenerate = settings.excerptAutoGenerate;
    _pinned = settings.pinned;
    _allowComment = settings.allowComment;
    _visible = settings.visible;
    _publishTime = settings.publishTime;
    _categoryNames
      ..clear()
      ..addAll(settings.categoryNames);
    _tagNames
      ..clear()
      ..addAll(settings.tagNames);
  }

  Future<void> _reloadTaxonomy() async {
    final results = await Future.wait<dynamic>([
      _safeCategories(),
      _safeTags(),
    ]);
    if (!mounted) return;
    setState(() {
      _categories = results[0] as List<HaloCategory>;
      _tags = results[1] as List<HaloTag>;
    });
  }

  Future<void> _openTaxonomy() async {
    if (_saving) return;
    final taxonomy = TaxonomyController(api: widget.controller.api);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TaxonomyScreen(
          api: widget.controller.api,
          controller: taxonomy,
          session: widget.controller.session,
          onChanged: () {},
        ),
      ),
    );
    taxonomy.dispose();
    if (!mounted) return;
    await _reloadTaxonomy();
  }

  Future<void> _pickCover() async {
    if (_pickingCover || _saving) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        final hasCover = _coverController.text.trim().isNotEmpty;
        final options =
            <
              ({
                String value,
                String label,
                String subtitle,
                IconData icon,
              })
            >[
              (
                value: 'upload',
                label: '上传',
                subtitle: '从相册选择图片上传并设为封面',
                icon: Icons.cloud_upload_outlined,
              ),
              (
                value: 'library',
                label: '媒体库',
                subtitle: '从已上传的附件中选择封面',
                icon: Icons.perm_media_outlined,
              ),
              (
                value: 'camera',
                label: '拍照',
                subtitle: '拍摄一张照片并上传为封面',
                icon: Icons.photo_camera_outlined,
              ),
            ];
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  child: Text(
                    hasCover ? '更换封面图' : '选择封面图',
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                SegmentedList(
                  itemCount: options.length,
                  onTap: (index) =>
                      Navigator.of(sheetContext).pop(options[index].value),
                  itemBuilder: (context, index) {
                    final option = options[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(option.icon, size: 23, color: colors.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  option.label,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  option.subtitle,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted) return;
    setState(() => _pickingCover = true);
    try {
      if (choice == 'library') {
        final picked = await showAttachmentPickerSheet(
          context,
          api: widget.controller.api,
          session: widget.controller.session,
          multiSelect: false,
          accepts: 'image/*',
          title: '选择文章封面',
        );
        if (picked == null || picked.isEmpty || !mounted) return;
        _applyCoverAttachment(picked.first);
        return;
      }
      final uploaded = await showAttachmentPickerUploadSheet(
        context,
        controller: _coverUploadController,
        quickSource: choice == 'camera'
            ? AttachmentUploadQuickSource.camera
            : AttachmentUploadQuickSource.gallery,
      );
      if (uploaded.isEmpty || !mounted) return;
      _applyCoverAttachment(uploaded.first);
    } finally {
      if (mounted) setState(() => _pickingCover = false);
    }
  }

  void _applyCoverAttachment(HaloAttachment attachment) {
    final raw = attachment.permalink ?? attachment.bestThumbnail ?? '';
    final resolved =
        widget.controller.session.resolveAssetUrl(raw) ?? raw.trim();
    if (resolved.isEmpty) {
      showAppSnack(context, '所选附件缺少可访问的封面链接', isError: true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _coverController.text = resolved;
      _saveError = null;
    });
  }

  String _tagDisplayName(String name) {
    for (final tag in _tags) {
      if (tag.name == name) return tag.displayName;
    }
    return name;
  }

  void _addSelectedTag(String name) {
    if (_saving) return;
    setState(() {
      _tagNames.add(name);
      _saveError = null;
    });
    _tagInputController.clear();
  }

  void _removeSelectedTag(String name) {
    if (_saving) return;
    setState(() {
      _tagNames.remove(name);
      _saveError = null;
    });
  }

  void _handleTagSuggestion(_TagSuggestion suggestion) {
    if (_saving) return;
    final existing = suggestion.tag;
    if (existing != null) {
      _addSelectedTag(existing.name);
      _tagFocusNode.requestFocus();
      return;
    }
    unawaited(_createTagAndSelect(suggestion.query));
  }

  Future<void> _submitTagInput(String raw) async {
    if (_saving || _creatingTag) return;
    final query = raw.trim().replaceAll(RegExp(r'^#+'), '');
    if (query.isEmpty) return;
    final lower = query.toLowerCase();
    for (final tag in _tags) {
      if (tag.displayName.toLowerCase() == lower ||
          tag.name.toLowerCase() == lower) {
        _addSelectedTag(tag.name);
        return;
      }
    }
    await _createTagAndSelect(query);
  }

  Future<void> _createTagAndSelect(String raw) async {
    if (_saving || _creatingTag) return;
    final displayName = raw.trim().replaceAll(RegExp(r'^#+'), '');
    if (displayName.isEmpty) return;
    final lower = displayName.toLowerCase();
    for (final tag in _tags) {
      if (tag.displayName.toLowerCase() == lower ||
          tag.name.toLowerCase() == lower) {
        _addSelectedTag(tag.name);
        return;
      }
    }
    setState(() {
      _creatingTag = true;
      _saveError = null;
    });
    try {
      final created = await widget.controller.api.createTag(
        HaloTagInput(
          displayName: displayName,
          slug: normalizeSlug(displayName, fallbackPrefix: 'tag'),
        ),
      );
      if (!mounted) return;
      setState(() {
        if (!_tags.any((tag) => tag.name == created.name)) {
          _tags = <HaloTag>[..._tags, created];
        }
        _tagNames.add(created.name);
        _tagInputController.clear();
        _creatingTag = false;
      });
      _tagFocusNode.requestFocus();
    } catch (e) {
      if (!mounted) return;
      _tagInputController.value = TextEditingValue(
        text: displayName,
        selection: TextSelection.collapsed(offset: displayName.length),
      );
      setState(() => _creatingTag = false);
      _tagFocusNode.requestFocus();
      showAppSnack(context, '创建标签失败：$e', isError: true);
    }
  }

  /// Resolves text currently sitting in the tag editor when the user taps
  /// save without selecting a suggestion. Existing names are matched first,
  /// otherwise a new Halo tag is created and attached to the post.
  Future<bool> _resolvePendingTagInput() async {
    final query = _tagInputController.text
        .trim()
        .replaceAll(RegExp(r'^#+'), '');
    if (query.isEmpty) return true;
    final lower = query.toLowerCase();
    for (final tag in _tags) {
      if (tag.displayName.toLowerCase() == lower ||
          tag.name.toLowerCase() == lower) {
        _tagNames.add(tag.name);
        _tagInputController.clear();
        return true;
      }
    }
    try {
      final created = await widget.controller.api.createTag(
        HaloTagInput(
          displayName: query,
          slug: normalizeSlug(query, fallbackPrefix: 'tag'),
        ),
      );
      if (!mounted) return false;
      if (!_tags.any((tag) => tag.name == created.name)) {
        _tags = <HaloTag>[..._tags, created];
      }
      _tagNames.add(created.name);
      _tagInputController.clear();
      setState(() {});
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = '创建标签失败：$e');
      }
      return false;
    }
  }

  Future<void> _pickPublishTime() async {
    if (_saving) return;
    final now = DateTime.now();
    final initial = _publishTime ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 10, 12, 31),
      helpText: '选择发布时间',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: '选择发布时间',
    );
    if (time == null || !mounted) return;
    setState(() {
      _publishTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _saveError = null;
    });
  }

  Future<void> _save() async {
    if (_saving || _creatingTag || !_initialized) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _saveError = '文章标题不能为空');
      return;
    }
    final slug = _slugController.text.trim();
    if (slug.isEmpty) {
      setState(() => _saveError = '文章别名（slug）不能为空');
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final tagResolved = await _resolvePendingTagInput();
      if (!mounted) return;
      if (!tagResolved) {
        setState(() => _saving = false);
        return;
      }
      final settings = HaloPostSettings(
        title: title,
        slug: slug,
        cover: _coverController.text.trim(),
        categoryNames: Set<String>.unmodifiable(_categoryNames),
        tagNames: Set<String>.unmodifiable(_tagNames),
        excerptAutoGenerate: _excerptAutoGenerate,
        excerptRaw: _excerptAutoGenerate
            ? ''
            : _excerptController.text.trim(),
        pinned: _pinned,
        allowComment: _allowComment,
        visible: _visible,
        publishTime: _publishTime,
      );
      await widget.controller.savePostSettings(settings);
      if (mounted) Navigator.of(context).pop(PostSettingsSheetResult.saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = '保存设置失败：$e';
        });
      }
    }
  }

  String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 10, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '文章设置',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '常用字段原生编辑，保留版本号与插件扩展字段',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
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
          ),
          Expanded(child: _buildBody(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: M3EButton(
                    onPressed:
                        _saving || _creatingTag || _loading || !_initialized
                        ? null
                        : _save,
                    label: Text(_saving ? '正在保存…' : '保存设置'),
                    icon: _saving
                        ? const AppInlineLoader(size: 18)
                        : const Icon(Icons.check_rounded, size: 18),
                    style: M3EButtonStyle.filled,
                    size: M3EButtonSize.md,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const AppLoadingView(message: '正在读取文章设置…');
    }
    if (_loadError != null && !_initialized) {
      return AppErrorView(
        title: '读取文章设置失败',
        message: _loadError!,
        onRetry: _loadAll,
      );
    }
    return _buildForm(context);
  }

  Widget _buildForm(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final post = widget.controller.post;
    final cover = _coverController.text.trim();
    final scheduled =
        !post.published &&
        _publishTime != null &&
        _publishTime!.toUtc().isAfter(DateTime.now().toUtc());
    final visibleIndex = switch (_visible) {
      'INTERNAL' => 1,
      'PRIVATE' => 2,
      _ => 0,
    };

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SettingsLabel('基础信息'),
                const SizedBox(height: 8),
                TextField(
                  controller: _titleController,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() => _saveError = null),
                  decoration: InputDecoration(
                    labelText: '文章标题',
                    prefixIcon: const Icon(Icons.title_rounded),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _slugController,
                  enabled: !_saving,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  onChanged: (_) => setState(() => _saveError = null),
                  decoration: InputDecoration(
                    labelText: '文章别名（slug）',
                    hintText: 'my-first-post',
                    prefixIcon: const Icon(Icons.alternate_email_rounded),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const _SettingsLabel('封面图'),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  height: 136,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: cover.isEmpty
                        ? ColoredBox(
                            color: colors.surfaceContainerLow,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.image_outlined,
                                  size: 32,
                                  color: colors.onSurfaceVariant,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '还没有设置封面图',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : HaloImage(
                            url:
                                widget.controller.session.resolveAssetUrl(
                                  cover,
                                ) ??
                                cover,
                            siteUrl: widget.controller.session.siteUrl,
                            width: double.infinity,
                            height: 136,
                            fit: BoxFit.cover,
                            borderRadius: BorderRadius.zero,
                            fallbackIcon: Icons.broken_image_outlined,
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _pickingCover || _saving ? null : _pickCover,
                      icon: _pickingCover
                          ? const AppInlineLoader(size: 16)
                          : const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 18,
                            ),
                      label: Text(cover.isEmpty ? '选择封面图' : '更换封面图'),
                    ),
                    if (cover.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _coverController.clear();
                                _saveError = null;
                              }),
                        child: const Text('清空封面'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(child: _SettingsLabel('分类与标签')),
                    TextButton(
                      onPressed: _saving ? null : _openTaxonomy,
                      child: const Text('管理分类/标签'),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '分类',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (_categories.isEmpty)
                  Text(
                    '暂无分类，可在“管理分类/标签”中创建',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      for (final category in _categories)
                        FilterChip(
                          label: Text(category.displayName),
                          selected: _categoryNames.contains(category.name),
                          showCheckmark: false,
                          onSelected: _saving
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _categoryNames.add(category.name);
                                  } else {
                                    _categoryNames.remove(category.name);
                                  }
                                }),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  '标签',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                if (_tagNames.isNotEmpty) ...[
                  Wrap(
                    spacing: 7,
                    runSpacing: 6,
                    children: [
                      for (final name in _tagNames)
                        InputChip(
                          label: Text('#${_tagDisplayName(name)}'),
                          visualDensity: VisualDensity.compact,
                          onDeleted: _saving
                              ? null
                              : () => _removeSelectedTag(name),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                RawAutocomplete<_TagSuggestion>(
                  textEditingController: _tagInputController,
                  focusNode: _tagFocusNode,
                  displayStringForOption: (option) => option.isCreate
                      ? '正在创建标签'
                      : '#${option.tag?.displayName ?? ''}',
                  optionsBuilder: (value) {
                    if (_saving || _creatingTag) {
                      return const Iterable<_TagSuggestion>.empty();
                    }
                    final query = value.text
                        .trim()
                        .replaceAll(RegExp(r'^#+'), '');
                    if (query.isEmpty) {
                      return const Iterable<_TagSuggestion>.empty();
                    }
                    final lower = query.toLowerCase();
                    final suggestions = <_TagSuggestion>[
                      for (final tag in _tags)
                        if (!_tagNames.contains(tag.name) &&
                            (tag.displayName.toLowerCase().contains(lower) ||
                                tag.name.toLowerCase().contains(lower)))
                          _TagSuggestion.tag(tag),
                    ];
                    final hasExact = _tags.any(
                      (tag) =>
                          tag.displayName.toLowerCase() == lower ||
                          tag.name.toLowerCase() == lower,
                    );
                    if (!hasExact) {
                      suggestions.add(_TagSuggestion.create(query));
                    }
                    return suggestions;
                  },
                  onSelected: _handleTagSuggestion,
                  fieldViewBuilder:
                      (context, controller, focusNode, onFieldSubmitted) {
                        return TextField(
                          key: const ValueKey('post-settings-tag-input'),
                          controller: controller,
                          focusNode: focusNode,
                          enabled: !_saving,
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => setState(() => _saveError = null),
                          onEditingComplete: () {},
                          onSubmitted: (value) {
                            onFieldSubmitted();
                            unawaited(_submitTagInput(value));
                          },
                          decoration: InputDecoration(
                            hintText: '输入标签，自动补全已有标签或创建新标签',
                            prefixIcon: const Icon(
                              Icons.tag_rounded,
                              size: 20,
                            ),
                            suffixIcon: _creatingTag
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: AppInlineLoader(size: 16),
                                  )
                                : _tagInputController.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: '清空标签输入',
                                    onPressed: _saving
                                        ? null
                                        : () {
                                            _tagInputController.clear();
                                            setState(() {});
                                          },
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            filled: true,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        );
                      },
                  optionsViewBuilder: (context, onSelected, options) {
                    final items = options.toList(growable: false);
                    final width = (MediaQuery.sizeOf(context).width - 32)
                        .clamp(180.0, 420.0);
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        color: colors.surfaceContainerHigh,
                        elevation: 6,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: SizedBox(
                          width: width,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: ListView.builder(
                              padding: const EdgeInsets.all(6),
                              shrinkWrap: true,
                              itemCount: items.length,
                              itemBuilder: (context, index) {
                                final item = items[index];
                                return Material(
                                  color: Colors.transparent,
                                  borderRadius: BorderRadius.circular(12),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => onSelected(item),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            item.isCreate
                                                ? Icons
                                                      .add_circle_outline_rounded
                                                : Icons.tag_rounded,
                                            size: 19,
                                            color: item.isCreate
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Text(
                                              item.isCreate
                                                  ? '创建标签“${item.query}”'
                                                  : '#${item.tag!.displayName}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: item.isCreate
                                                    ? colors.primary
                                                    : colors.onSurface,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                const _SettingsLabel('摘要'),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('自动生成摘要'),
                  subtitle: const Text('关闭后可自定义摘要内容'),
                  value: _excerptAutoGenerate,
                  onChanged: _saving
                      ? null
                      : (value) =>
                            setState(() => _excerptAutoGenerate = value),
                ),
                if (!_excerptAutoGenerate)
                  TextField(
                    controller: _excerptController,
                    enabled: !_saving,
                    minLines: 3,
                    maxLines: 5,
                    onChanged: (_) => setState(() => _saveError = null),
                    decoration: InputDecoration(
                      labelText: '自定义摘要',
                      hintText: '输入文章摘要，展示在列表与分享卡片中',
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                const _SettingsLabel('发布与互动'),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('置顶文章'),
                  subtitle: const Text('置顶后会优先展示在站点列表'),
                  value: _pinned,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _pinned = value),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('允许评论'),
                  subtitle: const Text('关闭后读者无法在这篇文章下留言'),
                  value: _allowComment,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _allowComment = value),
                ),
                const SizedBox(height: 8),
                Text(
                  '可见性',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                M3EFilterGroup(
                  selectedIndex: visibleIndex,
                  semanticLabel: '文章可见性',
                  options: [
                    M3EFilterOption(
                      label: '公开',
                      enabled: !_saving,
                      onTap: () => setState(() => _visible = 'PUBLIC'),
                    ),
                    M3EFilterOption(
                      label: '内部',
                      enabled: !_saving,
                      onTap: () => setState(() => _visible = 'INTERNAL'),
                    ),
                    M3EFilterOption(
                      label: '私密',
                      enabled: !_saving,
                      onTap: () => setState(() => _visible = 'PRIVATE'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(child: _SettingsLabel('发布与定时')),
                    if (scheduled)
                      AppStatusPill(
                        label: '定时发布',
                        color: colors.tertiary,
                        icon: Icons.schedule_rounded,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 20,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '发布时间',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _publishTime == null
                                      ? '未设置（留空则保持站点原值）'
                                      : _formatDateTime(_publishTime!),
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: _saving ? null : _pickPublishTime,
                            icon: const Icon(Icons.event_rounded, size: 18),
                            label: Text(
                              _publishTime == null ? '选择日期与时间' : '修改发布时间',
                            ),
                          ),
                          if (_publishTime != null) ...[
                            const SizedBox(width: 6),
                            TextButton(
                              onPressed: _saving
                                  ? null
                                  : () => setState(() {
                                      _publishTime = null;
                                      _saveError = null;
                                    }),
                              child: const Text('清除'),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '以本地时间选择，保存时转换为严格的 ISO-8601 UTC 字符串；不会提交空字符串。',
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_saveError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: colors.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _saveError!,
                            style: TextStyle(
                              color: colors.onErrorContainer,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(
                            context,
                          ).pop(PostSettingsSheetResult.openHalo),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('打开 Halo 完整设置（含插件扩展项）'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TagSuggestion {
  const _TagSuggestion.tag(this.tag) : query = '';

  const _TagSuggestion.create(this.query) : tag = null;

  final HaloTag? tag;
  final String query;

  bool get isCreate => tag == null;
}

class _SettingsLabel extends StatelessWidget {
  const _SettingsLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}
