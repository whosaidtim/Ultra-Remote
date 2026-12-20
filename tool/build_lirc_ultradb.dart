// Erzeugt eine Zusatz-Gerätedatenbank `ultradb/lirc.ultradb` im Schema von
// `CatalogSchema` aus einer lokalen Kopie des LIRC-Remote-Mirrors
// (https://github.com/probonopd/lirc-remotes, Branch `xml`).
//
// Aufruf:
//   dart run tool/build_lirc_ultradb.dart <pfad-zur-lirc-kopie> [ausgabe.ultradb]
//
// Konvertierung je Taste (XML-Element `<code>`):
// - Unterstützte Protokolle aus `<decoding>` (Device/Subdevice/OBC) werden
//   auf unsere Encoder abgebildet (wie im Flipper-Konverter) und als
//   `IrCode.protocol` gespeichert – nur so lassen sich die Signale beim
//   Kompilieren exakt gegen die Flipper-Datenbank deduplizieren. Die
//   Abbildung wird gegen die Wellenform aus `<ccf>` (Pronto) geprüft;
//   bei Abweichung gewinnt der Pronto-Code.
// - Nicht unterstützte Protokolle ohne verwertbare Abbildung werden als
//   `IrCode.pronto` aus dem `<ccf>`-Hex übernommen (gezählt). Das XML
//   enthält keine eigenständigen Raw-Timings, daher ist der Anteil
//   `IrCode.raw` null.
// - Kaputte Einträge und kaputte XML-Dateien werden übersprungen und
//   gezählt, nie abgebrochen. Einzelne Dateien des Mirrors sind nicht
//   strikt wohlgeformt (rohe `<`/`&`/Anführungszeichen in Tastennamen);
//   sie werden nach einer Reparatur erneut geparst.
//
// Deduplizierung: Kompilierte Schlüssel `Frequenz|Muster` aus der
// Flipper-Datenbank (`assets/catalog/flipper_irdb.db`) und aus anderen
// vorhandenen `*.ultradb` im Ausgabeverzeichnis werden ausgeschlossen
// (die Ausgabedatei selbst wird beim Neuaufbau ausgenommen).

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/ir/pronto_codec.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_signal.dart';
import 'package:ultra_remote/backend/util/button_naming.dart';
import 'package:xml/xml.dart';

/// Ein zur Aufnahme in die Datenbank bereites Signal.
class _Candidate {
  final String name;
  final String? canonical;
  final IrCode code;
  const _Candidate(this.name, this.canonical, this.code);
}

