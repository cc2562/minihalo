import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';

import '../models/editor_bridge_models.dart';

class EditorSnapshot {
  const EditorSnapshot({
    required this.html,
    required this.rawType,
    required this.changeRevision,
  });

  final String html;
  final String rawType;
  final int changeRevision;
}

class EditorBridgeController extends ChangeNotifier {
  InAppWebViewController? _webViewController;

  bool isReady = false;
  bool isStripped = true;
  bool isDark = false;
  double loadProgress = 0;
  String? currentUrl;
  String? lastError;

  EditorCapabilities capabilities = const EditorCapabilities();
  EditorActiveState activeState = const EditorActiveState();
  List<BubbleMenuAction> bubbleActions = const [];
  String bubbleMenuContext = '';
  String _lastBubbleSignature = '';
  final List<BridgeLogEntry> logs = [];

  static const int _maxLogs = 120;

  void attach(InAppWebViewController controller) {
    _webViewController = controller;
    controller.addJavaScriptHandler(
      handlerName: 'haloBridge',
      callback: (args) {
        if (args.isEmpty) return;
        final raw = args.first;
        if (raw is Map) {
          _handleMessage(Map<String, dynamic>.from(raw));
        }
      },
    );
  }

  void updateProgress(int progress) {
    loadProgress = progress / 100.0;
    notifyListeners();
  }

  void updateCurrentUrl(String? url) {
    currentUrl = url;
    notifyListeners();
  }

  void recordError(String message) {
    lastError = message;
    _appendLog('error', message);
    notifyListeners();
  }

  void clearError() {
    lastError = null;
    notifyListeners();
  }

  void _handleMessage(Map<String, dynamic> message) {
    final type = message['type']?.toString() ?? '';
    final rawData = message['data'];
    final data = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const <String, dynamic>{};

    switch (type) {
      case 'ready':
        isReady = true;
        lastError = null;
        capabilities = EditorCapabilities.fromJson(data);
        _appendLog(
          'info',
          'Bridge 就绪: ${capabilities.layer.badgeLabel} | '
              '节点=${capabilities.schemaNodes.length} | '
              '自定义/插件节点=${capabilities.customNodes.length}',
        );
        notifyListeners();
        break;
      case 'stateChanged':
        activeState = EditorActiveState.fromJson(
          data,
          previousLatencyMs: activeState.lastCommandLatencyMs,
          previousCommandName: activeState.lastCommandName,
          previousCommandLayer: activeState.lastCommandLayer,
        );
        notifyListeners();
        break;
      case 'status':
        isReady = data['ready'] == true;
        notifyListeners();
        break;
      case 'bubbleMenu':
        final rawActions = data['actions'];
        final actions = rawActions is List
            ? rawActions
                  .whereType<Map>()
                  .map(
                    (e) =>
                        BubbleMenuAction.fromJson(Map<String, dynamic>.from(e)),
                  )
                  .where((a) => a.id.isNotEmpty && a.label.isNotEmpty)
                  .toList(growable: false)
            : const <BubbleMenuAction>[];
        final contextLabel = data['context']?.toString() ?? '';
        final sig =
            '$contextLabel::${actions.map((a) => a.signature).join(',')}';
        if (sig != _lastBubbleSignature) {
          _lastBubbleSignature = sig;
          bubbleActions = actions;
          bubbleMenuContext = contextLabel;
          notifyListeners();
        }
        break;
      case 'log':
        _appendLog(
          data['level']?.toString() ?? 'info',
          data['message']?.toString() ?? '',
        );
        notifyListeners();
        break;
      default:
        break;
    }
  }

  void _appendLog(String level, String message) {
    logs.insert(
      0,
      BridgeLogEntry(timestamp: DateTime.now(), level: level, message: message),
    );
    if (logs.length > _maxLogs) {
      logs.removeRange(_maxLogs, logs.length);
    }
  }

