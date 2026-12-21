import 'package:material_ui/material_ui.dart';

import '../models/halo_post.dart';
import '../models/halo_session.dart';
import '../services/auth_storage_service.dart';
import '../services/halo_api_service.dart';
import 'auth_screen.dart';
import 'editor_prototype_screen.dart';

class PostListScreen extends StatefulWidget {
  const PostListScreen({
    super.key,
    required this.session,
    required this.storage,
  });

  final HaloSiteConfig session;
  final AuthStorageService storage;

  @override
  State<PostListScreen> createState() => _PostListScreenState();
}

class _PostListScreenState extends State<PostListScreen> {
  late final HaloApiService _api;
  late HaloSiteConfig _session;
  List<HaloPostSummary> _posts = const [];
  bool _loading = true;
  bool _creatingDraft = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session = widget.session;
    _api = HaloApiService(config: _session);
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await _api.fetchCurrentUser();
      await widget.storage.saveSession(profile);
      final posts = await _api.fetchPosts();
      if (!mounted) return;
      setState(() {
        _session = profile;
        _posts = posts;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createAndOpenTestDraft() async {
    setState(() => _creatingDraft = true);
    try {
      final draft = await _api.createTestDraftPost();
      if (!mounted) return;
      await _openEditor(draft);
      await _loadInitial();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('创建测试草稿失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _creatingDraft = false);
    }
  }

  Future<void> _openEditor(HaloPostSummary post) async {
    await widget.storage.saveLastPostName(post.name);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EditorPrototypeScreen(
          session: _session,
          post: post,
          api: _api,
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await widget.storage.clearSession(keepSiteUrl: true);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => AuthScreen(storage: widget.storage),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('文章列表（原型）', style: TextStyle(fontSize: 17)),
            Text(
              '${_session.preferredName} · ${_session.authMode.label}',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '刷新',
            onPressed: _loading ? null : _loadInitial,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: '切换账号/退出',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _creatingDraft ? null : _createAndOpenTestDraft,
        icon: _creatingDraft
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.note_add_outlined),
        label: const Text('新建测试草稿'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadInitial,
        child: _buildBody(cs),
      ),
    );
  }

  Widget _buildBody(ColorScheme cs) {
    if (_loading && _posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _posts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Icon(Icons.error_outline_rounded, size: 48, color: cs.error),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.error),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: _loadInitial,
              child: const Text('重试'),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _logout,
              child: const Text('返回重新登录'),
            ),
          ),
        ],
      );
    }
    if (_posts.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(32),
        children: const [
          SizedBox(height: 80),
          Center(child: Text('暂无文章，点击右下角“新建测试草稿”开始验证编辑器。')),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: _posts.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final post = _posts[index];
        final timeStr = post.updateTime != null
            ? '${post.updateTime!.year}-${post.updateTime!.month.toString().padLeft(2, '0')}-${post.updateTime!.day.toString().padLeft(2, '0')} '
                  '${post.updateTime!.hour.toString().padLeft(2, '0')}:${post.updateTime!.minute.toString().padLeft(2, '0')}'
            : '';
        return ListTile(
          title: Text(
            post.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${post.published ? (post.inProgress ? '已发布(有草稿修改)' : '已发布') : '草稿'}'
            '${timeStr.isNotEmpty ? ' · $timeStr' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: const Icon(Icons.edit_note_rounded),
          onTap: () => _openEditor(post),
        );
      },
    );
  }
}