void main(List<String> args) {
  if (args.isEmpty) {
    stderr.writeln(
      'Aufruf: dart run tool/build_lirc_ultradb.dart '
      '<pfad-zur-lirc-kopie> [ausgabe.ultradb]',
    );
    exit(64);
  }
  final sourceDir = Directory(args[0]);
  if (!sourceDir.existsSync()) {
    stderr.writeln('Quellordner nicht gefunden: ${args[0]}');
    exit(66);
  }
  final outputPath = args.length > 1 ? args[1] : 'ultradb/lirc.ultradb';
  final outputFile = File(outputPath);
  final flipperFile = File(CatalogSchema.assetPath);
  if (_samePath(outputFile.absolute.path, flipperFile.absolute.path)) {
    stderr.writeln('Die Ausgabedatei darf nicht die Flipper-Datenbank sein.');
    exit(64);
  }
  outputFile.parent.createSync(recursive: true);

  // Zähler und Schlüssel der Deduplizierung (vor dem Ersetzen der
  // Ausgabedatei laden; die Ausgabedatei selbst ausnehmen).
  var flipperKeyErrors = 0;
  final flipperKeys =
      _loadKeys(flipperFile, onError: () => flipperKeyErrors++);
  final otherKeys = <String>{};
  var otherKeyErrors = 0;
  for (final entity in outputFile.parent.listSync(followLinks: false)) {
    if (entity is! File) continue;
    if (!entity.path.toLowerCase().endsWith('.ultradb')) continue;
    if (_samePath(entity.absolute.path, outputFile.absolute.path)) {
      continue;
    }
    otherKeys.addAll(_loadKeys(entity, onError: () => otherKeyErrors++));
  }
  final internalKeys = <String>{};
  stdout.writeln(
    'Deduplizierung: ${flipperKeys.length} Flipper-Schlüssel, '
    '${otherKeys.length} Schlüssel aus anderen ultradb-Dateien.',
  );

  // XML-Dateien einsammeln (rekursiv, ohne .git).
  final sourcePrefix =
      sourceDir.absolute.path.replaceAll('\\', '/').replaceAll(RegExp(r'/$'), '');
  final files = <File>[];
  for (final entity in sourceDir.listSync(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final path = entity.path.replaceAll('\\', '/');
    final relative = path.startsWith('$sourcePrefix/')
        ? path.substring(sourcePrefix.length + 1)
        : path;
    if (relative.startsWith('.git/')) continue;
    if (!relative.toLowerCase().endsWith('.xml')) continue;
    files.add(entity);
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  stdout.writeln('${files.length} XML-Dateien gefunden.');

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
    'INSERT INTO devices (id, brand_id, name, category, source_path) '
    'VALUES (?, ?, ?, ?, ?)',
  );
  final insertSignal = db.prepare(
    'INSERT INTO signals (id, device_id, name, canonical, format, '
    'code_json, position) VALUES (?, ?, ?, ?, ?, ?, ?)',
  );

  final brandIds = <String, int>{};
  var deviceId = 0;
  var signalId = 0;
  var filesParsed = 0;
  var filesSkippedParse = 0;
  var remoteElements = 0;
  var multiRemoteFiles = 0;
  var codeElements = 0;
  var failedCodeElements = 0;
  var signalsWritten = 0;
  var protocolWritten = 0;
  var prontoWritten = 0;
  var rawWritten = 0;
  var dupFlipper = 0;
  var dupOther = 0;
  var dupInternal = 0;
  var skippedSignals = 0;
  final skipReasons = <String, int>{};
  final fallbackReasons = <String, int>{};
  final unsupportedRescued = <String, int>{};
  final unsupportedSkipped = <String, int>{};
  final mismatchByProtocol = <String, int>{};
  final categoryCounts = <String, int>{};

  void bumpReason(Map<String, int> map, String reason) {
    final key = reason.length > 70 ? reason.substring(0, 70) : reason;
    map[key] = (map[key] ?? 0) + 1;
  }

  void countSkip(String reason) {
    skippedSignals++;
    bumpReason(skipReasons, reason);
  }

  void bump(Map<String, int> map, String key) =>
      map[key] = (map[key] ?? 0) + 1;

  db.execute('BEGIN');
  for (final file in files) {
    final normalized = file.path.replaceAll('\\', '/');
    final relative = normalized.startsWith('$sourcePrefix/')
        ? normalized.substring(sourcePrefix.length + 1)
        : normalized;
    final parts = relative.split('/');
    final brandDir = parts.length >= 2 ? parts.first : 'Unbekannt';
    final fileBase = parts.last.replaceAll(
      RegExp(r'\.xml$', caseSensitive: false),
      '',
    );

    final XmlDocument? document = _tryParseXml(file);
    if (document == null) {
      filesSkippedParse++;
      continue;
    }
    filesParsed++;

    final remotes = document.rootElement.findAllElements('remote').toList();
    remoteElements += remotes.length;
    if (remotes.length > 1) multiRemoteFiles++;

    // Kandidaten dieser Datei sammeln; Gerät/Marke erst anlegen, wenn
    // mindestens ein Signal übrig bleibt.
    final candidates = <_Candidate>[];
    String? firstRemoteName;
    for (final remote in remotes) {
      firstRemoteName ??= remote.getAttribute('name');
      for (final element in remote.childElements) {
        final tag = element.name.local;
        if (tag == 'failedcode') {
          failedCodeElements++;
          continue;
        }
        if (tag != 'code') continue;
        codeElements++;
        final rawName = (element.getAttribute('name') ?? '').trim();
        final name = rawName.isEmpty
            ? 'Taste ${candidates.length + 1}'
            : rawName;
        XmlElement? decoding;
        String? ccfText;
        for (final child in element.childElements) {
          if (child.name.local == 'decoding') decoding = child;
          if (child.name.local == 'ccf') ccfText = child.innerText.trim();
        }

        // Pronto-Code und -Signal einmalig parsen.
        IrCode? prontoCode;
        IrSignal? prontoSignal;
        if (ccfText != null && ccfText.isNotEmpty) {
          try {
            prontoCode = ProntoCodec.createCode(ccfText);
            prontoSignal = IrEncoderRegistry.instance
                .compile(prontoCode, preview: true);
          } on IrValidationException catch (error) {
            bumpReason(fallbackReasons, 'Pronto ungültig: ${error.message}');
            prontoCode = null;
            prontoSignal = null;
          }
        }

        final protocolName = decoding?.getAttribute('protocol');
        IrCode? chosen;
        String? chosenKind;
        if (decoding != null && protocolName != null) {
          IrCode? protocolCode;
          try {
            protocolCode = _protocolCode(decoding, prontoSignal?.pattern);
          } on FormatException catch (error) {
            bumpReason(
              fallbackReasons,
              'Protokoll „$protocolName“: ${error.message}',
            );
          }
          if (protocolCode != null) {
            // Abbildung gegen die Pronto-Wellenform prüfen (Toggle-Bit
            // aus dem Diagnose-Text für den Vergleich übernehmen).
            var usable = true;
            try {
              IrCode compareCode = protocolCode;
              final toggle = _miscToggle(decoding.getAttribute('misc'));
              if (toggle != null &&
                  _toggleProtocols.contains(protocolCode.protocolId)) {
                compareCode = IrCode.protocol(
                  protocolId: protocolCode.protocolId!,
                  params: <String, dynamic>{
                    ...protocolCode.params,
                    'toggle': toggle,
                  },
                );
              }
              final protocolSignal = IrEncoderRegistry.instance
                  .compile(compareCode, preview: true);
              if (prontoSignal != null &&
                  !_matchesProtocol(protocolSignal, prontoSignal)) {
                bump(mismatchByProtocol, protocolName);
                usable = false;
              }
            } on IrValidationException catch (error) {
              bumpReason(
                fallbackReasons,
                'Protokoll „$protocolName“: ${error.message}',
              );
              usable = false;
            }
            if (usable) {
              chosen = protocolCode;
              chosenKind = 'protocol';
            }
          }
        }
        if (chosen == null && prontoCode != null) {
          chosen = prontoCode;
          chosenKind = 'pronto';
          if (decoding == null) {
            bump(unsupportedRescued, '(keine Dekodierung)');
          } else if (protocolName != null) {
            bump(unsupportedRescued, protocolName);
          }
        }
        if (chosen == null) {
          final label = protocolName ?? '(keine Dekodierung)';
          bump(unsupportedSkipped, label);
          countSkip('Kein verwertbares Signal für „$label“');
          continue;
        }

        // Deduplizierung über das kompilierte Signal.
        final IrSignal compiled;
        try {
          compiled = IrEncoderRegistry.instance.compile(chosen, preview: true);
        } on IrValidationException catch (error) {
          countSkip('Kompilieren fehlgeschlagen: ${error.message}');
          continue;
        }
        final key = '${compiled.frequencyHz}|${compiled.pattern.join(',')}';
        if (flipperKeys.contains(key)) {
          dupFlipper++;
          continue;
        }
        if (otherKeys.contains(key)) {
          dupOther++;
          continue;
        }
        if (!internalKeys.add(key)) {
          dupInternal++;
          continue;
        }
        candidates.add(
          _Candidate(name, ButtonNaming.canonicalFor(name), chosen),
        );
        if (chosenKind == 'protocol') {
          protocolWritten++;
        } else if (chosen.format == IrCodeFormat.raw) {
          rawWritten++;
        } else {
          prontoWritten++;
        }
      }
    }

    if (candidates.isEmpty) continue;

    final brandName = _prettify(brandDir);
    final brandKey = brandName.toLowerCase();
    final brandId = brandIds.putIfAbsent(brandKey, () {
      final id = brandIds.length + 1;
      insertBrand.execute(<Object?>[id, brandName, brandKey]);
      return id;
    });
    deviceId++;
    final deviceName = _deviceName(
      brandDir,
      brandName,
      firstRemoteName,
      fileBase,
    );
    final category = _categoryFor(
      '${firstRemoteName ?? ''} $fileBase'.toLowerCase(),
    );
    insertDevice.execute(<Object?>[
      deviceId,
      brandId,
      deviceName,
      category,
      relative,
    ]);
    bump(categoryCounts, category);
    for (var i = 0; i < candidates.length; i++) {
      final candidate = candidates[i];
      signalId++;
      insertSignal.execute(<Object?>[
        signalId,
        deviceId,
        candidate.name,
        candidate.canonical,
        candidate.code.format.name,
        jsonEncode(candidate.code.toJson()),
        i,
      ]);
      signalsWritten++;
    }
  }
  db.execute('COMMIT');

  final commit = _gitHead(sourceDir);
  final metaInsert = db.prepare('INSERT INTO meta (key, value) VALUES (?, ?)');
  final meta = <String, String>{
    'schema_version': '${CatalogSchema.version}',
    'catalog_version': '1',
    'source_name': 'LIRC',
    'source': 'LIRC remotes (probonopd/lirc-remotes, xml)',
    'source_commit': commit,
    'built_at': DateTime.now().toUtc().toIso8601String(),
    'device_count': '$deviceId',
    'signal_count': '$signalsWritten',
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
    ..writeln(
      'Marken: ${brandIds.length}, Geräte: $deviceId, Signale: '
      '$signalsWritten (Protokoll: $protocolWritten, Pronto: '
      '$prontoWritten, Raw: $rawWritten)',
    )
    ..writeln(
      'Dateien: ${files.length} gefunden, $filesParsed gelesen, '
      '$filesSkippedParse XML-übersprungen; Remote-Elemente: '
      '$remoteElements (in $multiRemoteFiles Dateien mehr als eines), '
      'Code-Elemente: $codeElements, failedcode-Elemente: '
      '$failedCodeElements',
    )
    ..writeln(
      'Dubletten: Flipper=$dupFlipper, andere ultradb=$dupOther, '
      'intern=$dupInternal; übersprungene Signale: $skippedSignals',
    )
    ..writeln('Kategorien (Top 10): ${_top(categoryCounts, 10)}');
  if (unsupportedRescued.isNotEmpty) {
    stdout.writeln(
      'Nicht abbildbare Protokolle, per Pronto gerettet (Top 15): '
      '${_top(unsupportedRescued, 15)}',
    );
  }
  if (mismatchByProtocol.isNotEmpty) {
    stdout.writeln(
      'Protokoll-Abbildung wich von Pronto ab (Top 10): '
      '${_top(mismatchByProtocol, 10)}',
    );
  }
  if (unsupportedSkipped.isNotEmpty) {
    stdout.writeln(
      'Übersprungene Protokolle ohne Signal (Top 15): '
      '${_top(unsupportedSkipped, 15)}',
    );
  }
  if (skipReasons.isNotEmpty) {
    stdout.writeln(
      'Häufigste Gründe für übersprungene Signale (Top 10): '
      '${_top(skipReasons, 10)}',
    );
  }
  if (fallbackReasons.isNotEmpty) {
    stdout.writeln(
      'Fehler mit Ersatzsignal aus anderer Quelle (Top 10): '
      '${_top(fallbackReasons, 10)}',
    );
  }
  if (flipperKeyErrors > 0 || otherKeyErrors > 0) {
    stdout.writeln(
      'Nicht kompilierbare Signale beim Schlüssel-Laden ignoriert: '
      'Flipper=$flipperKeyErrors, andere ultradb=$otherKeyErrors',
    );
  }
}

/// Pfadvergleich unabhängig von Trennzeichen-Schreibweise (`/` vs `\`).
bool _samePath(String a, String b) =>
    a.replaceAll('\\', '/').toLowerCase() == b.replaceAll('\\', '/').toLowerCase();

/// Protokolle mit Toggle-Bit, für die der Vergleichs-Compile den
/// Diagnose-Wert `T=` aus dem XML übernehmen darf.
const Set<String> _toggleProtocols = <String>{'rc5', 'rc5x', 'rc6', 'thomson7'};

/// Liest alle kompilierten Signal-Schlüssel (`Frequenz|Muster`) einer
/// vorhandenen Katalogdatenbank. Fehlerhafte Einträge werden ignoriert.
Set<String> _loadKeys(File file, {required void Function() onError}) {
  final keys = <String>{};
  if (!file.existsSync()) return keys;
  try {
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      final rows = db.select('SELECT code_json FROM signals');
      for (final row in rows) {
        try {
          final raw = row['code_json'] as String;
          final decoded = jsonDecode(raw);
          if (decoded is! Map<String, dynamic>) {
            onError();
            continue;
          }
          final code = IrCode.fromJson(decoded);
          final signal = IrEncoderRegistry.instance.compile(
            code,
            preview: true,
          );
          keys.add('${signal.frequencyHz}|${signal.pattern.join(',')}');
        } catch (_) {
          onError();
        }
      }
    } finally {
      db.close();
    }
  } catch (_) {
    stderr.writeln('Warnung: ${file.path} konnte nicht gelesen werden.');
  }
  return keys;
}

/// Parst eine XML-Datei; bei Fehlschlag wird die reparierte Fassung
/// versucht (der Mirror enthält nicht strikt wohlgeformte Dateien).
XmlDocument? _tryParseXml(File file) {
  final String text;
  try {
    text = file.readAsStringSync();
  } on FileSystemException {
    return null;
  }
  try {
    return XmlDocument.parse(text);
  } catch (_) {
    try {
      return XmlDocument.parse(_repairXml(text));
    } catch (_) {
      return null;
    }
  }
}

/// Repariert die bekannten Fehler des Mirrors:
/// - rohe Anführungszeichen in `name="..."` eines `<code>`-Tags
///   (an der nachfolgenden `codeno`-Angabe erkennbar),
/// - Steuerzeichen außerhalb von Tab/Neuzeile,
/// - rohe `<` und `&` innerhalb von Attributwerten.
String _repairXml(String text) {
  var repaired = text.replaceAllMapped(
    RegExp(r'(<code\s+name=")([^\r\n]*?)("\s+codeno=)'),
    (match) =>
        '${match[1]}${match[2]!.replaceAll('"', '&quot;')}${match[3]}',
  );
  repaired = repaired.replaceAll(
    RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'),
    '',
  );
  final entity = RegExp(r'&(#[0-9]+|#x[0-9a-fA-F]+|[A-Za-z]+);');
  final buffer = StringBuffer();
  var inTag = false;
  String? quote;
  var i = 0;
  while (i < repaired.length) {
    final ch = repaired[i];
    if (quote != null) {
      if (ch == quote) {
        quote = null;
        buffer.write(ch);
      } else if (ch == '<') {
        buffer.write('&lt;');
      } else if (ch == '&') {
        final match = entity.matchAsPrefix(repaired, i);
        if (match != null) {
          buffer.write(match[0]);
          i += match[0]!.length - 1;
        } else {
          buffer.write('&amp;');
        }
      } else {
        buffer.write(ch);
      }
      i++;
      continue;
    }
    if (inTag && (ch == '"' || ch == "'")) {
      quote = ch;
      buffer.write(ch);
    } else if (ch == '<') {
      inTag = true;
      buffer.write(ch);
    } else if (ch == '>') {
      inTag = false;
      buffer.write(ch);
    } else if (inTag && ch == '&') {
      final match = entity.matchAsPrefix(repaired, i);
      if (match != null) {
        buffer.write(match[0]);
        i += match[0]!.length - 1;
      } else {
        buffer.write('&amp;');
      }
    } else {
      buffer.write(ch);
    }
    i++;
  }
  return buffer.toString();
}

/// Abbildung der LIRC-Dekodierung auf unsere Protokoll-Encoder.
///
/// Die Semantik von `device`/`subdevice`/`obc` wurde an den
/// Pronto-Wellenformen des Bestands verifiziert, z. B.:
/// - NEC: Bytes `device, subdevice, obc, ~obc` (LSB-first) – mit
///   Subdevice ist das ein 16-Bit-Adressrahmen (NECext), ohne
///   Standard-NEC (Adresse + Invertierung).
/// - NECx: die vier Bytes erscheinen bitumgekehrt in Sende-Reihenfolge
///   (MSB-first), passend zum 32-Bit-Rahmen von NECx1.
/// - RC6: Adresse/Kommando erscheinen als `rev8(device)`/`rev8(obc)`.
/// - Sony20: 13-Bit-Adresse = `device | subdevice << 5`.
/// - RCA-38: Kommando ist `rev8(obc)`; Adresse/Kommando werden aus der
///   Wellenform gelesen (zwei Schreibweisen im Bestand).
/// - Sharp/Denon `{1}`/`{2}`: 13 Wire-Bits = LSB(device,5) gefolgt von
///   LSB(obc bzw. ~obc,8).
/// - JVC: Wire-Wert = `rev8(device) << 8 | rev8(obc)`.
/// - Thomson: Adresse = `rev4(device)`, Kommando = `rev6(obc)` (MSB).
/// - Panasonic/Kaseikyo: Parameter werden durch Rückrechnung aus den
///   48 Wire-Bits der Encoder-Formeln gewonnen.
///
/// Wirft [FormatException] bei fehlenden/ungueltigen Feldern; der
/// Aufrufer fällt dann auf Pronto zurück. Gibt `null` zurück, wenn das
/// Protokoll nicht abgebildet wird.
IrCode? _protocolCode(XmlElement decoding, List<int>? prontoPattern) {
  final protocol = decoding.getAttribute('protocol') ?? '';
  int field(String name) {
    final raw = decoding.getAttribute(name);
    final value = raw == null ? null : int.tryParse(raw.trim());
    if (value == null) {
      throw FormatException('Feld „$name“ fehlt oder ist ungültig: $raw.');
    }
    return value;
  }

  void requireRange(String name, int value, int max) {
    if (value < 0 || value > max) {
      throw FormatException(
        'Feld „$name“ außerhalb des Bereichs 0–$max: $value.',
      );
    }
  }

  IrCode proto(String id, Map<String, dynamic> params) =>
      IrCode.protocol(protocolId: id, params: params);

  switch (protocol) {
    case 'NEC':
      final device = field('device');
      final subdevice = field('subdevice');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      if (subdevice < 0) {
        return proto('nec', <String, dynamic>{
          'address': _hexByte(device),
          'command': _hexByte(obc),
        });
      }
      requireRange('subdevice', subdevice, 0xFF);
      return proto('necext', <String, dynamic>{
        'address': _hexValue(device | (subdevice << 8), 4),
        'command': _hexByte(obc),
      });
    case 'NEC2':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      return proto('nec2', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'NECx':
      final device = field('device');
      final subdevice = field('subdevice');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      final sub = subdevice < 0 ? (~device) & 0xFF : subdevice;
      requireRange('subdevice', sub, 0xFF);
      final frame = (_rev8(device) << 24) |
          (_rev8(sub) << 16) |
          (_rev8(obc) << 8) |
          _rev8((~obc) & 0xFF);
      return proto('necx1', <String, dynamic>{
        'hex': frame.toRadixString(16).toUpperCase().padLeft(8, '0'),
      });
    case 'RC5':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0x1F);
      requireRange('obc', obc, 0x7F);
      if (obc >= 0x40) {
        return proto('rc5x', <String, dynamic>{
          'address': _hexByte(device),
          'command': _hexByte(obc),
        });
      }
      return proto('rc5', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'RC6':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      return proto('rc6', <String, dynamic>{
        'address': _hexByte(_rev8(device)),
        'command': _hexByte(_rev8(obc)),
      });
    case 'Sony12':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0x1F);
      requireRange('obc', obc, 0x7F);
      return proto('sirc12', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'Sony15':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0x7F);
      return proto('sirc15', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'Sony20':
      final device = field('device');
      final subdevice = field('subdevice');
      final obc = field('obc');
      requireRange('device', device, 0x1F);
      requireRange('subdevice', subdevice, 0xFF);
      requireRange('obc', obc, 0x7F);
      final address = (device & 0x1F) | ((subdevice & 0xFF) << 5);
      return proto('sirc20', <String, dynamic>{
        'address': _hexValue(address, 4),
        'command': _hexByte(obc),
      });
    case 'Pioneer':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      return proto('pioneer', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'Samsung32':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      return proto('samsung32', <String, dynamic>{
        'address': _hexByte(device),
        'command': _hexByte(obc),
      });
    case 'JVC':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0xFF);
      requireRange('obc', obc, 0xFF);
      final wire = (_rev8(device) << 8) | _rev8(obc);
      return proto('jvc', <String, dynamic>{'hex': _hexValue(wire, 4)});
    case 'Thomson':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0x0F);
      requireRange('obc', obc, 0x3F);
      return proto('thomson7', <String, dynamic>{
        'address': _hexByte(_revBits(device, 4)),
        'command': _hexByte(_revBits(obc, 6)),
      });
    case 'Sharp{1}':
    case 'Sharp{2}':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0x1F);
      requireRange('obc', obc, 0xFF);
      final command = protocol.endsWith('{2}') ? (~obc) & 0xFF : obc;
      return proto('sharp', <String, dynamic>{
        'hex': _hexValue(_wire13(device, command), 4),
      });
    case 'Denon{1}':
    case 'Denon{2}':
      final device = field('device');
      final obc = field('obc');
      requireRange('device', device, 0x1F);
      requireRange('obc', obc, 0xFF);
      final command = protocol.endsWith('{2}') ? (~obc) & 0xFF : obc;
      return proto('denon', <String, dynamic>{
        'hex': _hexValue(_wire13(device, command), 4),
      });
    case 'RCA-38':
      if (prontoPattern == null) {
        throw const FormatException('RCA-38 ohne Pronto-Wellenform.');
      }
      final bits = _pwmBits(prontoPattern, 2, 24);
      if (bits.length < 24) {
        throw const FormatException('RCA-38: zu wenige Wire-Bits.');
      }
      final address = _lsbValue(bits, 0, 4);
      final command = _lsbValue(bits, 4, 8);
      return proto('rca', <String, dynamic>{
        'address': _hexByte(address),
        'command': _hexByte(command),
      });
    case 'Panasonic':
      if (prontoPattern == null) {
        throw const FormatException('Panasonic ohne Pronto-Wellenform.');
      }
      return _kaseikyoFromPattern(prontoPattern);
    default:
      if (protocol.contains('Kaseikyo')) {
        if (prontoPattern == null) {
          throw FormatException('$protocol ohne Pronto-Wellenform.');
        }
        return _kaseikyoFromPattern(prontoPattern);
      }
      return null;
  }
}

