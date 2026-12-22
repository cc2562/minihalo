import 'dart:async';

import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_controller.dart';
import '../../models/halo_session.dart';
import '../../services/halo_api_service.dart';
import '../../widgets/state_views.dart';

Future<HaloSession?> openHaloWebLogin(BuildContext context, String siteUrl) {
  return Navigator.of(context).push<HaloSession>(
    MaterialPageRoute(builder: (_) => HaloWebLoginPage(siteUrl: siteUrl)),
  );
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _siteController = TextEditingController();
  final _siteFocus = FocusNode();
  bool _connecting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedSite();
  }

  Future<void> _loadSavedSite() async {
    final saved = await widget.controller.storage.loadLastSiteUrl();
    if (saved != null && saved.trim().isNotEmpty && mounted) {
      _siteController.text = saved;
    }
  }

  @override
  void dispose() {
    _siteController.dispose();
    _siteFocus.dispose();
    super.dispose();
  }

  Future<void> _openWebViewLogin() async {
    if (_connecting) return;
    _siteFocus.unfocus();
    final siteUrl = HaloSession.normalizeSiteUrl(_siteController.text);
    final uri = Uri.tryParse(siteUrl);
    if (siteUrl.isEmpty ||
        uri == null ||
        uri.host.isEmpty ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      setState(() => _error = '请输入有效的 Halo 站点地址，例如 https://blog.example.com');
      return;
    }
    setState(() {
      _error = null;
      _connecting = true;
    });
    try {
      final session = await openHaloWebLogin(context, siteUrl);
      if (session == null || !mounted) return;
      await widget.controller.completeLogin(session);
    } catch (e) {
      if (mounted) setState(() => _error = '登录失败：$e');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final notice = widget.controller.authNotice;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 36, 24, 28),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 34,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'MiniHalo',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '把 Halo 博客装进口袋。连接你的站点，在手机上随时写作、发布与管理文章。',
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: colors.onSurfaceVariant, height: 1.55),
                ),
                const SizedBox(height: 28),
                if (notice != null) ...[
                  _NoticeBanner(
                    icon: Icons.info_outline_rounded,
                    message: notice,
                    background: colors.secondaryContainer,
                    foreground: colors.onSecondaryContainer,
                  ),
                  const SizedBox(height: 14),
                ],
                TextField(
                  controller: _siteController,
                  focusNode: _siteFocus,
                  enabled: !_connecting,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  autocorrect: false,
                  onSubmitted: (_) => _openWebViewLogin(),
                  decoration: InputDecoration(
                    labelText: 'Halo 站点地址',
                    hintText: 'https://blog.example.com',
                    prefixIcon: const Icon(Icons.public_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    filled: true,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _NoticeBanner(
                    icon: Icons.error_outline_rounded,
                    message: _error!,
                    background: colors.errorContainer,
                    foreground: colors.onErrorContainer,
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: M3EButton(
                    onPressed: _connecting ? null : _openWebViewLogin,
                    label: Text(_connecting ? '正在连接…' : '连接到站点'),
                    icon: _connecting
                        ? AppInlineLoader(size: 18)
                        : const Icon(Icons.login_rounded, size: 18),
                    size: M3EButtonSize.md,
                    style: M3EButtonStyle.filled,
                  ),
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 20,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '使用 Halo 官方登录页完成认证。登录凭据只提交给你的站点，应用不会保存密码或个人令牌。',
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '适用于 Halo 2.x · 需要启用 Console 控制台',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.message,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String message;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: foreground, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class HaloWebLoginPage extends StatefulWidget {
  const HaloWebLoginPage({super.key, required this.siteUrl});

  final String siteUrl;

  @override
  State<HaloWebLoginPage> createState() => _HaloWebLoginPageState();
}

class _HaloWebLoginPageState extends State<HaloWebLoginPage> {
  InAppWebViewController? _webView;
  double _progress = 0;
  bool _verifying = false;
  bool _verifyQueued = false;
  bool _completed = false;
  String? _loadError;
  String _hint = '请在下方完成 Halo 登录，成功后会自动返回应用。';

  Future<void> _verify({bool manual = false}) async {
    if (_completed) return;
    if (_verifying) {
      _verifyQueued = true;
      return;
    }
    _verifying = true;
    if (mounted) setState(() {});
    try {
      final cookies = await HaloApiService.inspectCookies(widget.siteUrl);
      if (!cookies.hasXsrfToken && !cookies.hasSessionCookie) {
        if (manual && mounted) {
          setState(() => _hint = '还没有检测到登录会话，请先在页面中完成登录。');
        }
        return;
      }
      final api = HaloApiService(config: HaloSession(siteUrl: widget.siteUrl));
      final session = await api.fetchCurrentUser();
      if (!mounted) return;
      _completed = true;
      Navigator.of(context).pop(session);
    } catch (e) {
      if (manual && mounted) {
        setState(() => _hint = '尚未完成登录：${e.toString()}');
      }
    } finally {
      _verifying = false;
      if (mounted) setState(() {});
      if (_verifyQueued && !_completed) {
        _verifyQueued = false;
        unawaited(_verify());
      }
    }
  }

  Future<void> _handleUrl(Uri? uri) async {
    final url = uri?.toString() ?? '';
    if (url.isEmpty) return;
    // Login success can land on a console/404 fallback instead of a known
    // redirect path. Session cookies are the source of truth, so verify on
    // every navigation to complete login automatically without a manual tap.
    await _verify();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final loginUrl = '${widget.siteUrl}/console/login';
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('登录 Halo', style: TextStyle(fontSize: 17)),
            Text(
              widget.siteUrl.replaceFirst(RegExp(r'^https?://'), ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _verifying ? null : () => _verify(manual: true),
              child: Text(_verifying ? '检查中…' : '已完成登录'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 1 && _loadError == null)
            AppLinearLoader(value: _progress > 0 ? _progress : null),
          Expanded(
            child: Stack(
              children: [
                InAppWebView(
                  initialUrlRequest: URLRequest(url: WebUri(loginUrl)),
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    domStorageEnabled: true,
                    sharedCookiesEnabled: true,
                    thirdPartyCookiesEnabled: true,
                    supportZoom: true,
                    useHybridComposition: true,
                  ),
                  onWebViewCreated: (controller) => _webView = controller,
                  onProgressChanged: (_, progress) {
                    if (mounted) setState(() => _progress = progress / 100.0);
                  },
                  onLoadStop: (_, uri) async {
                    if (mounted) setState(() => _loadError = null);
                    await _handleUrl(uri);
                  },
                  onUpdateVisitedHistory: (_, uri, _) => _handleUrl(uri),
                  onReceivedError: (_, request, error) {
                    if (request.isForMainFrame == true && mounted) {
                      setState(() {
                        _loadError = '页面加载失败：${error.description}';
                      });
                    }
                  },
                ),
                if (_loadError != null)
                  Positioned.fill(
                    child: ColoredBox(
                      color: colors.surface,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                size: 46,
                                color: colors.error,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _loadError!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 16),
                              M3EButton(
                                onPressed: () async {
                                  setState(() => _loadError = null);
                                  await _webView?.reload();
                                },
                                label: const Text('重新加载'),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: colors.surfaceContainerLow,
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
