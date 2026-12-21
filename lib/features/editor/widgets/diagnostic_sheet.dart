import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/editor_bridge_controller.dart';
import '../../../models/halo_session.dart';
import '../../../services/halo_api_service.dart';
import '../../../widgets/app_feedback.dart';

class DiagnosticSheet extends StatefulWidget {
  const DiagnosticSheet({
    super.key,
    required this.controller,
    required this.session,
    required this.postName,
  });

  final EditorBridgeController controller;
  final HaloSession session;
  final String postName;

  @override
  State<DiagnosticSheet> createState() => _DiagnosticSheetState();
}

class _DiagnosticSheetState extends State<DiagnosticSheet> {
  String? _cookieSummary;

  @override
  void initState() {
    super.initState();
    _readCookies();
  }

  Future<void> _readCookies() async {
    final status = await HaloApiService.inspectCookies(widget.session.siteUrl);
    if (!mounted) return;
    setState(() {
      _cookieSummary =
          '${status.cookieNames.join(', ')} '
          '(xsrf=${status.hasXsrfToken}, session=${status.hasSessionCookie})';
    });
  }

  Future<void> _copyReport() async {
    final report = widget.controller.buildDiagnosticReportJson(
      siteUrl: widget.session.siteUrl,
      authMode: 'WebView Cookie',
      postName: widget.postName,
      cookieSummary: _cookieSummary,
    );
    await Clipboard.setData(ClipboardData(text: report));
    if (mounted) showAppSnack(context, '诊断 JSON 已复制');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final capabilities = controller.capabilities;
        final state = controller.activeState;
        final colors = Theme.of(context).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.76,
          minChildSize: 0.42,
          maxChildSize: 0.95,
          builder: (sheetContext, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '编辑器诊断',
                        style: Theme.of(sheetContext).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: '重新探测',
                      onPressed: controller.reprobe,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    IconButton(
                      tooltip: '复制诊断 JSON',
                      onPressed: _copyReport,
                      icon: const Icon(Icons.copy_all_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _DiagnosticChip(
                      label: '命中层：${capabilities.layer.badgeLabel}',
                      ok: controller.isReady,
                    ),
                    _DiagnosticChip(
                      label: 'L1 Tiptap',
                      ok: capabilities.hasTiptap,
                    ),
                    _DiagnosticChip(
                      label: 'L2 ProseMirror',
                      ok: capabilities.hasProseMirrorView,
                    ),
                    _DiagnosticChip(
                      label: 'L3 DOM',
                      ok: capabilities.hasToolbarDom,
                    ),
                    _DiagnosticChip(label: 'WebView 会话', ok: true),
                    _DiagnosticChip(label: '深色画布', ok: controller.isDark),
                  ],
                ),
                if (controller.lastError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      controller.lastError!,
                      style: TextStyle(
                        color: colors.onErrorContainer,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _InfoCard(
                  title: '当前上下文',
                  lines: [
                    '文章标识：${widget.postName}',
                    '当前地址：${controller.currentUrl ?? '-'}',
                    'Cookie：${_cookieSummary ?? '读取中…'}',
                    '探测层：${capabilities.layer.badgeLabel}',
                    '命令延迟：${state.lastCommandLatencyMs ?? '-'} ms',
                    '最近命令：${state.lastCommandName.isEmpty ? '-' : state.lastCommandName} '
                        '(${state.lastCommandLayer.isEmpty ? '-' : state.lastCommandLayer})',
                    '内容版本：${state.changeRevision} · '
                        '${state.isDirty ? '未保存' : '已干净'}',
                    '选区：${state.selectionLength} 字符 · '
                        '段落：${state.headingLevel == 0 ? '正文' : 'H${state.headingLevel}'}'
                        ' · 对齐：${state.textAlign}',
                    '格式：粗体=${state.bold} 斜体=${state.italic} '
                        '下划线=${state.underline} 删除线=${state.strike} '
                        '高亮=${state.highlight} 链接=${state.linkHref}',
                  ],
                ),
                const SizedBox(height: 10),
                _InfoCard(
                  title: '桥接能力',
                  lines: [
                    'Schema 节点：${capabilities.schemaNodes.length}',
                    'Schema 标记：${capabilities.schemaMarks.join(', ')}',
                    '自定义/插件节点：${capabilities.customNodes.length}',
                    '工具项：${capabilities.toolbarItems.length}',
                    '扩展：${capabilities.extensionNames.take(24).join(', ')}',
                  ],
                ),
                const SizedBox(height: 10),
                _ExpandableLines(
                  title: '扩展节点清单（${capabilities.customNodes.length}）',
                  lines: capabilities.customNodes,
                ),
                _ExpandableLines(
                  title: '工具项（${capabilities.toolbarItems.length}）',
                  lines: [
                    for (final item in capabilities.toolbarItems)
                      '${item.label} · ${item.source}'
                          '${item.nodeName != null ? ' · ${item.nodeName}' : ''}'
                          '${item.isCustom ? ' · 插件' : ''}',
                  ],
                ),
                _ExpandableLines(
                  title: '探测说明（${capabilities.probeNotes.length}）',
                  lines: capabilities.probeNotes,
                ),
                _ExpandableLines(
                  title: '桥接日志（最近 35 条）',
                  lines: [
                    for (final entry in controller.logs.take(35))
                      '[${entry.timestamp.toIso8601String()}] '
                          '[${entry.level}] ${entry.message}',
                  ],
                ),
                if (controller.logs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '暂无桥接日志。',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }
}

class _DiagnosticChip extends StatelessWidget {
  const _DiagnosticChip({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: ok ? colors.primaryContainer : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: ok ? colors.onPrimaryContainer : colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 6),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                line,
                style: TextStyle(
                  fontSize: 11.8,
                  height: 1.4,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExpandableLines extends StatelessWidget {
  const _ExpandableLines({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    if (lines.isEmpty) return const SizedBox.shrink();
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: SelectableText(
                line,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.4,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
