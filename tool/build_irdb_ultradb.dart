// Erzeugt eine Zusatzdatenbank `ultradb/irdb.ultradb` aus einer lokalen
// Kopie der irdb-Datenbank von probonopd (https://github.com/probonopd/irdb).
//
// Aufruf:
//   dart run tool/build_irdb_ultradb.dart <pfad-zu-irdb> [ausgabe.ultradb]
//
// Erwartete Struktur (SRC kann das Repo-Root mit `codes/` oder direkt der
// `codes/`-Ordner sein):
//   codes/<Hersteller>/<Geräteklasse>/<device,subdevice>.csv
//
// Jede CSV-Datei hat die Kopfzeile
//   functionname,protocol,device,subdevice,function
// und je Zeile einen Funktionsnamen, den Protokollnamen sowie die
// dezimalen Werte für Gerät, Untergerät und Funktion.
//
// Konvertierung: Aus device/subdevice/function wird je nach Protokoll ein
// `IrCode` unserer Encoder gebaut (Parameter-Namen und Maskierung wie im
// Flipper-Konverter). Zu den abgedeckten irdb-Protokollen gehören NEC,
// NEC1, NEC2, NECx1, NECx2, RC5, RC5-7F, RC6, Sony12/15/20, JVC, Denon,
// Sharp, Pioneer, RCA, RCA-38, Thomson7, Samsung32 und – nur im belegten
// Teilbereich (subdevice 0–3, function 0–63) – Panasonic als
// Kaseikyo-Code. Alle übrigen Protokolle und Varianten (z. B. Aiwa,
// Mitsubishi, MCE, Denon-K, JVC{2}, NEC1-y1/y2/y3) werden übersprungen
// und nach Protokoll gezählt; kaputte Zeilen werden übersprungen und
// gezählt, ohne den Lauf abzubrechen.
//
// Deduplizierung: Ein Signal wird nur geschrieben, wenn sein kompiliertes
// Muster (`Frequenz|Pulsfolge`, kompiliert mit `preview: true`, damit
// Toggle-Bits stabil bleiben) weder in der gebündelten Flipper-Datenbank
// (`assets/catalog/flipper_irdb.db`), noch in einer anderen vorhandenen
// `ultradb/*.ultradb` und noch nicht weiter oben in dieser Erzeugung
// vorkommt. Geräte ohne neue Signale und Marken ohne Geräte entfallen.
//
// Die irdb steht unter einer eigenen, permissiven Lizenz
// (siehe LICENSE.md im irdb-Repo).

