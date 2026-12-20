import '../ir/ir_validation_exception.dart';
import '../ir/raw_signal_codec.dart';
import '../models/ir_code.dart';
import '../models/ir_key.dart';
import '../models/remote_device.dart';
import 'flipper_ir_parser.dart';

/// Ergebnis eines Flipper-Exports (Dateiinhalt plus Zähler).
///
/// [skippedCount] zählt die Tasten, die sich nicht ins Flipper-Format
/// umwandeln ließen (z. B. Pronto-Codes); sie fehlen im [content].
class FlipperExportResult {
  /// Vollständiger Inhalt der Flipper-`.ir`-Datei.
  final String content;

  /// Anzahl der exportierten Tasten.
  final int exportedCount;

  /// Anzahl der übersprungenen (nicht umwandelbaren) Tasten.
  final int skippedCount;

  const FlipperExportResult({
    required this.content,
    required this.exportedCount,
    required this.skippedCount,
  });
}

/// Wandelt Flipper-Zero-Signale in Ultra-Remote-`IrCode`-Objekte um.
///
/// Unterstützt werden die in Flipper-IRDB vorkommenden Protokolle NEC,
/// NECext, NEC42, Samsung32, RC5, RC5X, RC6, SIRC/SIRC15/SIRC20, Kaseikyo,
/// Pioneer und RCA sowie Raw-Signale.
class FlipperSignalConverter {
  /// Protokollnamen, die aus Flipper-Dateien übernommen werden können.
  static const List<String> supportedProtocols = <String>[
    'NEC',
    'NECext',
    'NEC42',
    'Samsung32',
    'RC5',
    'RC5X',
    'RC6',
    'SIRC',
    'SIRC15',
    'SIRC20',
    'Kaseikyo',
    'Pioneer',
    'RCA',
  ];

  /// Erwartete Standard-Lücke, falls eine Raw-Aufnahme mit einem Puls endet.
  static const int defaultTrailingGapUs = 30000;

  /// Wandelt ein Signal um; wirft [IrValidationException] bei nicht
  /// unterstützten Protokollen oder ungültigen Werten.
  static IrCode toIrCode(FlipperSignal signal) {
    switch (signal.type) {
      case FlipperSignalType.raw:
        return _rawToCode(signal);
      case FlipperSignalType.parsed:
        return _parsedToCode(signal);
    }
  }

  static IrCode _rawToCode(FlipperSignal signal) {
    final frequency = signal.frequencyHz;
    if (frequency == null ||
        frequency < RawSignalCodec.minFrequencyHz ||
        frequency > RawSignalCodec.maxFrequencyHz) {
      throw IrValidationException(
        'Die Trägerfrequenz von „${signal.name}“ liegt außerhalb des '
        'unterstützten Bereichs (${RawSignalCodec.minFrequencyHz}–'
        '${RawSignalCodec.maxFrequencyHz} Hz).',
      );
    }
    final timings = List<int>.of(signal.rawTimings ?? const <int>[]);
    if (timings.length < 2) {
      throw IrValidationException(
        'Das Raw-Signal „${signal.name}“ enthält zu wenige Timing-Werte.',
      );
    }
    if (timings.length > RawSignalCodec.maxEntries) {
      throw IrValidationException(
        'Das Raw-Signal „${signal.name}“ ist zu lang '
        '(${timings.length} Werte, erlaubt sind ${RawSignalCodec.maxEntries}).',
      );
    }
    // ConsumerIrManager erwartet Puls/Pause-Paare. Endet die Aufnahme mit
    // einem Puls, wird eine Standardpause angehängt.
    if (timings.length.isOdd) {
      timings.add(defaultTrailingGapUs);
    }
    return IrCode.raw(frequencyHz: frequency, pattern: timings);
  }

