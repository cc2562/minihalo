import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

const Color kMiniHaloSeedColor = Color(0xFF4A86E8);

/// Builds a high-chroma expressive scheme while keeping the MiniHalo blue seed.
///
/// `vibrant` keeps the brand hue recognisable (unlike `expressive`, which
/// shifts the primary hue) and produces cleaner, bluer surface containers
/// instead of muted grey-pink tones. Dynamic color still overrides this
/// template on supported Android devices.
M3EColorScheme buildMiniHaloColorScheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: kMiniHaloSeedColor,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
  );
  return M3EColorScheme.fromColorScheme(base).harmonized();
}

M3EThemeData buildMiniHaloThemeData() {
  return M3EThemeData(
    colorScheme: buildMiniHaloColorScheme(Brightness.light),
  );
}