import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/flipper/flipper_signal_converter.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_signal.dart';
import 'package:ultra_remote/backend/util/button_naming.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Aufruf: dart run tool/build_irdb_ultradb.dart <pfad-zu-irdb> [ausgabe.ultradb]',
    );
    exit(64);
  }
  final sourceDir = Directory(args[0]);
  if (!sourceDir.existsSync()) {
    stderr.writeln('Quellordner nicht gefunden: ${args[0]}');
    exit(66);
  }
  // Repo-Root (mit `codes/`) und `codes/`-Ordner selbst werden akzeptiert.
  final codesDir = Directory('${sourceDir.path}/codes').existsSync()
      ? Directory('${sourceDir.path}/codes')
      : sourceDir;
  final codesPrefix = codesDir.path.replaceAll('\\', '/');

  final outputPath = args.length > 1 ? args[1] : _defaultOutputPath();
  final outputFile = File(outputPath);

  final files = <File>[];
  for (final entity in codesDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll('\\', '/');
    final relative = path.substring(codesPrefix.length + 1);
    if (relative.startsWith('.git/')) continue;
    if (!relative.toLowerCase().endsWith('.csv')) continue;
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  stdout.writeln('${files.length} CSV-Dateien gefunden.');

  // Kompilierte Mustersschlüssel der Vergleichsdatenbanken laden.
  final flipperKeys = _loadKeys(_flipperDbPath(), 'Flipper-Datenbank');
  stdout.writeln(
    '${flipperKeys.length} kompilierte Signalmuster aus der Flipper-Datenbank geladen.',
  );
  final existingUltradbKeys = <String>{};
  final outputDir = outputFile.parent;
  if (outputDir.existsSync()) {
    final ownPath = outputFile.absolute.path.toLowerCase();
    for (final entity in outputDir.listSync()) {
      if (entity is! File) continue;
      if (!entity.path.toLowerCase().endsWith('.ultradb')) continue;
      if (entity.absolute.path.toLowerCase() == ownPath) continue;
      existingUltradbKeys.addAll(_loadKeys(entity.path, 'ultradb-Datei'));
    }
  }
  if (existingUltradbKeys.isNotEmpty) {
    stdout.writeln(
      '${existingUltradbKeys.length} kompilierte Signalmuster aus vorhandenen '
      'ultradb-Dateien geladen.',
    );
  }
  final writtenKeys = <String>{};

  outputFile.parent.createSync(recursive: true);
  if (outputFile.existsSync()) outputFile.deleteSync();

  final db = sqlite3.open(outputPath);
  db.execute('PRAGMA journal_mode = OFF');
  db.execute('PRAGMA synchronous = OFF');
  for (final statement in CatalogSchema.createStatements) {
    db.execute(statement);
  }

  final insertBrand = db.prepare(
    'INSERT INTO brands (id, name, sort_name) VALUES (?, ?, ?)',
  );
  final insertDevice = db.prepare(
    'INSERT INTO devices (id, brand_id, name, category, source_path) VALUES (?, ?, ?, ?, ?)',
  );
  final insertSignal = db.prepare(
    'INSERT INTO signals (id, device_id, name, canonical, format, code_json, position) '
    'VALUES (?, ?, ?, ?, ?, ?, ?)',
  );

  final brandIds = <String, int>{};
  var deviceId = 0;
  var signalId = 0;
  var filesParsed = 0;
  var filesSkipped = 0;
  var devicesWithoutSignals = 0;
  var totalRows = 0;
  var signalsImported = 0;
  var dupFlipper = 0;
  var dupUltradb = 0;
  var dupInternal = 0;
  var signalsError = 0;
  final unsupportedByProtocol = <String, int>{};
  final errorReasons = <String, int>{};
  final categoryCounts = <String, int>{};
  final writtenProtocolCounts = <String, int>{};

  void noteError(String reason) {
    signalsError++;
    final key = reason.length > 70 ? reason.substring(0, 70) : reason;
    errorReasons[key] = (errorReasons[key] ?? 0) + 1;
  }

  db.execute('BEGIN');
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final relative = normalized.substring(codesPrefix.length + 1);
    final parts = relative.split('/');
    if (parts.length < 3) {
      filesSkipped++;
      noteError('Datei ohne Hersteller-/Klassenordner: $relative');
      continue;
    }
    final brandName = parts[0];
    final deviceClassRaw = parts[1];
    final category = _categoryFor(deviceClassRaw);

    final String content;
    try {
      content = utf8.decode(
        file.readAsBytesSync(),
        allowMalformed: true,
      );
    } on FileSystemException catch (error) {
      filesSkipped++;
      noteError('Datei nicht lesbar: ${error.message}');
      continue;
    }
    final lines = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    if (lines.isEmpty) {
      filesSkipped++;
      noteError('Leere Datei: $relative');
      continue;
    }

    final header = _parseCsvLine(lines.first.replaceAll('\uFEFF', ''));
    final headerLower = <String>[
      for (final field in header) field.trim().toLowerCase(),
    ];
    final nameIdxRaw = headerLower.indexOf('functionname');
    final protocolIdx = headerLower.indexOf('protocol');
    final deviceIdx = headerLower.indexOf('device');
    final subdeviceIdx = headerLower.indexOf('subdevice');
    final functionIdx = headerLower.lastIndexOf('function');
    if (protocolIdx < 0 ||
        deviceIdx < 0 ||
        subdeviceIdx < 0 ||
        functionIdx < 0) {
      filesSkipped++;
      noteError('Datei ohne gültige Kopfzeile: $relative');
      continue;
    }
    final nameIdx = nameIdxRaw >= 0 ? nameIdxRaw : 0;
    filesParsed++;

    String? firstProtocol;
    String? firstDeviceRaw;
    String? firstSubdeviceRaw;
    final newSignals = <({String name, String? canonical, IrCode code})>[];

    for (var i = 1; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      totalRows++;
      final fields = _parseCsvLine(line);
      final maxIdx = <int>[
        nameIdx,
        protocolIdx,
        deviceIdx,
        subdeviceIdx,
        functionIdx,
      ].reduce((a, b) => a > b ? a : b);
      if (fields.length <= maxIdx) {
        noteError('Zeile mit zu wenigen Feldern in $relative');
        continue;
      }
      final protocolRaw = fields[protocolIdx].trim();
      if (firstProtocol == null) {
        firstProtocol = protocolRaw;
        firstDeviceRaw = fields[deviceIdx].trim();
        firstSubdeviceRaw = fields[subdeviceIdx].trim();
      }
      final device = int.tryParse(fields[deviceIdx].trim());
      final subdevice = int.tryParse(fields[subdeviceIdx].trim());
      final function = int.tryParse(fields[functionIdx].trim());
      if (device == null || subdevice == null || function == null) {
        noteError('Nichtnumerische device/subdevice/function-Werte in $relative');
        continue;
      }

      final IrCode? code;
      try {
        code = _convert(protocolRaw, device, subdevice, function);
      } on FormatException catch (error) {
        noteError(error.message);
        continue;
      }
      if (code == null) {
        final key = protocolRaw.isEmpty ? '(leer)' : protocolRaw;
        unsupportedByProtocol[key] = (unsupportedByProtocol[key] ?? 0) + 1;
        continue;
      }
      final String? key = _compiledKey(code);
      if (key == null) {
        noteError('Signal in $relative lässt sich nicht kompilieren.');
        continue;
      }
      if (flipperKeys.contains(key)) {
        dupFlipper++;
        continue;
      }
      if (existingUltradbKeys.contains(key)) {
        dupUltradb++;
        continue;
      }
      if (!writtenKeys.add(key)) {
        dupInternal++;
        continue;
      }
      var signalName = fields[nameIdx].trim();
      if (signalName.isEmpty) signalName = 'Taste $function';
      newSignals.add((
        name: signalName,
        canonical: ButtonNaming.canonicalFor(signalName),
        code: code,
      ));
    }

    if (newSignals.isEmpty) {
      devicesWithoutSignals++;
      continue;
    }

    // Marke und Gerät erst anlegen, wenn mindestens ein neues Signal da ist.
    final brandKey = brandName.toLowerCase();
    final brandId = brandIds.putIfAbsent(brandKey, () {
      final id = brandIds.length + 1;
      insertBrand.execute(<Object?>[id, brandName, brandKey]);
      return id;
    });

    deviceId++;
    insertDevice.execute(<Object?>[
      deviceId,
      brandId,
      _deviceName(
        brandName: brandName,
        deviceClassRaw: deviceClassRaw,
        fileName: parts.last,
        protocolRaw: firstProtocol ?? '',
        deviceRaw: firstDeviceRaw ?? '',
        subdeviceRaw: firstSubdeviceRaw ?? '',
      ),
      category,
      relative,
    ]);
    categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;

    var position = 0;
    for (final signal in newSignals) {
      signalId++;
      insertSignal.execute(<Object?>[
        signalId,
        deviceId,
        signal.name,
        signal.canonical,
        signal.code.format.name,
        jsonEncode(signal.code.toJson()),
        position,
      ]);
      position++;
      signalsImported++;
      final protocolId = signal.code.protocolId ?? '?';
      writtenProtocolCounts[protocolId] =
          (writtenProtocolCounts[protocolId] ?? 0) + 1;
    }
  }
  db.execute('COMMIT');

  final unsupportedTotal = unsupportedByProtocol.values.fold<int>(
    0,
    (sum, count) => sum + count,
  );
  final metaInsert = db.prepare('INSERT INTO meta (key, value) VALUES (?, ?)');
  final meta = <String, String>{
    'schema_version': '${CatalogSchema.version}',
    'catalog_version': '1',
    'source_name': 'irdb',
    'source': 'probonopd/irdb',
    'source_commit': _gitHead(sourceDir),
    'built_at': DateTime.now().toUtc().toIso8601String(),
    'device_count': '$deviceId',
    'signal_count': '$signalsImported',
    'brand_count': '${brandIds.length}',
    'duplicate_flipper_count': '$dupFlipper',
    'duplicate_ultradb_count': '$dupUltradb',
    'duplicate_internal_count': '$dupInternal',
    'skipped_unsupported_count': '$unsupportedTotal',
    'skipped_error_count': '$signalsError',
  };
  meta.forEach((key, value) => metaInsert.execute(<Object?>[key, value]));
  metaInsert.close();

  insertBrand.close();
  insertDevice.close();
  insertSignal.close();
  db.execute('VACUUM');
  db.close();

  final sizeMb = outputFile.lengthSync() / (1024 * 1024);
  stdout
    ..writeln('Fertig: $outputPath (${sizeMb.toStringAsFixed(2)} MB)')
    ..writeln(
      'Marken: ${brandIds.length}, Geräte: $deviceId, Signale: $signalsImported',
    )
    ..writeln(
      'Dateien: $filesParsed gelesen, $filesSkipped übersprungen; '
      'Zeilen gesamt: $totalRows; Geräte ohne neue Signale: $devicesWithoutSignals',
    )
    ..writeln(
      'Dubletten: $dupFlipper gegen Flipper-Datenbank, $dupUltradb gegen '
      'vorhandene ultradb-Dateien, $dupInternal intern',
    )
    ..writeln(
      'Übersprungen: $unsupportedTotal nicht unterstützte Protokoll-Zeilen, '
      '$signalsError fehlerhafte Zeilen',
    )
    ..writeln('Kategorien (Top 10): ${_top(categoryCounts, 10)}')
    ..writeln('Geschriebene Protokolle: ${_top(writtenProtocolCounts, 20)}');
  if (unsupportedByProtocol.isNotEmpty) {
    stdout.writeln(
      'Top übersprungene Protokolle: ${_top(unsupportedByProtocol, 15)}',
    );
  }
  if (errorReasons.isNotEmpty) {
    stdout.writeln('Häufigste Fehler: ${_top(errorReasons, 10)}');
  }
}

