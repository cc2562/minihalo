import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

import '../models/halo_session.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api_service.dart';
import 'post_list_screen.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.storage,
  });

  final AuthStorageService storage;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _siteController = TextEditingController(text: 'https://world.ccrice.com');
  final _patController = TextEditingController();

  HaloAuthMode _selectedMode = HaloAuthMode.webViewCookie;
  bool _loading = false;
  bool _obscurePat = true;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSavedSiteUrl();
  }

  Future<void> _loadSavedSiteUrl() async {
    final saved = await widget.storage.loadLastSiteUrl();
    if (saved != null && saved.trim().isNotEmpty && mounted) {
      _siteController.text = saved;
    }
  }

  @override
  void dispose() {
    _siteController.dispose();
    _patController.dispose();
    super.dispose();
  }

  String _normalizedUrl() => HaloSiteConfig.normalizeSiteUrl(_siteController.text);

  Future<void> _loginWithPat() async {
    final siteUrl = _normalizedUrl();
    var pat = _patController.text.trim();
    if (pat.toLowerCase().startsWith('bearer ')) {
      pat = pat.substring(7).trim();
    }
    if (siteUrl.isEmpty) {
      setState(() => _errorMessage = '请输入有效的 Halo 站点地址');
      return;
    }
    if (pat.isEmpty) {
      setState(() => _errorMessage = '请输入个人令牌（PAT，通常以 pat_ 开头）');
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = null;
      _statusMessage = '正在通过 Bearer PAT 校验 users/- …';
    });

    try {
      final api = HaloApiService(
        config: HaloSiteConfig(
          siteUrl: siteUrl,
          authMode: HaloAuthMode.pat,
          pat: pat,
        ),
      );
      final profile = await api.fetchCurrentUser();
      await widget.storage.saveSession(profile);
      if (!mounted) return;
      _navigateToPosts(profile);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _statusMessage = null;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openWebViewLogin() async {
    final siteUrl = _normalizedUrl();
    if (siteUrl.isEmpty) {
      setState(() => _errorMessage = '请输入有效的 Halo 站点地址');
      return;
    }
    setState(() {
      _errorMessage = null;
      _statusMessage = null;
    });

    final verified = await Navigator.of(context).push<HaloSiteConfig>(
      MaterialPageRoute(
        builder: (_) => _WebViewLoginPage(siteUrl: siteUrl),
      ),
    );
    if (verified == null || !mounted) return;

    await widget.storage.saveSession(verified);
    if (!mounted) return;
    _navigateToPosts(verified);
  }

  void _navigateToPosts(HaloSiteConfig session) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => PostListScreen(
          session: session,
          storage: widget.storage,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('MiniHalo 原型认证')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '连接 Halo 2.28 站点',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              '用于验证 RESTful API 认证与托管 Console 混合编辑器的实现路径。',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _siteController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Halo 站点地址',
                hintText: 'https://world.ccrice.com',
                prefixIcon: Icon(Icons.public_rounded),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SegmentedButton<HaloAuthMode>(
              segments: const [
                ButtonSegment(
                  value: HaloAuthMode.webViewCookie,
                  icon: Icon(Icons.web_rounded),
                  label: Text('WebView 登录'),
                ),
                ButtonSegment(
                  value: HaloAuthMode.pat,
                  icon: Icon(Icons.key_off_rounded),
                  label: Text('PAT (已弃用)'),
                ),
              ],
              selected: {_selectedMode},
              onSelectionChanged: (selection) {
                setState(() {
                  _selectedMode = selection.first;
                  _errorMessage = null;
                  _statusMessage = null;
                });
              },
            ),
            const SizedBox(height: 18),
            if (_selectedMode == HaloAuthMode.webViewCookie) ...[
              Card(
                margin: EdgeInsets.zero,
                color: cs.secondaryContainer.withValues(alpha: 0.45),
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '推荐模式（与托管 Console 编辑器无缝打通）',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      SizedBox(height: 6),
                      Text(
                        '将打开 Halo 官方登录页，自动处理 2FA 与 CSRF（XSRF-TOKEN），登录成功后同步 Cookie 给原生 RESTful API 客户端。',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loading ? null : _openWebViewLogin,
                icon: const Icon(Icons.login_rounded),
                label: const Text('打开 Halo 登录页并验证'),
              ),
            ] else ...[
              Card(
                margin: EdgeInsets.zero,
                color: cs.errorContainer.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '此认证方式已弃用：原型验证已确定采用 WebView 登录（Session Cookie + XSRF-TOKEN），PAT 仅作历史代码保留，不建议用于托管编辑器模式。',
                    style: TextStyle(color: cs.onErrorContainer, fontSize: 12.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _patController,
                obscureText: _obscurePat,
                decoration: InputDecoration(
                  labelText: '个人令牌 (PAT，已弃用)',
                  hintText: 'pat_xxxxxxxxxxxxxxxx',
                  prefixIcon: const Icon(Icons.vpn_key_outlined),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePat
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscurePat = !_obscurePat),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loginWithPat,
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.verified_user_outlined),
                label: const Text('仍以 PAT 尝试连接（已弃用）'),
              ),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 16),
              Text(
                _statusMessage!,
                style: TextStyle(color: cs.primary, fontSize: 13),
              ),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Card(
                color: cs.errorContainer,
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WebViewLoginPage extends StatefulWidget {
  const _WebViewLoginPage({required this.siteUrl});

  final String siteUrl;

  @override
  State<_WebViewLoginPage> createState() => _WebViewLoginPageState();
}

class _WebViewLoginPageState extends State<_WebViewLoginPage> {
  double _progress = 0;
  bool _verifying = false;
  String _cookieInfo = '等待登录…';
  bool _hasCompleted = false;

  Future<void> _verifyAndFinish({bool manual = false}) async {
    if (_verifying || _hasCompleted) return;
    setState(() => _verifying = true);
    try {
      final cookieStatus = await HaloApiService.inspectCookies(widget.siteUrl);
      setState(() {
        _cookieInfo =
            'Cookies: ${cookieStatus.cookieNames.join(', ')} | '
            'XSRF: ${cookieStatus.hasXsrfToken ? '是' : '否'}';
      });
      final api = HaloApiService(
        config: HaloSiteConfig(
          siteUrl: widget.siteUrl,
          authMode: HaloAuthMode.webViewCookie,
        ),
      );
      final profile = await api.fetchCurrentUser();
      _hasCompleted = true;
      if (!mounted) return;
      Navigator.of(context).pop(profile);
    } catch (e) {
      if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('尚未检测到有效登录会话：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loginUrl = '${widget.siteUrl}/console/login';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Halo 登录'),
        actions: [
          TextButton.icon(
            onPressed: _verifying ? null : () => _verifyAndFinish(manual: true),
            icon: _verifying
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: const Text('已完成登录'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 1.0) LinearProgressIndicator(value: _progress),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: WebUri(loginUrl)),
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                domStorageEnabled: true,
                sharedCookiesEnabled: true,
                thirdPartyCookiesEnabled: true,
              ),
              onProgressChanged: (_, p) {
                setState(() => _progress = p / 100.0);
              },
              onLoadStop: (_, uri) async {
                final url = uri?.toString() ?? '';
                // When Halo redirects out of /login into /console or /uc, auto-verify session
                if (url.contains('/console') && !url.contains('/login')) {
                  await _verifyAndFinish();
                } else if (url.contains('/uc') && !url.contains('/login')) {
                  await _verifyAndFinish();
                }
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Text(
                _cookieInfo,
                style: const TextStyle(fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
