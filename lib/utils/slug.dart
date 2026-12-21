String slugify(String input) {
  var value = input.trim().toLowerCase();
  value = value.replaceAll(RegExp("['’]"), '');
  value = value.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  value = value.replaceAll(RegExp(r'^-+|-+$'), '');
  return value;
}

/// Produces a Halo-safe slug, falling back to a short timestamp-like suffix
/// when the input has no Latin characters (for example a Chinese-only title).
String normalizeSlug(String input, {required String fallbackPrefix}) {
  final cleaned = slugify(input);
  if (cleaned.isNotEmpty) return cleaned;
  final suffix = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return '$fallbackPrefix-$suffix';
}

bool isValidHexColor(String value) {
  return RegExp(r'^#([a-fA-F0-9]{6}|[a-fA-F0-9]{3})$').hasMatch(value);
}

String normalizeHexColor(String value, {String fallback = '#4A86E8'}) {
  var color = value.trim();
  if (color.isEmpty) return fallback;
  if (!color.startsWith('#')) color = '#$color';
  if (!isValidHexColor(color)) return fallback;
  if (color.length == 4) {
    color =
        '#${color[1]}${color[1]}${color[2]}${color[2]}${color[3]}${color[3]}';
  }
  return color.toUpperCase();
}
