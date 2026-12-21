import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_ui/material_ui.dart';

class HaloImage extends StatefulWidget {
  const HaloImage({
    super.key,
    required this.url,
    required this.siteUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.fallbackIcon = Icons.image_outlined,
    this.fallback,
    this.backgroundColor,
  });

  final String? url;
  final String siteUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius borderRadius;
  final IconData fallbackIcon;
  final Widget? fallback;
  final Color? backgroundColor;

  @override
  State<HaloImage> createState() => _HaloImageState();
}

class _HaloImageState extends State<HaloImage> {
  late Future<Map<String, String>> _headersFuture;

  @override
  void initState() {
    super.initState();
    _headersFuture = _loadHeaders();
  }

  @override
  void didUpdateWidget(covariant HaloImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.siteUrl != widget.siteUrl) {
      _headersFuture = _loadHeaders();
    }
  }

  Future<Map<String, String>> _loadHeaders() async {
    final url = widget.url?.trim() ?? '';
    if (url.isEmpty) return const {};
    final imageUri = Uri.tryParse(url);
    final siteUri = Uri.tryParse(widget.siteUrl);
    if (imageUri == null || siteUri == null) return const {};
    if (imageUri.host != siteUri.host) return const {};
    try {
      final cookies = await CookieManager.instance().getCookies(
        url: WebUri(widget.siteUrl),
      );
      if (cookies.isEmpty) return const {};
      return {'Cookie': cookies.map((c) => '${c.name}=${c.value}').join('; ')};
    } catch (_) {
      return const {};
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final background = widget.backgroundColor ?? colors.surfaceContainerHighest;
    final url = widget.url?.trim() ?? '';
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Container(
        width: widget.width,
        height: widget.height,
        color: background,
        alignment: Alignment.center,
        child: url.isEmpty
            ? _placeholder(colors)
            : FutureBuilder<Map<String, String>>(
                future: _headersFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return _placeholder(colors);
                  return Image.network(
                    url,
                    width: widget.width,
                    height: widget.height,
                    fit: widget.fit,
                    headers: snapshot.data!.isEmpty ? null : snapshot.data,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => _placeholder(colors),
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return _placeholder(colors);
                    },
                  );
                },
              ),
      ),
    );
  }

  Widget _placeholder(ColorScheme colors) {
    final custom = widget.fallback;
    if (custom != null) return custom;
    return Icon(
      widget.fallbackIcon,
      color: colors.onSurfaceVariant,
      size: (widget.width != null && widget.width! < 48) ? 20 : 28,
    );
  }
}
