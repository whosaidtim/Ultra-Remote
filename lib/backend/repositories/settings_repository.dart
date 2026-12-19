import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_settings.dart';

/// Speichert die App-Einstellungen in `shared_preferences`.
class SettingsRepository {
  static const String _themeModeKey = 'theme_mode';
  static const String _dynamicColorKey = 'dynamic_color_enabled';
  static const String _seedColorKey = 'seed_color_index';
  static const String _demoModeKey = 'demo_mode';
  static const String _hapticsKey = 'haptics_enabled';
  static const String _tvKillerIntervalKey = 'tv_killer_interval_ms';
  static const String _tvKillerRepeatKey = 'tv_killer_repeat';
  static const String _tvKillerCatalogKey = 'tv_killer_include_catalog';

  final SharedPreferences _prefs;

  SettingsRepository(this._prefs);

  /// Öffnet das Repository mit der Standard-Instanz von `shared_preferences`.
  static Future<SettingsRepository> create() async =>
      SettingsRepository(await SharedPreferences.getInstance());

  AppSettings load() {
    final interval = _prefs.getInt(_tvKillerIntervalKey) ??
        const AppSettings().tvKillerIntervalMs;
    return AppSettings(
      themePreference: AppThemePreference.fromId(_prefs.getString(_themeModeKey)),
      dynamicColorEnabled: _prefs.getBool(_dynamicColorKey) ?? true,
      seedColorIndex: (_prefs.getInt(_seedColorKey) ?? 0).clamp(0, 32),
      demoMode: DemoModePreference.fromId(_prefs.getString(_demoModeKey)),
      hapticsEnabled: _prefs.getBool(_hapticsKey) ?? true,
      tvKillerIntervalMs: interval.clamp(
        AppSettings.minTvKillerIntervalMs,
        AppSettings.maxTvKillerIntervalMs,
      ),
      tvKillerRepeat: _prefs.getBool(_tvKillerRepeatKey) ?? false,
      tvKillerIncludeCatalog: _prefs.getBool(_tvKillerCatalogKey) ?? true,
    );
  }

  Future<void> save(AppSettings settings) async {
    await _prefs.setString(_themeModeKey, settings.themePreference.id);
    await _prefs.setBool(_dynamicColorKey, settings.dynamicColorEnabled);
    await _prefs.setInt(_seedColorKey, settings.seedColorIndex);
    await _prefs.setString(_demoModeKey, settings.demoMode.id);
    await _prefs.setBool(_hapticsKey, settings.hapticsEnabled);
    await _prefs.setInt(_tvKillerIntervalKey, settings.tvKillerIntervalMs);
    await _prefs.setBool(_tvKillerRepeatKey, settings.tvKillerRepeat);
    await _prefs.setBool(_tvKillerCatalogKey, settings.tvKillerIncludeCatalog);
  }
}
