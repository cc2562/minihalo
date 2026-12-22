import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../controllers/moment_list_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../models/halo_moment.dart';
import '../../../models/halo_session.dart';
import '../../../services/halo_api.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/m3e_filter_group.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';
import '../../attachments/widgets/attachment_picker_sheet.dart';
import '../../attachments/widgets/attachment_upload_sheet.dart';

Future<bool?> showMomentComposerSheet(
  BuildContext context, {
  required HaloApi api,
  required MomentListController controller,
  required HaloSession session,
  HaloMoment? moment,
  List<String> availableTags = const [],
}) {
  return showModalBottomSheet<bool>(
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
          heightFactor: 0.92,
          child: MomentComposerSheet(
            api: api,
            controller: controller,
            session: session,
            moment: moment,
            availableTags: availableTags,
          ),
        ),
      );
    },
  );
}

class MomentComposerSheet extends StatefulWidget {
  const MomentComposerSheet({
    super.key,
    required this.api,
    required this.controller,
    required this.session,
    this.moment,
    this.availableTags = const [],
  });

  final HaloApi api;
  final MomentListController controller;
  final HaloSession session;
  final HaloMoment? moment;
  final List<String> availableTags;

  @override
  State<MomentComposerSheet> createState() => _MomentComposerSheetState();
}

class _MomentComposerSheetState extends State<MomentComposerSheet> {
  late final TextEditingController _contentController;
  late final TextEditingController _tagController;
  late final AttachmentController _uploadController;
  late final Set<String> _tags;
  late final List<HaloMomentMedium> _media;
  late String _visible;
  bool _dirty = false;
  bool _allowPop = false;
  bool _saving = false;
  bool _addingMedia = false;

  bool get _isEditing => widget.moment != null;

  @override
  void initState() {
    super.initState();
    final moment = widget.moment;
    _contentController = TextEditingController(
      text: moment?.plainContent ?? '',
    );
    _tagController = TextEditingController();
    _uploadController = AttachmentController(api: widget.api);
    _tags = <String>{...?moment?.tags};
    _media = <HaloMomentMedium>[...?moment?.media];
    _visible = (moment?.visible.toUpperCase() == 'PRIVATE')
        ? 'PRIVATE'
        : 'PUBLIC';
  }

  @override
  void dispose() {
    _contentController.dispose();
    _tagController.dispose();
    _uploadController.dispose();
    super.dispose();
  }

  void _markDirty([VoidCallback? mutation]) {
    if (_saving) return;
    setState(() {
      mutation?.call();
      _dirty = true;
    });
  }

  Future<void> _requestClose() async {
    if (_saving) return;
    if (!_dirty) {
      await _popWithResult();
      return;
    }
    final discard = await showAppConfirmDialog(
      context,
      title: _isEditing ? '放弃修改？' : '放弃这条瞬间？',
      message: '当前编辑内容还没有发布，离开后将不会保留。',
      confirmLabel: '放弃',
      cancelLabel: '继续编辑',
      destructive: true,
    );
    if (discard && mounted) await _popWithResult();
  }

