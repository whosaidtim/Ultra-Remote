// Parser für Flipper-Zero-`.ir`-Dateien nach dem offiziellen Standard.
//
// Beispiel:
//   Filetype: IR signals file
//   Version: 1
//   #
//   name: Power
//   type: parsed
//   protocol: NEC
//   address: 04 00 00 00
//   command: 08 00 00 00
//   #
//   name: Up
//   type: raw
//   frequency: 38000
//   duty_cycle: 0.330000
//   data: 9040 4479 596 1648 ...

/// Fehler beim Einlesen einer Flipper-`.ir`-Datei (deutsche Meldung).
class FlipperParseException implements Exception {
  final String message;

  const FlipperParseException(this.message);

  @override
  String toString() => message;
}

/// Art eines Flipper-Signals.
enum FlipperSignalType {
  /// Protokollbasiert (`protocol`, `address`, `command`).
  parsed,

  /// Rohe Pulsfolge (`frequency`, `duty_cycle`, `data`).
  raw,
}

/// Ein einzelnes Signal aus einer Flipper-`.ir`-Datei.
class FlipperSignal {
  final String name;
  final FlipperSignalType type;

  /// Protokollname (nur bei [FlipperSignalType.parsed]), z. B. `NEC`.
  final String? protocol;

  /// Adressbytes als HEX-Paare (nur bei [FlipperSignalType.parsed]),
  /// z. B. `04 00 00 00`.
  final String? addressHex;

  /// Kommandobytes als HEX-Paare (nur bei [FlipperSignalType.parsed]),
  /// z. B. `08 00 00 00`.
  final String? commandHex;

  /// Trägerfrequenz in Hertz (nur bei [FlipperSignalType.raw]).
  final int? frequencyHz;

  /// Tastverhältnis 0..1 (optional, nur bei [FlipperSignalType.raw]).
  final double? dutyCycle;

  /// Roh-Pulsfolge in Mikrosekunden (nur bei [FlipperSignalType.raw]).
  final List<int>? rawTimings;

  /// Zeilennummer des `name:`-Eintrags (für Fehlermeldungen).
  final int line;

  const FlipperSignal({
    required this.name,
    required this.type,
    required this.line,
    this.protocol,
    this.addressHex,
    this.commandHex,
    this.frequencyHz,
    this.dutyCycle,
    this.rawTimings,
  });
}

/// Inhalt einer Flipper-`.ir`-Datei.
class FlipperIrFile {
  final int version;
  final List<FlipperSignal> signals;

  const FlipperIrFile({required this.version, required this.signals});
}

/// Parser für Flipper-`.ir`-Dateien.
class FlipperIrParser {
  static final RegExp _hexBytesPattern =
      RegExp(r'^[0-9A-Fa-f]{2}(\s+[0-9A-Fa-f]{2}){0,7}$');

  /// Liest den Dateiinhalt und liefert die enthaltenen Signale.
  ///
  /// Wirft [FlipperParseException] mit Zeilenangabe und deutscher Meldung.
  static FlipperIrFile parse(String content) {
    var text = content;
    // UTF-8-BOM entfernen, falls vorhanden.
    if (text.startsWith('\uFEFF')) text = text.substring(1);
    final lines = text.split(RegExp(r'\r\n|\n|\r'));

    String? filetype;
    int? version;
    Map<String, String>? current;
    var currentLine = 0;
    final signals = <FlipperSignal>[];

    void finishCurrent() {
      final block = current;
      if (block == null) return;
      signals.add(_buildSignal(block, currentLine));
      current = null;
    }

    for (var i = 0; i < lines.length; i++) {
      final lineNumber = i + 1;
      final raw = lines[i].trim();
      if (raw.isEmpty || raw.startsWith('#')) continue;
      final colon = raw.indexOf(':');
      if (colon <= 0) {
        throw FlipperParseException(
          'Zeile $lineNumber: Erwartet wird „Schlüssel: Wert“, gefunden wurde „$raw“.',
        );
      }
      final key = raw.substring(0, colon).trim().toLowerCase();
      final value = raw.substring(colon + 1).trim();

      if (key == 'name') {
        finishCurrent();
        current = <String, String>{'name': value};
        currentLine = lineNumber;
        continue;
      }

      final active = current;
      if (active == null) {
        // Dateikopf (Filetype, Version).
        if (key == 'filetype') {
          filetype = value;
        } else if (key == 'version') {
          version = int.tryParse(value);
          if (version == null) {
            throw FlipperParseException(
              'Zeile $lineNumber: Die Versionsangabe „$value“ ist keine Zahl.',
            );
          }
        }
        continue;
      }
      active[key] = value;
    }
    finishCurrent();

    if (filetype == null) {
      throw const FlipperParseException(
        'Die Datei enthält keine Kopfzeile „Filetype: IR signals file“.',
      );
    }
    if (!filetype.toLowerCase().contains('ir signals file')) {
      throw FlipperParseException(
        'Die Datei ist keine Flipper-IR-Datei (Filetype: „$filetype“).',
      );
    }
    if (version != null && version != 1) {
      throw FlipperParseException(
        'Die Dateiversion $version wird nicht unterstützt (unterstützt wird Version 1).',
      );
    }
    if (signals.isEmpty) {
      throw const FlipperParseException(
        'Die Datei enthält keine IR-Signale.',
      );
    }
    return FlipperIrFile(version: version ?? 1, signals: signals);
  }