  static IrCode _parsedToCode(FlipperSignal signal) {
    final protocol = signal.protocol ?? '';
    final addressBytes = parseFlipperHexBytes(signal.addressHex ?? '');
    final commandBytes = parseFlipperHexBytes(signal.commandHex ?? '');
    if (addressBytes.isEmpty || commandBytes.isEmpty) {
      throw IrValidationException(
        'Das Signal „${signal.name}“ enthält keine gültige Adresse oder kein '
        'gültiges Kommando.',
      );
    }

    IrCode protocolCode(String id, Map<String, dynamic> params) =>
        IrCode.protocol(protocolId: id, params: params);

    switch (protocol) {
      case 'NEC':
        return protocolCode('nec', <String, dynamic>{
          'address': hexByte(addressBytes[0]),
          'command': hexByte(commandBytes[0]),
        });
      case 'NECext':
        final address =
            addressBytes[0] | ((_byteAt(addressBytes, 1)) << 8);
        return protocolCode('necext', <String, dynamic>{
          'address': hexValue(address, 4),
          'command': hexByte(commandBytes[0]),
        });
      case 'NEC42':
        final address = (addressBytes[0] | (_byteAt(addressBytes, 1) << 8)) & 0x1FFF;
        return protocolCode('nec42', <String, dynamic>{
          'address': hexValue(address, 4),
          'command': hexByte(commandBytes[0]),
        });
      case 'Samsung32':
        return protocolCode('samsung32', <String, dynamic>{
          'address': hexByte(addressBytes[0]),
          'command': hexByte(commandBytes[0]),
        });
      case 'RC5':
        return protocolCode('rc5', <String, dynamic>{
          'address': hexByte(addressBytes[0] & 0x1F),
          'command': hexByte(commandBytes[0] & 0x3F),
        });
      case 'RC5X':
        return protocolCode('rc5x', <String, dynamic>{
          'address': hexByte(addressBytes[0] & 0x1F),
          'command': hexByte(commandBytes[0] & 0x7F),
        });
      case 'RC6':
        return protocolCode('rc6', <String, dynamic>{
          'address': hexByte(addressBytes[0]),
          'command': hexByte(commandBytes[0]),
        });
      case 'SIRC':
        return protocolCode('sirc12', <String, dynamic>{
          'address': hexByte(addressBytes[0] & 0x1F),
          'command': hexByte(commandBytes[0] & 0x7F),
        });
      case 'SIRC15':
        return protocolCode('sirc15', <String, dynamic>{
          'address': hexByte(addressBytes[0]),
          'command': hexByte(commandBytes[0] & 0x7F),
        });
      case 'SIRC20':
        final address = (addressBytes[0] | (_byteAt(addressBytes, 1) << 8)) & 0x1FFF;
        return protocolCode('sirc20', <String, dynamic>{
          'address': hexValue(address, 4),
          'command': hexByte(commandBytes[0] & 0x7F),
        });
      case 'Kaseikyo':
        final addr = <int>[
          for (var i = 0; i < 4; i++) _byteAt(addressBytes, i),
        ];
        final cmd = <int>[
          for (var i = 0; i < 2; i++) _byteAt(commandBytes, i),
        ];
        return protocolCode('kaseikyo', <String, dynamic>{
          'address': addr.map(hexByte).join(' '),
          'command': cmd.map(hexByte).join(' '),
        });
      case 'Pioneer':
        return protocolCode('pioneer', <String, dynamic>{
          'address': hexByte(addressBytes[0]),
          'command': hexByte(commandBytes[0]),
        });
      case 'RCA':
        return protocolCode('rca', <String, dynamic>{
          'address': hexByte(addressBytes[0] & 0x0F),
          'command': hexByte(commandBytes[0]),
        });
      default:
        throw IrValidationException(
          'Das Flipper-Protokoll „$protocol“ wird nicht unterstützt.',
        );
    }
  }

  static int _byteAt(List<int> bytes, int index) =>
      index < bytes.length ? bytes[index] : 0;

