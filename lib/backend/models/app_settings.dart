/// Theme-Auswahl des Nutzers.
enum AppThemePreference {
  system('system', 'System'),
  light('light', 'Hell'),
  dark('dark', 'Dunkel');

  final String id;
  final String label;

  const AppThemePreference(this.id, this.label);

  static AppThemePreference fromId(String? id) {
    for (final value in AppThemePreference.values) {
      if (value.id == id) return value;
    }
    return AppThemePreference.system;
  }
}

/// Verhalten, wenn kein IR-Blaster vorhanden ist.
enum DemoModePreference {
  /// Automatisch: Demo-Modus nur ohne IR-Blaster.
  auto('auto'),

  /// Demo-Modus immer aktiv (z. B. zum Testen auf einem Emulator).
  on('on'),

  /// Demo-Modus aus (Sendevorgänge schlagen ohne IR-Blaster fehl).
  off('off');

  final String id;

  const DemoModePreference(this.id);

  static DemoModePreference fromId(String? id) {
    for (final value in DemoModePreference.values) {
      if (value.id == id) return value;
    }
    return DemoModePreference.auto;
  }
}

/// Lokal gespeicherte App-Einstellungen (`shared_preferences`).
class AppSettings {
  final AppThemePreference themePreference;
  final bool dynamicColorEnabled;

  /// Index der Fallback-Akzentfarbe (siehe `frontend/theme/app_theme.dart`).
  final int seedColorIndex;
  final DemoModePreference demoMode;
  final bool hapticsEnabled;

  /// Pause zwischen zwei TV-Killer-Codes in Millisekunden.
  final int tvKillerIntervalMs;

  /// Wiederholungsmodus des TV-Killers.
  final bool tvKillerRepeat;

  /// Katalog-Power-Codes im Universal-Modus mitsenden.
  final bool tvKillerIncludeCatalog;

  const AppSettings({
    this.themePreference = AppThemePreference.system,
    this.dynamicColorEnabled = true,
    this.seedColorIndex = 0,
    this.demoMode = DemoModePreference.auto,
    this.hapticsEnabled = true,
    this.tvKillerIntervalMs = 1000,
    this.tvKillerRepeat = false,
    this.tvKillerIncludeCatalog = true,
  });

  static const int minTvKillerIntervalMs = 200;
  static const int maxTvKillerIntervalMs = 10000;

  AppSettings copyWith({
    AppThemePreference? themePreference,
    bool? dynamicColorEnabled,
    int? seedColorIndex,
    DemoModePreference? demoMode,
    bool? hapticsEnabled,
    int? tvKillerIntervalMs,
    bool? tvKillerRepeat,
    bool? tvKillerIncludeCatalog,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      dynamicColorEnabled: dynamicColorEnabled ?? this.dynamicColorEnabled,
      seedColorIndex: seedColorIndex ?? this.seedColorIndex,
      demoMode: demoMode ?? this.demoMode,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      tvKillerIntervalMs:
          (tvKillerIntervalMs ?? this.tvKillerIntervalMs).clamp(
        minTvKillerIntervalMs,
        maxTvKillerIntervalMs,
      ),
      tvKillerRepeat: tvKillerRepeat ?? this.tvKillerRepeat,
      tvKillerIncludeCatalog:
          tvKillerIncludeCatalog ?? this.tvKillerIncludeCatalog,
    );
  }
}
