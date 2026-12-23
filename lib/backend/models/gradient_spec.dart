import 'ir_code.dart';

/// Schlüssel für die Farbverlauf-Farben in [IrCode.params].
const String kGradientColorsKey = 'gradientColors';

/// Schlüssel für den Farbverlauf-Stil in [IrCode.params].
const String kGradientStyleKey = 'gradientStyle';

/// Darstellungsart eines Farbverlaufs auf einer Taste.
enum GradientStyle {
  /// Die Taste wird vollständig mit dem Verlauf gefüllt.
  fill,

  /// Nur ein Ring am Rand der Taste zeigt den Verlauf; die Füllung
  /// bleibt die normale Hintergrundfarbe.
  ring;

  /// Kennung für die Speicherung in [IrCode.params]
  /// (`'fill'` bzw. `'ring'`).
  String get id => switch (this) {
    GradientStyle.fill => 'fill',
    GradientStyle.ring => 'ring',
  };

  /// Liest einen Stil aus seiner Kennung. Unbekannte oder fehlende
  /// Werte fallen auf [GradientStyle.fill] zurück.
  static GradientStyle fromId(String? value) => switch (value) {
    'ring' => GradientStyle.ring,
    _ => GradientStyle.fill,
  };
}

/// Farbverlauf einer Taste: 2 bis 4 ARGB-Farben plus Stil.
///
/// Der Konstruktor saniert die Farben (höchstens 4, gültige ARGB-Werte,
/// fehlende Deckkraft wird auf deckend gesetzt); weniger als 2 gültige
/// Farben ergeben einen ungültigen (leeren) Verlauf – siehe [isEmpty].
/// Die leere Sentinel-Form [GradientSpec.empty] dient zum Entfernen
/// eines bestehenden Verlaufs über den Picker.
class GradientSpec {
  /// Verlauf-Farben als ARGB-Werte (2–4, deckend normalisiert) oder
  /// leer, wenn kein gültiger Verlauf vorliegt.
  final List<int> colors;

  /// Darstellungsart des Verlaufs (Füllung oder Ring).
  final GradientStyle style;

  GradientSpec({required List<int> colors, this.style = GradientStyle.fill})
    : colors = List<int>.unmodifiable(_sanitizeColors(colors));

  /// Leerer Verlauf als Sentinel: Der Aufrufer entfernt damit einen
  /// bestehenden Farbverlauf (siehe `withGradient`).
  const GradientSpec.empty({this.style = GradientStyle.fill})
    : colors = const <int>[];

  /// Ob kein gültiger Verlauf vorliegt (keine oder zu wenige Farben).
  bool get isEmpty => colors.length < 2;

  static List<int> _sanitizeColors(List<int> input) {
    final result = <int>[];
    for (final value in input) {
      if (result.length >= 4) break;
      if (value < 0 || value > 0xFFFFFFFF) continue;
      // Fehlende Deckkraft (reines RGB) als deckend behandeln.
      result.add(
        (value >> 24) & 0xFF == 0 ? 0xFF000000 | (value & 0x00FFFFFF) : value,
      );
    }
    // Weniger als 2 Farben ist kein gültiger Verlauf.
    return result.length < 2 ? const <int>[] : result;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! GradientSpec) return false;
    if (other.style != style || other.colors.length != colors.length) {
      return false;
    }
    for (var i = 0; i < colors.length; i++) {
      if (other.colors[i] != colors[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(style, Object.hashAll(colors));
}

/// Liest den Farbverlauf aus einem [IrCode] (aus `params`).
///
/// Farben werden tolerant geparst: `int` als ARGB-Wert oder String als
/// `'#RRGGBB'`/`'#AARRGGBB'`. Ungültige Einträge werden übersprungen;
/// bei weniger als 2 gültigen Farben ist das Ergebnis `null`.
GradientSpec? gradientSpecOf(IrCode code) {
  final raw = code.params[kGradientColorsKey];
  if (raw is! List) return null;
  final colors = <int>[];
  for (final entry in raw) {
    if (colors.length >= 4) break;
    final parsed = _parseGradientColor(entry);
    if (parsed != null) colors.add(parsed);
  }
  if (colors.length < 2) return null;
  final styleRaw = code.params[kGradientStyleKey];
  return GradientSpec(
    colors: colors,
    style: GradientStyle.fromId(styleRaw is String ? styleRaw : null),
  );
}

/// Parst einen Farbverlauf-Eintrag tolerant zu ARGB oder `null`.
int? _parseGradientColor(Object? entry) {
  if (entry is int) {
    if (entry < 0 || entry > 0xFFFFFFFF) return null;
    return (entry >> 24) & 0xFF == 0
        ? 0xFF000000 | (entry & 0x00FFFFFF)
        : entry;
  }
  if (entry is num) {
    final value = entry.toInt();
    if (entry != value || value < 0 || value > 0xFFFFFFFF) return null;
    return (value >> 24) & 0xFF == 0
        ? 0xFF000000 | (value & 0x00FFFFFF)
        : value;
  }
  if (entry is String) {
    final hex = entry.trim().replaceFirst('#', '');
    if ((hex.length != 6 && hex.length != 8) ||
        !RegExp(r'^[0-9A-Fa-f]+$').hasMatch(hex)) {
      return null;
    }
    final value = int.parse(hex, radix: 16);
    return hex.length == 6 ? 0xFF000000 | value : value;
  }
  return null;
}

/// Gibt einen neuen [IrCode] mit dem Farbverlauf [spec] zurück.
///
/// Alle übrigen `params` bleiben erhalten. Bei `null` oder leerem
/// Verlauf werden die Farbverlauf-Schlüssel entfernt. Gilt für alle
/// Formate (protocol/pronto/raw/popup/timer).
IrCode withGradient(IrCode code, GradientSpec? spec) {
  final params = Map<String, dynamic>.from(code.params);
  if (spec == null || spec.isEmpty) {
    params.remove(kGradientColorsKey);
    params.remove(kGradientStyleKey);
  } else {
    params[kGradientColorsKey] = List<int>.from(spec.colors);
    params[kGradientStyleKey] = spec.style.id;
  }
  return switch (code.format) {
    IrCodeFormat.protocol => IrCode.protocol(
      protocolId: code.protocolId ?? '',
      params: params,
    ),
    IrCodeFormat.pronto => IrCode.pronto(
      prontoHex: code.prontoHex!,
      frequencyHz: code.frequencyHz!,
      pattern: code.pattern!,
      params: params,
    ),
    IrCodeFormat.raw => IrCode.raw(
      frequencyHz: code.frequencyHz!,
      pattern: code.pattern!,
      params: params,
    ),
    IrCodeFormat.popup => IrCode.popup(params: params),
    IrCodeFormat.timer => IrCode.timer(params: params),
  };
}

/// Regenbogen-Verlauf mit 4 Farben (Rot, Gelb, Grün, Blau).
GradientSpec rainbowSpec({GradientStyle style = GradientStyle.fill}) {
  return GradientSpec(
    colors: const <int>[0xFFFF0000, 0xFFFFFF00, 0xFF00FF00, 0xFF0000FF],
    style: style,
  );
}
