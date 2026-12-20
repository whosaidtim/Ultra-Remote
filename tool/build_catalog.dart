// Erzeugt die gebündelte Gerätedatenbank `assets/catalog/flipper_irdb.db`
// aus einer lokalen Kopie der Flipper-IRDB (https://github.com/Lucaslhm/Flipper-IRDB).
//
// Aufruf:
//   dart run tool/build_catalog.dart <pfad-zur-Flipper-IRDB> [ausgabe.db]
//
// Die Flipper-IRDB steht unter CC0-1.0.

import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/flipper/flipper_ir_parser.dart';
import 'package:ultra_remote/backend/flipper/flipper_signal_converter.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/util/button_naming.dart';

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Aufruf: dart run tool/build_catalog.dart <pfad-zur-Flipper-IRDB> [ausgabe.db]',
    );
    exit(64);
  }
  final sourceDir = Directory(args[0]);
  if (!sourceDir.existsSync()) {
    stderr.writeln('Quellordner nicht gefunden: ${args[0]}');
    exit(66);
  }
  final outputPath =
      args.length > 1 ? args[1] : CatalogSchema.assetPath;
  final outputFile = File(outputPath);
  outputFile.parent.createSync(recursive: true);
  if (outputFile.existsSync()) outputFile.deleteSync();

  final files = <File>[];
  for (final entity in sourceDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll('\\', '/');
    final relative = path.substring(sourceDir.path.replaceAll('\\', '/').length + 1);
    if (relative.startsWith('.git/') || relative.startsWith('_Converted_/')) {
      continue;
    }
    if (!relative.toLowerCase().endsWith('.ir')) continue;
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  stdout.writeln('${files.length} .ir-Dateien gefunden.');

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
  var signalsImported = 0;
  var signalsSkipped = 0;
  var rawSignals = 0;
  var protocolSignals = 0;
  final skipReasons = <String, int>{};
  final protocolCounts = <String, int>{};
  final categoryCounts = <String, int>{};

  void skipSignal(String reason) {
    signalsSkipped++;
    final key = reason.length > 70 ? reason.substring(0, 70) : reason;
    skipReasons[key] = (skipReasons[key] ?? 0) + 1;
  }

  db.execute('BEGIN');
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final relative =
        normalized.substring(sourceDir.path.replaceAll('\\', '/').length + 1);
    final parts = relative.split('/');
    if (parts.length < 3) {
      filesSkipped++;
      continue;
    }
    final category = parts.first;
    final brandName = _prettify(parts[1]);
    final deviceName = _prettify(parts.last.replaceAll(RegExp(r'\.ir$', caseSensitive: false), ''));

    final FlipperIrFile parsed;
    try {
      parsed = FlipperIrParser.parse(file.readAsStringSync());
    } on FlipperParseException catch (error) {
      filesSkipped++;
      skipSignal('Datei: ${error.message}');
      continue;
    } on FileSystemException catch (error) {
      filesSkipped++;
      skipSignal('Datei nicht lesbar: ${error.message}');
      continue;
    }
    filesParsed++;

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
    categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;

    var position = 0;
    for (final signal in parsed.signals) {
      try {
        final code = FlipperSignalConverter.toIrCode(signal);
        final naming = ButtonNaming.describe(signal.name);
        signalId++;
        insertSignal.execute(<Object?>[
          signalId,
          deviceId,
          signal.name,
          naming.canonical,
          code.format.name,
          jsonEncode(code.toJson()),
          position,
        ]);
        position++;
        signalsImported++;
        if (code.format == IrCodeFormat.raw) {
          rawSignals++;
        } else {
          protocolSignals++;
          final protocolId = code.protocolId ?? '?';
          protocolCounts[protocolId] = (protocolCounts[protocolId] ?? 0) + 1;
        }
      } on IrValidationException catch (error) {
        skipSignal(error.message.replaceAll(RegExp(r'„[^“]*“'), '„…“'));
      }
    }
  }
  db.execute('COMMIT');

  final commit = _gitHead(sourceDir);
  final metaInsert = db.prepare('INSERT INTO meta (key, value) VALUES (?, ?)');
  final meta = <String, String>{
    'schema_version': '${CatalogSchema.version}',
    'catalog_version': CatalogSchema.catalogVersion,
    'source': 'Lucaslhm/Flipper-IRDB (CC0-1.0)',
    'source_commit': commit,
    // Stand-Datum: Commit-Datum der Quelle (nicht der Bautag),
    // damit die Anzeige das Upstream-Datum zeigt.
    'built_at': _gitCommitDate(sourceDir),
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
    ..writeln('Marken: ${brandIds.length}, Geräte: $deviceId, Signale: $signalsImported '
        '(Protokoll: $protocolSignals, Raw: $rawSignals)')
    ..writeln('Dateien: $filesParsed gelesen, $filesSkipped übersprungen; '
        'Signale übersprungen: $signalsSkipped')
    ..writeln('Kategorien (Top 10): ${_top(categoryCounts, 10)}')
    ..writeln('Protokolle: ${_top(protocolCounts, 20)}');
  if (skipReasons.isNotEmpty) {
    stdout.writeln('Häufigste übersprungene Signale: ${_top(skipReasons, 10)}');
  }
}

String _prettify(String raw) {
  final text = raw.replaceAll(RegExp(r'[_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return raw;
  // Wörter mit mehr als einem Buchstaben groß beginnen, kurze Wörter (z. B. "TV") erhalten.
  return text
      .split(' ')
      .map((word) {
        if (word.length <= 2 && word == word.toUpperCase()) return word;
        return word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);
      })
      .join(' ');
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

/// ISO-Datum des letzten Commits im Quell-Repo (Fallback: jetzt).
/// Wird als `built_at`-Stand in der Katalogdatenbank gespeichert,
/// damit „Stand vom …“ das Upstream-Datum zeigt statt des Bautags.
String _gitCommitDate(Directory repo) {
  try {
    final result = Process.runSync(
      'git',
      <String>['-C', repo.path, 'log', '-1', '--format=%cI'],
    );
    if (result.exitCode == 0) {
      final parsed = DateTime.tryParse((result.stdout as String).trim());
      if (parsed != null) return parsed.toUtc().toIso8601String();
    }
  } catch (_) {
    // Kein Git verfügbar – Fallback unten.
  }
  return DateTime.now().toUtc().toIso8601String();
}
