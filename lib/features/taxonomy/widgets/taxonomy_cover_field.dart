import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/halo_session.dart';
import '../../../services/halo_api.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/segmented_list.dart';
import '../../attachments/widgets/attachment_picker_sheet.dart';

class TaxonomyCoverField extends StatelessWidget {
  const TaxonomyCoverField({
    super.key,
    required this.cover,
    required this.session,
    required this.api,
    required this.onChanged,
    this.label = '封面',
  });

  final String cover;
  final HaloSession session;
  final HaloApi api;
  final ValueChanged<String> onChanged;
  final String label;

  Future<void> _pickCover(BuildContext context) async {
    final picked = await showAttachmentPickerSheet(
      context,
      api: api,
      session: session,
      multiSelect: false,
      accepts: 'image/*',
      title: '选择$label',
    );
    if (picked == null || picked.isEmpty) return;
    final attachment = picked.first;
    final raw = (attachment.permalink ?? attachment.bestThumbnail ?? '').trim();
    if (raw.isNotEmpty) onChanged(raw);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final resolved = session.resolveAssetUrl(cover);
    final hasCover = cover.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            HaloImage(
              url: resolved,
              siteUrl: session.siteUrl,
              width: 72,
              height: 48,
              borderRadius: BorderRadius.circular(10),
              fallbackIcon: Icons.photo_size_select_actual_outlined,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasCover ? '已选择封面图片' : '未设置封面',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '从附件库快速选择图片',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (hasCover)
              IconButton(
                tooltip: '清除$label',
                onPressed: () => onChanged(''),
                icon: const Icon(Icons.close_rounded),
              ),
            m3eButton(
              label: hasCover ? '更换' : '选择',
              icon: Icons.photo_library_outlined,
              style: M3EButtonStyle.tonal,
              onPressed: () => _pickCover(context),
            ),
          ],
        ),
      ],
    );
  }
}
