import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/editor_bridge_controller.dart';
import '../models/halo_post.dart';
import '../models/halo_session.dart';
import '../services/halo_api_service.dart';
import '../widgets/diagnostic_sheet.dart';
import '../widgets/editor_toolbar.dart';

class EditorPrototypeScreen extends StatefulWidget {
  const EditorPrototypeScreen({
    super.key,
    required this.session,
    required this.post,
    required this.api,
  });

  final HaloSiteConfig session;
  final HaloPostSummary post;
  final HaloApiService api;

  @override
  State<EditorPrototypeScreen> createState() => _EditorPrototypeScreenState();
}

class _EditorPrototypeScreenState extends State<EditorPrototypeScreen> {
  final EditorBridgeController _bridge = EditorBridgeController();

  bool _assetsLoaded = false;
  bool _savingDraft = false;
  String _bridgeJs = '';
  String _mobileCss = '';

  @override
  void initState() {
    super.initState();
    _loadInjectedAssets();
  }

  Future<void> _loadInjectedAssets() async {
    final results = await Future.wait([
      rootBundle.loadString('assets/js/halo_editor_bridge.js'),
      rootBundle.loadString('assets/css/halo_editor_mobile.css'),
    ]);
    if (!mounted) return;
    setState(() {
      _bridgeJs = results[0];
      _mobileCss = results[1];
      _assetsLoaded = true;
    });
  }

  @override
  void dispose() {
    _bridge.dispose();
    super.dispose();
  }

  String _buildPatInterceptorJs(String pat) {
    final encodedPat = jsonEncode('Bearer $pat');
    return '''
(function () {
  if (window.__MINIHALO_PAT_PATCHED__) return;
  window.__MINIHALO_PAT_PATCHED__ = true;
  var authHeader = $encodedPat;
  var origFetch = window.fetch;
  if (typeof origFetch === 'function') {
    window.fetch = function (input, init) {
      try {
        var urlStr = typeof input === 'string' ? input : (input && input.url) || '';
        if (urlStr.startsWith('/apis/') || urlStr.startsWith(location.origin + '/apis/')) {
          init = init ? Object.assign({}, init) : {};
          var headers = new Headers(init.headers || (input && input.headers) || undefined);
          if (!headers.has('Authorization')) {
            headers.set('Authorization', authHeader);
          }
          init.headers = headers;
        }
      } catch (e) {}
      return origFetch.call(this, input, init);
    };
  }
  var origOpen = XMLHttpRequest.prototype.open;
  var origSend = XMLHttpRequest.prototype.send;
  XMLHttpRequest.prototype.open = function (method, url) {
    this.__minihaloUrl = String(url || '');
    return origOpen.apply(this, arguments);
  };
  XMLHttpRequest.prototype.send = function () {
    try {
      if (this.__minihaloUrl &&
          (this.__minihaloUrl.startsWith('/apis/') ||
           this.__minihaloUrl.startsWith(location.origin + '/apis/'))) {
        this.setRequestHeader('Authorization', authHeader);
      }
    } catch (e) {}
    return origSend.apply(this, arguments);
  };
})();
''';
  }

  UnmodifiableListView<UserScript> _buildUserScripts() {
    final scripts = <UserScript>[];
    if (widget.session.authMode == HaloAuthMode.pat &&
        (widget.session.pat?.isNotEmpty == true)) {
      scripts.add(
        UserScript(
          source: _buildPatInterceptorJs(widget.session.pat!),
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: true,
        ),
      );
    }
    scripts.add(
      UserScript(
        source:
            'if (document.documentElement) { document.documentElement.classList.add("minihalo-stripped"); }',
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      ),
    );
    return UnmodifiableListView(scripts);
  }

  Future<void> _injectMobileCssAndBridge(
    InAppWebViewController controller,
  ) async {
    final encodedCss = jsonEncode(_mobileCss);
    await controller.evaluateJavascript(
      source: '''
(function () {
  var styleId = 'minihalo-mobile-css';
  if (!document.getElementById(styleId)) {
    var st = document.createElement('style');
    st.id = styleId;
    st.textContent = $encodedCss;
    (document.head || document.documentElement).appendChild(st);
  }
  if (${_bridge.isStripped}) {
    document.documentElement.classList.add('minihalo-stripped');
  }
})();
''',
    );
    await controller.evaluateJavascript(source: _bridgeJs);
    await controller.evaluateJavascript(
      source: 'window.haloEditorBridge && window.haloEditorBridge.probe();',
    );
  }

