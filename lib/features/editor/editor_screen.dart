import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/editor_controller.dart';
import '../../models/editor_target.dart';
import '../../models/halo_post.dart';
import '../../models/halo_session.dart';
import '../../services/auth_storage_service.dart';
import '../../services/halo_api.dart';
import '../../services/local_draft_service.dart';
import '../../services/settings_storage_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/m3e_dropdown_field.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../browser/in_app_browser_screen.dart';
import 'editor_theme.dart';
import 'widgets/diagnostic_sheet.dart';
import 'widgets/editor_toolbar.dart';
import 'widgets/link_editor_sheet.dart';
import 'widgets/media_insert_sheet.dart';
import 'widgets/post_settings_sheet.dart';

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
    this.target = EditorTargetType.post,
    this.localDrafts,
    this.preferences = const EditorPreferences(),
  });

  final HaloApi api;
  final HaloSession session;
  final AuthStorageService storage;
  final HaloPostSummary post;
  final VoidCallback onSessionExpired;
  final EditorTargetType target;
  final LocalDraftService? localDrafts;
  final EditorPreferences preferences;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with WidgetsBindingObserver {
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
  bool _localDraftPrompted = false;
  bool _strippedPreferenceApplied = false;
  int _lastAutoSaveNoticeRevision = 0;
  Widget? _webViewWidget;

  EditorTargetType get _target => widget.target;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = EditorController(
      api: widget.api,
      session: widget.session,
      storage: widget.storage,
      post: widget.post,
      onSessionExpired: widget.onSessionExpired,
      target: widget.target,
      localDrafts: widget.localDrafts,
      preferences: widget.preferences,
    );
    _lastAutoSaveNoticeRevision = _controller.autoSaveNoticeRevision;
    _controller.addListener(_onControllerChangedForNotice);
    _controller.bridge.addListener(_onBridgeForDraftRecovery);
    _loadInjectedAssets();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(_controller.flushLocalBackup());
    }
  }

  void _onControllerChangedForNotice() {
    final revision = _controller.autoSaveNoticeRevision;
    if (revision == _lastAutoSaveNoticeRevision) return;
    _lastAutoSaveNoticeRevision = revision;
    final notice = _controller.lastAutoSaveNotice;
    if (notice == null || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showAppSnack(context, notice, isError: true);
    });
  }

  void _onBridgeForDraftRecovery() {
    if (!_controller.bridge.isReady || !mounted) return;
    if (!_strippedPreferenceApplied) {
      _strippedPreferenceApplied = true;
      if (!widget.preferences.strippedByDefault &&
          _controller.bridge.isStripped) {
        unawaited(_controller.bridge.applyStrippedPreference(false));
      }
    }
    if (!_localDraftPrompted) {
      _localDraftPrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_maybeOfferLocalDraft());
      });
    }
  }

  Future<void> _maybeOfferLocalDraft() async {
    final backup = await _controller.loadLocalBackup();
    if (backup == null || !mounted) return;
    final savedAt = backup.savedAt.toLocal();
    final time =
        '${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')}';
    final restore = await showAppConfirmDialog(
      context,
      title: '发现本地未保存备份',
      message:
          '《${backup.title.isEmpty ? _controller.post.title : backup.title}》在 $time 有过未同步的本地备份。\n\n恢复会替换当前编辑区内容，并标记为未保存修改；丢弃则删除该本地备份。',
      confirmLabel: '恢复备份',
      cancelLabel: '丢弃备份',
      destructive: true,
    );
    if (!mounted) return;
    if (restore) {
      final ok = await _controller.restoreLocalBackup(backup);
      if (!mounted) return;
      showAppSnack(
        context,
        ok ? '已恢复本地备份，请检查内容后保存。' : '本地备份恢复失败，请重新打开编辑器后重试。',
        isError: !ok,
      );
    } else {
      await _controller.discardLocalBackup(backup);
      if (mounted) showAppSnack(context, '已丢弃本地备份');
    }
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
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onControllerChangedForNotice);
    _controller.bridge.removeListener(_onBridgeForDraftRecovery);
    _controller.dispose();
    super.dispose();
  }

  bool _isLoginUrl(String? url) {
    final value = (url ?? '').toLowerCase();
    return value.contains('/login');
  }

  String get _editorUrl =>
      _target.editorUrl(widget.session.siteUrl, widget.post.name);

  UnmodifiableListView<UserScript> _buildUserScripts() {
    return UnmodifiableListView([
      UserScript(
        source: buildEditorThemeBootstrapScript(dark: _lastDark),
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

  Future<void> _openMediaInsertSheet() async {
    if (_controller.isBusy || !_controller.bridge.isReady) return;
    await showEditorMediaInsertSheet(
      context,
      api: widget.api,
      session: widget.session,
      bridge: _controller.bridge,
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
    final item = _target.singularLabel;
    final confirmed = await showAppConfirmDialog(
      context,
      title: updating ? '更新发布$item？' : '发布这$item？',
      message: updating
          ? '发布前会先保存当前草稿，再把最新内容更新到站点前台。'
          : '发布前会先保存当前草稿，成功后$item将出现在站点前台（受可见性设置影响）。',
      confirmLabel: updating ? '更新发布' : '发布',
    );
    if (!confirmed || !mounted) return;
    final published = await _controller.publish();
    if (!mounted) return;
    if (published) {
      final stillDirty = await _controller.hasLiveUnsavedChanges();
      if (!mounted) return;
      showAppSnack(
        context,
        stillDirty ? '已发布，但发布期间产生的新修改仍保存在草稿中' : '$item已发布',
      );
    } else {
      showAppSnack(
        context,
        _controller.lastError ?? '发布失败，请稍后重试。',
        isError: true,
      );
    }
  }

  Future<void> _openPostSettings() async {
    if (_target == EditorTargetType.post) {
      final result = await showPostSettingsSheet(
        context,
        controller: _controller,
      );
      if (!mounted) return;
      if (result == PostSettingsSheetResult.saved) {
        showAppSnack(context, '文章设置已保存');
      } else if (result == PostSettingsSheetResult.openHalo) {
        await _openHaloPostSettings();
      }
      return;
    }
    await _openHaloPostSettings();
  }

  Future<void> _openHaloPostSettings() async {
    final result = await _controller.openPostSettings();
    if (!mounted) return;
    if (result?['ok'] != true) {
      showAppSnack(
        context,
        widget.preferences.developerDiagnostics
            ? '未找到 Halo ${_target.settingsTooltip}按钮，可在“更多”中切换原样网页或打开编辑器诊断。'
            : '未找到 Halo ${_target.settingsTooltip}按钮，可在“更多”中切换原样网页。',
        isError: true,
      );
    }
  }

  Future<void> _openPreview() async {
    if (_controller.isBusy) return;
    // Halo's own preview action saves the draft first, then opens the
    // session-authenticated preview route so unpublished posts do not 404.
    var saved = await _controller.saveDraft();
    if (!mounted) return;
    if (saved) {
      final stillDirty = await _controller.hasLiveUnsavedChanges();
      if (stillDirty) saved = await _controller.saveDraft();
    }
    if (!mounted) return;
    if (!saved) {
      showAppSnack(
        context,
        _controller.lastError ?? '保存草稿失败，无法生成最新预览。',
        isError: true,
      );
      return;
    }
    final stillDirty = await _controller.hasLiveUnsavedChanges();
    if (!mounted) return;
    if (stillDirty) {
      showAppSnack(context, '预览前仍有未保存的修改，请稍后重试。', isError: true);
      return;
    }
    await openInAppBrowser(
      context,
      url: _target.previewUrl(widget.session.siteUrl, _controller.post.name),
      title: _controller.post.title,
    );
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
        await _controller.clearStoredLocalBackup();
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
                  tooltip: _target.settingsTooltip,
                  onPressed: bridge.isReady ? _openPostSettings : null,
                  icon: const Icon(Icons.tune_rounded),
                ),
                if (_controller.saving || _controller.publishing)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Center(child: AppInlineLoader(size: 19)),
                  )
                else
                  IconButton(
                    tooltip: '保存草稿',
                    onPressed: bridge.isReady ? _saveDraft : null,
                    icon: const Icon(Icons.cloud_upload_outlined),
                  ),
                M3EIconMenuButton(
                  tooltip: '更多',
                  children: [
                    M3EMenuEntry(
                      label: post.published
                          ? '更新发布'
                          : _target.publishActionLabel,
                      leading: const Icon(Icons.publish_rounded, size: 20),
                      enabled: bridge.isReady && !_controller.isBusy,
                      onPressed: () =>
                          unawaited(_handleMenu(_EditorMenu.publish)),
                    ),
                    M3EMenuEntry(
                      label: _target.previewActionLabel,
                      leading: const Icon(Icons.open_in_new_rounded, size: 20),
                      enabled: bridge.isReady && !_controller.isBusy,
                      onPressed: () =>
                          unawaited(_handleMenu(_EditorMenu.preview)),
                    ),
                    M3EMenuEntry(
                      label: bridge.isStripped ? '切换原样网页' : '切换去壳模式',
                      leading: Icon(
                        bridge.isStripped
                            ? Icons.web_rounded
                            : Icons.smartphone_rounded,
                        size: 20,
                      ),
                      onPressed: () =>
                          unawaited(_handleMenu(_EditorMenu.toggleStripped)),
                    ),
                    M3EMenuEntry(
                      label: '重新探测编辑器',
                      leading: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: () =>
                          unawaited(_handleMenu(_EditorMenu.reprobe)),
                    ),
                    if (widget.preferences.developerDiagnostics) ...[
                      const M3EMenuDivider(),
                      M3EMenuEntry(
                        label: '开发者诊断',
                        leading: const Icon(
                          Icons.bug_report_outlined,
                          size: 20,
                        ),
                        onPressed: () => unawaited(
                          _handleMenu(_EditorMenu.diagnostics),
                        ),
                      ),
                    ],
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
                    onInsertImage: _openMediaInsertSheet,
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
        if (!_isLoginUrl(url) &&
            url.contains(_target.editorPathSegment)) {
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
            child: AppLinearLoader(value: bridge.loadProgress),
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
            AppInlineLoader(size: 13, color: colors.onSecondaryContainer),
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
