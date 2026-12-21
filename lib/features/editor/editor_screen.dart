import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../controllers/editor_controller.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../services/auth_storage_service.dart';
import '../../services/halo_api.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import 'widgets/diagnostic_sheet.dart';
import 'widgets/editor_toolbar.dart';
import 'widgets/link_editor_sheet.dart';

enum _LeaveChoice { saveAndLeave, discard, keepEditing }

enum _EditorMenu { publish, preview, toggleStripped, reprobe, diagnostics }

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    required this.api,
    required this.session,
    required this.storage,
    required this.post,
    required this.onSessionExpired,
  });

  final HaloApi api;
  final HaloSession session;
  final AuthStorageService storage;
  final HaloPostSummary post;
  final VoidCallback onSessionExpired;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final EditorController _controller;
  bool _assetsLoaded = false;
  String? _assetsError;
  String _bridgeJs = '';
  String _mobileCss = '';
  bool _lastDark = false;
  bool _themeInitialized = false;
  bool _popping = false;
  bool _handlingBack = false;
  bool _leaveDialogOpen = false;
  Widget? _webViewWidget;

  @override
  void initState() {
    super.initState();
    _controller = EditorController(
      api: widget.api,
      session: widget.session,
      storage: widget.storage,
      post: widget.post,
      onSessionExpired: widget.onSessionExpired,
    );
    _loadInjectedAssets();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (!_themeInitialized || dark != _lastDark) {
      _themeInitialized = true;
      _lastDark = dark;
      if (_assetsLoaded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.bridge.applyTheme(dark: _lastDark);
        });
      }
    }
  }

  Future<void> _loadInjectedAssets() async {
    setState(() => _assetsError = null);
    try {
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
    } catch (e) {
      if (mounted) setState(() => _assetsError = '编辑器资源加载失败：$e');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _isLoginUrl(String? url) {
    final value = (url ?? '').toLowerCase();
    return value.contains('/login');
  }

  String get _editorUrl =>
      '${widget.session.siteUrl}/console/posts/editor?name=${Uri.encodeComponent(widget.post.name)}';

  UnmodifiableListView<UserScript> _buildUserScripts() {
    final early = StringBuffer(
      'if (document.documentElement) { '
      'document.documentElement.classList.add("minihalo-stripped");',
    );
    if (_lastDark) {
      early.write(
        'document.documentElement.classList.add("dark", "minihalo-dark"); '
        'document.documentElement.style.colorScheme = "dark";',
      );
    }
    early.write('}');
    return UnmodifiableListView([
      UserScript(
        source: early.toString(),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: true,
      ),
    ]);
  }

  Future<void> _injectMobileCssAndBridge(InAppWebViewController webView) async {
    final current = _controller.bridge.currentUrl;
    if (_isLoginUrl(current)) return;
    final encodedCss = jsonEncode(_mobileCss);
    await webView.evaluateJavascript(
      source:
          '''
(function () {
  var styleId = 'minihalo-mobile-css';
  if (!document.getElementById(styleId)) {
    var st = document.createElement('style');
    st.id = styleId;
    st.textContent = $encodedCss;
    (document.head || document.documentElement).appendChild(st);
  }
  if (${_controller.bridge.isStripped}) {
    document.documentElement.classList.add('minihalo-stripped');
  }
})();
''',
    );
    await webView.evaluateJavascript(source: _bridgeJs);
    await webView.evaluateJavascript(
      source:
          'window.haloEditorBridge && window.haloEditorBridge.setDark(${_lastDark ? 'true' : 'false'});',
    );
    await webView.evaluateJavascript(
      source: 'window.haloEditorBridge && window.haloEditorBridge.probe();',
    );
  }

  Future<void> _editLink() async {
    final state = _controller.bridge.activeState;
    final result = await showLinkEditorSheet(
      context,
      selectionText: state.selectionText,
      currentHref: state.linkHref,
    );
    if (result == null || !mounted) return;
    Map<String, dynamic>? response;
    if (result.href.isEmpty) {
      response = await _controller.bridge.unsetLink();
    } else {
      response = await _controller.bridge.setLink(
        text: result.text,
        href: result.href,
      );
    }
    if (!mounted) return;
    if (response == null || response['ok'] != true) {
      showAppSnack(context, '未能更新链接，请重新选中文字后再试。', isError: true);
    }
  }

  Future<void> _saveDraft() async {
    if (_controller.isBusy) return;
    final saved = await _controller.saveDraft();
    if (!mounted) return;
    if (!saved) {
      showAppSnack(
        context,
        _controller.lastError ?? '保存草稿失败，请稍后重试。',
        isError: true,
      );
      return;
    }
    final stillDirty = await _controller.hasLiveUnsavedChanges();
    if (!mounted) return;
    if (stillDirty) {
      showAppSnack(context, '草稿已保存，但保存期间产生的更新尚未保存。');
    } else {
      showAppSnack(context, '草稿已保存');
    }
  }

  Future<void> _publish() async {
    if (_controller.isBusy) return;
    final updating = _controller.post.published;
    final confirmed = await showAppConfirmDialog(
      context,
      title: updating ? '更新发布文章？' : '发布这篇文章？',
      message: updating
          ? '发布前会先保存当前草稿，再把最新内容更新到站点前台。'
          : '发布前会先保存当前草稿，成功后文章将出现在站点前台（受文章可见性设置影响）。',
      confirmLabel: updating ? '更新发布' : '发布',
    );
    if (!confirmed || !mounted) return;
    final published = await _controller.publish();
    if (!mounted) return;
    if (published) {
      final stillDirty = await _controller.hasLiveUnsavedChanges();
      if (!mounted) return;
      showAppSnack(context, stillDirty ? '已发布，但发布期间产生的新修改仍保存在草稿中' : '文章已发布');
    } else {
      showAppSnack(
        context,
        _controller.lastError ?? '发布失败，请稍后重试。',
        isError: true,
      );
    }
  }

  Future<void> _openPostSettings() async {
    final result = await _controller.openPostSettings();
    if (!mounted) return;
    if (result?['ok'] != true) {
      showAppSnack(
        context,
        '未找到 Halo 文章设置按钮，可在“更多”中切换原样网页或打开编辑器诊断。',
        isError: true,
      );
    }
  }

  Future<void> _openPreview() async {
    final link = _controller.post.permalink?.trim() ?? '';
    final uri = Uri.tryParse(link);
    if (uri == null || link.isEmpty) {
      showAppSnack(context, '文章暂时没有可访问的前台链接，发布后会自动获取。', isError: true);
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        showAppSnack(context, '无法打开文章预览，请检查是否已安装浏览器。', isError: true);
      }
    } catch (_) {
      if (mounted) {
        showAppSnack(context, '无法打开文章预览，请检查是否已安装浏览器。', isError: true);
      }
    }
  }

  void _openDiagnostics() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DiagnosticSheet(
        controller: _controller.bridge,
        session: widget.session,
        postName: widget.post.name,
      ),
    );
  }

  Future<void> _handleMenu(_EditorMenu menu) async {
    switch (menu) {
      case _EditorMenu.publish:
        await _publish();
        return;
      case _EditorMenu.preview:
        await _openPreview();
        return;
      case _EditorMenu.toggleStripped:
        HapticFeedback.selectionClick();
        await _controller.bridge.toggleStrippedMode();
        return;
      case _EditorMenu.reprobe:
        HapticFeedback.selectionClick();
        await _controller.bridge.reprobe();
        return;
      case _EditorMenu.diagnostics:
        _openDiagnostics();
        return;
    }
  }

  void _popEditor() {
    if (_popping || !mounted) return;
    _popping = true;
    Navigator.of(context).pop(true);
  }

  Future<void> _handleBack() async {
    if (_popping || _handlingBack || _leaveDialogOpen) return;
    _handlingBack = true;
    try {
      if (_controller.isBusy) {
        if (mounted) showAppSnack(context, '正在保存或发布，请稍候…');
        return;
      }
      final dirty = await _controller.hasLiveUnsavedChanges();
      if (!mounted || _popping) return;
      if (!dirty) {
        _popEditor();
        return;
      }
      _leaveDialogOpen = true;
      final choice = await showDialog<_LeaveChoice>(
        context: context,
        builder: (dialogContext) {
          final colors = Theme.of(dialogContext).colorScheme;
          return AlertDialog(
            icon: Icon(Icons.edit_note_rounded, color: colors.primary),
            title: const Text('有未保存的修改'),
            content: const Text(
              '离开前要保存当前草稿吗？放弃修改会丢失上次保存之后的编辑内容。',
              style: TextStyle(height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(_LeaveChoice.keepEditing),
                child: const Text('继续编辑'),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(_LeaveChoice.discard),
                style: TextButton.styleFrom(foregroundColor: colors.error),
                child: const Text('放弃修改'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(_LeaveChoice.saveAndLeave),
                child: const Text('保存草稿并离开'),
              ),
            ],
          );
        },
      );
      _leaveDialogOpen = false;
      if (!mounted || choice == null || choice == _LeaveChoice.keepEditing) {
        return;
      }
      if (choice == _LeaveChoice.discard) {
        _popEditor();
        return;
      }
      final saved = await _controller.saveDraft();
      if (!mounted) return;
      if (!saved) {
        showAppSnack(
          context,
          _controller.lastError ?? '保存草稿失败，尚未离开编辑器。',
          isError: true,
        );
        return;
      }
      final dirtyAfterSave = await _controller.hasLiveUnsavedChanges();
      if (!mounted) return;
      if (dirtyAfterSave) {
        showAppSnack(context, '草稿已保存，但保存期间又有新修改，请再次保存后离开。', isError: true);
        return;
      }
      _popEditor();
    } finally {
      _handlingBack = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final bridge = _controller.bridge;
        final post = _controller.post;
        final colors = Theme.of(context).colorScheme;
        final isDirty = _controller.hasUnsavedChanges;
        final statusColor = isDirty || _controller.lastError != null
            ? colors.error
            : bridge.isReady
            ? colors.primary
            : colors.onSurfaceVariant;
        return PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleBack();
          },
          child: Scaffold(
            resizeToAvoidBottomInset: true,
            appBar: AppBar(
              leadingWidth: 44,
              titleSpacing: 0,
              leading: IconButton(
                tooltip: '返回',
                onPressed: _handleBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    post.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    _controller.statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: statusColor),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: '文章设置',
                  onPressed: bridge.isReady ? _openPostSettings : null,
                  icon: const Icon(Icons.tune_rounded),
                ),
                if (_controller.saving || _controller.publishing)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: SizedBox(
                        width: 19,
                        height: 19,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                else
                  IconButton(
                    tooltip: '保存草稿',
                    onPressed: bridge.isReady ? _saveDraft : null,
                    icon: const Icon(Icons.cloud_upload_outlined),
                  ),
                PopupMenuButton<_EditorMenu>(
                  tooltip: '更多',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: _handleMenu,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _EditorMenu.publish,
                      enabled: bridge.isReady && !_controller.isBusy,
                      child: _MenuRow(
                        icon: Icons.publish_rounded,
                        label: post.published ? '更新发布' : '发布文章',
                      ),
                    ),
                    if ((post.permalink?.trim().isNotEmpty ?? false))
                      const PopupMenuItem(
                        value: _EditorMenu.preview,
                        child: _MenuRow(
                          icon: Icons.open_in_new_rounded,
                          label: '预览文章',
                        ),
                      ),
                    PopupMenuItem(
                      value: _EditorMenu.toggleStripped,
                      child: _MenuRow(
                        icon: bridge.isStripped
                            ? Icons.web_rounded
                            : Icons.smartphone_rounded,
                        label: bridge.isStripped ? '切换原样网页' : '切换去壳模式',
                      ),
                    ),
                    const PopupMenuItem(
                      value: _EditorMenu.reprobe,
                      child: _MenuRow(
                        icon: Icons.refresh_rounded,
                        label: '重新探测编辑器',
                      ),
                    ),
                    const PopupMenuDivider(),
                    const PopupMenuItem(
                      value: _EditorMenu.diagnostics,
                      child: _MenuRow(
                        icon: Icons.bug_report_outlined,
                        label: '开发者诊断',
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 2),
              ],
            ),
            body: Column(
              children: [
                Expanded(child: _buildEditorArea(context)),
                SafeArea(
                  top: false,
                  child: NativeEditorToolbar(
                    controller: bridge,
                    onEditLink: _editLink,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _createWebViewWidget() {
    final bridge = _controller.bridge;
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(_editorUrl)),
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
      onWebViewCreated: (webView) {
        bridge.attach(webView);
      },
      onLoadStart: (_, uri) {
        bridge.updateCurrentUrl(uri?.toString());
        bridge.clearError();
      },
      onProgressChanged: (_, progress) {
        bridge.updateProgress(progress);
      },
      onLoadStop: (webView, uri) async {
        bridge.updateCurrentUrl(uri?.toString());
        if (_isLoginUrl(uri?.toString())) return;
        bridge.clearError();
        await _injectMobileCssAndBridge(webView);
      },
      onUpdateVisitedHistory: (webView, uri, _) async {
        final url = uri?.toString() ?? '';
        bridge.updateCurrentUrl(url);
        if (!_isLoginUrl(url) && url.contains('/posts/editor')) {
          await _injectMobileCssAndBridge(webView);
        }
      },
      onReceivedError: (_, request, error) {
        if (request.isForMainFrame == true) {
          bridge.recordError('主页面加载失败：${error.description}');
        }
      },
    );
  }

  Widget _buildEditorArea(BuildContext context) {
    if (_assetsError != null) {
      return AppErrorView(
        title: '编辑器无法启动',
        message: _assetsError!,
        onRetry: _loadInjectedAssets,
      );
    }
    if (!_assetsLoaded) {
      return const AppLoadingView(message: '正在准备编辑器资源…');
    }
    final bridge = _controller.bridge;
    final loginRequired = _isLoginUrl(bridge.currentUrl);
    final hasError = bridge.lastError != null;
    final preparing =
        !bridge.isReady &&
        !loginRequired &&
        !hasError &&
        bridge.loadProgress >= 1.0;

    return Stack(
      children: [
        Positioned.fill(child: _webViewWidget ??= _createWebViewWidget()),
        if (bridge.loadProgress > 0 && bridge.loadProgress < 1)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              value: bridge.loadProgress,
              minHeight: 2,
            ),
          ),
        if (preparing)
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(
              child: _StatusBubble(
                text: bridge.isStripped ? '正在准备编辑器…' : '正在探测编辑器…',
              ),
            ),
          ),
        if (loginRequired)
          Positioned.fill(
            child: _EditorOverlay(
              icon: Icons.lock_clock_rounded,
              title: '登录状态已失效',
              message: '站点要求重新登录后才能继续编辑。当前尚未同步到服务器的页面修改不会被上传。',
              primaryLabel: '重新登录',
              primaryIcon: Icons.login_rounded,
              onPrimary: widget.onSessionExpired,
            ),
          )
        else if (hasError)
          Positioned.fill(
            child: _EditorOverlay(
              icon: Icons.cloud_off_rounded,
              title: '编辑器加载失败',
              message: bridge.lastError!,
              primaryLabel: '重新加载',
              primaryIcon: Icons.refresh_rounded,
              onPrimary: () {
                bridge.clearError();
                bridge.reload();
              },
              secondaryLabel: '重新登录',
              onSecondary: widget.onSessionExpired,
            ),
          ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [Icon(icon, size: 19), const SizedBox(width: 10), Text(label)],
    );
  }
}

class _StatusBubble extends StatelessWidget {
  const _StatusBubble({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      elevation: 2,
      borderRadius: BorderRadius.circular(999),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: colors.onSecondaryContainer,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditorOverlay extends StatelessWidget {
  const _EditorOverlay({
    required this.icon,
    required this.title,
    required this.message,
    required this.primaryLabel,
    required this.primaryIcon,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final IconData icon;
  final String title;
  final String message;
  final String primaryLabel;
  final IconData primaryIcon;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surface.withValues(alpha: 0.97),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, size: 30, color: colors.onErrorContainer),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.onSurfaceVariant, height: 1.5),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  child: m3eButton(
                    label: primaryLabel,
                    icon: primaryIcon,
                    onPressed: onPrimary,
                  ),
                ),
                if (secondaryLabel != null && onSecondary != null) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: m3eButton(
                      label: secondaryLabel!,
                      style: M3EButtonStyle.outlined,
                      onPressed: onSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