  Future<void> _saveDraftViaRestApi() async {
    if (_savingDraft) return;
    setState(() => _savingDraft = true);
    try {
      final html = await _bridge.getSnapshotHtml();
      if (html == null || html.isEmpty) {
        throw const HaloApiException('未能从 WebView 读取到正文内容，请确认编辑器已就绪。');
      }
      final saved = await widget.api.saveDraftContent(
        postName: widget.post.name,
        htmlContent: html,
      );
      await _bridge.markClean();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '草稿已回写 Halo（${html.length} 字符，快照: ${saved.snapshotName ?? '已更新'}）',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存草稿失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _savingDraft = false);
    }
  }

  Future<void> _openPostSettings() async {
    final res = await _bridge.openPostSettings();
    final ok = res?['ok'] == true;
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('未找到 Halo 文章设置按钮，可打开诊断面板查看日志或切换原样网页确认。'),
        ),
      );
    }
  }

  void _openDiagnostics() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DiagnosticSheet(
        controller: _bridge,
        session: widget.session,
        postName: widget.post.name,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editorUrl =
        '${widget.session.siteUrl}/console/posts/editor?name=${Uri.encodeComponent(widget.post.name)}';

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        titleSpacing: 0,
        title: ListenableBuilder(
          listenable: _bridge,
          builder: (_, _) {
            final layer = _bridge.capabilities.layer;
            final latency = _bridge.activeState.lastCommandLatencyMs;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.post.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15),
                ),
                Row(
                  children: [
                    Text(
                      _bridge.isReady ? layer.badgeLabel : '探测编辑器中…',
                      style: TextStyle(
                        fontSize: 11,
                        color: _bridge.isReady
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (latency != null)
                      Text(
                        ' · ${latency}ms',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    if (_bridge.activeState.isDirty)
                      Text(
                        ' · 未保存',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
        actions: [
          ListenableBuilder(
            listenable: _bridge,
            builder: (_, _) => IconButton(
              tooltip: _bridge.isStripped ? '切换原样网页' : '切换去壳模式',
              icon: Icon(
                _bridge.isStripped
                    ? Icons.smartphone_rounded
                    : Icons.web_rounded,
              ),
              onPressed: _bridge.toggleStrippedMode,
            ),
          ),
          IconButton(
            tooltip: '文章设置',
            icon: const Icon(Icons.tune_rounded),
            onPressed: _openPostSettings,
          ),
          IconButton(
            tooltip: '诊断面板',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: _openDiagnostics,
          ),
          IconButton(
            tooltip: '一键保存草稿回写 Halo',
            icon: _savingDraft
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_outlined),
            onPressed: _savingDraft ? null : _saveDraftViaRestApi,
          ),
        ],
      ),
      body: !_assetsLoaded
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                ListenableBuilder(
                  listenable: _bridge,
                  builder: (_, _) {
                    if (_bridge.loadProgress >= 1.0) {
                      return const SizedBox.shrink();
                    }
                    return LinearProgressIndicator(
                      value: _bridge.loadProgress > 0
                          ? _bridge.loadProgress
                          : null,
                    );
                  },
                ),
                Expanded(
                  child: InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(editorUrl)),
                    initialUserScripts: _buildUserScripts(),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      sharedCookiesEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      mediaPlaybackRequiresUserGesture: false,
                      allowsInlineMediaPlayback: true,
                      supportZoom: false,
                      useHybridComposition: true,
                    ),
                    onWebViewCreated: (controller) {
                      _bridge.attach(controller);
                    },
                    onProgressChanged: (_, progress) {
                      _bridge.updateProgress(progress);
                    },
                    onLoadStop: (controller, uri) async {
                      _bridge.updateCurrentUrl(uri?.toString());
                      await _injectMobileCssAndBridge(controller);
                    },
                    onUpdateVisitedHistory: (controller, uri, _) async {
                      _bridge.updateCurrentUrl(uri?.toString());
                      if ((uri?.toString() ?? '').contains('/posts/editor')) {
                        await _injectMobileCssAndBridge(controller);
                      }
                    },
                    onReceivedError: (_, request, error) {
                      if (request.isForMainFrame == true) {
                        _bridge.recordError(
                          '主页面加载失败: ${error.description}',
                        );
                      }
                    },
                  ),
                ),
                SafeArea(
                  top: false,
                  child: ListenableBuilder(
                    listenable: _bridge,
                    builder: (_, _) => NativeEditorToolbar(controller: _bridge),
                  ),
                ),
              ],
            ),
    );
  }
}
