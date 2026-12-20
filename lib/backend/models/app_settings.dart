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

/// Lokal gespeicherte App-Einstellungen (`shared_preferences`).
class AppSettings {
  final AppThemePreference themePreference;
  final bool dynamicColorEnabled;

  /// Index der Fallback-Akzentfarbe (siehe `frontend/theme/app_theme.dart`).
  final int seedColorIndex;
  final bool hapticsEnabled;

  /// Pause zwischen zwei TV-Killer-Codes in Millisekunden.
  /// Standard ist der Minimalwert, damit der TV-Killer so schnell wie
  /// möglich sendet (höchste Trefferquote in kürzester Zeit).
  final int tvKillerIntervalMs;

  /// Wiederholungsmodus des TV-Killers.
  final bool tvKillerRepeat;

  const AppSettings({
    this.themePreference = AppThemePreference.system,
    this.dynamicColorEnabled = true,
    this.seedColorIndex = 0,
    this.hapticsEnabled = true,
    this.tvKillerIntervalMs = minTvKillerIntervalMs,
    this.tvKillerRepeat = false,
  });

  static const int minTvKillerIntervalMs = 200;
  static const int maxTvKillerIntervalMs = 10000;

  AppSettings copyWith({
    AppThemePreference? themePreference,
    bool? dynamicColorEnabled,
    int? seedColorIndex,
    bool? hapticsEnabled,
    int? tvKillerIntervalMs,
    bool? tvKillerRepeat,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      dynamicColorEnabled: dynamicColorEnabled ?? this.dynamicColorEnabled,
      seedColorIndex: seedColorIndex ?? this.seedColorIndex,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      tvKillerIntervalMs:
          (tvKillerIntervalMs ?? this.tvKillerIntervalMs).clamp(
        minTvKillerIntervalMs,
        maxTvKillerIntervalMs,
      ),
      tvKillerRepeat: tvKillerRepeat ?? this.tvKillerRepeat,
    );
  }
}