  static FlipperSignal _buildSignal(Map<String, String> block, int line) {
    final name = (block['name'] ?? '').trim();
    if (name.isEmpty) {
      throw FlipperParseException('Zeile $line: Das Signal hat keinen Namen.');
    }
    final typeText = (block['type'] ?? '').trim().toLowerCase();
    switch (typeText) {
      case 'parsed':
        final protocol = (block['protocol'] ?? '').trim();
        if (protocol.isEmpty) {
          throw FlipperParseException(
            'Zeile $line: Beim Signal „$name“ fehlt die Angabe „protocol“.',
          );
        }
        final address = (block['address'] ?? '').trim();
        if (!_hexBytesPattern.hasMatch(address)) {
          throw FlipperParseException(
            'Zeile $line: Die Adresse von „$name“ ist ungültig („$address“). '
            'Erwartet werden HEX-Bytes wie „04 00 00 00“.',
          );
        }
        final command = (block['command'] ?? '').trim();
        if (!_hexBytesPattern.hasMatch(command)) {
          throw FlipperParseException(
            'Zeile $line: Das Kommando von „$name“ ist ungültig („$command“). '
            'Erwartet werden HEX-Bytes wie „08 00 00 00“.',
          );
        }
        return FlipperSignal(
          name: name,
          type: FlipperSignalType.parsed,
          line: line,
          protocol: protocol,
          addressHex: _normalizeHexBytes(address),
          commandHex: _normalizeHexBytes(command),
        );
      case 'raw':
        final frequency = int.tryParse((block['frequency'] ?? '').trim());
        if (frequency == null) {
          throw FlipperParseException(
            'Zeile $line: Beim Signal „$name“ fehlt eine gültige Frequenz („frequency“).',
          );
        }
        final data = (block['data'] ?? '').trim();
        if (data.isEmpty) {
          throw FlipperParseException(
            'Zeile $line: Beim Signal „$name“ fehlen die Rohdaten („data“).',
          );
        }
        final timings = <int>[];
        for (final token in data.split(RegExp(r'\s+'))) {
          final value = int.tryParse(token);
          if (value == null || value <= 0) {
            throw FlipperParseException(
              'Zeile $line: Ungültiger Timing-Wert „$token“ bei „$name“.',
            );
          }
          timings.add(value);
        }
        final dutyRaw = (block['duty_cycle'] ?? '').trim();
        double? duty;
        if (dutyRaw.isNotEmpty) {
          duty = double.tryParse(dutyRaw.replaceAll(',', '.'));
          if (duty == null) {
            throw FlipperParseException(
              'Zeile $line: Ungültiges Tastverhältnis „$dutyRaw“ bei „$name“.',
            );
          }
        }
        return FlipperSignal(
          name: name,
          type: FlipperSignalType.raw,
          line: line,
          frequencyHz: frequency,
          dutyCycle: duty,
          rawTimings: timings,
        );
      default:
        throw FlipperParseException(
          'Zeile $line: Unbekannter Signaltyp „${block['type'] ?? ''}“ bei '
          '„$name“ (erwartet werden „parsed“ oder „raw“).',
        );
    }
  }

  static String _normalizeHexBytes(String value) => value
      .trim()
      .split(RegExp(r'\s+'))
      .map((part) => part.toUpperCase())
      .join(' ');
}