/// Kaseikyo-Parameter durch Rückrechnung aus den 48 Wire-Bits
/// (Formeln des Encoders invertiert).
IrCode _kaseikyoFromPattern(List<int> pattern) {
  final bits = _pwmBits(pattern, 2, 48);
  if (bits.length < 48) {
    throw const FormatException('Kaseikyo: zu wenige Wire-Bits.');
  }
  final bytes = <int>[
    for (var i = 0; i < 48; i += 8) _lsbValue(bits, i, 8),
  ];
  final d0 = bytes[0];
  final d1 = bytes[1];
  final d2 = bytes[2];
  final d3 = bytes[3];
  final d4 = bytes[4];
  final genre1 = (d2 >> 4) & 0x0F;
  final genre2 = d3 & 0x0F;
  final id2 = (d4 >> 6) & 0x03;
  final command10 = ((d3 >> 4) & 0x0F) | ((d4 & 0x3F) << 4);
  final address = <String>[
    _hexByte((genre1 << 4) | genre2),
    _hexByte(d0),
    _hexByte(d1),
    _hexByte(id2),
  ].join(' ');
  final command = '${_hexByte(command10 & 0xFF)} '
      '${_hexByte((command10 >> 8) & 0xFF)}';
  if (bytes[5] == ((d2 ^ d3 ^ d4) & 0xFF)) {
    return IrCode.protocol(
      protocolId: 'kaseikyo',
      params: <String, dynamic>{'address': address, 'command': command},
    );
  }
  throw const FormatException('Kaseikyo: Prüfbyte stimmt nicht.');
}

