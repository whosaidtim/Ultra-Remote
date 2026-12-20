// Erzeugt eine Zusatzdatenbank `ultradb/xiaomi.ultradb` aus den Flipper-`.ir`-
// Dateien, die der Python-Exporter des Projekts ysard/mi_remote_database
// (https://github.com/ysard/mi_remote_database) aus dem Xiaomi-Mi-Remote-Dump
// erzeugt hat. Der Dump liegt als Release-Asset `database_dump.tar.xz` vor;
// der Export läuft mit `python -m src db_export -f flipper -d <typ>`.
//
// Aufruf:
//   dart run tool/build_xiaomi_ultradb.dart <pfad-zur-exportierten-.ir-Struktur> [ausgabe.ultradb]
//
// Erwartete Struktur (ein Export-Ordner je Gerätetyp, Dateien flach darin):
//   <struktur>/1_TV/*.ir
//   <struktur>/4_DVD/*.ir
//   <struktur>/6_Fan/*.ir
//   <struktur>/10_Projector/*.ir
//
// Die Kategorie kommt aus dem Typ-Ordner bzw. der Kopfzeile der `.ir`-Datei
// (`# Device: …; Brand: …; Model: …`). Berücksichtigt werden ausschließlich
// die Festcode-Gerätetypen 1 (TV → TVs), 4 (DVD → DVD_Players),
// 6 (Ventilator → Fans) und 10 (Projektor → Projectors). Klimaanlagen
// (Typ 3, verschlüsselt/stateful) und alle übrigen Typen werden ausdrücklich
// übersprungen.
//
// Marke und Modell stammen aus dem Export-Kontext: Die Marke aus der
// Kopfzeile (bzw. dem Dateinamen-Präfix), die Modellkennung aus dem
// Dateinamen des Exporters (`<Marke>_<Modellkennung>.ir`), weil die
// Modellangabe in der Kopfzeile durch das Muster-Caching des Exporters
// von einer anderen Modelldatei stammen kann.
//
// Deduplizierung: Ein Signal wird nur geschrieben, wenn sein kompiliertes
// Muster (`Frequenz|Pulsfolge`) weder in der gebündelten Flipper-Datenbank
// (`assets/catalog/flipper_irdb.db`), noch in einer anderen vorhandenen
// `ultradb/*.ultradb` und noch nicht weiter oben in dieser Erzeugung
// vorkommt. Geräte ohne neue Signale und Marken ohne Geräte entfallen.

import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/flipper/flipper_ir_parser.dart';
import 'package:ultra_remote/backend/flipper/flipper_signal_converter.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_signal.dart';
import 'package:ultra_remote/backend/util/button_naming.dart';

/// Festcode-Gerätetypen des Xiaomi-Dumps → Katalog-Kategorien.
///
/// Typ 3 (Klimaanlagen) fehlt bewusst: Diese Signale sind verschlüsselt bzw.
/// stateful und werden nicht exportiert.
const Map<String, String> _categoryByTypeId = <String, String>{
  '1': 'TVs',
  '4': 'DVD_Players',
  '6': 'Fans',
  '10': 'Projectors',
};

/// Gerätenamen aus der `.ir`-Kopfzeile → Katalog-Kategorien (Ersatz, falls
/// kein Typ-Ordner in der Struktur vorhanden ist).
const Map<String, String> _categoryByDeviceName = <String, String>{
  'TV': 'TVs',
  'DVD': 'DVD_Players',
  'Fan': 'Fans',
  'Projector': 'Projectors',
};

/// Ausgabereihenfolge der Gerätetypen (Dump-ID → Kategorie).
const List<String> _orderedTypeIds = <String>['1', '4', '6', '10'];

final RegExp _typeDirPattern = RegExp(r'^(\d+)_');
final RegExp _headerPattern =
    RegExp(r'^#\s*Device:\s*(.+?);\s*Brand:\s*(.+?);\s*Model:\s*(.+?);', multiLine: true);
