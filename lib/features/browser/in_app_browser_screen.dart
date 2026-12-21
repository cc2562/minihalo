import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/app_feedback.dart';
import '../../widgets/state_views.dart';

/// Accepts absolute http(s) links, protocol-relative links, site-relative paths
/// and bare domains. Non-web schemes (mailto/tel/intent/custom) are rejected so
/// the in-app browser never hands navigation to an external application.
String? normalizeBrowserUrl(String raw, {String? baseUrl}) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  if (value.startsWith('//')) value = 'https:$value';

  Uri? parsed = Uri.tryParse(value);
  if (parsed != null && parsed.hasScheme) {
    final scheme = parsed.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || parsed.host.isEmpty) {
      return null;
    }
    return parsed.toString();
  }

  final base = baseUrl == null ? null : Uri.tryParse(baseUrl.trim());
  if (value.startsWith('/') || value.startsWith('#') || value.startsWith('?')) {
    if (base == null || base.host.isEmpty) return null;
    final resolved = base.resolve(value);
    final scheme = resolved.scheme.toLowerCase();
    if ((scheme != 'http' && scheme != 'https') || resolved.host.isEmpty) {
      return null;
    }
    return resolved.toString();
  }

  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(value)) {
    return null;
  }

  // Treat bare domains as https URLs before trying relative resolution.
  if (!value.contains(' ') && value.contains('.')) {
    final domain = Uri.tryParse('https://$value');
    if (domain != null &&
        domain.host.contains('.') &&
        !domain.host.contains(' ')) {
      return domain.toString();
    }
  }

  if (base != null && base.host.isNotEmpty) {
    final resolved = base.resolve(value);
    final scheme = resolved.scheme.toLowerCase();
    if ((scheme == 'http' || scheme == 'https') && resolved.host.isNotEmpty) {
      return resolved.toString();
    }
  }
  return null;
}

Future<void> openInAppBrowser(
  BuildContext context, {
  required String url,
  String? title,
  String? baseUrl,
}) async {
  final resolved = normalizeBrowserUrl(url, baseUrl: baseUrl);
  if (resolved == null) {
    if (context.mounted) {
      showAppSnack(context, '无法打开链接：仅支持有效的 http/https 网页地址', isError: true);
    }
    return;
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => InAppBrowserScreen(url: resolved, title: title),
    ),
  );
}

class InAppBrowserScreen extends StatefulWidget {
  const InAppBrowserScreen({super.key, required this.url, this.title});

  final String url;
  final String? title;

  @override
  State<InAppBrowserScreen> createState() => _InAppBrowserScreenState();
}

