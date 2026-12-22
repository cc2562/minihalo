import 'package:material_ui/material_ui.dart';

import '../../../controllers/attachment_controller.dart';
import '../../../models/halo_attachment.dart';
import '../../../models/halo_session.dart';
import '../../../services/halo_api.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/segmented_list.dart';
import '../../../widgets/state_views.dart';
import 'attachment_filter_sheet.dart';
import 'attachment_grid_tile.dart';

Future<List<HaloAttachment>?> showAttachmentPickerSheet(
  BuildContext context, {
  required HaloApi api,
  required HaloSession session,
  bool multiSelect = true,
  String? accepts = 'image/*',
  String title = '选择附件',
}) {
  return showModalBottomSheet<List<HaloAttachment>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => AttachmentPickerSheet(
      api: api,
      session: session,
      multiSelect: multiSelect,
      accepts: accepts,
      title: title,
    ),
  );
}

AttachmentTypeFilter attachmentTypeForAccepts(String? accepts) {
  final value = accepts?.trim().toLowerCase() ?? '';
  if (value.startsWith('image/')) return AttachmentTypeFilter.image;
  if (value.startsWith('video/')) return AttachmentTypeFilter.video;
  if (value.startsWith('audio/')) return AttachmentTypeFilter.audio;
  return AttachmentTypeFilter.all;
}

class AttachmentPickerSheet extends StatefulWidget {
  const AttachmentPickerSheet({
    super.key,
    required this.api,
    required this.session,
    this.multiSelect = true,
    this.accepts = 'image/*',
    this.title = '选择附件',
  });

  final HaloApi api;
  final HaloSession session;
  final bool multiSelect;
  final String? accepts;
  final String title;

  @override
  State<AttachmentPickerSheet> createState() => _AttachmentPickerSheetState();
}

class _AttachmentPickerSheetState extends State<AttachmentPickerSheet> {
  late final AttachmentController _controller;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _selected = <String>{};

  @override
  void initState() {
    super.initState();
    _controller = AttachmentController(
      api: widget.api,
      type: attachmentTypeForAccepts(widget.accepts),
    );
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.ensureLoaded();
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 280) {
      _controller.loadMore();
    }
  }

  Future<void> _openFilter() async {
    final selection = await showModalBottomSheet<AttachmentFilterSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AttachmentFilterSheet(controller: _controller),
    );
    if (selection == null || !mounted) return;
    _controller.applyAdvancedFilters(
      policyName: selection.policyName,
      groupName: selection.groupName,
      ungroupedOnly: selection.ungroupedOnly,
      type: selection.type,
      sort: selection.sort,
    );
  }

  void _handleTap(HaloAttachment attachment) {
    if (!widget.multiSelect) {
      Navigator.of(context).pop(<HaloAttachment>[attachment]);
      return;
    }
    setState(() {
      if (!_selected.add(attachment.name)) {
        _selected.remove(attachment.name);
      }
    });
  }

  List<HaloAttachment> _selectedAttachments() {
    return _controller.attachments
        .where((item) => _selected.contains(item.name))
        .toList(growable: false);
  }

  void _confirm() {
    final items = _selectedAttachments();
    if (items.isEmpty) {
      showAppSnack(context, '请先选择至少一个附件', isError: true);
      return;
    }
    Navigator.of(context).pop(items);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: FractionallySizedBox(
        heightFactor: 0.86,
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final colors = Theme.of(context).colorScheme;
              final attachments = _controller.attachments;
              final query = _controller.query;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 12, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                widget.multiSelect
                                    ? '可多选，已选择 ${_selected.length} 项'
                                    : '点击附件即可插入',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭选择器',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _searchController,
                            builder: (context, value, _) {
                              return TextField(
                                controller: _searchController,
                                textInputAction: TextInputAction.search,
                                onChanged: _controller.setKeyword,
                                onSubmitted: _controller.submitKeyword,
                                decoration: InputDecoration(
                                  hintText: '搜索文件名或显示名',
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: value.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: '清空搜索',
                                          onPressed: () {
                                            _searchController.clear();
                                            _controller.clearKeyword();
                                          },
                                          icon: const Icon(
                                            Icons.close_rounded,
                                          ),
                                        ),
                                  filled: true,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(15),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: '筛选附件',
                          onPressed: _openFilter,
                          icon: Badge(
                            isLabelVisible: query.enabledFilterCount > 0,
                            label: Text('${query.enabledFilterCount}'),
                            child: const Icon(Icons.tune_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_controller.refreshing) const AppLinearLoader(),
                  Expanded(
                    child: _buildBody(context, attachments),
                  ),
                  if (widget.multiSelect)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _selected.isEmpty
                                  ? '未选择附件'
                                  : '已选择 ${_selected.length} 项',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          m3eButton(
                            label: _selected.isEmpty
                                ? '请选择附件'
                                : '使用已选 ${_selected.length} 项',
                            icon: Icons.check_rounded,
                            onPressed: _selected.isEmpty ? null : _confirm,
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, List<HaloAttachment> attachments) {
    if (_controller.loading && attachments.isEmpty) {
      return const AppLoadingView(message: '正在加载附件库…');
    }
    if (_controller.error != null && attachments.isEmpty) {
      return AppErrorView(
        message: _controller.error!,
        onRetry: _controller.refresh,
        compact: true,
      );
    }
    if (attachments.isEmpty) {
      return AppEmptyView(
        icon: Icons.photo_library_outlined,
        title: '没有可选择的附件',
        message: _controller.query.enabledFilterCount > 0 || _controller.query.keyword.isNotEmpty
            ? '没有符合当前搜索或筛选条件的附件。'
            : '附件库还在等你放点素材进来，先在“附件”Tab 上传图片吧。',
      );
    }
    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      physics: const AlwaysScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: MediaQuery.sizeOf(context).width >= 560 ? 4 : 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.82,
      ),
      itemCount: attachments.length + (_controller.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == attachments.length) {
          return Center(
            child: _controller.loadingMore
                ? const AppInlineLoader(size: 20)
                : TextButton(
                    onPressed: _controller.loadMore,
                    child: const Text('加载更多'),
                  ),
          );
        }
        final attachment = attachments[index];
        final selected = _selected.contains(attachment.name);
        return Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _handleTap(attachment),
            child: AttachmentGridTile(
              attachment: attachment,
              session: widget.session,
              selected: selected,
            ),
          ),
        );
      },
    );
  }
}
