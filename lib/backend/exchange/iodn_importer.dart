import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../ir/ir_encoder_registry.dart';
import '../ir/ir_validation_exception.dart';
import '../ir/raw_signal_codec.dart';
import '../models/ir_code.dart';
import '../models/ir_key.dart';
import '../models/remote_device.dart';
import '../util/button_naming.dart';

/// Fehler beim Import einer Sicherung der App „IR Blaster“
/// (deutsche Meldung, direkt in der Oberfläche anzeigbar).
class IodnImportException implements Exception {
  final String message;

  const IodnImportException(this.message);

  @override
  String toString() => message;
}

/// Ergebnis der Umwandlung einer „IR Blaster“-Sicherung.
///
/// Einzelne Tasten, deren Signal sich nicht übernehmen lässt, werden nicht
/// als Fehler behandelt, sondern übersprungen und in [skippedButtons]
/// gezählt; [skippedReasons] enthält höchstens fünf Beispielbegründungen
/// (auf Deutsch). Makros der Quelldatei werden nicht importiert, nur in
/// [skippedMacros] gezählt.
class IodnConversionResult {
  final List<RemoteWithKeys> remotes;
  final int skippedButtons;
  final List<String> skippedReasons;
  final int skippedMacros;

  const IodnConversionResult({
    required this.remotes,
    this.skippedButtons = 0,
    this.skippedReasons = const <String>[],
    this.skippedMacros = 0,
  });
}

/// Interne Ausnahme: Eine einzelne Taste wird übersprungen (kein Abbruch).
class _SkippedButton implements Exception {
  final String reason;

  const _SkippedButton(this.reason);

  @override
  String toString() => reason;
}

/// Bezeichnung und optionaler Symbolschlüssel zu einem Material-Icon.
class _IconInfo {
  final String label;
  final String? iconKey;

  const _IconInfo(this.label, [this.iconKey]);
}

/// Wandelt Sicherungen der App „IR Blaster“ (iodn/android-ir-blaster,
/// `schema: "irblaster.backup"`) in [RemoteWithKeys] um.
///
/// NEC-Signale werden – wie im Referenzprojekt – als [IrCode.raw] mit
/// MSB-first-Bitfolge abgelegt (Träger 38222 Hz, Vorspann 9000/4500 µs,
/// Bit-Puls 562 µs mit 562/1687 µs Pause, Gesamtlänge auf 108800 µs
/// aufgefüllt), weil unsere eigenen NEC-Encoder die Bytes LSB-first
/// senden. Alle anderen Protokolle werden als [IrCode.protocol] mit
/// denselben Parametern übernommen und vorab per
/// [IrEncoderRegistry.compile] (Vorschau) validiert.
class IodnImporter {
  /// Schema-Kennung der Quelldateien.
  static const String schemaId = 'irblaster.backup';

  /// Unterstützte Version der Quelldateien.
  static const int supportedVersion = 1;

  // NEC-Konstanten nach dem Referenz-Encoder `nec.dart`.
  static const int _necCarrierHz = 38222;
  static const int _necPreambleMarkUs = 9000;
  static const int _necPreambleSpaceUs = 4500;
  static const int _necBitMarkUs = 562;
  static const int _necZeroSpaceUs = 562;
  static const int _necOneSpaceUs = 1687;
  static const int _necTargetUs = 108800;

  /// Maximal übernommene Beispielbegründungen für übersprungene Tasten.
  static const int _maxStoredReasons = 5;

  /// Protokoll-Aliasse der Quell-App auf unsere Protokoll-Kennungen.
  static const Map<String, String> _protocolAliases = <String, String>{
    'rca_38': 'rca',
    'rca38': 'rca',
    'sony12': 'sirc12',
    'sony15': 'sirc15',
    'sony20': 'sirc20',
    'sirc': 'sirc12',
    'nec_42': 'nec42',
    'samsung_32': 'samsung32',
    'samsung_36': 'samsung36',
  };