class _InAppBrowserScreenState extends State<InAppBrowserScreen> {
  InAppWebViewController? _webView;
  late String _title;
  late final String _initialHost;
  double _progress = 0;
  bool _loading = true;
  bool _canGoBack = false;
  bool _canGoForward = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final uri = Uri.tryParse(widget.url);
    _initialHost = uri?.host ?? widget.url;
    _title = (widget.title?.trim().isNotEmpty ?? false)
        ? widget.title!.trim()
        : _initialHost;
  }

  Future<void> _syncNavigationState() async {
    final controller = _webView;
    if (controller == null) return;
    try {
      final back = await controller.canGoBack();
      final forward = await controller.canGoForward();
      if (!mounted) return;
      if (back != _canGoBack || forward != _canGoForward) {
        setState(() {
          _canGoBack = back;
          _canGoForward = forward;
        });
      }
    } catch (_) {
      // Navigation capability is best-effort.
    }
  }

  Future<void> _reload() async {
    final controller = _webView;
    if (controller == null) return;
    setState(() {
      _error = null;
      _loading = true;
      _progress = 0;
    });
    await controller.reload();
  }

  Future<void> _goHome() async {
    final controller = _webView;
    if (controller == null) return;
    setState(() {
      _error = null;
      _loading = true;
      _progress = 0;
      _title = (widget.title?.trim().isNotEmpty ?? false)
          ? widget.title!.trim()
          : _initialHost;
    });
    await controller.loadUrl(urlRequest: URLRequest(url: WebUri(widget.url)));
  }

  Future<void> _goBack() async {
    final controller = _webView;
    if (controller == null) return;
    if (await controller.canGoBack()) {
      await controller.goBack();
    }
  }

  Future<void> _goForward() async {
    final controller = _webView;
    if (controller == null) return;
    if (await controller.canGoForward()) {
      await controller.goForward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            if (_title != _initialHost)
              Text(
                _initialHost,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(widget.url)),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      sharedCookiesEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      mediaPlaybackRequiresUserGesture: false,
                      allowsInlineMediaPlayback: true,
                      supportZoom: true,
                      useHybridComposition: true,
                    ),
                    onWebViewCreated: (controller) {
                      _webView = controller;
                    },
                    shouldOverrideUrlLoading: (controller, action) async {
                      final uri = action.request.url;
                      final scheme = uri?.scheme.toLowerCase() ?? '';
                      if (scheme == 'http' ||
                          scheme == 'https' ||
                          scheme == 'about') {
                        return NavigationActionPolicy.ALLOW;
                      }
                      return NavigationActionPolicy.CANCEL;
                    },
                    onLoadStart: (_, _) {
                      if (mounted) {
                        setState(() {
                          _loading = true;
                          _progress = 0;
                          _error = null;
                        });
                      }
                    },
                    onProgressChanged: (_, progress) {
                      if (!mounted) return;
                      setState(() => _progress = progress / 100.0);
                    },
                    onLoadStop: (_, uri) async {
                      if (!mounted) return;
                      setState(() {
                        _loading = false;
                        _progress = 1;
                        _error = null;
                      });
                      await _syncNavigationState();
                    },
                    onUpdateVisitedHistory: (_, uri, _) async {
                      if (uri != null && mounted) {
                        await _syncNavigationState();
                      }
                    },
                    onTitleChanged: (_, title) {
                      final next = (title ?? '').trim();
                      if (next.isNotEmpty && mounted && next != _title) {
                        setState(() => _title = next);
                      }
                    },
                    onReceivedError: (_, request, error) {
                      if (request.isForMainFrame == true && mounted) {
                        setState(() {
                          _loading = false;
                          _error = '网页加载失败：${error.description}';
                        });
                      }
                    },
                  ),
                ),
                if (_loading)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: AppLinearLoader(
                      value: _progress > 0 && _progress < 1 ? _progress : null,
                    ),
                  ),
                if (_error != null)
                  Positioned.fill(
                    child: ColoredBox(
                      color: colors.surface,
                      child: AppErrorView(
                        title: '网页加载失败',
                        message: _error!,
                        onRetry: _reload,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _BrowserToolbar(
            canGoBack: _canGoBack,
            canGoForward: _canGoForward,
            loading: _loading,
            onBack: _goBack,
            onForward: _goForward,
            onReload: _reload,
            onHome: _goHome,
          ),
        ],
      ),
    );
  }
}

class _BrowserToolbar extends StatelessWidget {
  const _BrowserToolbar({
    required this.canGoBack,
    required this.canGoForward,
    required this.loading,
    required this.onBack,
    required this.onForward,
    required this.onReload,
    required this.onHome,
  });

  final bool canGoBack;
  final bool canGoForward;
  final bool loading;
  final VoidCallback onBack;
  final VoidCallback onForward;
  final VoidCallback onReload;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerHigh,
      elevation: 6,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: colors.outlineVariant, width: 0.5),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                IconButton(
                  tooltip: '后退',
                  onPressed: canGoBack ? onBack : null,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                IconButton(
                  tooltip: '前进',
                  onPressed: canGoForward ? onForward : null,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
                IconButton(
                  tooltip: '刷新',
                  onPressed: onReload,
                  icon: Icon(
                    loading ? Icons.refresh_rounded : Icons.sync_rounded,
                  ),
                ),
                IconButton(
                  tooltip: '回到首页',
                  onPressed: onHome,
                  icon: const Icon(Icons.home_outlined),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
