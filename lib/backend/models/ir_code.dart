/// Format, in dem ein IR-Signal gespeichert ist.
enum IrCodeFormat {
  /// Protokollbasiert (z. B. NEC, Samsung32, RC6) mit Encoder-Parametern.
  protocol,

  /// Pronto-Hex-Code (Raw-Format 0000 oder gelerntes Format 0100).
  pronto,

  /// Rohe Puls-/Pausenfolge in Mikrosekunden mit Trägerfrequenz.
  raw,
}

/// Ein IR-Signal in einem der unterstützten Formate.
///
/// [IrCode] ist ein reiner Datenträger. Die Umwandlung in ein sendbares
/// Signal übernimmt der Encoder der Registry (`IrEncoderRegistry.compile`).
class IrCode {
  final IrCodeFormat format;

  /// Protokoll-Kennung, nur bei [IrCodeFormat.protocol] gesetzt.
  final String? protocolId;

  /// Parameter des Protokolls (z. B. `address`, `command`).
  final Map<String, dynamic> params;

  /// Normalisierter Pronto-Hex-String, nur bei [IrCodeFormat.pronto].
  final String? prontoHex;

  /// Trägerfrequenz in Hertz (bei `raw` und `pronto`).
  final int? frequencyHz;

  /// Puls-/Pausenfolge in Mikrosekunden (bei `raw` und `pronto`).
  final List<int>? pattern;

  const IrCode.protocol({
    required String this.protocolId,
    required this.params,
  })  : format = IrCodeFormat.protocol,
        prontoHex = null,
        frequencyHz = null,
        pattern = null;

  const IrCode.pronto({
    required String this.prontoHex,
    required int this.frequencyHz,
    required List<int> this.pattern,
  })  : format = IrCodeFormat.pronto,
        protocolId = null,
        params = const <String, dynamic>{};

  const IrCode.raw({
    required int this.frequencyHz,
    required List<int> this.pattern,
  })  : format = IrCodeFormat.raw,
        protocolId = null,
        params = const <String, dynamic>{},
        prontoHex = null;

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
        };
      case IrCodeFormat.raw:
        return <String, dynamic>{
          'format': 'raw',
          'frequencyHz': frequencyHz,
          'pattern': pattern,
        };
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
        );
      case 'raw':
        final frequencyHz = json['frequencyHz'];
        final pattern = _readPattern(json['pattern']);
        if (frequencyHz is! int) {
          throw const FormatException(
            'Ungültiger Raw-Code: Die Trägerfrequenz fehlt.',
          );
        }
        return IrCode.raw(frequencyHz: frequencyHz, pattern: pattern);
      default:
        throw FormatException('Unbekanntes IR-Code-Format „$format“.');
    }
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