  /// Bekannte MaterialIcons-Codepoints (nur `MaterialIcons`-Schrift).
  ///
  /// Die Werte stammen aus der offiziellen Flutter-Icontabelle
  /// (`material/icons.dart`); nur sicher zuzuordnende Tasten sind enthalten.
  /// Ein Symbolschlüssel wird nur für die gängigen Fernbedienungsfunktionen
  /// gesetzt.
  static const Map<int, _IconInfo> _materialIconLabels = <int, _IconInfo>{
    58595: _IconInfo('Ein/Aus', 'power'), // power_settings_new
    59077: _IconInfo('Lauter', 'vol_up'), // volume_up
    59074: _IconInfo('Leiser', 'vol_dn'), // volume_down
    59075: _IconInfo('Stumm', 'mute'), // volume_mute
    57504: _IconInfo('Hoch', 'up'), // arrow_upward
    57495: _IconInfo('Runter', 'down'), // arrow_downward
    57522: _IconInfo('Links', 'left'), // arrow_back
    57531: _IconInfo('Rechts', 'right'), // arrow_forward
    58198: _IconInfo('Hoch', 'up'), // keyboard_arrow_up
    58195: _IconInfo('Runter', 'down'), // keyboard_arrow_down
    58196: _IconInfo('Links', 'left'), // keyboard_arrow_left
    58197: _IconInfo('Rechts', 'right'), // keyboard_arrow_right
    57686: _IconInfo('OK', 'ok'), // check
    57613: _IconInfo('Helligkeit +'), // brightness_high
    57614: _IconInfo('Helligkeit −'), // brightness_low
    58235: _IconInfo('Licht'), // lightbulb
    58236: _IconInfo('Licht'), // lightbulb_outline
    58416: _IconInfo('Nachtmodus'), // nights_stay
    58978: _IconInfo('Timer'), // timer
    58848: _IconInfo('Geschwindigkeit'), // speed
    57724: _IconInfo('Farbe'), // color_lens
  };

  const IodnImporter();

  /// Wandelt den JSON-Text einer „IR Blaster“-Sicherung um.
  ///
  /// Wirft [IodnImportException] mit deutscher Meldung, wenn die Datei
  /// kein gültiges JSON ist oder Schema/Version nicht passen.
  static IodnConversionResult convert(String content) {
    final Object? decoded;
    try {
      decoded = jsonDecode(content);
    } on FormatException catch (error) {
      throw IodnImportException(
        'Die Datei enthält kein gültiges JSON (${error.message}).',
      );
    }
    if (decoded is! Map) {
      throw const IodnImportException(
        'Die Datei ist keine IR-Blaster-Sicherung (JSON-Objekt erwartet).',
      );
    }
    return convertMap(Map<String, dynamic>.from(decoded));
  }

