import 'dart:async';
import 'dart:math' as math;

import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_controller.dart';
import '../../models/halo_session.dart';
import '../../services/halo_api_service.dart';
import '../../widgets/minihalo_logo.dart';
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

class _AuthScreenState extends State<AuthScreen> with TickerProviderStateMixin {
  final _siteController = TextEditingController();
  final _siteFocus = FocusNode();
  late final AnimationController _ambientController;
  late bool _showConnectStep;
  bool _connecting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Skip welcome splash automatically when returning from an expired session.
    _showConnectStep = widget.controller.authNotice != null;
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    )..repeat();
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
    _ambientController.dispose();
    _siteController.dispose();
    _siteFocus.dispose();
    super.dispose();
  }

  void _goToConnectStep() {
    setState(() {
      _showConnectStep = true;
      _error = null;
    });
  }

  void _goBackToWelcome() {
    _siteFocus.unfocus();
    setState(() {
      _showConnectStep = false;
      _error = null;
    });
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
    return Scaffold(
      backgroundColor: colors.surface,
      body: Stack(
        children: [
          Positioned.fill(
            child: _ExpressiveShapeBackdrop(
              animation: _ambientController,
              compact: _showConnectStep,
            ),
          ),
          SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 380),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final slide = Tween<Offset>(
                  begin: Offset(
                    child.key == const ValueKey('connect') ? 0.08 : -0.08,
                    0,
                  ),
                  end: Offset.zero,
                ).animate(animation);
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: slide, child: child),
                );
              },
              child: _showConnectStep
                  ? _ConnectSiteStep(
                      key: const ValueKey('connect'),
                      siteController: _siteController,
                      siteFocus: _siteFocus,
                      connecting: _connecting,
                      error: _error,
                      notice: widget.controller.authNotice,
                      onBack: _goBackToWelcome,
                      onSubmit: _openWebViewLogin,
                    )
                  : _WelcomeHeroStep(
                      key: const ValueKey('welcome'),
                      animation: _ambientController,
                      onStart: _goToConnectStep,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpressiveShapeBackdrop extends StatelessWidget {
  const _ExpressiveShapeBackdrop({
    required this.animation,
    required this.compact,
  });

  final Animation<double> animation;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = animation.value * math.pi * 2;
          final driftY = math.sin(t) * 14;
          final driftX = math.cos(t) * 10;
          final slowSpin = t;
          final alphaScale = compact ? 0.52 : 1.0;

          return AnimatedOpacity(
            duration: const Duration(milliseconds: 420),
            opacity: alphaScale,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Top-right bold rotating sunny shape
                Positioned(
                  right: -74 + driftX,
                  top: -64 + driftY * 0.8,
                  child: Transform.rotate(
                    angle: slowSpin * 0.35,
                    child: M3EShapeContainer(
                      kind: M3EShapeKind.sunny,
                      width: 248,
                      height: 248,
                      color: colors.primaryContainer,
                    ),
                  ),
                ),
                // Left floating clover
                Positioned(
                  left: -58 - driftX * 0.7,
                  top: compact ? 360 : 250 + driftY,
                  child: Transform.rotate(
                    angle: -slowSpin * 0.28,
                    child: M3EShapeContainer(
                      kind: M3EShapeKind.clover4Leaf,
                      width: 170,
                      height: 170,
                      color: colors.tertiaryContainer,
                    ),
                  ),
                ),
                // Bottom-right soft burst anchor
                Positioned(
                  right: -46 - driftX * 0.5,
                  bottom: 108 - driftY * 0.9,
                  child: Transform.rotate(
                    angle: slowSpin * 0.22,
                    child: M3EShapeContainer(
                      kind: M3EShapeKind.softBurst,
                      width: 158,
                      height: 158,
                      color: colors.secondaryContainer,
                    ),
                  ),
                ),
                // Subtle accent dot bottom-left
                Positioned(
                  left: 28 + driftX * 0.6,
                  bottom: 162 + driftY * 0.6,
                  child: M3EShapeContainer(
                    kind: M3EShapeKind.cookie4Sided,
                    width: 44,
                    height: 44,
                    color: colors.primary.withValues(alpha: 0.14),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WelcomeHeroStep extends StatelessWidget {
  const _WelcomeHeroStep({
    super.key,
    required this.animation,
    required this.onStart,
  });

  final Animation<double> animation;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, constraints.maxHeight - 52),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        M3EShapeContainer(
                          kind: M3EShapeKind.sunny,
                          width: 14,
                          height: 14,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Halo 移动端客户端',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedBuilder(
                        animation: animation,
                        builder: (context, child) {
                          final wave = math.sin(animation.value * math.pi * 2);
                          return Transform.rotate(
                            angle: wave * 0.08,
                            child: Transform.scale(
                              scale: 1 + wave * 0.03,
                              child: child,
                            ),
                          );
                        },
                        child: const MiniHaloLogo(size: 108),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        'miniHalo',
                        style: TextStyle(
                          fontSize: 52,
                          height: 1.0,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.8,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '把你的 Halo 博客\n装进口袋，随时写下灵感。',
                        style: TextStyle(
                          fontSize: 19,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 26),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _HeroFeaturePill(
                            icon: Icons.edit_rounded,
                            label: '写作 · 插件全兼容',
                            background: colors.primaryContainer,
                            foreground: colors.onPrimaryContainer,
                          ),
                          _HeroFeaturePill(
                            icon: Icons.chat_bubble_outline_rounded,
                            label: '评论 · 随手回应',
                            background: colors.secondaryContainer,
                            foreground: colors.onSecondaryContainer,
                          ),
                          _HeroFeaturePill(
                            icon: Icons.photo_library_outlined,
                            label: '附件 · 一键直传',
                            background: colors.tertiaryContainer,
                            foreground: colors.onTertiaryContainer,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeroPrimaryButton(
                      label: '开始连接',
                      icon: Icons.arrow_forward_rounded,
                      onTap: onStart,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '使用 Halo 官方登录页安全认证',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HeroFeaturePill extends StatelessWidget {
  const _HeroFeaturePill({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: foreground),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroPrimaryButton extends StatefulWidget {
  const _HeroPrimaryButton({
    required this.label,
    required this.icon,
    this.loading = false,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback? onTap;

  @override
  State<_HeroPrimaryButton> createState() => _HeroPrimaryButtonState();
}

class _HeroPrimaryButtonState extends State<_HeroPrimaryButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final enabled = widget.onTap != null && !widget.loading;
    return AnimatedScale(
      scale: _pressed && enabled ? 0.965 : 1,
      duration: const Duration(milliseconds: 150),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: Material(
        color: enabled ? colors.primary : colors.primary.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: enabled ? widget.onTap : null,
          child: SizedBox(
            height: 64,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  const SizedBox(width: 36),
                  Expanded(
                    child: Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.onPrimary.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: widget.loading
                          ? AppInlineLoader(size: 18)
                          : Icon(widget.icon, size: 20, color: colors.onPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectSiteStep extends StatelessWidget {
  const _ConnectSiteStep({
    super.key,
    required this.siteController,
    required this.siteFocus,
    required this.connecting,
    required this.error,
    required this.notice,
    required this.onBack,
    required this.onSubmit,
  });

  final TextEditingController siteController;
  final FocusNode siteFocus;
  final bool connecting;
  final String? error;
  final String? notice;
  final VoidCallback onBack;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton.filledTonal(
                tooltip: '返回引导页',
                onPressed: connecting ? null : onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const MiniHaloLogo(size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'miniHalo',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '连接你的 Halo 站点',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '输入站点域名，接下来将在官方页面安全完成登录。',
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 14.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 24),
            if (notice != null) ...[
              _NoticeBanner(
                icon: Icons.info_outline_rounded,
                message: notice!,
                background: colors.secondaryContainer,
                foreground: colors.onSecondaryContainer,
              ),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: siteController,
              focusNode: siteFocus,
              enabled: !connecting,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              autocorrect: false,
              onSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                labelText: 'Halo 站点地址',
                hintText: 'https://blog.example.com',
                prefixIcon: const Icon(Icons.public_rounded),
                filled: true,
                fillColor: colors.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide(color: colors.primary, width: 2),
                ),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              _NoticeBanner(
                icon: Icons.error_outline_rounded,
                message: error!,
                background: colors.errorContainer,
                foreground: colors.onErrorContainer,
              ),
            ],
            const SizedBox(height: 20),
            _HeroPrimaryButton(
              label: connecting ? '正在连接…' : '连接到站点',
              icon: Icons.login_rounded,
              loading: connecting,
              onTap: connecting ? null : onSubmit,
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(18),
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
                      '登录凭据仅提交给你的 Halo 站点，应用不会保存账号密码，也不会在本地记录明文令牌。',
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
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
  String _hint = '请在上方完成 Halo 登录，成功后会自动返回应用。';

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
        if (e is HaloApiException && e.statusCode == 401) {
          setState(() => _hint = '尚未检测到有效登录，请先在页面中完成账号登录。');
        } else {
          setState(() => _hint = '尚未完成登录：${e.toString()}');
        }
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
