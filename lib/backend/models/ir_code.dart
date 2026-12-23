/// Format, in dem ein IR-Signal gespeichert ist.
enum IrCodeFormat {
  /// Protokollbasiert (z. B. NEC, Samsung32, RC6) mit Encoder-Parametern.
  protocol,

  /// Pronto-Hex-Code (Raw-Format 0000 oder gelerntes Format 0100).
  pronto,

  /// Rohe Puls-/Pausenfolge in Mikrosekunden mit Trägerfrequenz.
  raw,

  /// Popup-Taste: enthält eine Liste frei belegbarer Einträge
  /// (siehe `popup_code.dart`), die in einem Popup-Raster
  /// angezeigt und einzeln gesendet werden. Kein direkt
  /// sendbares Signal – `IrEncoderRegistry.compile` lehnt es ab.
  popup,

  /// Timer-Taste: sendet den darin eingebetteten Code erst nach
  /// Ablauf einer Wartezeit (siehe `timer_code.dart`). Kein
  /// direkt sendbares Signal.
  timer,
}

/// Ein IR-Signal in einem der unterstützten Formate.
///
/// [IrCode] ist ein reiner Datenträger. Die Umwandlung in ein sendbares
/// Signal übernimmt der Encoder der Registry (`IrEncoderRegistry.compile`).
class IrCode {
  final IrCodeFormat format;

  /// Protokoll-Kennung, nur bei [IrCodeFormat.protocol] gesetzt.
  final String? protocolId;

  /// Parameter des Protokolls (z. B. `address`, `command`). Bei
  /// Pronto/Raw meist leer; Popup-/Timer-Daten und optische
  /// Zusatzdaten (z. B. Farbverlauf) liegen ebenfalls hier.
  final Map<String, dynamic> params;

  /// Normalisierter Pronto-Hex-String, nur bei [IrCodeFormat.pronto].
  final String? prontoHex;

  /// Trägerfrequenz in Hertz (bei `raw` und `pronto`).
  final int? frequencyHz;

  /// Puls-/Pausenfolge in Mikrosekunden (bei `raw` und `pronto`).
  final List<int>? pattern;

  const IrCode.protocol({required String this.protocolId, required this.params})
    : format = IrCodeFormat.protocol,
      prontoHex = null,
      frequencyHz = null,
      pattern = null;

  const IrCode.pronto({
    required String this.prontoHex,
    required int this.frequencyHz,
    required List<int> this.pattern,
    this.params = const <String, dynamic>{},
  }) : format = IrCodeFormat.pronto,
       protocolId = null;

  const IrCode.raw({
    required int this.frequencyHz,
    required List<int> this.pattern,
    this.params = const <String, dynamic>{},
  }) : format = IrCodeFormat.raw,
       protocolId = null,
       prontoHex = null;

  /// Popup-Taste mit Einträgen in [params] (`entries`, siehe
  /// `popup_code.dart`).
  const IrCode.popup({required this.params})
    : format = IrCodeFormat.popup,
      protocolId = null,
      prontoHex = null,
      frequencyHz = null,
      pattern = null;

  /// Timer-Taste mit Wartezeit + eingebettetem Code in [params]
  /// (`minutes`, `code`, siehe `timer_code.dart`).
  const IrCode.timer({required this.params})
    : format = IrCodeFormat.timer,
      protocolId = null,
      prontoHex = null,
      frequencyHz = null,
      pattern = null;

  /// Serialisiert den Code für Datenbank und `.ultraremote`-Dateien.
  Map<String, dynamic> toJson() {
    switch (format) {
      case IrCodeFormat.protocol:
        return <String, dynamic>{
          'format': 'protocol',
          'protocolId': protocolId,
          'params': params,
        };
      case IrCodeFormat.pronto:
        return <String, dynamic>{
          'format': 'pronto',
          'prontoHex': prontoHex,
          'frequencyHz': frequencyHz,
          'pattern': pattern,
          // Nur mitschreiben, wenn Zusatzdaten vorliegen (alte
          // Dateien bleiben unverändert lesbar).
          if (params.isNotEmpty) 'params': params,
        };
      case IrCodeFormat.raw:
        return <String, dynamic>{
          'format': 'raw',
          'frequencyHz': frequencyHz,
          'pattern': pattern,
          if (params.isNotEmpty) 'params': params,
        };
      case IrCodeFormat.popup:
        return <String, dynamic>{'format': 'popup', 'params': params};
      case IrCodeFormat.timer:
        return <String, dynamic>{'format': 'timer', 'params': params};
    }
  }

  /// Liest einen Code aus JSON; wirft [FormatException] mit deutscher
  /// Meldung bei ungültiger Struktur.
  factory IrCode.fromJson(Map<String, dynamic> json) {
    final format = json['format'];
    switch (format) {
      case 'protocol':
        final protocolId = json['protocolId'];
        final params = json['params'];
        if (protocolId is! String || protocolId.isEmpty || params is! Map) {
          throw const FormatException(
            'Ungültiger Protokoll-Code: protocolId oder params fehlen.',
          );
        }
        return IrCode.protocol(
          protocolId: protocolId,
          params: Map<String, dynamic>.from(params),
        );
      case 'pronto':
        final prontoHex = json['prontoHex'];
        final frequencyHz = json['frequencyHz'];
        final pattern = _readPattern(json['pattern']);
        if (prontoHex is! String || prontoHex.isEmpty || frequencyHz is! int) {
          throw const FormatException(
            'Ungültiger Pronto-Code: prontoHex oder frequencyHz fehlen.',
          );
        }
        return IrCode.pronto(
          prontoHex: prontoHex,
          frequencyHz: frequencyHz,
          pattern: pattern,
          params: _readParams(json['params']),
        );
      case 'raw':
        final frequencyHz = json['frequencyHz'];
        final pattern = _readPattern(json['pattern']);
        if (frequencyHz is! int) {
          throw const FormatException(
            'Ungültiger Raw-Code: Die Trägerfrequenz fehlt.',
          );
        }
        return IrCode.raw(
          frequencyHz: frequencyHz,
          pattern: pattern,
          params: _readParams(json['params']),
        );
      case 'popup':
        return IrCode.popup(
          params: _readRequiredParams(json['params'], 'Popup'),
        );
      case 'timer':
        return IrCode.timer(
          params: _readRequiredParams(json['params'], 'Timer'),
        );
      default:
        throw FormatException('Unbekanntes IR-Code-Format „$format“.');
    }
  }

  /// Optionale Zusatz-Parameter (z. B. Farbverlauf bei Pronto/Raw):
  /// fehlend oder falsch typisiert → leer.
  static Map<String, dynamic> _readParams(Object? raw) {
    if (raw is! Map) return const <String, dynamic>{};
    return Map<String, dynamic>.from(raw);
  }

  static Map<String, dynamic> _readRequiredParams(Object? raw, String kind) {
    if (raw is! Map) {
      throw FormatException('Ungültiger $kind-Code: params fehlen.');
    }
    return Map<String, dynamic>.from(raw);
  }

  static List<int> _readPattern(Object? raw) {
    if (raw is! List || raw.isEmpty) {
      throw const FormatException(
        'Ungültiger IR-Code: Das Timing-Muster fehlt oder ist leer.',
      );
    }
    final result = <int>[];
    for (final entry in raw) {
      if (entry is! int || entry <= 0) {
        throw const FormatException(
          'Ungültiger IR-Code: Das Timing-Muster enthält ungültige Werte.',
        );
      }
      result.add(entry);
    }
    return result;
  }
}