  /// Zerlegt eine Flipper-Hex-Bytefolge (z. B. `04 00 00 00`) in Bytes.
  static List<int> parseFlipperHexBytes(String hex) {
    final compact = hex.replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty || !RegExp(r'^[0-9A-Fa-f]+$').hasMatch(compact)) {
      return const <int>[];
    }
    final result = <int>[];
    for (var i = 0; i + 2 <= compact.length; i += 2) {
      result.add(int.parse(compact.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  /// Formatiert ein Byte als zweistelliges HEX (z. B. `04`).
  static String hexByte(int value) =>
      value.toRadixString(16).toUpperCase().padLeft(2, '0');

  /// Formatiert einen Wert als HEX mit führenden Nullen.
  static String hexValue(int value, int digits) =>
      value.toRadixString(16).toUpperCase().padLeft(digits, '0');

  /// Wandelt ein Protokoll-Signal zurück in das Flipper-Format (für den
  /// Export von Flipper-`.ir`-Dateien).
  static FlipperSignal? fromIrCode({
    required String name,
    required IrCode code,
    int line = 0,
  }) {
    if (code.format == IrCodeFormat.raw) {
      return FlipperSignal(
        name: name,
        type: FlipperSignalType.raw,
        line: line,
        frequencyHz: code.frequencyHz,
        dutyCycle: 0.33,
        rawTimings: code.pattern,
      );
    }
    if (code.format != IrCodeFormat.protocol) return null;
    final p = code.params;
    String bytes4(int b0, [int b1 = 0, int b2 = 0, int b3 = 0]) =>
        '${hexByte(b0)} ${hexByte(b1)} ${hexByte(b2)} ${hexByte(b3)}';
    String hexParam(String key, {int fallback = 0}) {
      final raw = p[key];
      if (raw is int) return raw.toRadixString(16);
      if (raw is String) return raw.trim();
      return fallback.toRadixString(16);
    }

    int value(String key) {
      final text = hexParam(key).replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
      if (text.isEmpty) return 0;
      return int.parse(text, radix: 16);
    }

    FlipperSignal parsed(String protocol, String address, String command) =>
        FlipperSignal(
          name: name,
          type: FlipperSignalType.parsed,
          line: line,
          protocol: protocol,
          addressHex: address,
          commandHex: command,
        );

    switch (code.protocolId) {
      case 'nec':
      case 'nec2':
        return parsed('NEC', bytes4(value('address') & 0xFF), bytes4(value('command') & 0xFF));
      case 'necext':
        final a = value('address') & 0xFFFF;
        return parsed(
          'NECext',
          bytes4(a & 0xFF, (a >> 8) & 0xFF),
          bytes4(value('command') & 0xFF, (~value('command')) & 0xFF),
        );
      case 'nec42':
        final a = value('address') & 0x1FFF;
        return parsed(
          'NEC42',
          bytes4(a & 0xFF, (a >> 8) & 0xFF),
          bytes4(value('command') & 0xFF),
        );
      case 'samsung32':
        return parsed('Samsung32', bytes4(value('address') & 0xFF), bytes4(value('command') & 0xFF));
      case 'rc5':
        return parsed('RC5', bytes4(value('address') & 0x1F), bytes4(value('command') & 0x3F));
      case 'rc5x':
        return parsed('RC5X', bytes4(value('address') & 0x1F), bytes4(value('command') & 0x7F));
      case 'rc6':
        return parsed('RC6', bytes4(value('address') & 0xFF), bytes4(value('command') & 0xFF));
      case 'sirc12':
        return parsed('SIRC', bytes4(value('address') & 0x1F), bytes4(value('command') & 0x7F));
      case 'sirc15':
        return parsed('SIRC15', bytes4(value('address') & 0xFF), bytes4(value('command') & 0x7F));
      case 'sirc20':
        final a = value('address') & 0x1FFF;
        return parsed(
          'SIRC20',
          bytes4(a & 0xFF, (a >> 8) & 0xFF),
          bytes4(value('command') & 0x7F),
        );
      case 'kaseikyo':
        final addr = parseFlipperHexBytes(hexParam('address'));
        final cmd = parseFlipperHexBytes(hexParam('command'));
        return parsed(
          'Kaseikyo',
          bytes4(
            _byteAt(addr, 0),
            _byteAt(addr, 1),
            _byteAt(addr, 2),
            _byteAt(addr, 3),
          ),
          bytes4(_byteAt(cmd, 0), _byteAt(cmd, 1)),
        );
      case 'pioneer':
        return parsed('Pioneer', bytes4(value('address') & 0xFF), bytes4(value('command') & 0xFF));
      case 'rca':
        return parsed('RCA', bytes4(value('address') & 0x0F), bytes4(value('command') & 0xFF));
      default:
        return null;
    }
  }

  /// Bereinigt ein Button-Label für den `name:`-Eintrag einer `.ir`-Datei:
  /// Doppelpunkte und Zeilenumbrüche (sowie weitere Steuerzeichen) werden
  /// entfernt, Leerzeichen zusammengefasst und auf höchstens 24 Zeichen
  /// gekürzt. Icons werden nie als Name verwendet – immer der Text.
  static String _flipperButtonName(String label, int fallbackIndex) {
    var cleaned = label
        .replaceAll(RegExp(r'[:\r\n]+'), ' ')
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) cleaned = 'Taste ${fallbackIndex + 1}';
    final runes = cleaned.runes.toList();
    if (runes.length > 24) {
      cleaned = String.fromCharCodes(runes.take(24)).trim();
    }
    return cleaned.isEmpty ? 'Taste ${fallbackIndex + 1}' : cleaned;
  }

  /// Erzeugt eine vollständige Flipper-`.ir`-Datei aus einer
  /// Fernbedienung.
  ///
  /// Die Tasten werden in Layout-Reihenfolge (Zeile, Spalte, Position)
  /// exportiert; der Name je Block ist das bereinigte Button-Label als
  /// Text. Tasten, die sich mit [fromIrCode] nicht umwandeln lassen
  /// (z. B. Pronto-Codes oder unbekannte Protokolle), werden übersprungen
  /// und in `FlipperExportResult.skippedCount` gezählt – sie fehlen im
  /// Dateiinhalt. Die `data:`-Zeile von Raw-Signalen wird wie im
  /// Flipper-Standard und wie vom vorhandenen Parser erwartet in einer
  /// einzigen (gegebenenfalls langen) Zeile geschrieben.
  static FlipperExportResult remoteToIrFileContent(RemoteWithKeys remote) {
    final keys = List<IrKey>.of(remote.keys)
      ..sort((a, b) {
        final byRow = a.gridRow.compareTo(b.gridRow);
        if (byRow != 0) return byRow;
        final byColumn = a.gridColumn.compareTo(b.gridColumn);
        if (byColumn != 0) return byColumn;
        return a.position.compareTo(b.position);
      });

    final buffer = StringBuffer()
      ..writeln('Filetype: IR signals file')
      ..writeln('Version: 1');
    var exported = 0;
    var skipped = 0;

    for (var i = 0; i < keys.length; i++) {
      final key = keys[i];
      final signal = fromIrCode(
        name: _flipperButtonName(key.label, i),
        code: key.code,
      );
      if (signal == null) {
        skipped++;
        continue;
      }
      if (signal.type == FlipperSignalType.raw &&
          (signal.frequencyHz == null ||
              (signal.rawTimings ?? const <int>[]).isEmpty)) {
        skipped++;
        continue;
      }
      buffer.writeln('#');
      buffer.writeln('name: ${signal.name}');
      if (signal.type == FlipperSignalType.parsed) {
        buffer
          ..writeln('type: parsed')
          ..writeln('protocol: ${signal.protocol ?? ''}')
          ..writeln('address: ${signal.addressHex ?? ''}')
          ..writeln('command: ${signal.commandHex ?? ''}');
      } else {
        buffer
          ..writeln('type: raw')
          ..writeln('frequency: ${signal.frequencyHz}')
          ..writeln(
            'duty_cycle: '
            '${(signal.dutyCycle ?? 0.33).toStringAsFixed(6)}',
          )
          ..writeln('data: ${(signal.rawTimings ?? const <int>[]).join(' ')}');
      }
      exported++;
    }

    return FlipperExportResult(
      content: buffer.toString(),
      exportedCount: exported,
      skippedCount: skipped,
    );
  }
}