/// Wandelt eine irdb-Zeile in einen `IrCode` um.
///
/// Rückgabe `null` heißt: Protokoll oder Variante wird nicht unterstützt.
/// Wirft [FormatException] mit deutscher Meldung bei kaputten Werten
/// (negative Werte oder Werte außerhalb der Byte-/Bitbereiche).
IrCode? _convert(String protocolRaw, int device, int subdevice, int function) {
  if (device < 0 || function < 0 || subdevice < -1) {
    throw FormatException(
      'Negative device-/subdevice-/function-Werte '
      '($device/$subdevice/$function) für Protokoll „$protocolRaw“.',
    );
  }
  final protocol = protocolRaw.trim().toLowerCase();
  String byte(int value) => FlipperSignalConverter.hexByte(value);
  IrCode proto(String id, Map<String, dynamic> params) =>
      IrCode.protocol(protocolId: id, params: params);
  void requireByte(int value, String label) {
    if (value < 0 || value > 0xFF) {
      throw FormatException(
        '$label-Wert $value liegt außerhalb des Bytebereichs '
        'für Protokoll „$protocolRaw“.',
      );
    }
  }

  switch (protocol) {
    case 'nec' || 'nec1':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      if (subdevice == -1) {
        return proto('nec', <String, dynamic>{
          'address': byte(device),
          'command': byte(function),
        });
      }
      requireByte(subdevice, 'Subdevice');
      return proto('necext', <String, dynamic>{
        'address': FlipperSignalConverter.hexValue(
          device | (subdevice << 8),
          4,
        ),
        'command': byte(function),
      });
    case 'nec2':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      if (subdevice == -1) {
        return proto('nec2', <String, dynamic>{
          'address': byte(device),
          'command': byte(function),
        });
      }
      requireByte(subdevice, 'Subdevice');
      // Drahtfolge device, subdevice, function, ~function (MSB-/LSB-übergreifend
      // über die NEC-Familie) entspricht der 16-Bit-Adresse von NECext.
      return proto('necext', <String, dynamic>{
        'address': FlipperSignalConverter.hexValue(
          device | (subdevice << 8),
          4,
        ),
        'command': byte(function),
      });
    case 'necx1' || 'necx2':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      final int secondByte;
      if (subdevice == -1) {
        secondByte = (~device) & 0xFF;
      } else {
        requireByte(subdevice, 'Subdevice');
        secondByte = subdevice;
      }
      final frame =
          (device << 24) |
          (secondByte << 16) |
          (function << 8) |
          ((~function) & 0xFF);
      return proto(protocol, <String, dynamic>{
        'hex': FlipperSignalConverter.hexValue(frame, 8),
      });
    case 'samsung32':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      return proto('samsung32', <String, dynamic>{
        'address': byte(device),
        'command': byte(function),
      });
    case 'rc5':
      if (function <= 0x3F) {
        return proto('rc5', <String, dynamic>{
          'address': byte(device & 0x1F),
          'command': byte(function),
        });
      }
      return proto('rc5x', <String, dynamic>{
        'address': byte(device & 0x1F),
        'command': byte(function),
      });
    case 'rc5-7f':
      return proto('rc5x', <String, dynamic>{
        'address': byte(device & 0x1F),
        'command': byte(function),
      });
    case 'rc6':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      return proto('rc6', <String, dynamic>{
        'address': byte(device),
        'command': byte(function),
      });
    case 'sony12':
      return proto('sirc12', <String, dynamic>{
        'address': byte(device & 0x1F),
        'command': byte(function & 0x7F),
      });
    case 'sony15':
      requireByte(device, 'Device');
      return proto('sirc15', <String, dynamic>{
        'address': byte(device),
        'command': byte(function & 0x7F),
      });
    case 'sony20':
      if (subdevice < 0) return null;
      requireByte(subdevice, 'Subdevice');
      return proto('sirc20', <String, dynamic>{
        'address': FlipperSignalConverter.hexValue(
          (device & 0x1F) | (subdevice << 5),
          4,
        ),
        'command': byte(function & 0x7F),
      });
    case 'jvc':
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      // JVC sendet beide Bytes LSB-zuerst; der Encoder sendet die 16 Bit
      // MSB-zuerst, daher werden beide Bytes bitgedreht übergeben.
      final combined = (_reverse8(device) << 8) | _reverse8(function);
      return proto('jvc', <String, dynamic>{
        'hex': FlipperSignalConverter.hexValue(combined, 4),
      });
    case 'denon' || 'sharp':
      if (device > 0x1F) {
        throw FormatException(
          'Device-Wert $device ist für „$protocolRaw“ zu groß (5 Bit).',
        );
      }
      requireByte(function, 'Function');
      // 13-Bit-Drahtfolge: 5 Bit Adresse, danach 8 Bit Kommando (MSB-zuerst).
      final combined = (device << 11) | (function << 3);
      return proto(protocol, <String, dynamic>{
        'hex': FlipperSignalConverter.hexValue(combined, 4),
      });
    case 'pioneer':
      // Mit Untergerät trägt Pioneer ein zweites Adressbyte, das unser
      // Encoder nicht abbildet – diese Zeilen werden übersprungen.
      if (subdevice != -1) return null;
      requireByte(device, 'Device');
      requireByte(function, 'Function');
      return proto('pioneer', <String, dynamic>{
        'address': byte(device),
        'command': byte(function),
      });
    case 'rca' || 'rca-38':
      requireByte(function, 'Function');
      return proto('rca', <String, dynamic>{
        'address': byte(device & 0x0F),
        'command': byte(function),
      });
    case 'panasonic':
      // Belegter Teilbereich: device = Genrebyte (Adressbyte 0),
      // subdevice = ID-Byte (0–3), Kommando = function << 4 mit
      // Herstellerbytes 02 20 (Kaseikyo). Größere Werte gehören zu
      // Varianten, die unser Encoder nicht sicher abbildet.
      if (subdevice < 0 || subdevice > 3 || function > 63) return null;
      requireByte(device, 'Device');
      final command16 = function << 4;
      return proto('kaseikyo', <String, dynamic>{
        'address': '${byte(device)} 02 20 ${byte(subdevice)}',
        'command': '${byte(command16 & 0xFF)} ${byte((command16 >> 8) & 0xFF)}',
      });
    case 'thomson7':
      return proto('thomson7', <String, dynamic>{
        'address': byte(device & 0x0F),
        'command': byte(function),
      });
    default:
      return null;
  }
}

