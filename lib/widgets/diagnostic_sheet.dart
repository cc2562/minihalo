import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/editor_bridge_controller.dart';
import '../models/halo_session.dart';
import '../services/halo_api_service.dart';

class DiagnosticSheet extends StatelessWidget {
  const DiagnosticSheet({
    super.key,
    required this.controller,
    required this.session,
    required this.postName,
  });

  final EditorBridgeController controller;
  final HaloSiteConfig session;
  final String postName;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final caps = controller.capabilities;
        final state = controller.activeState;
        final cs = Theme.of(context).colorScheme;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.94,
          builder: (sheetCtx, scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '编辑器实现路径诊断',
                        style: Theme.of(sheetCtx).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: '重新探测',
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: controller.reprobe,
                    ),
                    IconButton(
                      tooltip: '复制诊断 JSON',
                      icon: const Icon(Icons.copy_all_rounded),
                      onPressed: () => _copyReport(sheetCtx),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatusChip(
                      label: '命中层: ${caps.layer.badgeLabel}',
                      ok: controller.isReady,
                    ),
                    _StatusChip(label: 'L1 Tiptap', ok: caps.hasTiptap),
                    _StatusChip(
                      label: 'L2 ProseMirror',
                      ok: caps.hasProseMirrorView,
                    ),
                    _StatusChip(label: 'L3 DOM', ok: caps.hasToolbarDom),
                    _StatusChip(
                      label: session.authMode.label,
                      ok: true,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _SectionCard(
                  title: '最近指令与状态',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('当前光标节点: ${state.activeNodeName.isEmpty ? '-' : state.activeNodeName}'),
                      Text('标题级别: ${state.headingLevel > 0 ? 'H${state.headingLevel}' : '正文'}'),
                      Text('上次指令: ${state.lastCommandName.isEmpty ? '-' : state.lastCommandName} (${state.lastCommandLayer})'),
                      Text('指令往返耗时: ${state.lastCommandLatencyMs != null ? '${state.lastCommandLatencyMs} ms' : '-'}'),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          controller.triggerHaloNativeSave();
                          Navigator.pop(sheetCtx);
                        },
                        icon: const Icon(Icons.save_as_outlined, size: 18),
                        label: const Text('测试触发 Console 原生保存按钮'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title: '探测日志 (${caps.probeNotes.length})',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: caps.probeNotes.isEmpty
                        ? [const Text('暂无探测记录')]
                        : caps.probeNotes.map((n) => Text('• $n')).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title: '非基础/第三方插件节点 (${caps.customNodes.length})',
                  child: caps.customNodes.isEmpty
                      ? const Text('未发现非基础节点')
                      : Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: caps.customNodes
                              .map(
                                (n) => Chip(
                                  label: Text(n),
                                  backgroundColor: cs.tertiaryContainer,
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title:
                      '全部 Schema 节点 (${caps.schemaNodes.length}) & Marks (${caps.schemaMarks.length})',
                  child: Text(
                    'Nodes: ${caps.schemaNodes.join(', ')}\n\nMarks: ${caps.schemaMarks.join(', ')}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 10),
                _SectionCard(
                  title: 'Bridge 事件日志 (${controller.logs.length})',
                  child: controller.logs.isEmpty
                      ? const Text('暂无日志')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: controller.logs.take(30).map((e) {
                            final ts =
                                '${e.timestamp.hour.toString().padLeft(2, '0')}:'
                                '${e.timestamp.minute.toString().padLeft(2, '0')}:'
                                '${e.timestamp.second.toString().padLeft(2, '0')}';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                '[$ts][${e.level}] ${e.message}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontFamily: 'monospace',
                                  color: e.level == 'error'
                                      ? cs.error
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _copyReport(BuildContext context) async {
    final cookies = await HaloApiService.inspectCookies(session.siteUrl);
    final report = controller.buildDiagnosticReportJson(
      siteUrl: session.siteUrl,
      authMode: session.authMode.storageKey,
      postName: postName,
      cookieSummary:
          'names=${cookies.cookieNames}, xsrf=${cookies.hasXsrfToken}, session=${cookies.hasSessionCookie}',
    );
    await Clipboard.setData(ClipboardData(text: report));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已复制诊断 JSON 报告到剪贴板')),
      );
    }
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Chip(
      avatar: Icon(
        ok ? Icons.check_circle_rounded : Icons.cancel_outlined,
        size: 16,
        color: ok ? cs.primary : cs.outline,
      ),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
