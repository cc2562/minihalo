import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

const Color kMiniHaloSeedColor = Color(0xFF7C5CD6);

class MiniHaloThemePreset {
  const MiniHaloThemePreset({
    required this.key,
    required this.label,
    required this.seedColor,
  });

  final String key;
  final String label;
  final Color seedColor;
}

const List<MiniHaloThemePreset> kMiniHaloThemePresets = [
  MiniHaloThemePreset(
    key: 'oceanBlue',
    label: '晴空蓝',
    seedColor: Color(0xFF4A86E8),
  ),
  MiniHaloThemePreset(
    key: 'mintTeal',
    label: '薄荷青',
    seedColor: Color(0xFF00897B),
  ),
  MiniHaloThemePreset(
    key: 'sakuraPink',
    label: '樱花粉',
    seedColor: Color(0xFFD85A8B),
  ),
  MiniHaloThemePreset(
    key: 'sunsetCoral',
    label: '珊瑚橘',
    seedColor: Color(0xFFE86A4A),
  ),
  MiniHaloThemePreset(
    key: 'amberHoney',
    label: '琥珀蜜',
    seedColor: Color(0xFFD48A00),
  ),
  MiniHaloThemePreset(
    key: 'lavender',
    label: '薰衣草',
    seedColor: Color(0xFF7C5CD6),
  ),
  MiniHaloThemePreset(
    key: 'sageGreen',
    label: '鼠尾草',
    seedColor: Color(0xFF4F8A5B),
  ),
  MiniHaloThemePreset(
    key: 'slateIndigo',
    label: '靛青蓝',
    seedColor: Color(0xFF5265B5),
  ),
];

MiniHaloThemePreset resolveMiniHaloPreset(String? key) {
  for (final preset in kMiniHaloThemePresets) {
    if (preset.key == key) return preset;
  }
  return kMiniHaloThemePresets.firstWhere(
    (preset) => preset.key == 'lavender',
    orElse: () => kMiniHaloThemePresets.first,
  );
}

/// Builds a high-chroma expressive scheme while keeping the selected seed hue.
///
/// `vibrant` keeps the brand hue recognisable (unlike `expressive`, which
/// shifts the primary hue) and produces cleaner, brighter surface containers
/// instead of muted grey-pink tones. Dynamic color overrides this template
/// when enabled on supported Android devices.
M3EColorScheme buildMiniHaloColorScheme(
  Brightness brightness, {
  Color seedColor = kMiniHaloSeedColor,
}) {
  final base = ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
  );
  return M3EColorScheme.fromColorScheme(base).harmonized();
}

M3EThemeData buildMiniHaloThemeData({
  Color seedColor = kMiniHaloSeedColor,
}) {
  return M3EThemeData(
    colorScheme: buildMiniHaloColorScheme(
      Brightness.light,
      seedColor: seedColor,
    ),
  );
}
