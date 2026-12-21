import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';

enum _TaskState { pending, uploading, success, failed }

class _UploadTask {
  _UploadTask({
    required this.id,
    required this.fileName,
    required this.length,
    required this.openRead,
  });

  final String id;
  final String fileName;
  final int length;
  final Stream<List<int>> Function() openRead;
  _TaskState state = _TaskState.pending;
  double progress = 0;
  String? error;
}

enum AttachmentUploadQuickSource { gallery, camera }

Future<List<HaloAttachment>> showAttachmentPickerUploadSheet(
  BuildContext context, {
  required AttachmentController controller,
  required AttachmentUploadQuickSource quickSource,
  String? initialGroupName,
}) async {
  final uploaded = <HaloAttachment>[];
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => AttachmentUploadSheet(
      controller: controller,
      initialGroupName: initialGroupName,
      quickSource: quickSource,
      imageOnly: true,
      autoCloseOnSuccess: true,
      onUploaded: uploaded.add,
    ),
  );
  return uploaded;
}

Future<void> showAttachmentUploadSheet(
  BuildContext context, {
  required AttachmentController controller,
  String? initialGroupName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => AttachmentUploadSheet(
      controller: controller,
      initialGroupName: initialGroupName,
    ),
  );
}

class AttachmentUploadSheet extends StatefulWidget {
  const AttachmentUploadSheet({
    super.key,
    required this.controller,
    this.initialGroupName,
    this.quickSource,
    this.onUploaded,
    this.autoCloseOnSuccess = false,
    this.imageOnly = false,
  });

  final AttachmentController controller;
  final String? initialGroupName;
  final AttachmentUploadQuickSource? quickSource;
  final ValueChanged<HaloAttachment>? onUploaded;
  final bool autoCloseOnSuccess;
  final bool imageOnly;

  @override
  State<AttachmentUploadSheet> createState() => _AttachmentUploadSheetState();
}

class _AttachmentUploadSheetState extends State<AttachmentUploadSheet> {
  final _picker = ImagePicker();
  final _urlController = TextEditingController();
  final _urlNameController = TextEditingController();
  final List<_UploadTask> _tasks = [];

