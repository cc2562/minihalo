import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../controllers/editor_bridge_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../models/halo_session.dart';
import '../../../services/halo_api.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';
import '../../attachments/widgets/attachment_picker_sheet.dart';
import '../../attachments/widgets/attachment_upload_sheet.dart';

Future<void> showEditorMediaInsertSheet(
  BuildContext context, {
  required HaloApi api,
  required HaloSession session,
  required EditorBridgeController bridge,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) =>
        EditorMediaInsertSheet(api: api, session: session, bridge: bridge),
  );
}

class EditorMediaInsertSheet extends StatefulWidget {
  const EditorMediaInsertSheet({
    super.key,
    required this.api,
    required this.session,
    required this.bridge,
  });

  final HaloApi api;
  final HaloSession session;
  final EditorBridgeController bridge;

  @override
  State<EditorMediaInsertSheet> createState() => _EditorMediaInsertSheetState();
}

class _EditorMediaInsertSheetState extends State<EditorMediaInsertSheet> {
  late final AttachmentController _uploadController;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _uploadController = AttachmentController(api: widget.api);
  }

  @override
  void dispose() {
    _uploadController.dispose();
    super.dispose();
  }

  Future<void> _pickFromLibrary() async {
    if (_working) return;
    final picked = await showAttachmentPickerSheet(
      context,
      api: widget.api,
      session: widget.session,
      multiSelect: true,
      accepts: 'image/*',
      title: '从附件库选择图片',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await _insertAttachments(picked);
  }

  Future<void> _uploadAndInsert(AttachmentUploadQuickSource source) async {
    if (_working) return;
    final uploaded = await showAttachmentPickerUploadSheet(
      context,
      controller: _uploadController,
      quickSource: source,
    );
    if (uploaded.isEmpty || !mounted) return;
    await _insertAttachments(uploaded);
  }

  Future<void> _insertBlankOrLink() async {
    final result = await widget.bridge.insertImage();
    if (!mounted) return;
    if (result == null || result['ok'] != true) {
      showAppSnack(context, '未能打开图片插入面板，请确认编辑器已就绪。', isError: true);
      return;
    }
    Navigator.of(context).pop();
  }

  Future<String?> _chooseGalleryMode(int count) {
    final schema = widget.bridge.capabilities.schemaNodes;
    final options = <({String mode, String label, String subtitle, IconData icon})>[
      (
        mode: 'single',
        label: '逐张插入图片',
        subtitle: '按选择顺序插入 $count 张独立图片',
        icon: Icons.photo_library_outlined,
      ),
      if (schema.contains('stackedGallery'))
        (
          mode: 'stackedGallery',
          label: '插入为堆叠图片',
          subtitle: '使用 Diaspora 堆叠图片区块展示',
          icon: Icons.filter_none_rounded,
        ),
      if (schema.contains('photoWall'))
        (
          mode: 'photoWall',
          label: '插入为照片墙',
          subtitle: '使用 Diaspora 照片墙区块展示',
          icon: Icons.grid_view_rounded,
        ),
    ];
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                  child: Text(
                    '选择插入方式',
                    style: Theme.of(sheetContext).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                SegmentedList(
                  itemCount: options.length,
                  onTap: (index) =>
                      Navigator.of(sheetContext).pop(options[index].mode),
                  itemBuilder: (context, index) {
                    final option = options[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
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
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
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
  }

  Future<void> _insertAttachments(List<HaloAttachment> attachments) async {
    final mediaItems = <Map<String, dynamic>>[];
    for (final attachment in attachments) {
      final url =
          widget.session.resolveAssetUrl(
            attachment.permalink ?? attachment.bestThumbnail,
          ) ??
          '';
      if (url.isEmpty) continue;
      mediaItems.add({
        'url': url,
        'alt': attachment.displayName,
        'mediaType': attachment.mediaType,
        'caption': '',
      });
    }
    if (mediaItems.isEmpty) {
      if (mounted) {
        showAppSnack(context, '所选附件缺少可访问的链接，无法插入。', isError: true);
      }
      return;
    }
    var mode = 'single';
    if (mediaItems.length > 1) {
      final chosen = await _chooseGalleryMode(mediaItems.length);
      if (chosen == null || !mounted) return;
      mode = chosen;
    }
    setState(() => _working = true);
    final result = await widget.bridge.insertMedia(mediaItems, mode: mode);
    if (!mounted) return;
    setState(() => _working = false);
    if (result == null || result['ok'] != true) {
      showAppSnack(context, '未能把图片插入到编辑器，请重试。', isError: true);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = <({
      String label,
      String subtitle,
      IconData icon,
      Future<void> Function()? onTap,
    })>[
      (
        label: '从附件库选择',
        subtitle: '搜索并多选已上传的图片，支持直接插入图库区块',
        icon: Icons.perm_media_outlined,
        onTap: _pickFromLibrary,
      ),
      (
        label: '从相册上传并插入',
        subtitle: '选择相册图片，上传完成后自动插入编辑器',
        icon: Icons.photo_library_outlined,
        onTap: () => _uploadAndInsert(AttachmentUploadQuickSource.gallery),
      ),
      (
        label: '拍照上传并插入',
        subtitle: '调用相机拍摄一张照片，上传后自动插入',
        icon: Icons.photo_camera_outlined,
        onTap: () => _uploadAndInsert(AttachmentUploadQuickSource.camera),
      ),
      (
        label: '空白图片块 / 外链',
        subtitle: '打开 Halo 原生图片面板，可填写外链或自行上传',
        icon: Icons.add_photo_alternate_outlined,
        onTap: _insertBlankOrLink,
      ),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Text(
                '插入图片',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                '从附件库选择，或直接上传后插入当前光标位置。',
                style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
              ),
            ),
            if (_working) const AppLinearLoader(),
            SegmentedList(
              itemCount: items.length,
              onTap: _working ? (_) {} : (index) => items[index].onTap?.call(),
              itemBuilder: (context, index) {
                final item = items[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 22),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.subtitle,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: colors.onSurfaceVariant,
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
  }
}