  /// Wandelt eine bereits geparste „IR Blaster“-Sicherung um.
  ///
  /// Wirft [IodnImportException] mit deutscher Meldung bei falschem Schema,
  /// nicht unterstützter Version oder fehlender Remotes-Liste.
  static IodnConversionResult convertMap(Map<String, dynamic> json) {
    if (json['schema'] != schemaId) {
      throw const IodnImportException(
        'Die Datei ist kein Backup der App „IR Blaster“ '
        '(Feld „schema“ fehlt oder ist falsch).',
      );
    }
    final version = _readInt(json['version']);
    if (version == null || version < 1) {
      throw const IodnImportException(
        'Die Datei enthält keine gültige Versionsangabe.',
      );
    }
    if (version > supportedVersion) {
      throw IodnImportException(
        'Die Datei wurde mit einer neueren Version der App „IR Blaster“ '
        'erstellt (Version $version). Unterstützt wird Version '
        '$supportedVersion.',
      );
    }

    final rawRemotes = json['remotes'];
    if (rawRemotes is! List) {
      throw const IodnImportException(
        'Die Datei enthält keine Liste von Fernbedienungen '
        '(Feld „remotes“ fehlt oder ist falsch).',
      );
    }

    final rawMacros = json['macros'];
    final skippedMacros = rawMacros is List ? rawMacros.length : 0;

    const uuid = Uuid();
    final now = DateTime.now();
    final remotes = <RemoteWithKeys>[];
    var skippedButtons = 0;
    final skippedReasons = <String>[];

    void recordSkip(String reason) {
      skippedButtons++;
      if (skippedReasons.length < _maxStoredReasons) {
        skippedReasons.add(reason);
      }
    }

    for (final entry in rawRemotes) {
      if (entry is! Map) continue;
      final remoteJson = Map<String, dynamic>.from(entry);
      final name = _readName(remoteJson);
      final buttons = _orderedButtons(remoteJson);

      final remoteId = uuid.v4();
      final keys = <IrKey>[];
      for (var index = 0; index < buttons.length; index++) {
        final button = buttons[index];
        final naming = _describeButton(button, index);
        try {
          final code = _convertButton(button);
          keys.add(
            IrKey(
              id: uuid.v4(),
              remoteId: remoteId,
              label: naming.label,
              iconKey: naming.iconKey,
              position: keys.length,
              code: code,
              createdAt: now,
            ),
          );
        } on _SkippedButton catch (skip) {
          recordSkip('Fernbedienung „$name“, Taste „${naming.label}“: '
              '${skip.reason}');
        }
      }

      remotes.add(
        RemoteWithKeys(
          device: RemoteDevice(
            id: remoteId,
            name: name,
            category: DeviceCategory.other,
            iconKey: DeviceCategory.other.iconKey,
            isFavorite: false,
            createdAt: now,
            updatedAt: now,
          ),
          keys: keys,
        ),
      );
    }

    return IodnConversionResult(
      remotes: remotes,
      skippedButtons: skippedButtons,
      skippedReasons: skippedReasons,
      skippedMacros: skippedMacros,
    );
  }

  // ---------------------------------------------------------------------
  // Ablauf je Fernbedienung
  // ---------------------------------------------------------------------

  /// Name einer Fernbedienung; ohne Namen wird ein Ersatzname verwendet.
  static String _readName(Map<String, dynamic> remoteJson) {
    final raw = remoteJson['name'];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return 'Fernbedienung ohne Namen';
  }

  /// Liefert die Tasten in der gewünschten Reihenfolge.
  ///
  /// Ist ein Raster (`gridLayout.cells`) vorhanden, zählt die Reihenfolge
  /// der Zellen und nur die darin vorkommenden Tasten werden übernommen.
  /// Sonst gilt die Reihenfolge der `buttons`-Liste.
  static List<Map<String, dynamic>> _orderedButtons(
    Map<String, dynamic> remoteJson,
  ) {
    final rawButtons = remoteJson['buttons'];
    final buttons = <Map<String, dynamic>>[];
    final byId = <String, Map<String, dynamic>>{};
    if (rawButtons is List) {
      for (final entry in rawButtons) {
        if (entry is! Map) continue;
        final button = Map<String, dynamic>.from(entry);
        buttons.add(button);
        final id = button['id'];
        if (id is String && id.isNotEmpty) byId.putIfAbsent(id, () => button);
      }
    }

    final gridLayout = remoteJson['gridLayout'];
    if (gridLayout is Map) {
      final cells = gridLayout['cells'];
      if (cells is List && cells.isNotEmpty) {
        final ordered = <Map<String, dynamic>>[];
        final used = <Map<String, dynamic>>{};
        for (final cell in cells) {
          if (cell is! String || cell.isEmpty) continue;
          final button = byId[cell];
          if (button == null) continue;
          // Dieselbe Schaltfläche kann nicht zweimal vorkommen.
          if (!used.add(button)) continue;
          ordered.add(button);
        }
        return ordered;
      }
    }
    return buttons;
  }

