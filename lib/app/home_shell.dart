import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/attachment_controller.dart';
import '../controllers/comment_list_controller.dart';
import '../controllers/dashboard_controller.dart';
import '../controllers/link_list_controller.dart';
import '../controllers/moment_list_controller.dart';
import '../controllers/post_list_controller.dart';
import '../controllers/single_page_list_controller.dart';
import '../controllers/taxonomy_controller.dart';
import '../features/attachments/attachment_screen.dart';
import '../features/comments/comment_list_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/editor/editor_screen.dart';
import '../features/links/links_screen.dart';
import '../features/moments/moment_list_screen.dart';
import '../features/posts/post_list_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/single_pages/single_page_list_screen.dart';
import '../features/sites/site_switcher_sheet.dart';
import '../features/taxonomy/taxonomy_screen.dart';
import '../models/editor_target.dart';
import '../models/halo_comment.dart';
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
  late final CommentListController _comments;
  late final AttachmentController _attachments;
  late final SinglePageListController _singlePages;
  late final TaxonomyController _taxonomy;
  late final MomentListController _moments;
  late final LinkListController _links;
  final Set<int> _visitedTabs = <int>{0};
  final ValueNotifier<CommentOpenRequest?> _commentOpenRequest = ValueNotifier(
    null,
  );
  int _commentRequestId = 0;
  int _tabIndex = 0;
  bool _creatingPost = false;
  bool _creatingSinglePage = false;

  @override
  void initState() {
    super.initState();
    _api = widget.controller.requireApi;
    _dashboard = DashboardController(
      api: _api,
      storage: widget.controller.storage,
    );
    _posts = PostListController(api: _api);
    _comments = CommentListController(api: _api);
    _attachments = AttachmentController(api: _api);
    _singlePages = SinglePageListController(api: _api);
    _taxonomy = TaxonomyController(api: _api);
    _moments = MomentListController(api: _api);
    _links = LinkListController(api: _api);
    _dashboard.load();
  }

  @override
  void dispose() {
    _commentOpenRequest.dispose();
    _dashboard.dispose();
    _posts.dispose();
    _comments.dispose();
    _attachments.dispose();
    _singlePages.dispose();
    _taxonomy.dispose();
    _moments.dispose();
    _links.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    if (index == _tabIndex) return;
    setState(() {
      _tabIndex = index;
      _visitedTabs.add(index);
    });
    switch (index) {
      case 1:
        _posts.ensureLoaded();
        break;
      case 2:
        _comments.ensureLoaded();
        break;
      case 3:
        _attachments.ensureLoaded();
        break;
      case 0:
        break;
    }
  }

  Future<void> _refreshAll() async {
    await _dashboard.refresh();
    if (_visitedTabs.contains(1)) {
      await _posts.refreshSilently();
    }
  }

  Future<void> _openEditor(
    HaloPostSummary post, {
    EditorTargetType target = EditorTargetType.post,
    bool fromSinglePageRoute = false,
  }) async {
    final appController = widget.controller;
    final session = appController.session;
    if (session == null) return;
    final storage = appController.storage;
    final localDrafts = appController.localDrafts;
    final preferences = appController.editorPreferences;
    final onSessionExpired = appController.handleUnauthorized;
    if (target == EditorTargetType.post) {
      try {
        await storage.saveLastPostName(post.name);
      } catch (_) {
        // Editing can continue even if "continue editing" cannot be remembered.
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EditorScreen(
          api: _api,
          session: session,
          storage: storage,
          post: post,
          target: target,
          localDrafts: localDrafts,
          preferences: preferences,
          onSessionExpired: onSessionExpired,
        ),
      ),
    );
    if (!mounted) return;
    if (target == EditorTargetType.singlePage || fromSinglePageRoute) {
      await _singlePages.refreshSilently();
    }
    await _refreshAll();
  }

  Future<void> _createPost() async {
    if (_creatingPost) return;
    setState(() => _creatingPost = true);
    showAppSnack(context, '正在创建草稿…');
    try {
      final draft = await _api.createDraft();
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

  Future<void> _createSinglePage() async {
    if (_creatingSinglePage) return;
    setState(() => _creatingSinglePage = true);
    showAppSnack(context, '正在创建页面草稿…');
    try {
      final draft = await _api.createSinglePageDraft();
      if (!mounted) return;
      await _openEditor(draft, target: EditorTargetType.singlePage);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '创建页面草稿失败：$e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _creatingSinglePage = false);
    }
  }

  Future<void> _openSinglePages() async {
    final session = widget.controller.session;
    if (session == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SinglePageListScreen(
          controller: _singlePages,
          session: session,
          onCreatePage: _createSinglePage,
          onOpenEditor: (page) => _openEditor(
            page,
            target: EditorTargetType.singlePage,
            fromSinglePageRoute: true,
          ),
          onDataChanged: _onListDataChanged,
        ),
      ),
    );
    if (!mounted) return;
    _dashboard.refresh();
  }

  Future<void> _openTaxonomy() async {
    final session = widget.controller.session;
    if (session == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => TaxonomyScreen(
          api: _api,
          controller: _taxonomy,
          session: session,
          onChanged: () => _posts.loadTaxonomy(),
        ),
      ),
    );
    if (!mounted) return;
    _posts.loadTaxonomy();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(controller: widget.controller),
      ),
    );
    if (!mounted) return;
    _dashboard.refresh();
  }

  Future<void> _openMoments() async {
    final session = widget.controller.session;
    if (session == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MomentListScreen(
          controller: _moments,
          api: _api,
          session: session,
          taxonomy: _taxonomy,
        ),
      ),
    );
    if (!mounted) return;
    _dashboard.refresh();
  }

  Future<void> _openSiteSwitcher() async {
    await showSiteSwitcherSheet(
      context,
      controller: widget.controller,
    );
  }

  Future<void> _openLinks() async {
    final session = widget.controller.session;
    if (session == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LinksScreen(
          controller: _links,
          session: session,
        ),
      ),
    );
    if (!mounted) return;
    _dashboard.refresh();
  }

  void _onListDataChanged() {
    _dashboard.refresh();
  }

  void _onCommentsChanged() {
    _dashboard.refresh();
  }

  void _openComments({CommentStatusFilter? filter, HaloComment? detail}) {
    if (filter != null) {
      _comments.setStatus(filter);
    }
    _selectTab(2);
    if (detail != null) {
      final request = CommentOpenRequest(
        id: ++_commentRequestId,
        comment: detail,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _commentOpenRequest.value = request;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final session = controller.session;
    if (session == null) return const SizedBox.shrink();
    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          DashboardScreen(
            controller: _dashboard,
            session: session,
            themeMode: controller.themeMode,
            onThemeModeChanged: controller.setThemeMode,
            onLogout: () => controller.logout(),
            onOpenPosts: () => _selectTab(1),
            onCreatePost: _createPost,
            onOpenEditor: _openEditor,
            onOpenComments: () =>
                _openComments(filter: CommentStatusFilter.all),
            onOpenPendingComments: () =>
                _openComments(filter: CommentStatusFilter.pending),
            onOpenRecentComment: (comment) => _openComments(detail: comment),
            onOpenSinglePages: _openSinglePages,
            onOpenTaxonomy: _openTaxonomy,
            onOpenSettings: _openSettings,
            onOpenMoments: _openMoments,
            onOpenLinks: _openLinks,
            savedSitesCount: controller.savedSites.length,
            onOpenSiteSwitcher: _openSiteSwitcher,
          ),
          if (_visitedTabs.contains(1))
            PostListScreen(
              controller: _posts,
              session: session,
              onCreatePost: _createPost,
              onOpenEditor: _openEditor,
              onDataChanged: _onListDataChanged,
              onOpenSinglePages: _openSinglePages,
              onOpenTaxonomy: _openTaxonomy,
            )
          else
            const SizedBox.shrink(),
          if (_visitedTabs.contains(2))
            CommentListScreen(
              controller: _comments,
              session: session,
              onDataChanged: _onCommentsChanged,
              openRequest: _commentOpenRequest,
            )
          else
            const SizedBox.shrink(),
          if (_visitedTabs.contains(3))
            AttachmentScreen(
              controller: _attachments,
              session: session,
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
          M3ENavigationBarDestination(
            icon: Icon(Icons.forum_outlined),
            selectedIcon: Icon(Icons.forum_rounded),
            label: '评论',
          ),
          M3ENavigationBarDestination(
            icon: Icon(Icons.attach_file_outlined),
            selectedIcon: Icon(Icons.attach_file_rounded),
            label: '附件',
          ),
        ],
      ),
    );
  }
}
