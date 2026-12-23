import 'ir_code.dart';

/// Ein Eintrag einer Popup-Taste (z. B. eine Ziffer des Ziffernblocks).
///
/// Das Popup selbst ist ein [IrCode] mit Format
/// [IrCodeFormat.popup]; die Einträge liegen darin als JSON-Liste unter
/// dem Schlüssel `entries` (siehe [buildPopupCode] und
/// [popupEntriesOf]). Ein Eintrag ohne [code] ist im Popup zwar
/// sichtbar, kann aber kein Signal senden – er wird im Ziffernblock
/// ausgegraut dargestellt. Das ist der Normalfall für die
/// [popupDigitPresetEntries], bis der Nutzer den Einträgen Signale
/// zugewiesen hat.
class PopupEntry {
  /// Anzeige-Text der Taste (z. B. `'1'` oder `'Ein/Aus'`).
  final String label;

  /// Symbolschlüssel (siehe `icon_catalog.dart` der Oberfläche);
  /// `null` = kein Symbol, nur die Bezeichnung wird gezeigt.
  final String? iconKey;

  /// Eigene Hintergrundfarbe als ARGB-Wert; `null` = Standardfarbe.
  final int? colorValue;

  /// Form der Taste als Kennung (z. B. `'rounded'`, der Standard).
  /// Die Auswertung übernimmt die Oberfläche über ihre
  /// ShapeBorder-Hilfe; unbekannte Werte fallen dort auf `'rounded'`
  /// zurück.
  final String buttonShape;

  /// Das vom Eintrag zu sendende Signal; `null` = noch kein Signal
  /// zugewiesen (Eintrag ist im Popup deaktiviert).
  final IrCode? code;

  const PopupEntry({
    required this.label,
    this.iconKey,
    this.colorValue,
    this.buttonShape = 'rounded',
    this.code,
  });

  /// Ob diesem Eintrag ein Signal zugewiesen ist.
  bool get hasCode => code != null;

  /// Kopie mit Änderungen. Mit `clearIconKey`/`clearColor`/`clearCode`
  /// = `true` wird der jeweilige Wert auf `null` zurückgesetzt; das
  /// hat Vorrang vor dem entsprechenden Wert-Parameter (Muster wie
  /// bei `IrKey.copyWith`).
  PopupEntry copyWith({
    String? label,
    String? iconKey,
    bool clearIconKey = false,
    int? colorValue,
    bool clearColor = false,
    String? buttonShape,
    IrCode? code,
    bool clearCode = false,
  }) {
    return PopupEntry(
      label: label ?? this.label,
      iconKey: clearIconKey ? null : (iconKey ?? this.iconKey),
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      buttonShape: buttonShape ?? this.buttonShape,
      code: clearCode ? null : (code ?? this.code),
    );
  }

  /// Serialisiert den Eintrag für die Ablage in einem Popup-Code.
  ///
  /// Optionale Felder werden nur mitgeschrieben, wenn sie gesetzt
  /// sind; [buttonShape] wird immer mitgeschrieben, damit die Form
  /// auch bei vom Standard abweichenden Werten erhalten bleibt.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'label': label,
      if (iconKey != null) 'iconKey': iconKey,
      if (colorValue != null) 'colorValue': colorValue,
      'buttonShape': buttonShape,
      if (code != null) 'code': code!.toJson(),
    };
  }

  /// Liest einen Eintrag aus JSON.
  ///
  /// Fehlende oder falsch typisierte optionale Felder fallen auf
  /// ihre Standardwerte zurück (kein Symbol, Standardfarbe, Form
  /// `'rounded'`, kein Signal). Eine [FormatException] wird geworfen,
  /// wenn die Bezeichnung fehlt oder kein String ist oder wenn ein
  /// vorhandener Signal-Code ungültig ist – [popupEntriesOf] fängt
  /// das ab und überspringt solche Einträge.
  factory PopupEntry.fromJson(Map<String, dynamic> json) {
    final label = json['label'];
    if (label is! String) {
      throw const FormatException(
        'Ungültiger Popup-Eintrag: Die Bezeichnung fehlt oder ist kein Text.',
      );
    }
    final iconKey = json['iconKey'];
    final colorValue = json['colorValue'];
    final buttonShape = json['buttonShape'];
    final rawCode = json['code'];
    IrCode? code;
    if (rawCode != null) {
      if (rawCode is! Map) {
        throw const FormatException(
          'Ungültiger Popup-Eintrag: Das Signal ist kein Objekt.',
        );
      }
      // Wirft [FormatException] mit deutscher Meldung, wenn der
      // eingebettete Code ungültig ist (siehe [IrCode.fromJson]).
      code = IrCode.fromJson(Map<String, dynamic>.from(rawCode));
    }
    return PopupEntry(
      label: label,
      iconKey: iconKey is String && iconKey.isNotEmpty ? iconKey : null,
      colorValue: colorValue is int
          ? colorValue
          : colorValue is num
          ? colorValue.toInt()
          : null,
      buttonShape: buttonShape is String && buttonShape.isNotEmpty
          ? buttonShape
          : 'rounded',
      code: code,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PopupEntry &&
        other.label == label &&
        other.iconKey == iconKey &&
        other.colorValue == colorValue &&
        other.buttonShape == buttonShape &&
        _codeEquals(other.code, code);
  }

  @override
  int get hashCode =>
      Object.hash(label, iconKey, colorValue, buttonShape, _codeHash(code));

  /// Tiefer Vergleich zweier Codes: [IrCode] hat selbst keine
  /// Gleichheit, also werden Format, Kennung, Pronto/Roh-Daten und
  /// die Parameter (rekursiv) verglichen.
  static bool _codeEquals(IrCode? a, IrCode? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.format == b.format &&
        a.protocolId == b.protocolId &&
        a.prontoHex == b.prontoHex &&
        a.frequencyHz == b.frequencyHz &&
        _patternEquals(a.pattern, b.pattern) &&
        _deepEquals(a.params, b.params);
  }

  static bool _patternEquals(List<int>? a, List<int>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) {
          return false;
        }
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  static int _codeHash(IrCode? code) {
    if (code == null) return 0;
    return Object.hash(
      code.format,
      code.protocolId,
      code.prontoHex,
      code.frequencyHz,
      code.pattern == null ? null : Object.hashAll(code.pattern!),
      _deepHash(code.params),
    );
  }

  /// Hash für verschachtelte JSON-Werte; bei Maps reihenfolge-
  /// unabhängig, damit er zum tiefen Vergleich in [_deepEquals]
  /// passt.
  static int _deepHash(Object? value) {
    if (value is Map) {
      return Object.hashAllUnordered(
        value.entries.map(
          (entry) => Object.hash(entry.key, _deepHash(entry.value)),
        ),
      );
    }
    if (value is List) {
      return Object.hashAll(value.map(_deepHash));
    }
    return value.hashCode;
  }
}

