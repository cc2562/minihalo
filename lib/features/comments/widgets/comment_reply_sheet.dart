import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../controllers/comment_list_controller.dart';
import '../../../models/halo_comment.dart';
import '../../../widgets/segmented_list.dart';

class CommentReplySheet extends StatefulWidget {
  const CommentReplySheet({
    super.key,
    required this.controller,
    required this.comment,
    this.reply,
  });

  final CommentListController controller;
  final HaloComment comment;
  final HaloReply? reply;

  @override
  State<CommentReplySheet> createState() => _CommentReplySheetState();
}

class _CommentReplySheetState extends State<CommentReplySheet> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = '请输入回复内容');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.controller.createReply(
        widget.comment.name,
        raw,
        quoteReply: widget.reply?.name,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = '发送失败：$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final targetName = widget.reply?.authorName ?? widget.comment.authorName;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 14,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.reply == null ? '回复 $targetName' : '引用回复 $targetName',
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '回复会以当前管理员身份发送，并自动通过审核。',
                style: TextStyle(
                  color: colors.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
              if (widget.reply != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    border: Border(
                      left: BorderSide(color: colors.primary, width: 3),
                    ),
                  ),
                  child: Text(
                    widget.reply!.content,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: true,
                enabled: !_sending,
                minLines: 3,
                maxLines: 6,
                maxLength: 2000,
                textInputAction: TextInputAction.newline,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                decoration: InputDecoration(
                  hintText: '写下回复内容…',
                  alignLabelWithHint: true,
                  errorText: _error,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: m3eButton(
                      label: '取消',
                      onPressed: _sending
                          ? null
                          : () => Navigator.of(context).pop(false),
                      style: M3EButtonStyle.outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: m3eButton(
                      label: _sending ? '发送中…' : '发送回复',
                      icon: Icons.send_rounded,
                      onPressed: _sending ? null : _send,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