/// Wire-Bits eines Puls-/Pausen-Protokolls aus den Pausen ab
/// [startIndex] (Musterindex des ersten Bits) lesen; die Schwelle
/// liegt zwischen den beiden Pausen-Clustern.
List<int> _pwmBits(List<int> pattern, int startIndex, int count) {
  final spaces = <int>[
    for (var i = startIndex;
        i + 1 < pattern.length && i < startIndex + count * 2;
        i += 2)
      pattern[i + 1],
  ];
  if (spaces.length < count) return const <int>[];
  final lo = spaces.reduce(min);
  final hi = spaces.reduce(max);
  if (hi <= lo * 1.25) return List<int>.filled(count, 0);
  final threshold = (lo + hi) / 2;
  return <int>[for (final space in spaces) space > threshold ? 1 : 0];
}

/// Wert aus LSB-first liegenden Bits ab [offset].
int _lsbValue(List<int> bits, int offset, int count) {
  var value = 0;
  for (var i = 0; i < count; i++) {
    value |= bits[offset + i] << i;
  }
  return value;
}

/// Baut den 16-Bit-Wert, dessen ersten 13 MSB-Bits die Sharp/Denon-
/// Wire-Bits `LSB(device,5)` gefolgt von `LSB(command,8)` sind.
int _wire13(int device, int command) {
  final bits = <int>[
    for (var i = 0; i < 5; i++) (device >> i) & 1,
    for (var i = 0; i < 8; i++) (command >> i) & 1,
  ];
  var value = 0;
  for (final bit in bits) {
    value = (value << 1) | bit;
  }
  return value << 3;
}

