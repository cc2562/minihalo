import 'package:material_ui/material_ui.dart';

import '../../../models/halo_attachment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/halo_image.dart';

class AttachmentGridTile extends StatelessWidget {
  const AttachmentGridTile({
    super.key,
    required this.attachment,
    required this.session,
    this.selected = false,
  });

  final HaloAttachment attachment;
  final HaloSession session;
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
    final previewUrl = session.resolveAssetUrl(
      attachment.bestThumbnail ?? attachment.permalink,
    );
    return Container(
      decoration: BoxDecoration(
        color: selected
            ? colors.secondaryContainer.withValues(alpha: 0.72)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      foregroundDecoration: selected
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.primary, width: 2),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (attachment.isImage && previewUrl != null)
                  Positioned.fill(
                    child: HaloImage(
                      url: previewUrl,
                      siteUrl: session.siteUrl,
                      width: double.infinity,
                      height: double.infinity,
                      fit: BoxFit.cover,
                      borderRadius: BorderRadius.zero,
                      fallbackIcon: Icons.broken_image_outlined,
                    ),
                  )
                else
                  Container(
                    color: colors.surfaceContainerHigh,
                    child: Icon(
                      _fallbackIcon,
                      size: 38,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (attachment.isVideo)
                  Center(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                  ),
                if (selected)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: colors.surface.withValues(alpha: 0.9),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: colors.onPrimary,
                      ),
                    ),
                  ),
                Positioned(
                  left: 6,
                  top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.68),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      attachment.extension,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.35,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  attachment.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatFileSize(attachment.size),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