  /// Bezeichnung und Symbolschlüssel einer Taste.
  ///
  /// Das Feld `image` der Quelldatei hat Vorrang; sonst wird ein bekannter
  /// MaterialIcons-Codepoint ausgewertet, andernfalls „Taste N“ verwendet.
  static ({String label, String? iconKey}) _describeButton(
    Map<String, dynamic> button,
    int index,
  ) {
    final image = button['image'];
    if (image is String && image.trim().isNotEmpty) {
      final label = image.trim();
      // Nur den Symbolschlüssel aus dem Text übernehmen, die Bezeichnung
      // bleibt wie in der Quelldatei angegeben.
      return (label: label, iconKey: ButtonNaming.describe(label).iconKey);
    }

    final family = button['iconFontFamily'];
    final codePoint = _readInt(button['iconCodePoint']);
    if (codePoint != null &&
        (family == null || family == 'MaterialIcons')) {
      final info = _materialIconLabels[codePoint];
      if (info != null) return (label: info.label, iconKey: info.iconKey);
    }

    return (label: 'Taste ${index + 1}', iconKey: null);
  }

  // ---------------------------------------------------------------------
  // Signal-Umwandlung
  // ---------------------------------------------------------------------

  /// Wandelt das Signal einer einzelnen Taste um.
  ///
  /// Wirft [_SkippedButton] mit deutscher Begründung, wenn die Taste nicht
  /// übernommen werden kann (die Datei wird dadurch nicht abgebrochen).
  static IrCode _convertButton(Map<String, dynamic> button) {
    final rawData = _readNonEmptyString(button['rawData']);
    if (rawData != null &&
        rawData.trimLeft().toUpperCase().startsWith('NEC:')) {
      throw const _SkippedButton(
        'Kundenspezifische NEC-Zeiten werden nicht unterstützt.',
      );
    }

    final protocolId = _normalizeProtocolId(button['protocol']);
    final params = _readParams(button['protocolParams']);

    // NEC: Das HEX-Feld (8-stelliger 32-Bit-Code) hat Vorrang vor einem
    // Legacy-Code; das Signal wird als Rohmuster MSB-first abgelegt.
    if (protocolId == 'nec') {
      return _convertNec(button, params);
    }

    if (protocolId.isNotEmpty) {
      return _convertProtocol(protocolId, params);
    }

    // Kein Protokoll: echte Rohdaten oder Legacy-NEC-Code.
    final code = _readInt(button['code']);
    if (rawData != null) {
      final frequencyRaw = button['frequency'];
      if (frequencyRaw == null) {
        throw const _SkippedButton(
          'Für die Rohdaten fehlt die Trägerfrequenz.',
        );
      }
      try {
        final frequency = RawSignalCodec.parseFrequency(frequencyRaw);
        final pattern = _parseRawPattern(rawData);
        return IrCode.raw(frequencyHz: frequency, pattern: pattern);
      } on IrValidationException catch (error) {
        throw _SkippedButton(error.message);
      }
    }
    if (code != null) {
      return _necRawFromInt(code);
    }
    throw const _SkippedButton(
      'Für diese Taste ist kein Signal angegeben.',
    );
  }

  /// NEC-Taste: 32-Bit-HEX-Code (vorrangig) oder Legacy-Code als Rohmuster.
  static IrCode _convertNec(Map<String, dynamic> button, Map<String, Object?> params) {
    final hexRaw = params['hex'];
    if (hexRaw != null && '$hexRaw'.trim().isNotEmpty) {
      return _necRawFromHex('$hexRaw'.trim());
    }
    final code = _readInt(button['code']);
    if (code != null) return _necRawFromInt(code);
    throw const _SkippedButton(
      'Für den NEC-Code fehlt der HEX-Wert (Feld „hex“).',
    );
  }

  /// Protokollbasierte Taste auf unseren Encoder abbilden und validieren.
  static IrCode _convertProtocol(
    String protocolId,
    Map<String, Object?> params,
  ) {
    final alias = _protocolAliases[protocolId] ?? protocolId;
    final registry = IrEncoderRegistry.instance;
    if (!registry.supports(alias)) {
      throw _SkippedButton(
        'Das Protokoll „$protocolId“ wird nicht unterstützt.',
      );
    }

    var mapped = _mapParams(alias, params);
    if (alias == 'rca') {
      mapped = _normalizeRcaParams(mapped);
    }

    final code = IrCode.protocol(protocolId: alias, params: mapped);
    try {
      registry.compile(code, preview: true);
    } on IrValidationException catch (error) {
      throw _SkippedButton('Protokoll „$protocolId“: ${error.message}');
    }
    return code;
  }

