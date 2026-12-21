import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/comment_list_controller.dart';
import '../../../models/halo_comment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/app_feedback.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/state_views.dart';
import '../../browser/in_app_browser_screen.dart';

class CommentDetailSheet extends StatefulWidget {
  const CommentDetailSheet({
    super.key,
    required this.controller,
    required this.comment,
    required this.session,
    this.onChanged,
  });

  final CommentListController controller;
  final HaloComment comment;
  final HaloSession session;
  final VoidCallback? onChanged;

  @override
  State<CommentDetailSheet> createState() => _CommentDetailSheetState();
}

class _CommentDetailSheetState extends State<CommentDetailSheet> {
  late HaloComment _comment;
  final _replyController = TextEditingController();
  final _replyFocus = FocusNode();
  final Set<String> _busyReplyNames = <String>{};

  List<HaloReply> _replies = const [];
  bool _loadingReplies = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  bool _commentBusy = false;
  bool _sendingReply = false;
  String? _repliesError;
  HaloReply? _replyTarget;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _comment = widget.comment;
    _loadReplies();
  }

  @override
  void dispose() {
    _replyController.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  Future<void> _loadReplies({bool loadMore = false}) async {
    if (loadMore) {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loadingReplies = true;
        _repliesError = null;
      });
    }
    final page = loadMore ? _page + 1 : 1;
    try {
      final result = await widget.controller.fetchReplies(
        _comment.name,
        page: page,
        size: 50,
      );
      if (!mounted) return;
      setState(() {
        if (loadMore) {
          final existing = _replies.map((item) => item.name).toSet();
          _replies = [
            ..._replies,
            ...result.items.where((item) => existing.add(item.name)),
          ];
        } else {
          _replies = result.items;
        }
        _page = page;
        _hasMore = result.hasNext;
        _repliesError = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _repliesError = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() {
          _loadingReplies = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _runCommentAction(
    Future<void> Function() action, {
    HaloComment? next,
    bool closeAfter = false,
  }) async {
    if (_commentBusy) return;
    setState(() => _commentBusy = true);
    try {
      await action();
      if (!mounted) return;
      if (next != null) setState(() => _comment = next);
      widget.onChanged?.call();
      if (closeAfter) {
        Navigator.of(context).pop(true);
        return;
      }
      await _loadReplies();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _commentBusy = false);
    }
  }

  Future<void> _approveComment() {
    return _runCommentAction(
      () => widget.controller.approveComment(_comment),
      next: _comment.copyWith(approved: true),
    );
  }

  Future<void> _toggleCommentHidden() {
    final hide = !_comment.hidden;
    return _runCommentAction(
      () => hide
          ? widget.controller.hideComment(_comment)
          : widget.controller.showComment(_comment),
      next: _comment.copyWith(hidden: hide),
    );
  }

  Future<void> _deleteComment() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除这条评论？',
      message: '评论及其所有回复会被永久删除，且无法恢复。',
      confirmLabel: '删除评论',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _runCommentAction(
      () => widget.controller.deleteComment(_comment),
      closeAfter: true,
    );
  }

  Future<void> _sendReply() async {
    if (_sendingReply) return;
    final raw = _replyController.text.trim();
    if (raw.isEmpty) {
      showAppSnack(context, '请输入回复内容', isError: true);
      return;
    }
    setState(() => _sendingReply = true);
    try {
      await widget.controller.createReply(
        _comment.name,
        raw,
        quoteReply: _replyTarget?.name,
      );
      if (!mounted) return;
      _replyController.clear();
      setState(() {
        _replyTarget = null;
        _comment = _comment.copyWith(replyCount: _comment.replyCount + 1);
      });
      widget.onChanged?.call();
      await _loadReplies();
    } catch (e) {
      // Keep the draft so the user can retry.
      if (mounted) showAppSnack(context, '发送失败：$e', isError: true);
    } finally {
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  Future<void> _replyAction(HaloReply reply, String action) async {
    if (_busyReplyNames.contains(reply.name)) return;
    if (action == 'delete') {
      final confirmed = await showAppConfirmDialog(
        context,
        title: '删除这条回复？',
        message: '回复删除后无法恢复。',
        confirmLabel: '删除回复',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    _busyReplyNames.add(reply.name);
    setState(() {});
    try {
      switch (action) {
        case 'approve':
          await widget.controller.approveReply(reply);
          break;
        case 'hide':
          await widget.controller.hideReply(reply, hidden: true);
          break;
        case 'show':
          await widget.controller.hideReply(reply, hidden: false);
          break;
        case 'delete':
          await widget.controller.deleteReply(reply);
          break;
      }
      if (!mounted) return;
      widget.onChanged?.call();
      await _loadReplies();
    } catch (e) {
      if (mounted) showAppSnack(context, e.toString(), isError: true);
    } finally {
      _busyReplyNames.remove(reply.name);
      if (mounted) setState(() {});
    }
  }

  void _startQuote(HaloReply reply) {
    setState(() => _replyTarget = reply);
    _replyFocus.requestFocus();
  }

  Future<void> _copy(String value, String label) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (mounted) showAppSnack(context, '$label已复制');
  }

  Future<void> _openExternal(String? link) async {
    final raw = link?.trim() ?? '';
    if (raw.isEmpty) return;
    await openInAppBrowser(
      context,
      url: raw,
      baseUrl: widget.session.siteUrl,
      title: _comment.subjectTitle ?? '评论原文',
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final available =
        media.size.height - media.viewInsets.bottom - media.padding.top - 24;
    final sheetHeight = media.size.height * 0.88 < available
        ? media.size.height * 0.88
        : available.clamp(300.0, double.infinity);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: sheetHeight,
          child: Column(
            children: [
              _buildHeader(context),
              const Divider(height: 1),
              Expanded(child: _buildScrollBody(context)),
              _buildComposer(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '评论详情',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (_commentBusy)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: AppInlineLoader(size: 18),
            )
          else
            IconButton(
              tooltip: '删除评论',
              onPressed: _deleteComment,
              icon: Icon(Icons.delete_outline_rounded, color: colors.error),
            ),
          IconButton(
            tooltip: '关闭',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollBody(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.only(top: 14, bottom: 18),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _avatar(
                    context,
                    _comment.authorName,
                    _comment.authorAvatar,
                    42,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _comment.authorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 7),
                            AppStatusPill(
                              label: _comment.statusLabel,
                              color: _comment.hidden
                                  ? colors.error
                                  : _comment.approved
                                  ? colors.primary
                                  : colors.tertiary,
                              dense: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatRelativeTime(_comment.createdAt),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                _comment.content,
                style: const TextStyle(fontSize: 14.5, height: 1.6),
              ),
              const SizedBox(height: 14),
              if (_comment.authorEmail?.isNotEmpty == true)
                _InfoRow(
                  icon: Icons.mail_outline_rounded,
                  label: _comment.authorEmail!,
                  onCopy: () => _copy(_comment.authorEmail!, '邮箱'),
                ),
              if (_comment.authorWebsite?.isNotEmpty == true)
                _InfoRow(
                  icon: Icons.public_rounded,
                  label: _comment.authorWebsite!,
                  onCopy: () => _copy(_comment.authorWebsite!, '网址'),
                ),
              if (_comment.subjectTitle?.isNotEmpty == true)
                _InfoRow(
                  icon: Icons.article_outlined,
                  label: '《${_comment.subjectTitle}》',
                  onTap: _comment.permalink?.isNotEmpty == true
                      ? () => _openExternal(_comment.permalink)
                      : null,
                  trailingIcon: _comment.permalink?.isNotEmpty == true
                      ? Icons.open_in_new_rounded
                      : null,
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!_comment.approved && !_comment.hidden)
                    _ActionChipButton(
                      icon: Icons.check_circle_outline_rounded,
                      label: '审核通过',
                      highlighted: true,
                      onTap: _commentBusy ? null : _approveComment,
                    ),
                  _ActionChipButton(
                    icon: _comment.hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    label: _comment.hidden ? '取消隐藏' : '隐藏评论',
                    onTap: _commentBusy ? null : _toggleCommentHidden,
                  ),
                  _ActionChipButton(
                    icon: Icons.reply_rounded,
                    label: '回复',
                    onTap: () {
                      setState(() => _replyTarget = null);
                      _replyFocus.requestFocus();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Text(
                    '回复',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${_replies.length}${_hasMore ? '+' : ''}',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        if (_loadingReplies)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: AppInlineLoader(size: 22)),
          )
        else if (_repliesError != null && _replies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: AppErrorView(
              title: '回复加载失败',
              message: _repliesError!,
              onRetry: _loadReplies,
              compact: true,
            ),
          )
        else if (_replies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '还没有回复，写下第一条回复吧。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final reply in _replies) ...[
            _ReplyTile(
              key: ValueKey('comment-reply-${reply.name}'),
              reply: reply,
              session: widget.session,
              busy: _busyReplyNames.contains(reply.name),
              quotedAuthor: _replyTargetAuthor(reply.quoteReply),
              onApprove: () => _replyAction(reply, 'approve'),
              onToggleHidden: () =>
                  _replyAction(reply, reply.hidden ? 'show' : 'hide'),
              onReply: () => _startQuote(reply),
              onDelete: () => _replyAction(reply, 'delete'),
              onOpenPermalink: reply.permalink?.isNotEmpty == true
                  ? () => _openExternal(reply.permalink)
                  : null,
            ),
            const SizedBox(height: 2),
          ],
        if (_repliesError != null && _replies.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Column(
              children: [
                Text(
                  _repliesError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.error, fontSize: 12),
                ),
                TextButton(
                  onPressed: _loadReplies,
                  child: const Text('重试加载回复'),
                ),
              ],
            ),
          ),
        if (_hasMore) ...[
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: _loadingMore
                  ? null
                  : () => _loadReplies(loadMore: true),
              child: Text(_loadingMore ? '加载中…' : '加载更多回复'),
            ),
          ),
        ],
      ],
    );
  }

  String? _replyTargetAuthor(String? replyName) {
    if (replyName == null || replyName.isEmpty) return null;
    for (final item in _replies) {
      if (item.name == replyName) return item.authorName;
    }
    return null;
  }

  Widget _buildComposer(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyTarget != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.format_quote_rounded,
                    size: 15,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '引用回复 ${_replyTarget!.authorName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _replyTarget = null),
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _replyController,
                  focusNode: _replyFocus,
                  enabled: !_sendingReply,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _replyTarget == null
                        ? '回复 ${_comment.authorName}…'
                        : '回复 ${_replyTarget!.authorName}…',
                    isDense: true,
                    filled: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: '发送回复',
                onPressed: _sendingReply ? null : _sendReply,
                icon: _sendingReply
                    ? AppInlineLoader(size: 18)
                    : const Icon(Icons.send_rounded, size: 20),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _avatar(
    BuildContext context,
    String name,
    String? rawAvatar,
    double size,
  ) {
    final colors = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty
        ? '访'
        : String.fromCharCode(name.trim().runes.first);
    return HaloImage(
      url: widget.session.resolveAssetUrl(rawAvatar),
      siteUrl: widget.session.siteUrl,
      width: size,
      height: size,
      borderRadius: BorderRadius.circular(size / 2),
      backgroundColor: colors.secondaryContainer,
      fallback: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w700,
            color: colors.onSecondaryContainer,
          ),
        ),
      ),
    );
  }
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile({
    super.key,
    required this.reply,
    required this.session,
    required this.busy,
    required this.quotedAuthor,
    required this.onApprove,
    required this.onToggleHidden,
    required this.onReply,
    required this.onDelete,
    this.onOpenPermalink,
  });

  final HaloReply reply;
  final HaloSession session;
  final bool busy;
  final String? quotedAuthor;
  final VoidCallback onApprove;
  final VoidCallback onToggleHidden;
  final VoidCallback onReply;
  final VoidCallback onDelete;
  final VoidCallback? onOpenPermalink;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = reply.hidden
        ? colors.error
        : reply.approved
        ? colors.primary
        : colors.tertiary;
    final initial = reply.authorName.trim().isEmpty
        ? '访'
        : String.fromCharCode(reply.authorName.trim().runes.first);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 13, 18, 13),
      decoration: BoxDecoration(color: colors.surfaceContainerLow),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HaloImage(
            url: session.resolveAssetUrl(reply.authorAvatar),
            siteUrl: session.siteUrl,
            width: 32,
            height: 32,
            borderRadius: BorderRadius.circular(16),
            backgroundColor: colors.secondaryContainer,
            fallback: Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: colors.onSecondaryContainer,
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        reply.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AppStatusPill(
                      label: reply.statusLabel,
                      color: statusColor,
                      dense: true,
                    ),
                    const Spacer(),
                    Text(
                      formatRelativeTime(reply.createdAt),
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (reply.quoteReply?.isNotEmpty == true) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        size: 13,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          quotedAuthor == null
                              ? '引用了一条回复'
                              : '回复 @$quotedAuthor',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  reply.content,
                  style: const TextStyle(fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (!reply.approved && !reply.hidden)
                      _ActionChipButton(
                        icon: Icons.check_circle_outline_rounded,
                        label: '通过',
                        highlighted: true,
                        onTap: busy ? null : onApprove,
                      ),
                    _ActionChipButton(
                      icon: reply.hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      label: reply.hidden ? '显示' : '隐藏',
                      onTap: busy ? null : onToggleHidden,
                    ),
                    _ActionChipButton(
                      icon: Icons.reply_rounded,
                      label: '回复',
                      onTap: busy ? null : onReply,
                    ),
                    if (onOpenPermalink != null)
                      _ActionIconButton(
                        tooltip: '打开回复链接',
                        icon: Icons.open_in_new_rounded,
                        onTap: busy ? null : onOpenPermalink!,
                      ),
                    _ActionIconButton(
                      tooltip: '删除回复',
                      icon: Icons.delete_outline_rounded,
                      color: colors.error,
                      onTap: busy ? null : onDelete,
                    ),
                    if (busy) AppInlineLoader(size: 15),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    this.onCopy,
    this.onTap,
    this.trailingIcon,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onCopy;
  final VoidCallback? onTap;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Icon(icon, size: 16, color: colors.onSurfaceVariant),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            if (onCopy != null)
              IconButton(
                tooltip: '复制',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 16),
              ),
            if (trailingIcon != null)
              Icon(trailingIcon, size: 15, color: colors.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: highlighted
          ? colors.primaryContainer.withValues(alpha: 0.8)
          : colors.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: onTap == null
                    ? colors.onSurface.withValues(alpha: 0.3)
                    : highlighted
                    ? colors.onPrimaryContainer
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: onTap == null
                      ? colors.onSurface.withValues(alpha: 0.3)
                      : highlighted
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionIconButton extends StatelessWidget {
  const _ActionIconButton({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.color,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            icon,
            size: 17,
            color: onTap == null
                ? colors.onSurface.withValues(alpha: 0.3)
                : (color ?? colors.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}
