import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/dashboard_controller.dart';
import '../controllers/post_list_controller.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/editor/editor_screen.dart';
import '../features/posts/post_list_screen.dart';
import '../features/posts/widgets/new_post_sheet.dart';
import '../models/halo_post.dart';
import '../services/halo_api.dart';
import '../widgets/app_feedback.dart';
import 'app_controller.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final HaloApi _api;
  late final DashboardController _dashboard;
  late final PostListController _posts;
  final Set<int> _visitedTabs = <int>{0};
  int _tabIndex = 0;
  bool _creatingPost = false;

  @override
  void initState() {
    super.initState();
    _api = widget.controller.requireApi;
    _dashboard = DashboardController(
      api: _api,
      storage: widget.controller.storage,
    );
    _posts = PostListController(api: _api);
    _dashboard.load();
  }

  @override
  void dispose() {
    _dashboard.dispose();
    _posts.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    if (index == _tabIndex) return;
    setState(() {
      _tabIndex = index;
      _visitedTabs.add(index);
    });
    if (index == 1) _posts.ensureLoaded();
  }

  Future<void> _refreshAll() async {
    await _dashboard.refresh();
    if (_visitedTabs.contains(1)) {
      await _posts.refreshSilently();
    }
  }

  void _onListDataChanged() {
    _dashboard.refresh();
  }

  Future<void> _openEditor(HaloPostSummary post) async {
    try {
      await widget.controller.storage.saveLastPostName(post.name);
    } catch (_) {
      // Editing can continue even if "continue editing" cannot be remembered.
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          api: _api,
          session: widget.controller.session!,
          storage: widget.controller.storage,
          post: post,
          onSessionExpired: widget.controller.handleUnauthorized,
        ),
      ),
    );
    if (!mounted) return;
    await _refreshAll();
  }

  Future<void> _createPost() async {
    if (_creatingPost) return;
    final title = await showNewPostTitleSheet(context);
    if (title == null || !mounted) return;
    setState(() => _creatingPost = true);
    showAppSnack(context, '正在创建草稿…');
    try {
      final draft = await _api.createDraft(
        title: title.trim().isEmpty ? null : title.trim(),
      );
      if (!mounted) return;
      await _openEditor(draft);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '创建草稿失败：$e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _creatingPost = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          DashboardScreen(
            controller: _dashboard,
            session: controller.session!,
            themeMode: controller.themeMode,
            onThemeModeChanged: controller.setThemeMode,
            onLogout: () => controller.logout(),
            onOpenPosts: () => _selectTab(1),
            onCreatePost: _createPost,
            onOpenEditor: _openEditor,
          ),
          if (_visitedTabs.contains(1))
            PostListScreen(
              controller: _posts,
              session: controller.session!,
              onCreatePost: _createPost,
              onOpenEditor: _openEditor,
              onDataChanged: _onListDataChanged,
            )
          else
            const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: M3ENavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: _selectTab,
        destinations: const [
          M3ENavigationBarDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: '仪表盘',
          ),
          M3ENavigationBarDestination(
            icon: Icon(Icons.article_outlined),
            selectedIcon: Icon(Icons.article_rounded),
            label: '文章',
          ),
        ],
      ),
    );
  }
}
