import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_controller.dart';
import 'app/app_theme.dart';
import 'app/home_shell.dart';
import 'features/auth/auth_screen.dart';
import 'models/halo_session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController();
  await controller.initialize();
  runApp(MiniHaloApp(controller: controller));
}

class MiniHaloApp extends StatefulWidget {
  const MiniHaloApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<MiniHaloApp> createState() => _MiniHaloAppState();
}

class _MiniHaloAppState extends State<MiniHaloApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  M3EThemeController? _themeController;
  ThemeMode? _appliedThemeMode;
  HaloSession? _lastSession;

  @override
  void initState() {
    super.initState();
    _lastSession = widget.controller.session;
    widget.controller.addListener(_handleControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerChanged);
    _themeController?.dispose();
    super.dispose();
  }

  void _handleControllerChanged() {
    final currentSession = widget.controller.session;
    final last = _lastSession;
    final signedOut = last != null && currentSession == null;
    final siteChanged =
        last != null &&
        currentSession != null &&
        (last.siteUrl != currentSession.siteUrl ||
            last.username != currentSession.username);
    if (signedOut || siteChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigatorKey.currentState?.popUntil((route) => route.isFirst);
      });
    }
    _lastSession = currentSession;
  }

  M3EThemeController _themeControllerFor() {
    if (_themeController != null && _appliedThemeMode == ThemeMode.light) {
      return _themeController!;
    }
    final previous = _themeController;
    final next = M3EThemeController();
    // Temporarily force light mode across the entire app until dark mode polish returns.
    next.setBrightness(Brightness.light);
    _themeController = next;
    _appliedThemeMode = ThemeMode.light;
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    return next;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final m3eController = _themeControllerFor();
        final Widget home;
        if (controller.initializing) {
          home = const _LaunchSplash();
        } else if (controller.isAuthenticated) {
          home = HomeShell(
            key: ValueKey(
              'shell-${controller.session!.siteUrl}-${controller.siteRevision}',
            ),
            controller: controller,
          );
        } else {
          home = AuthScreen(
            key: const ValueKey('auth'),
            controller: controller,
          );
        }

        final colorPrefs = controller.colorPreferences;
        final preset = resolveMiniHaloPreset(colorPrefs.seedColorKey);
        return M3EMaterialApp(
          title: 'MiniHalo',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          data: buildMiniHaloThemeData(seedColor: preset.seedColor),
          autoTheming: false,
          initialTheme: Brightness.light,
          dynamicColoring: colorPrefs.useDynamicColor,
          controller: m3eController,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: home,
        );
      },
    );
  }
}

class _LaunchSplash extends StatelessWidget {
  const _LaunchSplash();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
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
            const SizedBox(height: 20),
            const M3ELoadingIndicator(),
          ],
        ),
      ),
    );
  }
}