  /// Übernimmt nur die Parameter, die unser Encoder kennt (Werte als Text).
  static Map<String, dynamic> _mapParams(
    String protocolId,
    Map<String, Object?> params,
  ) {
    final definition = IrEncoderRegistry.instance.definitionFor(protocolId);
    final fieldIds = definition?.fields.map((field) => field.id).toSet();
    final mapped = <String, dynamic>{};
    params.forEach((key, value) {
      if (value == null) return;
      if (fieldIds != null && !fieldIds.contains(key)) return;
      final String? text;
      if (value is String) {
        text = value;
      } else if (value is bool) {
        text = value ? 'true' : 'false';
      } else if (value is int) {
        text = value.toString();
      } else if (value is double) {
        text = value == value.truncateToDouble()
            ? value.truncate().toString()
            : value.toString();
      } else {
        return;
      }
      if (text.trim().isNotEmpty) mapped[key] = text;
    });
    return mapped;
  }

  /// RCA-Adresse auf ein Nibble (4 Bit) normalisieren.
  ///
  /// Zweistellige Werte wie `0F` werden auf `F` gekürzt; Werte oberhalb
  /// von 0x0F lassen sich nicht übernehmen und werden übersprungen.
  static Map<String, dynamic> _normalizeRcaParams(Map<String, dynamic> params) {
    final raw = params['address'];
    if (raw == null) return params;
    final text = '$raw'.trim();
    if (text.length <= 1) return params;
    final value = int.tryParse(text, radix: 16);
    if (value == null || value > 0x0F) {
      throw _SkippedButton(
        'Die RCA-Adresse „$text“ ist kein gültiges 4-Bit-Nibble (0–F).',
      );
    }
    return <String, dynamic>{
      ...params,
      'address': value.toRadixString(16).toUpperCase(),
    };
  }

  /// Standardpause am Ende einer Aufnahme, die mit einem Puls endet
  /// (wie im Flipper-Konverter).
  static const int _defaultTrailingGapUs = 30000;