  String _selectedPolicy = '';
  String _selectedGroup = '';
  bool _uploading = false;
  bool _urlUploading = false;
  String? _urlError;
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    final query = widget.controller.query;
    final initialGroup = widget.initialGroupName;
    if (initialGroup != null && initialGroup.isNotEmpty) {
      _selectedGroup = initialGroup;
    } else if (query.groupName != null) {
      _selectedGroup = query.groupName!;
    }
    widget.controller.addListener(_syncSelections);
    _syncSelections();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.controller.policies.isEmpty ||
          widget.controller.groups.isEmpty) {
        widget.controller.loadMetadata();
      }
      if (widget.quickSource == AttachmentUploadQuickSource.gallery) {
        unawaited(_pickGallery());
      } else if (widget.quickSource == AttachmentUploadQuickSource.camera) {
        unawaited(_pickCamera());
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncSelections);
    _urlController.dispose();
    _urlNameController.dispose();
    super.dispose();
  }

  void _syncSelections() {
    if (!mounted) return;
    final policies = widget.controller.policies;
    final groups = widget.controller.groups;
    var changed = false;
    var nextPolicy = _selectedPolicy;
    var nextGroup = _selectedGroup;
    if (policies.isNotEmpty &&
        !policies.any((policy) => policy.name == nextPolicy)) {
      final preferred = widget.controller.query.policyName;
      nextPolicy =
          preferred != null &&
              policies.any((policy) => policy.name == preferred)
          ? preferred
          : policies.first.name;
      changed = true;
    }
    if (nextGroup.isNotEmpty &&
        !groups.any((group) => group.name == nextGroup)) {
      nextGroup = '';
      changed = true;
    }
    if (changed) {
      setState(() {
        _selectedPolicy = nextPolicy;
        _selectedGroup = nextGroup;
      });
    }
  }

  void _addTasks(List<_UploadTask> tasks) {
    if (tasks.isEmpty || !mounted) return;
    setState(() => _tasks.addAll(tasks));
  }

  String _nextTaskId() =>
      'task-${_nextId++}-${DateTime.now().microsecondsSinceEpoch}';

  Future<void> _pickGallery() async {
    try {
      final files = await _picker.pickMultiImage();
      final tasks = <_UploadTask>[];
      for (final file in files) {
        final length = await file.length();
        tasks.add(
          _UploadTask(
            id: _nextTaskId(),
            fileName: file.name,
            length: length,
            openRead: () => file.openRead(),
          ),
        );
      }
      _addTasks(tasks);
    } catch (e) {
      if (mounted) showAppSnack(context, '选择图片失败：$e', isError: true);
    }
  }

  Future<void> _pickCamera() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
      );
      if (file == null) return;
      final length = await file.length();
      _addTasks([
        _UploadTask(
          id: _nextTaskId(),
          fileName: file.name.isNotEmpty
              ? file.name
              : 'camera-${DateTime.now().millisecondsSinceEpoch}.jpg',
          length: length,
          openRead: () => file.openRead(),
        ),
      ]);
    } catch (e) {
      if (mounted) showAppSnack(context, '拍照失败：$e', isError: true);
    }
  }

  Future<void> _pickFiles() async {
    try {
      final files = await FilePicker.pickFiles();
      final tasks = <_UploadTask>[];
      for (final file in files) {
        final knownLength = await file.length();
        if (knownLength != null) {
          tasks.add(
            _UploadTask(
              id: _nextTaskId(),
              fileName: file.name,
              length: knownLength,
              openRead: () => file.readAsByteStream(),
            ),
          );
        } else {
          final Uint8List bytes = await file.readAsBytes();
          tasks.add(
            _UploadTask(
              id: _nextTaskId(),
              fileName: file.name,
              length: bytes.length,
              openRead: () => Stream<List<int>>.value(bytes),
            ),
          );
        }
      }
      _addTasks(tasks);
    } catch (e) {
      if (mounted) showAppSnack(context, '选择文件失败：$e', isError: true);
    }
  }

  int get _pendingCount =>
      _tasks.where((task) => task.state != _TaskState.success).length;

  Future<void> _startUploads() async {
    if (_uploading) return;
    if (_selectedPolicy.isEmpty ||
        !widget.controller.policies.any((p) => p.name == _selectedPolicy)) {
      showAppSnack(context, '请先选择存储策略', isError: true);
      return;
    }
    final targets = _tasks
        .where((task) => task.state != _TaskState.success)
        .toList(growable: false);
    if (targets.isEmpty) return;
    final groupName = _selectedGroup.isEmpty ? null : _selectedGroup;
    setState(() => _uploading = true);
    var success = 0;
    var failed = 0;
    for (final task in targets) {
      if (!mounted) break;
      setState(() {
        task.state = _TaskState.uploading;
        task.progress = 0;
        task.error = null;
      });
      try {
        final uploaded = await widget.controller.uploadAttachment(
          stream: task.openRead(),
          length: task.length,
          fileName: task.fileName,
          policyName: _selectedPolicy,
          groupName: groupName,
          onProgress: (sent, total) {
            if (!mounted || task.state != _TaskState.uploading) return;
            setState(() {
              task.progress = total > 0
                  ? (sent / total).clamp(0.0, 1.0).toDouble()
                  : 0;
            });
          },
        );
        if (!mounted) return;
        setState(() {
          task.state = _TaskState.success;
          task.progress = 1;
        });
        if (uploaded != null) widget.onUploaded?.call(uploaded);
        success++;
        widget.controller.scheduleRefreshAfterUpload();
      } catch (e) {
        failed++;
        if (!mounted) return;
        setState(() {
          task.state = _TaskState.failed;
          task.error = e.toString();
        });
      }
    }
    if (!mounted) return;
    setState(() => _uploading = false);
    widget.controller.scheduleRefreshAfterUpload();
    if (widget.autoCloseOnSuccess && success > 0 && failed == 0) {
      Navigator.of(context).pop();
      return;
    }
    if (success > 0) {
      showAppSnack(
        context,
        failed == 0 ? '已上传 $success 个附件' : '上传完成：成功 $success 个，失败 $failed 个',
        isError: failed > 0 && success == 0,
      );
    }
  }

  Future<void> _uploadFromUrl() async {
    if (_urlUploading) return;
    if (_selectedPolicy.isEmpty ||
        !widget.controller.policies.any((p) => p.name == _selectedPolicy)) {
      setState(() => _urlError = '请先选择存储策略');
      return;
    }
    final url = _urlController.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      setState(() => _urlError = '请输入有效的 http/https 文件链接');
      return;
    }
    setState(() {
      _urlError = null;
      _urlUploading = true;
    });
    try {
      await widget.controller.uploadAttachmentFromUrl(
        url: url,
        filename: _urlNameController.text.trim().isEmpty
            ? null
            : _urlNameController.text.trim(),
        policyName: _selectedPolicy,
        groupName: _selectedGroup.isEmpty ? null : _selectedGroup,
      );
      if (!mounted) return;
      _urlController.clear();
      _urlNameController.clear();
      widget.controller.scheduleRefreshAfterUpload();
      showAppSnack(context, '远程文件已转存到附件库');
    } catch (e) {
      if (mounted) setState(() => _urlError = e.toString());
    } finally {
      if (mounted) setState(() => _urlUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available =
        media.size.height - media.viewInsets.bottom - media.padding.top - 24;
    final sheetHeight = media.size.height * 0.9 < available
        ? media.size.height * 0.9
        : available.clamp(300.0, double.infinity);
    final busy = _uploading || _urlUploading;
    final pending = _pendingCount;
    final hasFailed = _tasks.any((task) => task.state == _TaskState.failed);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.imageOnly ? '上传图片并插入' : '上传附件',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.imageOnly
                          ? '选择存储策略与分组，上传成功后会自动插入编辑器。'
                          : '选择存储策略与分组，支持相册、拍照、文件和远程 URL。',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  children: [
                    _buildTargetSelectors(context, enabled: !busy),
                    const SizedBox(height: 18),
                    Text(
                      '选择来源',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _SourceCard(
                            icon: Icons.photo_library_outlined,
                            label: '从相册',
                            enabled: !_uploading && !_urlUploading,
                            onTap: _pickGallery,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _SourceCard(
                            icon: Icons.photo_camera_outlined,
                            label: '拍照上传',
                            enabled: !_uploading && !_urlUploading,
                            onTap: _pickCamera,
                          ),
                        ),
                        if (!widget.imageOnly) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: _SourceCard(
                              icon: Icons.folder_open_outlined,
                              label: '选择文件',
                              enabled: !_uploading && !_urlUploading,
                              onTap: _pickFiles,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (_tasks.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Text(
                            '上传队列',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${_tasks.length} 个文件',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final task in _tasks)
                        _TaskTile(
                          task: task,
                          onRemove:
                              _uploading || task.state == _TaskState.uploading
                              ? null
                              : () => setState(() => _tasks.remove(task)),
                        ),
                    ],
                    if (!widget.imageOnly) ...[
                      const SizedBox(height: 20),
                      Text(
                        '从 URL 转存',
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _urlController,
                        enabled: !_urlUploading && !_uploading,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        onChanged: (_) {
                          if (_urlError != null) {
                            setState(() => _urlError = null);
                          }
                        },
                        decoration: InputDecoration(
                          labelText: '远程文件链接',
                          hintText: 'https://example.com/image.png',
                          prefixIcon: const Icon(Icons.link_rounded),
                          errorText: _urlError,
                          errorMaxLines: 3,
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _urlNameController,
                        enabled: !_urlUploading && !_uploading,
                        decoration: InputDecoration(
                          labelText: '保存名称（可选）',
                          hintText: '留空则由服务器或链接推断',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: m3eButton(
                          label: _urlUploading ? '正在转存…' : '转存远程文件',
                          icon: Icons.cloud_download_outlined,
                          style: M3EButtonStyle.tonal,
                          onPressed: busy ? null : _uploadFromUrl,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                      width: 0.5,
                    ),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: m3eButton(
                        label: '关闭',
                        style: M3EButtonStyle.outlined,
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: m3eButton(
                        label: _uploading
                            ? '上传中…'
                            : pending > 0
                            ? (hasFailed
                                  ? '重试上传 ($pending)'
                                  : '开始上传 ($pending)')
                            : _tasks.isEmpty
                            ? '开始上传'
                            : '完成',
                        icon: _uploading
                            ? Icons.hourglass_top_rounded
                            : pending > 0
                            ? Icons.cloud_upload_outlined
                            : Icons.check_rounded,
                        onPressed: busy
                            ? null
                            : pending > 0
                            ? (_selectedPolicy.isEmpty ? null : _startUploads)
                            : () => Navigator.of(context).pop(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTargetSelectors(BuildContext context, {required bool enabled}) {
    final controller = widget.controller;
    final colors = Theme.of(context).colorScheme;
    final policies = controller.policies;
    final groups = controller.groups;
    final policyValue = policies.any((p) => p.name == _selectedPolicy)
        ? _selectedPolicy
        : null;
    final groupValue =
        _selectedGroup.isEmpty ||
            groups.any((group) => group.name == _selectedGroup)
        ? _selectedGroup
        : '';
    return Column(
      children: [
        _SelectorBox(
          label: '存储策略',
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: policyValue,
              isExpanded: true,
              hint: Text(controller.metadataLoading ? '正在加载存储策略…' : '暂无可用存储策略'),
              items: [
                for (final policy in policies)
                  DropdownMenuItem(
                    value: policy.name,
                    child: Text(
                      policy.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: enabled && policies.isNotEmpty
                  ? (value) {
                      if (value != null) {
                        setState(() => _selectedPolicy = value);
                      }
                    }
                  : null,
            ),
          ),
        ),
        if (controller.policyError != null && policies.isEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  controller.policyError!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: colors.error),
                ),
              ),
              TextButton(
                onPressed: controller.retryMetadata,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('重试'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        _SelectorBox(
          label: '附件分组',
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: groupValue,
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('未分组')),
                for (final group in groups)
                  DropdownMenuItem(
                    value: group.name,
                    child: Text(
                      group.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: enabled
                  ? (value) {
                      if (value != null) setState(() => _selectedGroup = value);
                    }
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _SelectorBox extends StatelessWidget {
  const _SelectorBox({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 74,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SourceCard extends StatelessWidget {
  const _SourceCard({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: Column(
            children: [
              Icon(
                icon,
                size: 22,
                color: enabled
                    ? colors.primary
                    : colors.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: enabled
                      ? colors.onSurface
                      : colors.onSurface.withValues(alpha: 0.35),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.onRemove});

  final _UploadTask task;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isUploading = task.state == _TaskState.uploading;
    final isSuccess = task.state == _TaskState.success;
    final isFailed = task.state == _TaskState.failed;
    final statusColor = isFailed
        ? colors.error
        : isSuccess
        ? colors.primary
        : colors.onSurfaceVariant;
    final statusText = switch (task.state) {
      _TaskState.pending => '等待上传',
      _TaskState.uploading => '上传中 ${(task.progress * 100).round()}%',
      _TaskState.success => '已上传',
      _TaskState.failed => task.error ?? '上传失败',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(11, 9, 4, 9),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess
                ? Icons.check_circle_rounded
                : isFailed
                ? Icons.error_outline_rounded
                : isUploading
                ? Icons.cloud_upload_outlined
                : Icons.schedule_rounded,
            size: 20,
            color: isSuccess
                ? colors.primary
                : isFailed
                ? colors.error
                : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatFileSize(task.length)} · $statusText',
                  maxLines: isFailed ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: statusColor),
                ),
                if (isUploading) ...[
                  const SizedBox(height: 6),
                  AppLinearLoader(
                    value: task.progress > 0 ? task.progress : null,
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: '移除',
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            padding: EdgeInsets.zero,
            icon: Icon(
              Icons.close_rounded,
              size: 17,
              color: onRemove == null
                  ? colors.onSurface.withValues(alpha: 0.25)
                  : colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