/// Ob [code] eine Popup-Taste ist.
bool isPopupCode(IrCode code) => code.format == IrCodeFormat.popup;

/// Baut aus [entries] einen Popup-Code.
///
/// Die Einträge werden als JSON-Liste unter `entries` in den
/// Parametern abgelegt; der Code eines Eintrags wird via
/// `IrCode.toJson()` eingebettet und bei `null` weggelassen (siehe
/// [PopupEntry.toJson]).
IrCode buildPopupCode(List<PopupEntry> entries) {
  return IrCode.popup(
    params: <String, dynamic>{
      'entries': <Map<String, dynamic>>[
        for (final entry in entries) entry.toJson(),
      ],
    },
  );
}

/// Liest die Einträge eines Popup-Codes.
///
/// Wirft nie: Ist [code] keine Popup-Taste oder die Eintrageliste
/// fehlt/kaputt, wird eine leere Liste zurückgegeben; fehlerhafte
/// einzelne Einträge werden übersprungen statt den Rest zu
/// verwerfen.
List<PopupEntry> popupEntriesOf(IrCode code) {
  if (!isPopupCode(code)) return const <PopupEntry>[];
  final raw = code.params['entries'];
  if (raw is! List) return const <PopupEntry>[];
  final result = <PopupEntry>[];
  for (final item in raw) {
    if (item is! Map) continue;
    try {
      result.add(PopupEntry.fromJson(Map<String, dynamic>.from(item)));
    } catch (_) {
      // Fehlerhaften Eintrag überspringen, die übrigen bleiben lesbar.
      continue;
    }
  }
  return result;
}

/// Liest eine Eintragsliste aus beliebigem JSON (z. B. der Spalte
/// `popup_entries_json` einer Fernbedienung).
///
/// Wirft nie: Ist [raw] keine Liste, wird eine leere Liste
/// zurückgegeben; fehlerhafte Einträge werden übersprungen.
List<PopupEntry> popupEntriesFromJsonList(Object? raw) {
  if (raw is! List) return const <PopupEntry>[];
  final result = <PopupEntry>[];
  for (final item in raw) {
    if (item is! Map) continue;
    try {
      result.add(PopupEntry.fromJson(Map<String, dynamic>.from(item)));
    } catch (_) {
      continue;
    }
  }
  return result;
}

/// Ziffernblock-Voreinstellung: die Einträge `'1'` bis `'9'` und
/// `'0'` in dieser Reihenfolge.
///
/// Vorhandene Einträge mit gleichem Label (bis auf umgebende
/// Leerzeichen) werden übernommen – ihr Code, Symbol, Farbe und Form
/// bleiben erhalten, nur das Label wird auf die reine Ziffer
/// normalisiert. Die übrigen Ziffern bekommen `code: null` (noch
/// kein Signal zugewiesen) und werden im Popup ausgegraut gezeigt,
/// bis der Nutzer ihnen Signale zuweist.
List<PopupEntry> popupDigitPresetEntries([
  List<PopupEntry> existing = const <PopupEntry>[],
]) {
  const digits = <String>['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
  final byLabel = <String, PopupEntry>{};
  for (final entry in existing) {
    byLabel.putIfAbsent(entry.label.trim(), () => entry);
  }
  return <PopupEntry>[
    for (final digit in digits)
      if (byLabel.containsKey(digit))
        byLabel[digit]!.copyWith(label: digit)
      else
        PopupEntry(label: digit),
  ];
}