  /// Parst Rohdaten wie [RawSignalCodec.parsePattern], hängt aber an eine
  /// Aufnahme mit ungerader Wertanzahl (endet mit Puls) eine Standardpause
  /// an, statt sie zu verwerfen – `ConsumerIrManager` erwartet Paare.
  static List<int> _parseRawPattern(String rawData) {
    final cleaned = rawData
        .replaceAll(RegExp(r'//[^\n]*'), ' ')
        .replaceAll(RegExp(r'#[^\n]*'), ' ')
        .replaceAll(RegExp(r'[\[\]\(\)]'), ' ');
    final tokens = cleaned
        .split(RegExp(r'[\s,;]+'))
        .where((token) => token.isNotEmpty)
        .toList();
    if (tokens.isEmpty) {
      throw const IrValidationException(
        'Die Pulsfolge ist leer. Erwartet werden Werte in Mikrosekunden '
        '(z. B. „9000 4500 560 560 …“).',
      );
    }
    if (tokens.length > RawSignalCodec.maxEntries) {
      throw IrValidationException(
        'Die Pulsfolge ist zu lang (${tokens.length} Werte). Erlaubt sind '
        'höchstens ${RawSignalCodec.maxEntries} Werte.',
      );
    }
    final pattern = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      final value = _parseRawInt(tokens[i]);
      if (value == null) {
        throw IrValidationException(
          'Ungültiger Wert „${tokens[i]}“ an Position ${i + 1}. Erlaubt sind '
          'ganze Zahlen in Mikrosekunden (z. B. 9000 oder 0x2328).',
        );
      }
      if (value < RawSignalCodec.minDurationUs ||
          value > RawSignalCodec.maxDurationUs) {
        throw IrValidationException(
          'Der Wert an Position ${i + 1} ($value µs) liegt außerhalb des '
          'erlaubten Bereichs von ${RawSignalCodec.minDurationUs} bis '
          '${RawSignalCodec.maxDurationUs} µs.',
        );
      }
      pattern.add(value);
    }
    if (pattern.length < 2) {
      throw const IrValidationException(
        'Die Pulsfolge muss mindestens aus einem Puls und einer Pause '
        'bestehen (z. B. „9000 4500“).',
      );
    }
    if (pattern.length.isOdd) {
      pattern.add(_defaultTrailingGapUs);
    }
    return pattern;
  }

  /// Liest einen einzelnen Timing-Wert (Dezimal oder `0x`-HEX).
  static int? _parseRawInt(String token) {
    if (RegExp(r'^0[xX][0-9a-fA-F]+$').hasMatch(token)) {
      return int.tryParse(token.substring(2), radix: 16);
    }
    if (RegExp(r'^\d+$').hasMatch(token)) return int.tryParse(token);
    return null;
  }

  // ---------------------------------------------------------------------
  // NEC-Rohmuster (Referenz-„nec.dart“)
  // ---------------------------------------------------------------------

  /// Baut das NEC-Rohmuster aus einem 32-Bit-HEX-Code (MSB-first).
  static IrCode _necRawFromHex(String hex) {
    var text = hex.trim().replaceAll(RegExp(r'\s+'), '');
    if (text.toLowerCase().startsWith('0x')) text = text.substring(2);
    if (text.isEmpty ||
        text.length > 8 ||
        !RegExp(r'^[0-9a-fA-F]+$').hasMatch(text)) {
      throw _SkippedButton(
        'Der NEC-Code „$hex“ ist kein gültiger HEX-Wert (bis zu 8 Stellen).',
      );
    }
    final value = int.parse(text, radix: 16) & 0xFFFFFFFF;
    return _necRawFromInt(value);
  }

  /// Baut das NEC-Rohmuster aus einem 32-Bit-Code (MSB-first, mit Pad).
  static IrCode _necRawFromInt(int code) {
    final value = code & 0xFFFFFFFF;
    final pattern = <int>[_necPreambleMarkUs, _necPreambleSpaceUs];
    for (var bitIndex = 31; bitIndex >= 0; bitIndex--) {
      final bit = (value >> bitIndex) & 1;
      pattern
        ..add(_necBitMarkUs)
        ..add(bit == 0 ? _necZeroSpaceUs : _necOneSpaceUs);
    }
    pattern.add(_necBitMarkUs);
    var used = 0;
    for (final entry in pattern) {
      used += entry;
    }
    final gap = _necTargetUs - used;
    pattern.add(gap > 0 ? gap : 0);
    return IrCode.raw(frequencyHz: _necCarrierHz, pattern: pattern);
  }

  // ---------------------------------------------------------------------
  // Hilfsfunktionen
  // ---------------------------------------------------------------------

  /// Normalisiert eine Protokoll-Kennung (Kleinbuchstaben, `-` → `_`).
  static String _normalizeProtocolId(Object? raw) {
    if (raw is! String) return '';
    return raw.trim().toLowerCase().replaceAll('-', '_');
  }

  /// Liest die Protokollparameter als Map (leere Map, wenn nichts vorliegt).
  static Map<String, Object?> _readParams(Object? raw) {
    if (raw is! Map) return const <String, Object?>{};
    final params = <String, Object?>{};
    raw.forEach((key, value) {
      params['$key'] = value;
    });
    return params;
  }

  /// Liest eine Ganzzahl aus int/num/String, sonst `null`.
  static int? _readInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  /// Liest einen nicht-leeren Text, sonst `null`.
  static String? _readNonEmptyString(Object? raw) {
    if (raw is! String) return null;
    return raw.trim().isEmpty ? null : raw;
  }
}