/// Kategorie-Slug aus dem Geräteklassen-Verzeichnis (Keyword-Mapping).
String _categoryFor(String deviceClassRaw) {
  final name = deviceClassRaw.toLowerCase();
  if (name.contains('tv')) return 'TVs';
  if (name.contains('projector')) return 'Projectors';
  if (name.contains('dvd')) return 'DVD_Players';
  if (name.contains('amplifier') ||
      name.contains('receiver') ||
      name.contains('audio')) {
    return 'Audio_and_Video_Receivers';
  }
  if (name.contains('cable') || name.contains('satellite')) {
    return 'Cable_Boxes';
  }
  return 'Miscellaneous';
}

/// Gerätename: `<Hersteller> · <Geräteklasse> · <Protokoll> <device>/<subdevice>`.
String _deviceName({
  required String brandName,
  required String deviceClassRaw,
  required String fileName,
  required String protocolRaw,
  required String deviceRaw,
  required String subdeviceRaw,
}) {
  final deviceClass = deviceClassRaw
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final protocol = protocolRaw.trim().isEmpty ? 'Unbekannt' : protocolRaw.trim();

  var deviceToken = deviceRaw.trim();
  var subdeviceToken = subdeviceRaw.trim();
  final stem = fileName.replaceAll(
    RegExp(r'\.csv$', caseSensitive: false),
    '',
  );
  final commaParts = stem.split(',');
  if (commaParts.length == 2 &&
      int.tryParse(commaParts[0].trim()) != null &&
      int.tryParse(commaParts[1].trim()) != null) {
    deviceToken = commaParts[0].trim();
    subdeviceToken = commaParts[1].trim();
  }
  if (deviceToken.isEmpty) deviceToken = '?';
  if (subdeviceToken.isEmpty) subdeviceToken = '?';
  return '$brandName · $deviceClass · $protocol $deviceToken/$subdeviceToken';
}

