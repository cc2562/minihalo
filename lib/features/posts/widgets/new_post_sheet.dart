import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../widgets/segmented_list.dart';

/// Returns `null` when cancelled, or the optional title (possibly empty).
Future<String?> showNewPostTitleSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _NewPostTitleSheet(),
  );
}

class _NewPostTitleSheet extends StatefulWidget {
  const _NewPostTitleSheet();

  @override
  State<_NewPostTitleSheet> createState() => _NewPostTitleSheetState();
}

class _NewPostTitleSheetState extends State<_NewPostTitleSheet> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '新建文章',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              '可以先写标题，也可以直接进入编辑器。',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              focusNode: _focus,
              textInputAction: TextInputAction.done,
              maxLength: 120,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: '文章标题（可选）',
                hintText: '例如：周末随笔',
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: m3eButton(
                    label: '取消',
                    onPressed: () => Navigator.of(context).pop(),
                    style: M3EButtonStyle.outlined,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: m3eButton(
                    label: '开始写作',
                    icon: Icons.edit_rounded,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