int _revBits(int value, int count) {
  var result = 0;
  for (var i = 0; i < count; i++) {
    result = (result << 1) | ((value >> i) & 1);
  }
  return result;
}

int _rev8(int value) => _revBits(value & 0xFF, 8);

String _hexByte(int value) =>
    (value & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0');

String _hexValue(int value, int digits) =>
    value.toRadixString(16).toUpperCase().padLeft(digits, '0');

/// Toggle-Bit aus dem Diagnose-Text (`T=0`/`T=1`), sonst `null`.
String? _miscToggle(String? misc) {
  if (misc == null) return null;
  final match = RegExp(r'T=([01])').firstMatch(misc);
  return match?.group(1);
}

/// Prüft, ob das kompilierte Protokoll-Signal zur Pronto-Wellenform
/// passt (gleiches Bitmuster, ggf. als Wiederholung; Toleranz auf den
/// letzten, als Lücke dienenden Eintrag wird nicht geprüft).
bool _matchesProtocol(IrSignal protocol, IrSignal pronto) {
  final shorter = min(protocol.pattern.length, pronto.pattern.length);
  if (shorter < 8) return false;
  final longer = max(protocol.pattern.length, pronto.pattern.length);
  final ratio = longer / shorter;
  if (ratio > 1.3) {
    final repeats = ratio.round();
    if (repeats < 2 || repeats > 4) return false;
    if ((longer - repeats * shorter).abs() >
        max(4, (shorter * 0.15).round())) {
      return false;
    }
  } else if ((protocol.pattern.length - pronto.pattern.length).abs() >
      max(2, (shorter * 0.1).round())) {
    return false;
  }
  var checked = 0;
  var matches = 0;
  for (var i = 0; i < shorter - 1; i++) {
    checked++;
    final expected = pronto.pattern[i];
    final tolerance = max(160, (0.35 * expected).round());
    if ((protocol.pattern[i] - expected).abs() <= tolerance) {
      matches++;
    } else if (i == 0) {
      return false;
    }
  }
  return checked > 0 && matches / checked >= 0.92;
}

/// Gerätekategorie aus Remote-Name/Dateiname (Schlüsselwörter).
String _categoryFor(String haystack) {
  bool hasToken(String token) =>
      RegExp('(^|[^a-z0-9])${RegExp.escape(token)}([^a-z0-9]|\$)')
          .hasMatch(haystack);
  if (haystack.contains('projector') || haystack.contains('beamer')) {
    return 'Projectors';
  }
  if (haystack.contains('soundbar')) return 'SoundBars';
  if (haystack.contains('vcr')) return 'VCR';
  if (haystack.contains('dvd') ||
      haystack.contains('bluray') ||
      haystack.contains('blu-ray') ||
      haystack.contains('blu_ray')) {
    return 'DVD_Players';
  }
  if (haystack.contains('cable') ||
      haystack.contains('satellite') ||
      haystack.contains('dth') ||
      hasToken('sat')) {
    return 'Cable_Boxes';
  }
  if (haystack.contains('receiver') ||
      haystack.contains('amplifier') ||
      haystack.contains('verstarker') ||
      hasToken('avr')) {
    return 'Audio_and_Video_Receivers';
  }
  if (haystack.contains('universal')) return 'Universal_TV_Remotes';
  if (hasToken('tv') ||
      haystack.contains('television') ||
      haystack.contains('fernseher')) {
    return 'TVs';
  }
  if (haystack.contains('monitor')) return 'Monitors';
  if (hasToken('cd')) return 'CD_Players';
  return 'Miscellaneous';
}

/// Bereinigt einen Namen aus Pfad- oder XML-Angaben.
String _cleanName(String raw) => raw
    .replaceAll('_', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Geräteanzeigename: `<Marke> <RemoteName>`, wobei eine vorangestellte
/// Marke im Remote-Namen nicht gedoppelt wird.
String _deviceName(
  String brandDir,
  String brandPretty,
  String? remoteName,
  String fileBase,
) {
  var raw = _cleanName(
    (remoteName != null && remoteName.trim().isNotEmpty)
        ? remoteName
        : fileBase,
  );
  final brandTokens = brandDir
      .toLowerCase()
      .split(RegExp(r'[_-]+'))
      .where((token) => token.isNotEmpty)
      .toSet();
  final words = raw.split(' ').where((word) => word.isNotEmpty).toList();
  while (words.isNotEmpty) {
    final firstLower = words.first.toLowerCase();
    String? prefix;
    for (final token in brandTokens) {
      if (firstLower.startsWith('$token-')) prefix = token;
    }
    if (brandTokens.contains(firstLower)) {
      words.removeAt(0);
    } else if (prefix != null) {
      final rest = words.first.substring(prefix.length + 1);
      if (rest.isEmpty) {
        words.removeAt(0);
      } else {
        words[0] = rest;
      }
    } else {
      break;
    }
  }
  raw = words.join(' ');
  if (raw.isEmpty) return brandPretty;
  return '$brandPretty $raw';
}

String _prettify(String raw) {
  final text = raw
      .replaceAll(RegExp(r'[_]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (text.isEmpty) return raw;
  return text.split(' ').map((word) {
    if (word.length <= 2 && word == word.toUpperCase()) return word;
    return word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);
  }).join(' ');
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
