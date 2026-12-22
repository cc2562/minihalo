import 'package:shared_preferences/shared_preferences.dart';

class EditorPreferences {
  const EditorPreferences({
    this.autoSaveEnabled = true,
    this.autoSaveIntervalSeconds = 15,
    this.strippedByDefault = true,
    this.developerDiagnostics = false,
    this.localBackupCount = 0,
  });

  final bool autoSaveEnabled;
  final int autoSaveIntervalSeconds;
  final bool strippedByDefault;
  final bool developerDiagnostics;
  final int localBackupCount;

  Duration get autoSaveInterval =>
      Duration(seconds: autoSaveIntervalSeconds.clamp(8, 60));

  EditorPreferences copyWith({
    bool? autoSaveEnabled,
    int? autoSaveIntervalSeconds,
    bool? strippedByDefault,
    bool? developerDiagnostics,
    int? localBackupCount,
  }) {
    return EditorPreferences(
      autoSaveEnabled: autoSaveEnabled ?? this.autoSaveEnabled,
      autoSaveIntervalSeconds:
          autoSaveIntervalSeconds ?? this.autoSaveIntervalSeconds,
      strippedByDefault: strippedByDefault ?? this.strippedByDefault,
      developerDiagnostics:
          developerDiagnostics ?? this.developerDiagnostics,
      localBackupCount: localBackupCount ?? this.localBackupCount,
    );
  }
}

class AppColorPreferences {
  const AppColorPreferences({
    this.useDynamicColor = false,
    this.seedColorKey = 'lavender',
  });

  final bool useDynamicColor;
  final String seedColorKey;

  AppColorPreferences copyWith({
    bool? useDynamicColor,
    String? seedColorKey,
  }) {
    return AppColorPreferences(
      useDynamicColor: useDynamicColor ?? this.useDynamicColor,
      seedColorKey: seedColorKey ?? this.seedColorKey,
    );
  }
}

class SettingsStorageService {
  SettingsStorageService({SharedPreferences? preferences})
    : _prefs = preferences;

  static const _kAutoSaveEnabled = 'minihalo_editor_auto_save';
  static const _kAutoSaveInterval = 'minihalo_editor_auto_save_interval';
  static const _kStrippedByDefault = 'minihalo_editor_stripped_default';
  static const _kDeveloperDiagnostics = 'minihalo_editor_diagnostics';
  static const _kUseDynamicColor = 'minihalo_use_dynamic_color';
  static const _kSeedColorKey = 'minihalo_seed_color_key';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<AppColorPreferences> loadColorPreferences() async {
    final prefs = await _instance();
    return AppColorPreferences(
      useDynamicColor: prefs.getBool(_kUseDynamicColor) ?? false,
      seedColorKey: prefs.getString(_kSeedColorKey) ?? 'lavender',
    );
  }

  Future<AppColorPreferences> saveColorPreferences(
    AppColorPreferences preferences,
  ) async {
    final prefs = await _instance();
    await prefs.setBool(_kUseDynamicColor, preferences.useDynamicColor);
    await prefs.setString(_kSeedColorKey, preferences.seedColorKey);
    return preferences;
  }

  Future<EditorPreferences> load() async {
    final prefs = await _instance();
    return EditorPreferences(
      autoSaveEnabled: prefs.getBool(_kAutoSaveEnabled) ?? true,
      autoSaveIntervalSeconds: prefs.getInt(_kAutoSaveInterval) ?? 15,
      strippedByDefault: prefs.getBool(_kStrippedByDefault) ?? true,
      developerDiagnostics: prefs.getBool(_kDeveloperDiagnostics) ?? false,
    );
  }

  Future<EditorPreferences> save(EditorPreferences preferences) async {
    final prefs = await _instance();
    await prefs.setBool(_kAutoSaveEnabled, preferences.autoSaveEnabled);
    await prefs.setInt(
      _kAutoSaveInterval,
      preferences.autoSaveIntervalSeconds,
    );
    await prefs.setBool(_kStrippedByDefault, preferences.strippedByDefault);
    await prefs.setBool(
      _kDeveloperDiagnostics,
      preferences.developerDiagnostics,
    );
    return preferences;
  }
}