/// Dreht die Bitreihenfolge eines Bytes um (Bit 0 wird Bit 7 usw.).
int _reverse8(int value) {
  var result = 0;
  for (var i = 0; i < 8; i++) {
    result = (result << 1) | ((value >> i) & 1);
  }
  return result;
}

/// Parst eine CSV-Zeile; Felder in doppelten Anführungszeichen werden
/// als ein Feld gelesen (`""` ist ein ausgeschriebenes Anführungszeichen).
/// Anführungszeichen mitten im Feld bleiben unverändert.
List<String> _parseCsvLine(String line) {
  final fields = <String>[];
  var index = 0;
  final length = line.length;
  while (true) {
    final buffer = StringBuffer();
    if (index < length && line[index] == '"') {
      index++;
      while (index < length) {
        final char = line[index];
        if (char == '"') {
          if (index + 1 < length && line[index + 1] == '"') {
            buffer.write('"');
            index += 2;
          } else {
            index++;
            break;
          }
        } else {
          buffer.write(char);
          index++;
        }
      }
      // Etwaige Zeichen bis zum nächsten Komma anhängen (defensive
      // Behandlung fehlerhafter Zeilen wie `"OK"x,…`).
      while (index < length && line[index] != ',') {
        buffer.write(line[index]);
        index++;
      }
    } else {
      while (index < length && line[index] != ',') {
        buffer.write(line[index]);
        index++;
      }
    }
    fields.add(buffer.toString());
    if (index >= length) break;
    index++; // Komma überspringen; ein abschließendes Komma ergibt ein leeres Feld.
    if (index > length) break;
    if (index == length) {
      fields.add('');
      break;
    }
  }
  return fields;
}