  Future<Map<String, dynamic>?> exec(
    String command, [
    Map<String, dynamic>? payload,
  ]) async {
    final controller = _webViewController;
    if (controller == null) return null;
    final encodedPayload = jsonEncode(payload ?? const <String, dynamic>{});
    final encodedCmd = jsonEncode(command);
    try {
      final result = await controller.evaluateJavascript(
        source:
            'window.haloEditorBridge && window.haloEditorBridge.exec($encodedCmd, $encodedPayload);',
      );
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }
      return null;
    } catch (e) {
      _appendLog('error', '执行命令 $command 失败: $e');
      notifyListeners();
      return null;
    }
  }

  Future<void> toggleHeading(int level) => exec('heading', {'level': level});
  Future<void> toggleBlockquote() => exec('blockquote');
  Future<void> toggleBold() => exec('bold');
  Future<void> toggleItalic() => exec('italic');
  Future<void> toggleStrike() => exec('strike');
  Future<void> toggleUnderline() => exec('underline');
  Future<void> toggleCode() => exec('code');
  Future<void> toggleBulletList() => exec('bulletList');
  Future<void> toggleOrderedList() => exec('orderedList');
  Future<void> toggleTaskList() => exec('taskList');
  Future<void> toggleCodeBlock() => exec('codeBlock');
  Future<void> insertHorizontalRule() => exec('horizontalRule');
  Future<Map<String, dynamic>?> insertImage() => exec('insertImage');
  Future<Map<String, dynamic>?> insertMedia(
    List<Map<String, dynamic>> items, {
    String mode = 'single',
  }) => exec('insertMedia', {'items': items, 'mode': mode});
  Future<Map<String, dynamic>?> setContent(String html) =>
      exec('setContent', {'html': html});
  Future<Map<String, dynamic>?> insertSlash() => exec('slash');
  Future<void> undo() => exec('undo');
  Future<void> redo() => exec('redo');
  Future<void> focus() => exec('focus');
  Future<void> blur() => exec('blur');
  Future<void> triggerHaloNativeSave() => exec('triggerSave');
  Future<Map<String, dynamic>?> openPostSettings() => exec('openSettings');
  Future<Map<String, dynamic>?> setTitle(String title) =>
      exec('setTitle', {'title': title});

  Future<void> toggleHighlight() => exec('highlight');
  Future<void> toggleSubscript() => exec('subscript');
  Future<void> toggleSuperscript() => exec('superscript');
  Future<void> setTextAlign(String align) => exec('align', {'align': align});
  Future<void> clearFormatting() => exec('clearFormatting');

  Future<Map<String, dynamic>?> setLink({
    required String text,
    required String href,
  }) {
    return exec('setLink', {'text': text, 'href': href});
  }

  Future<Map<String, dynamic>?> unsetLink() => exec('unsetLink');

  Future<void> applyTheme({required bool dark}) async {
    final changed = isDark != dark;
    isDark = dark;
    if (changed) notifyListeners();
    final controller = _webViewController;
    if (controller == null) return;
    try {
      await controller.evaluateJavascript(
        source:
            'window.haloEditorBridge && window.haloEditorBridge.setDark(${dark ? 'true' : 'false'});',
      );
    } catch (e) {
      _appendLog('warn', '同步编辑器主题失败: $e');
    }
  }

  Future<void> reload() async {
    final controller = _webViewController;
    if (controller == null) return;
    isReady = false;
    lastError = null;
    loadProgress = 0;
    notifyListeners();
    await controller.reload();
  }

  /// Reloads the Halo editor page and waits until the bridge reports ready
  /// again, so metadata changed through native APIs is fetched fresh.
  Future<bool> reloadAndWait({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final controller = _webViewController;
    if (controller == null) return false;
    isReady = false;
    lastError = null;
    loadProgress = 0;
    notifyListeners();
    final completer = Completer<bool>();
    void handleState() {
      if (isReady && !completer.isCompleted) {
        completer.complete(true);
      }
    }

    addListener(handleState);
    try {
      await controller.reload();
      return await completer.future.timeout(
        timeout,
        onTimeout: () => false,
      );
    } catch (e) {
      _appendLog('error', '重新加载编辑器失败: $e');
      return false;
    } finally {
      removeListener(handleState);
    }
  }

  Future<void> insertPluginNode(String nodeName) =>
      exec('insertNode', {'nodeName': nodeName});

  Future<void> triggerDomItem(String itemId) =>
      exec('triggerDomItem', {'id': itemId});

  Future<void> triggerBubbleAction(String itemId) =>
      exec('triggerBubbleItem', {'id': itemId});

  Future<void> toggleStrippedMode() async {
    isStripped = !isStripped;
    notifyListeners();
    final controller = _webViewController;
    if (controller == null) return;
    await controller.evaluateJavascript(
      source:
          'window.haloEditorBridge && window.haloEditorBridge.setStripped($isStripped);',
    );
  }

  Future<void> applyStrippedPreference(bool stripped) async {
    if (isStripped == stripped) return;
    await toggleStrippedMode();
  }

  Future<void> reprobe() async {
    final controller = _webViewController;
    if (controller == null) return;
    _appendLog('info', '手动触发重新探测…');
    notifyListeners();
    await controller.evaluateJavascript(
      source: 'window.haloEditorBridge && window.haloEditorBridge.probe();',
    );
  }

  Future<void> markClean() async {
    final controller = _webViewController;
    if (controller == null) return;
    await controller.evaluateJavascript(
      source: 'window.haloEditorBridge && window.haloEditorBridge.markClean();',
    );
    activeState = activeState.copyWith(isDirty: false);
    notifyListeners();
  }

  Future<int?> currentChangeRevision() async {
    final controller = _webViewController;
    if (controller == null) return null;
    try {
      final result = await controller.evaluateJavascript(
        source: 'window.haloEditorBridge ? window.haloEditorBridge.getState().changeRevision : null;',
      );
      if (result is num) return result.toInt();
      if (result is String) return int.tryParse(result);
    } catch (e) {
      _appendLog('warn', '读取内容变更版本失败: $e');
    }
    return null;
  }

  Future<bool?> currentIsDirty() async {
    final controller = _webViewController;
    if (controller == null) return null;
    try {
      final result = await controller.evaluateJavascript(
        source: 'window.haloEditorBridge ? !!window.haloEditorBridge.getState().isDirty : null;',
      );
      if (result is bool) return result;
    } catch (e) {
      _appendLog('warn', '读取未保存状态失败: $e');
    }
    return null;
  }

  Future<EditorSnapshot?> captureSnapshot() async {
    final controller = _webViewController;
    if (controller == null) return null;
    try {
      final res = await controller.evaluateJavascript(
        source: 'window.haloEditorBridge ? window.haloEditorBridge.getSnapshot() : null;',
      );
      if (res is Map) {
        final map = Map<String, dynamic>.from(res);
        final html = map['html']?.toString();
        if (html == null) return null;
        final rawRevision = map['changeRevision'] ?? map['revision'];
        return EditorSnapshot(
          html: html,
          rawType: map['rawType']?.toString() ?? 'HTML',
          changeRevision: rawRevision is num
              ? rawRevision.toInt()
              : int.tryParse(rawRevision?.toString() ?? '') ?? 0,
        );
      }
      return null;
    } catch (e) {
      _appendLog('error', '读取正文快照失败: $e');
      notifyListeners();
      return null;
    }
  }

  Future<String?> getSnapshotHtml() async {
    return (await captureSnapshot())?.html;
  }

  String buildDiagnosticReportJson({
    required String siteUrl,
    required String authMode,
    required String postName,
    String? cookieSummary,
  }) {
    final map = {
      'timestamp': DateTime.now().toIso8601String(),
      'siteUrl': siteUrl,
      'authMode': authMode,
      'postName': postName,
      'currentUrl': currentUrl,
      'cookieSummary': cookieSummary,
      'bridgeReady': isReady,
      'strippedMode': isStripped,
      'darkMode': isDark,
      'capabilities': {
        'layer': capabilities.layer.badgeLabel,
        'hasTiptap': capabilities.hasTiptap,
        'hasProseMirrorView': capabilities.hasProseMirrorView,
        'hasToolbarDom': capabilities.hasToolbarDom,
        'hasToolboxDom': capabilities.hasToolboxDom,
        'schemaNodes': capabilities.schemaNodes,
        'customNodes': capabilities.customNodes,
        'schemaMarks': capabilities.schemaMarks,
        'toolbarItemCount': capabilities.toolbarItems.length,
        'probeNotes': capabilities.probeNotes,
      },
      'activeState': {
        'headingLevel': activeState.headingLevel,
        'activeNodeName': activeState.activeNodeName,
        'highlight': activeState.highlight,
        'linkHref': activeState.linkHref,
        'textAlign': activeState.textAlign,
        'isDirty': activeState.isDirty,
        'changeRevision': activeState.changeRevision,
        'lastCommandName': activeState.lastCommandName,
        'lastCommandLayer': activeState.lastCommandLayer,
        'lastCommandLatencyMs': activeState.lastCommandLatencyMs,
      },
      'recentLogs': logs
          .take(25)
          .map(
            (e) =>
                '[${e.timestamp.toIso8601String()}][${e.level}] ${e.message}',
          )
          .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(map);
  }
}
