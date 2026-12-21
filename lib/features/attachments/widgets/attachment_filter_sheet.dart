import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../widgets/segmented_list.dart';
import 'attachment_group_sheet.dart';

class AttachmentFilterSelection {
  const AttachmentFilterSelection({
    required this.policyName,
    required this.groupName,
    required this.ungroupedOnly,
    required this.type,
    required this.sort,
  });

  final String? policyName;
  final String? groupName;
  final bool ungroupedOnly;
  final AttachmentTypeFilter type;
  final AttachmentSort sort;
}

class AttachmentFilterSheet extends StatefulWidget {
  const AttachmentFilterSheet({super.key, required this.controller});

  final AttachmentController controller;

  @override
  State<AttachmentFilterSheet> createState() => _AttachmentFilterSheetState();
}

class _AttachmentFilterSheetState extends State<AttachmentFilterSheet> {
  String? _policyName;
  String? _groupName;
  bool _ungroupedOnly = false;
  AttachmentTypeFilter _type = AttachmentTypeFilter.all;
  AttachmentSort _sort = AttachmentSort.newest;

  @override
  void initState() {
    super.initState();
    final query = widget.controller.query;
    _policyName = query.policyName;
    _groupName = query.groupName;
    _ungroupedOnly = query.ungroupedOnly;
    _type = query.type;
    _sort = query.sort;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = widget.controller;
      if ((controller.policies.isEmpty || controller.groups.isEmpty) &&
          !controller.metadataLoading) {
        controller.loadMetadata();
      }
    });
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_policyName != null &&
        !widget.controller.policies.any((p) => p.name == _policyName)) {
      _policyName = null;
    }
    if (_groupName != null &&
        !widget.controller.groups.any((g) => g.name == _groupName)) {
      _groupName = null;
    }
  }

  void _reset() {
    setState(() {
      _policyName = null;
      _groupName = null;
      _ungroupedOnly = false;
      _type = AttachmentTypeFilter.all;
      _sort = AttachmentSort.newest;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      AttachmentFilterSelection(
        policyName: _policyName,
        groupName: _groupName,
        ungroupedOnly: _ungroupedOnly,
        type: _type,
        sort: _sort,
      ),
    );
  }

  Future<void> _manageGroups() async {
    await showAttachmentGroupSheet(context, controller: widget.controller);
    if (!mounted) return;
    setState(() {
      if (_groupName != null &&
          !widget.controller.groups.any((g) => g.name == _groupName)) {
        _groupName = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.82;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final colors = Theme.of(context).colorScheme;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '筛选附件',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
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
                        const _SectionTitle(title: '存储策略'),
                        const SizedBox(height: 8),
                        if (controller.policyError != null &&
                            controller.policies.isEmpty)
                          _InlineRetry(
                            message: controller.policyError!,
                            onRetry: controller.retryMetadata,
                          )
                        else if (controller.policies.isEmpty)
                          Text(
                            controller.metadataLoading
                                ? '正在加载存储策略…'
                                : '站点暂无存储策略',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.onSurfaceVariant,
                            ),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('全部策略'),
                                selected: _policyName == null,
                                showCheckmark: false,
                                onSelected: (_) =>
                                    setState(() => _policyName = null),
                              ),
                              for (final policy in controller.policies)
                                ChoiceChip(
                                  label: Text(policy.displayName),
                                  selected: _policyName == policy.name,
                                  showCheckmark: false,
                                  onSelected: (_) => setState(() {
                                    _policyName = _policyName == policy.name
                                        ? null
                                        : policy.name;
                                  }),
                                ),
                            ],
                          ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            const Expanded(child: _SectionTitle(title: '附件分组')),
                            TextButton.icon(
                              onPressed: _manageGroups,
                              icon: const Icon(
                                Icons.settings_outlined,
                                size: 16,
                              ),
                              label: const Text('管理分组'),
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (controller.groupError != null &&
                            controller.groups.isEmpty)
                          _InlineRetry(
                            message: controller.groupError!,
                            onRetry: controller.retryMetadata,
                          )
                        else if (controller.groups.isEmpty &&
                            controller.metadataLoading)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '正在加载附件分组…',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              label: const Text('全部分组'),
                              selected: _groupName == null && !_ungroupedOnly,
                              showCheckmark: false,
                              onSelected: (_) => setState(() {
                                _groupName = null;
                                _ungroupedOnly = false;
                              }),
                            ),
                            ChoiceChip(
                              label: const Text('未分组'),
                              selected: _ungroupedOnly,
                              showCheckmark: false,
                              onSelected: (_) => setState(() {
                                _groupName = null;
                                _ungroupedOnly = true;
                              }),
                            ),
                            for (final group in controller.groups)
                              ChoiceChip(
                                label: Text(group.displayName),
                                selected: _groupName == group.name,
                                showCheckmark: false,
                                onSelected: (_) => setState(() {
                                  _groupName = _groupName == group.name
                                      ? null
                                      : group.name;
                                  _ungroupedOnly = false;
                                }),
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const _SectionTitle(title: '文件类型'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final type in AttachmentTypeFilter.values)
                              ChoiceChip(
                                label: Text(type.label),
                                selected: _type == type,
                                showCheckmark: false,
                                onSelected: (_) => setState(() => _type = type),
                              ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        const _SectionTitle(title: '排序方式'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final sort in AttachmentSort.values)
                              ChoiceChip(
                                label: Text(sort.label),
                                selected: _sort == sort,
                                showCheckmark: false,
                                onSelected: (_) => setState(() => _sort = sort),
                              ),
                          ],
                        ),
                        if (_policyName != null ||
                            _groupName != null ||
                            _type == AttachmentTypeFilter.other ||
                            (_sort != AttachmentSort.newest &&
                                _sort != AttachmentSort.oldest))
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Text(
                              '按存储策略、具体分组、其他类型或名称/大小排序时，会完整读取附件结果后在本地筛选分页。',
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.45,
                                color: colors.onSurfaceVariant,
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall
          ?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _InlineRetry extends StatelessWidget {
  const _InlineRetry({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: colors.error),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}