/// Kompiliert einen Code und liefert den Dedupe-Schlüssel
/// `Frequenz|Pulsfolge` (Toggle-Zustände bleiben unverändert) oder `null`.
String? _compiledKey(IrCode code) {
  try {
    final IrSignal compiled =
        IrEncoderRegistry.instance.compile(code, preview: true);
    return '${compiled.frequencyHz}|${compiled.pattern.join(',')}';
  } on IrValidationException {
    return null;
  }
}

/// Lädt die Dedupe-Schlüssel aller Signale einer vorhandenen Katalogdatenbank.
Set<String> _loadKeys(String path, String label) {
  final keys = <String>{};
  if (!File(path).existsSync()) {
    stderr.writeln('Hinweis: $label nicht gefunden ($path) – wird übersprungen.');
    return keys;
  }
  final Database db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
  } on SqliteException catch (error) {
    stderr.writeln(
      'Hinweis: $label konnte nicht geöffnet werden: ${error.message}',
    );
    return keys;
  }
  try {
    final rows = db.select('SELECT code_json FROM signals');
    for (final row in rows) {
      try {
        final code = IrCode.fromJson(
          Map<String, dynamic>.from(
            jsonDecode(row['code_json'] as String) as Map,
          ),
        );
        final key = _compiledKey(code);
        if (key != null) keys.add(key);
      } on FormatException {
        // Defekte Zeile – ohne Schlüssel zählt sie nicht als Dublette.
      }
    }
  } on SqliteException catch (error) {
    stderr.writeln('Hinweis: $label konnte nicht gelesen werden: ${error.message}');
  } finally {
    db.close();
  }
  return keys;
}

/// Pfad zur gebündelten Flipper-Datenbank: Arbeitsverzeichnis zuerst,
/// sonst relativ zum Skript (`tool/` → Repo-Wurzel).
String _flipperDbPath() {
  if (File(CatalogSchema.assetPath).existsSync()) {
    return CatalogSchema.assetPath;
  }
  return _repoRelative(CatalogSchema.assetPath);
}

/// Standard-Ausgabepfad relativ zum Repo (`ultradb/irdb.ultradb`).
String _defaultOutputPath() => _repoRelative('ultradb/irdb.ultradb');

String _repoRelative(String relativePath) {
  final scriptDir = File.fromUri(Platform.script).parent;
  return '${scriptDir.parent.path}/$relativePath';
}

String _top(Map<String, int> counts, int limit) {
  final entries = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return entries.take(limit).map((e) => '${e.key}=${e.value}').join(', ');
}

String _gitHead(Directory repo) {
  try {
    final result = Process.runSync(
      'git',
      <String>['-C', repo.path, 'rev-parse', 'HEAD'],
    );
    if (result.exitCode == 0) return (result.stdout as String).trim();
  } catch (_) {
    // Kein Git verfügbar – kein Beinbruch.
  }
  return 'unbekannt';
}
