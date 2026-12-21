import 'package:material_ui/material_ui.dart';

import '../../../models/halo_attachment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/state_views.dart';

class AttachmentListItem extends StatelessWidget {
  const AttachmentListItem({
    super.key,
    required this.attachment,
    required this.session,
    required this.groupLabel,
    required this.policyLabel,
    required this.busy,
    this.selected = false,
  });

  final HaloAttachment attachment;
  final HaloSession session;
  final String groupLabel;
  final String policyLabel;
  final bool busy;
  final bool selected;

  IconData get _fallbackIcon {
    if (attachment.isVideo) return Icons.videocam_outlined;
    if (attachment.isAudio) return Icons.audiotrack_rounded;
    if (attachment.mediaType.toLowerCase() == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (attachment.isDocument) return Icons.description_outlined;
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final thumbUrl = session.resolveAssetUrl(
      attachment.bestThumbnail ?? attachment.permalink,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 46,
              height: 46,
              child: attachment.isImage && thumbUrl != null
                  ? HaloImage(
                      url: thumbUrl,
                      siteUrl: session.siteUrl,
                      width: 46,
                      height: 46,
                      borderRadius: BorderRadius.zero,
                      fallbackIcon: Icons.broken_image_outlined,
                    )
                  : Container(
                      color: colors.surfaceContainerHigh,
                      child: Icon(
                        _fallbackIcon,
                        size: 24,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatFileSize(attachment.size)} · ${attachment.typeLabel}'
                  '${attachment.extension.isNotEmpty ? ' · ${attachment.extension}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$groupLabel · $policyLabel'
                  '${attachment.createdAt != null ? ' · ${formatRelativeTime(attachment.createdAt)}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (busy)
            AppInlineLoader(size: 18)
          else if (selected)
            Icon(Icons.check_circle_rounded, size: 21, color: colors.primary)
          else
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.onSurfaceVariant,
            ),
        ],
      ),
    );
  }
}
