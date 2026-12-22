import 'package:flutter/gestures.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/halo_moment.dart';
import '../../../models/halo_session.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/halo_image.dart';
import '../../../widgets/m3e_dropdown_field.dart';
import '../../../widgets/state_views.dart';

enum _MomentCardAction { edit, toggleVisibility, delete }

class MomentCard extends StatelessWidget {
  const MomentCard({
    super.key,
    required this.moment,
    required this.session,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleVisibility,
    required this.onOpenLink,
    this.onTagTap,
  });

  final HaloMoment moment;
  final HaloSession session;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleVisibility;
  final ValueChanged<String> onOpenLink;
  final ValueChanged<String>? onTagTap;

  Future<void> _handleAction(
    BuildContext context,
    _MomentCardAction action,
  ) async {
    switch (action) {
      case _MomentCardAction.edit:
        onEdit();
        return;
      case _MomentCardAction.toggleVisibility:
        onToggleVisibility();
        return;
      case _MomentCardAction.delete:
        onDelete();
        return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatarFallback = _MomentAvatarFallback(name: moment.authorName);
    return M3ECard(
      variant: M3ECardVariant.filled,
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipPath(
                  clipper: const M3EShapeClipper(M3EShapeKind.cookie9Sided),
                  child: HaloImage(
                    url: session.resolveAssetUrl(moment.authorAvatar),
                    siteUrl: session.siteUrl,
                    width: 38,
                    height: 38,
                    borderRadius: BorderRadius.zero,
                    backgroundColor: colors.secondaryContainer,
                    fallback: avatarFallback,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        moment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatRelativeTime(
                          moment.releaseTime ?? moment.createdAt,
                        ),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                AppStatusPill(
                  label: moment.visibilityLabel,
                  color: moment.isPublic ? colors.primary : colors.tertiary,
                  dense: true,
                  icon: moment.isPublic
                      ? Icons.public_rounded
                      : Icons.lock_outline_rounded,
                ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: AppInlineLoader(size: 17),
                  )
                else
                  M3EIconMenuButton(
                    tooltip: '更多操作',
                    children: [
                      M3EMenuEntry(
                        label: '编辑瞬间',
                        leading: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _handleAction(
                          context,
                          _MomentCardAction.edit,
                        ),
                      ),
                      M3EMenuEntry(
                        label: moment.isPublic ? '设为私有' : '设为公开',
                        leading: Icon(
                          moment.isPublic
                              ? Icons.lock_outline_rounded
                              : Icons.public_rounded,
                          size: 20,
                        ),
                        onPressed: () => _handleAction(
                          context,
                          _MomentCardAction.toggleVisibility,
                        ),
                      ),
                      const M3EMenuDivider(),
                      M3EMenuEntry(
                        label: '删除瞬间',
                        leading: Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: colors.error,
                        ),
                        onPressed: () =>
                            _handleAction(context, _MomentCardAction.delete),
                      ),
                    ],
                  ),
              ],
            ),
            if (moment.plainContent.isNotEmpty) ...[
              const SizedBox(height: 10),
              _MomentRichText(
                text: moment.plainContent,
                onOpenLink: onOpenLink,
              ),
            ],
            if (moment.media.isNotEmpty) ...[
              const SizedBox(height: 11),
              _MomentMediaGrid(
                media: moment.media,
                session: session,
                onTap: (index) => _openMediaViewer(
                  context,
                  media: moment.media,
                  initialIndex: index,
                  session: session,
                ),
              ),
            ],
            if (moment.tags.isNotEmpty) ...[
              const SizedBox(height: 11),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final tag in moment.tags)
                    _MomentTagChip(
                      label: tag,
                      onTap: onTagTap == null ? null : () => onTagTap!(tag),
                    ),
                ],
              ),
            ],
            if ((moment.commentCount ?? 0) > 0 ||
                (moment.likeCount ?? 0) > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  if ((moment.commentCount ?? 0) > 0)
                    _MomentMeta(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: '${moment.commentCount} 条评论',
                    ),
                  if ((moment.commentCount ?? 0) > 0 &&
                      (moment.likeCount ?? 0) > 0)
                    const SizedBox(width: 12),
                  if ((moment.likeCount ?? 0) > 0)
                    _MomentMeta(
                      icon: Icons.favorite_border_rounded,
                      label: '${moment.likeCount} 次点赞',
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MomentAvatarFallback extends StatelessWidget {
  const _MomentAvatarFallback({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final trimmed = name.trim();
    final glyph = trimmed.isEmpty
        ? 'H'
        : String.fromCharCode(trimmed.runes.first).toUpperCase();
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.primaryContainer),
      child: Center(
        child: Text(
          glyph,
          style: TextStyle(
            color: colors.onPrimaryContainer,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _MomentTagChip extends StatelessWidget {
  const _MomentTagChip({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.secondaryContainer,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          child: Text(
            '#$label',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class _MomentMeta extends StatelessWidget {
  const _MomentMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11.5, color: color)),
      ],
    );
  }
}

class _MomentRichText extends StatefulWidget {
  const _MomentRichText({required this.text, required this.onOpenLink});

  final String text;
  final ValueChanged<String> onOpenLink;

  @override
  State<_MomentRichText> createState() => _MomentRichTextState();
}

class _MomentRichTextState extends State<_MomentRichText> {
  final Map<String, TapGestureRecognizer> _recognizers = {};
  static final RegExp _urlPattern = RegExp(r'https?://[^\s]+');

  TapGestureRecognizer _recognizerFor(String url) {
    return _recognizers.putIfAbsent(url, () {
      return TapGestureRecognizer()..onTap = () => widget.onOpenLink(url);
    });
  }

  @override
  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = widget.text;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _urlPattern.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final url = match.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: colors.primary,
          ),
          recognizer: _recognizerFor(url),
        ),
      );
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(
      TextSpan(
        style: TextStyle(
          fontSize: 14.5,
          height: 1.55,
          color: colors.onSurface,
        ),
        children: spans,
      ),
    );
  }
}

class _MomentMediaGrid extends StatelessWidget {
  const _MomentMediaGrid({
    required this.media,
    required this.session,
    required this.onTap,
  });

  final List<HaloMomentMedium> media;
  final HaloSession session;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    if (media.length == 1) {
      return SizedBox(
        height: 190,
        width: double.infinity,
        child: _MomentMediaTile(
          medium: media.first,
          session: session,
          index: 0,
          onTap: () => onTap(0),
        ),
      );
    }
    final columns = media.length == 2 || media.length == 4 ? 2 : 3;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: media.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, index) => _MomentMediaTile(
        medium: media[index],
        session: session,
        index: index,
        onTap: () => onTap(index),
      ),
    );
  }
}

