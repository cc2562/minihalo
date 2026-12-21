import 'package:material_ui/material_ui.dart';

import 'models/halo_session.dart';
import 'screens/auth_screen.dart';
import 'screens/post_list_screen.dart';
import 'services/auth_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MiniHaloApp());
}

class MiniHaloApp extends StatelessWidget {
  const MiniHaloApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MiniHalo 原型',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: .fromSeed(seedColor: const Color(0xFF4A86E8)),
        useMaterial3: true,
      ),
      home: const _BootstrapGate(),
    );
  }
}

class _BootstrapGate extends StatefulWidget {
  const _BootstrapGate();

  @override
  State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
  final AuthStorageService _storage = AuthStorageService();
  late final Future<HaloSiteConfig?> _sessionFuture;

  @override
  void initState() {
    super.initState();
    _sessionFuture = _storage.loadSession();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<HaloSiteConfig?>(
      future: _sessionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final session = snapshot.data;
        if (session != null) {
          return PostListScreen(session: session, storage: _storage);
        }
        return AuthScreen(storage: _storage);
      },
    );
  }
}