final RegExp _modelIdPattern = RegExp(r'_(xm|kk|mi|mx|yk)_\d+(?:_\d+)*$');

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Aufruf: dart run tool/build_xiaomi_ultradb.dart '
      '<pfad-zur-exportierten-.ir-Struktur> [ausgabe.ultradb]',
    );
    exit(64);
  }
  final sourceDir = Directory(args[0]);
  if (!sourceDir.existsSync()) {
    stderr.writeln('Quellordner nicht gefunden: ${args[0]}');
    exit(66);
  }
  final outputPath = args.length > 1 ? args[1] : 'ultradb/xiaomi.ultradb';
  final outputFile = File(outputPath);
  final sourcePrefix = sourceDir.path.replaceAll('\\', '/');

  final files = <File>[];
  for (final entity in sourceDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll('\\', '/');
    final relative = path.substring(sourcePrefix.length + 1);
    if (relative.startsWith('.git/')) continue;
    if (!relative.toLowerCase().endsWith('.ir')) continue;
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  stdout.writeln('${files.length} .ir-Dateien gefunden.');

  // Kompilierte Mustersschlüssel der Vergleichsdatenbanken laden.
  final flipperKeys = _loadKeys(CatalogSchema.assetPath, 'Flipper-Datenbank');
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
  var filesSkipped = 0;
  var filesSkippedType = 0;
  var devicesWithoutSignals = 0;
  var signalsImported = 0;
  var dupFlipper = 0;
  var dupUltradb = 0;
  var dupInternal = 0;
  var signalsError = 0;
  final skipReasons = <String, int>{};
  final exportedModels = <String, int>{};
  final exportedSignals = <String, int>{};
  final writtenDevices = <String, int>{};
  final writtenSignals = <String, int>{};

  void noteError(String reason) {
    signalsError++;
    final key = reason.length > 70 ? reason.substring(0, 70) : reason;
    skipReasons[key] = (skipReasons[key] ?? 0) + 1;
  }

  db.execute('BEGIN');
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final relative = normalized.substring(sourcePrefix.length + 1);
    final parts = relative.split('/');

    String content;
    try {
      content = file.readAsStringSync();
    } on FileSystemException catch (error) {
      filesSkipped++;
      noteError('Datei nicht lesbar: ${error.message}');
      continue;
    }

    // Kategorie: Typ-Ordner in der Struktur, sonst Kopfzeile der Datei.
    String? category;
    var typeRejected = false;
    for (final part in parts) {
      final match = _typeDirPattern.firstMatch(part);
      if (match != null) {
        category = _categoryByTypeId[match.group(1)!];
        typeRejected = category == null;
        break;
      }
    }
    final header = _headerPattern.firstMatch(content);
    if (category == null && !typeRejected) {
      category = _categoryByDeviceName[header?.group(1)?.trim() ?? ''];
    }
    if (category == null) {
      // Klimaanlagen (Typ 3) und alle übrigen Typen gehören nicht hierher.
      filesSkippedType++;
      continue;
    }
    exportedModels[category] = (exportedModels[category] ?? 0) + 1;

    final FlipperIrFile parsed;
    try {
      parsed = FlipperIrParser.parse(content);
    } on FlipperParseException catch (error) {
      filesSkipped++;
      noteError('Datei: ${error.message}');
      continue;
    }
    exportedSignals[category] =
        (exportedSignals[category] ?? 0) + parsed.signals.length;

    final stem = parts.last.replaceAll(RegExp(r'\.ir$', caseSensitive: false), '');
    final modelMatch = _modelIdPattern.firstMatch(stem);
    final deviceName = modelMatch != null
        ? stem.substring(modelMatch.start + 1)
        : (header?.group(3)?.trim().isNotEmpty == true
            ? header!.group(3)!.trim()
            : stem);
    final rawBrand = header?.group(2)?.trim().isNotEmpty == true
        ? header!.group(2)!.trim()
        : (modelMatch != null ? stem.substring(0, modelMatch.start) : stem);
    final brandName = _cleanBrand(rawBrand);

    // Neue Signale dieser Datei sammeln; erst mit mindestens einem neuen
    // Signal werden Marke und Gerät überhaupt angelegt.
    final newSignals = <({String name, String? canonical, IrCode code})>[];
    for (final signal in parsed.signals) {
      final IrCode code;
      try {
        code = FlipperSignalConverter.toIrCode(signal);
      } on IrValidationException catch (error) {
        noteError(error.message.replaceAll(RegExp(r'„[^“]*“'), '„…“'));
        continue;
      }
      final String? key = _compiledKey(code);
      if (key == null) {
        noteError('Signal „${signal.name}“ lässt sich nicht kompilieren.');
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
      newSignals.add((
        name: signal.name,
        canonical: ButtonNaming.canonicalFor(signal.name),
        code: code,
      ));
    }
    if (newSignals.isEmpty) {
      devicesWithoutSignals++;
      continue;
    }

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
      deviceName,
      category,
      relative,
    ]);
    writtenDevices[category] = (writtenDevices[category] ?? 0) + 1;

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
      writtenSignals[category] = (writtenSignals[category] ?? 0) + 1;
    }
  }
  db.execute('COMMIT');

  final metaInsert = db.prepare('INSERT INTO meta (key, value) VALUES (?, ?)');
  final meta = <String, String>{
    'schema_version': '${CatalogSchema.version}',
    'catalog_version': CatalogSchema.catalogVersion,
    'source_name': 'Xiaomi',
    'source': 'Xiaomi Mi Remote (ysard/mi_remote_database dump)',
    'source_commit': _gitHead(sourceDir),
    'built_at': DateTime.now().toUtc().toIso8601String(),
    'device_types': _orderedTypeIds.join(','),
    'device_count': '$deviceId',
    'signal_count': '$signalsImported',
    'brand_count': '${brandIds.length}',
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
    ..writeln('Marken: ${brandIds.length}, Geräte: $deviceId, Signale: $signalsImported');
  for (final typeId in _orderedTypeIds) {
    final category = _categoryByTypeId[typeId]!;
    stdout.writeln(
      'Typ $typeId ($category): exportiert ${exportedModels[category] ?? 0} Modelle, '
      '${exportedSignals[category] ?? 0} Signale; geschrieben '
      '${writtenDevices[category] ?? 0} Geräte, ${writtenSignals[category] ?? 0} Signale',
    );
  }
  stdout
    ..writeln('Dubletten: $dupFlipper gegen Flipper-Datenbank, $dupUltradb gegen '
        'vorhandene ultradb-Dateien, $dupInternal intern')
    ..writeln('Fehler: $signalsError Signale; Geräte ohne neue Signale: $devicesWithoutSignals; '
        'Dateien übersprungen: $filesSkipped, wegen Gerätetyps: $filesSkippedType');
  if (skipReasons.isNotEmpty) {
    stdout.writeln('Häufigste Fehler: ${_top(skipReasons, 10)}');
  }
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
    stderr.writeln('Hinweis: $label konnte nicht geöffnet werden: ${error.message}');
    return keys;
  }
  try {
    final rows = db.select('SELECT code_json FROM signals');
    for (final row in rows) {
      try {
        final code = IrCode.fromJson(
          Map<String, dynamic>.from(jsonDecode(row['code_json'] as String) as Map),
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

/// Bereinigt einen Markennamen aus dem Export-Kontext: Die angehängte
/// numerische Marken-ID (`<Name>_<ID>`) und Unterstriche werden entfernt.
String _cleanBrand(String raw) {
  final text = raw
      .trim()
      .replaceAll(RegExp(r'_\d+$'), '')
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return text.isEmpty ? raw.trim() : text;
}

String _top(Map<String, int> counts, int limit) {
  final entries = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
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