class _MomentMediaTile extends StatelessWidget {
  const _MomentMediaTile({
    required this.medium,
    required this.session,
    required this.index,
    required this.onTap,
  });

  final HaloMomentMedium medium;
  final HaloSession session;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final url = session.resolveAssetUrl(medium.url) ?? medium.url;
    final Widget content;
    if (medium.isPhoto) {
      content = SizedBox.expand(
        child: HaloImage(
          url: url,
          siteUrl: session.siteUrl,
          width: double.infinity,
          height: double.infinity,
          fit: BoxFit.cover,
          borderRadius: BorderRadius.zero,
          fallbackIcon: Icons.broken_image_outlined,
        ),
      );
    } else {
      content = ColoredBox(
        color: colors.surfaceContainerHigh,
        child: Center(
          child: Icon(
            medium.isVideo
                ? Icons.play_circle_outline_rounded
                : Icons.audiotrack_rounded,
            size: 34,
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              content,
              if (!medium.isPhoto)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colors.scrim.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      medium.isVideo
                          ? Icons.play_arrow_rounded
                          : Icons.graphic_eq_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _openMediaViewer(
  BuildContext context, {
  required List<HaloMomentMedium> media,
  required int initialIndex,
  required HaloSession session,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _MomentMediaViewerPage(
        media: media,
        initialIndex: initialIndex,
        session: session,
      ),
    ),
  );
}

class _MomentMediaViewerPage extends StatefulWidget {
  const _MomentMediaViewerPage({
    required this.media,
    required this.initialIndex,
    required this.session,
  });

  final List<HaloMomentMedium> media;
  final int initialIndex;
  final HaloSession session;

  @override
  State<_MomentMediaViewerPage> createState() => _MomentMediaViewerPageState();
}

class _MomentMediaViewerPageState extends State<_MomentMediaViewerPage> {
  late final PageController _pageController;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.media.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final medium = widget.media[_index];
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.media.length > 1
              ? '${_index + 1} / ${widget.media.length}'
              : '查看图片',
          style: const TextStyle(fontSize: 16),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.media.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) {
                final item = widget.media[index];
                final itemUrl =
                    widget.session.resolveAssetUrl(item.url) ?? item.url;
                if (!item.isPhoto) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.isVideo
                                ? Icons.play_circle_outline_rounded
                                : Icons.audiotrack_rounded,
                            size: 72,
                            color: Colors.white70,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            item.alt.isNotEmpty ? item.alt : itemUrl,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: HaloImage(
                      url: itemUrl,
                      siteUrl: widget.session.siteUrl,
                      width: MediaQuery.sizeOf(context).width,
                      height: MediaQuery.sizeOf(context).height * 0.72,
                      fit: BoxFit.contain,
                      backgroundColor: Colors.transparent,
                      borderRadius: BorderRadius.zero,
                      fallbackIcon: Icons.broken_image_outlined,
                    ),
                  ),
                );
              },
            ),
          ),
          if (medium.caption.isNotEmpty || medium.alt.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Text(
                  medium.caption.isNotEmpty ? medium.caption : medium.alt,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
