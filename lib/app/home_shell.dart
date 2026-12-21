import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../controllers/attachment_controller.dart';
import '../controllers/comment_list_controller.dart';
import '../controllers/dashboard_controller.dart';
import '../controllers/post_list_controller.dart';
import '../features/attachments/attachment_screen.dart';
import '../features/comments/comment_list_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/editor/editor_screen.dart';
import '../features/posts/post_list_screen.dart';
import '../features/posts/widgets/new_post_sheet.dart';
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
  final Set<int> _visitedTabs = <int>{0};
  final ValueNotifier<CommentOpenRequest?> _commentOpenRequest = ValueNotifier(
    null,
  );
  int _commentRequestId = 0;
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
    _comments = CommentListController(api: _api);
    _attachments = AttachmentController(api: _api);
    _dashboard.load();
  }

  @override
  void dispose() {
    _commentOpenRequest.dispose();
    _dashboard.dispose();
    _posts.dispose();
    _comments.dispose();
    _attachments.dispose();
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
            onOpenComments: () =>
                _openComments(filter: CommentStatusFilter.all),
            onOpenPendingComments: () =>
                _openComments(filter: CommentStatusFilter.pending),
            onOpenRecentComment: (comment) => _openComments(detail: comment),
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
          if (_visitedTabs.contains(2))
            CommentListScreen(
              controller: _comments,
              session: controller.session!,
              onDataChanged: _onCommentsChanged,
              openRequest: _commentOpenRequest,
            )
          else
            const SizedBox.shrink(),
          if (_visitedTabs.contains(3))
            AttachmentScreen(
              controller: _attachments,
              session: controller.session!,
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