  Future<void> _popWithResult([bool? result]) async {
    if (!mounted) return;
    setState(() => _allowPop = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop(result);
  }

  void _addTag() {
    final tag = _tagController.text.trim().replaceAll(RegExp(r'^#+'), '');
    if (tag.isEmpty) return;
    _tagController.clear();
    if (_tags.contains(tag)) {
      showAppSnack(context, '标签 #$tag 已添加');
      return;
    }
    _markDirty(() => _tags.add(tag));
  }

  void _addTagValue(String tag) {
    final value = tag.trim().replaceAll(RegExp(r'^#+'), '');
    if (value.isEmpty || _tags.contains(value)) return;
    _markDirty(() => _tags.add(value));
  }

  Future<void> _openMediaMenu() async {
    if (_addingMedia || _saving) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final options =
            <({String value, String label, String subtitle, IconData icon})>[
              (
                value: 'library',
                label: '从附件库选择',
                subtitle: '多选已上传的图片、视频或音频',
                icon: Icons.perm_media_outlined,
              ),
              (
                value: 'gallery',
                label: '从相册选择并上传',
                subtitle: '选择手机相册图片，上传后自动添加',
                icon: Icons.photo_library_outlined,
              ),
              (
                value: 'camera',
                label: '拍照上传',
                subtitle: '调用相机拍摄一张照片并添加',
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
                    '添加瞬间媒体',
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
                          Icon(option.icon, size: 22),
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
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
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
    _addingMedia = true;
    try {
      if (choice == 'library') {
        final picked = await showAttachmentPickerSheet(
          context,
          api: widget.api,
          session: widget.session,
          multiSelect: true,
          accepts: null,
          title: '选择瞬间媒体',
        );
        if (picked == null || picked.isEmpty || !mounted) return;
        _appendAttachments(picked);
      } else {
        final uploaded = await showAttachmentPickerUploadSheet(
          context,
          controller: _uploadController,
          quickSource: choice == 'camera'
              ? AttachmentUploadQuickSource.camera
              : AttachmentUploadQuickSource.gallery,
        );
        if (uploaded.isEmpty || !mounted) return;
        _appendAttachments(uploaded);
      }
    } finally {
      _addingMedia = false;
    }
  }

  void _appendAttachments(List<HaloAttachment> attachments) {
    final existing = _media.map((item) => item.url).toSet();
    final next = <HaloMomentMedium>[];
    for (final attachment in attachments) {
      final rawUrl = attachment.permalink ?? attachment.bestThumbnail ?? '';
      final resolved = widget.session.resolveAssetUrl(rawUrl) ?? rawUrl.trim();
      if (resolved.isEmpty || !existing.add(resolved)) continue;
      final medium = HaloMomentMedium.fromAttachment(
        permalink: resolved,
        mediaType: attachment.mediaType,
        name: attachment.displayName,
      );
      if (medium != null) next.add(medium);
    }
    if (next.isEmpty) {
      showAppSnack(context, '所选附件缺少可访问的媒体链接', isError: true);
      return;
    }
    _markDirty(() => _media.addAll(next));
  }

  void _removeMedia(int index) {
    if (index < 0 || index >= _media.length) return;
    _markDirty(() => _media.removeAt(index));
  }

  void _reorderMedia(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _media.length) return;
    final target = newIndex.clamp(0, _media.length - 1);
    if (target == oldIndex) return;
    _markDirty(() {
      final item = _media.removeAt(oldIndex);
      _media.insert(target, item);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final text = _contentController.text.trim();
    if (text.isEmpty && _media.isEmpty) {
      showAppSnack(context, '请输入瞬间内容或添加媒体', isError: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final draft = HaloMomentDraft(
        rawText: text,
        media: List<HaloMomentMedium>.unmodifiable(_media),
        visible: _visible,
        tags: _tags.toList(growable: false),
        releaseTime: _isEditing ? widget.moment?.releaseTime : null,
      );
      if (_isEditing) {
        await widget.controller.updateMoment(widget.moment!, draft);
      } else {
        await widget.controller.createMoment(draft);
      }
      if (!mounted) return;
      _dirty = false;
      await _popWithResult(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showAppSnack(context, '保存瞬间失败：$e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final suggestions = widget.availableTags
        .where((tag) => tag.trim().isNotEmpty && !_tags.contains(tag.trim()))
        .take(12)
        .toList(growable: false);

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _requestClose();
      },
      child: SafeArea(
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
                          _isEditing ? '编辑瞬间' : '发瞬间',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '记录此刻的片段，支持图文随心发布',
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
                    onPressed: _saving ? null : _requestClose,
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _contentController,
                      enabled: !_saving,
                      minLines: 4,
                      maxLines: 10,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => _markDirty(),
                      decoration: InputDecoration(
                        hintText: '今天发生了什么？写下这一刻…',
                        filled: true,
                        contentPadding: const EdgeInsets.all(14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text(
                          '媒体',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (_media.isNotEmpty)
                          Text(
                            '${_media.length} 项 · 长按拖动排序',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 92,
                      child: Row(
                        children: [
                          _AddMediaTile(
                            busy: _addingMedia,
                            onTap: _openMediaMenu,
                          ),
                          if (_media.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: ReorderableListView.builder(
                                scrollDirection: Axis.horizontal,
                                buildDefaultDragHandles: false,
                                padding: EdgeInsets.zero,
                                itemCount: _media.length,
                                onReorderItem: _reorderMedia,
                                proxyDecorator: (child, index, animation) =>
                                    Material(
                                      color: Colors.transparent,
                                      elevation: 4,
                                      borderRadius: BorderRadius.circular(14),
                                      child: child,
                                    ),
                                itemBuilder: (context, index) {
                                  final medium = _media[index];
                                  return Padding(
                                    key: ObjectKey(medium),
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ReorderableDragStartListener(
                                      index: index,
                                      child: _ComposerMediaTile(
                                        medium: medium,
                                        session: widget.session,
                                        index: index,
                                        onRemove: _saving
                                            ? null
                                            : () => _removeMedia(index),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '标签',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (_tags.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in _tags)
                            InputChip(
                              label: Text('#$tag'),
                              visualDensity: VisualDensity.compact,
                              onDeleted: _saving
                                  ? null
                                  : () => _markDirty(() => _tags.remove(tag)),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextField(
                      controller: _tagController,
                      enabled: !_saving,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addTag(),
                      decoration: InputDecoration(
                        hintText: '输入新标签后回车添加',
                        prefixIcon: const Icon(
                          Icons.tag_rounded,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          tooltip: '添加标签',
                          onPressed: _saving ? null : _addTag,
                          icon: const Icon(Icons.add_rounded),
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
                    ),
                    if (suggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in suggestions)
                            ActionChip(
                              label: Text(tag),
                              visualDensity: VisualDensity.compact,
                              onPressed: _saving
                                  ? null
                                  : () => _addTagValue(tag),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      '可见性',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    M3EFilterGroup(
                      selectedIndex: _visible == 'PRIVATE' ? 1 : 0,
                      semanticLabel: '瞬间可见性',
                      options: [
                        M3EFilterOption(
                          label: '公开',
                          enabled: !_saving,
                          onTap: () {
                            if (_visible != 'PUBLIC') {
                              _markDirty(() => _visible = 'PUBLIC');
                            }
                          },
                        ),
                        M3EFilterOption(
                          label: '私有',
                          enabled: !_saving,
                          onTap: () {
                            if (_visible != 'PRIVATE') {
                              _markDirty(() => _visible = 'PRIVATE');
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: M3EButton(
                  onPressed: _saving ? null : _save,
                  label: Text(
                    _saving
                        ? '正在保存…'
                        : _isEditing
                        ? '保存修改'
                        : '发布瞬间',
                  ),
                  icon: _saving
                      ? const AppInlineLoader(size: 18)
                      : const Icon(Icons.send_rounded, size: 18),
                  style: M3EButtonStyle.filled,
                  size: M3EButtonSize.md,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddMediaTile extends StatelessWidget {
  const _AddMediaTile({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : onTap,
        child: SizedBox(
          width: 84,
          height: 84,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const AppInlineLoader(size: 20)
              else
                Icon(
                  Icons.add_photo_alternate_outlined,
                  color: colors.onSecondaryContainer,
                  size: 25,
                ),
              const SizedBox(height: 4),
              Text(
                '添加媒体',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: colors.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComposerMediaTile extends StatelessWidget {
  const _ComposerMediaTile({
    required this.medium,
    required this.session,
    required this.index,
    required this.onRemove,
  });

  final HaloMomentMedium medium;
  final HaloSession session;
  final int index;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final url = session.resolveAssetUrl(medium.url) ?? medium.url;
    return SizedBox(
      width: 84,
      height: 84,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: medium.isPhoto
                  ? HaloImage(
                      url: url,
                      siteUrl: session.siteUrl,
                      width: 84,
                      height: 84,
                      fit: BoxFit.cover,
                      borderRadius: BorderRadius.zero,
                      fallbackIcon: Icons.broken_image_outlined,
                    )
                  : ColoredBox(
                      color: colors.surfaceContainerHigh,
                      child: Center(
                        child: Icon(
                          medium.isVideo
                              ? Icons.play_circle_outline_rounded
                              : Icons.audiotrack_rounded,
                          size: 30,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          ),
          Positioned(
            left: 5,
            bottom: 5,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.scrim.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${index + 1}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: -5,
              right: -5,
              child: Material(
                color: colors.error,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onRemove,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: colors.onError,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
