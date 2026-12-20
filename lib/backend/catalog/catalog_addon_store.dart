import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'catalog_database.dart';

/// Fehler beim Umgang mit Zusatzdatenbanken mit deutscher Nutzermeldung.
class CatalogAddonException implements Exception {
  final String message;

  const CatalogAddonException(this.message);

  @override
  String toString() => message;
}

/// Metadaten einer importierten Zusatzdatenbank (`.ultradb`).
class AddonDatabaseInfo {
  /// Stabile Kennung; die Datenbankdatei liegt unter `catalog/addons/<id>.db`.
  final String id;

  /// Ursprünglicher Dateiname beim Import (z. B. `meine-db.ultradb`).
  final String fileName;

  /// Anzeige-Label aus der Meta-Tabelle (`source_name`, sonst `source`),
  /// sonst der Dateiname ohne Endung.
  final String label;

  /// Ob diese Zusatzdatenbank beim Start geladen werden soll.
  final bool enabled;

  final int brandCount;
  final int deviceCount;
  final int signalCount;

  /// Zeitpunkt des Imports.
  final DateTime addedAt;

  const AddonDatabaseInfo({
    required this.id,
    required this.fileName,
    required this.label,
    required this.enabled,
    required this.brandCount,
    required this.deviceCount,
    required this.signalCount,
    required this.addedAt,
  });
}

/// Eine geöffnete Zusatzdatenbank für [CatalogRepository.setAddonDatabases].
class AddonOpenedDatabase {
  final String id;
  final String label;
  final CatalogDatabase database;

  const AddonOpenedDatabase({
    required this.id,
    required this.label,
    required this.database,
  });
}

/// Verwaltet optional importierte Zusatzdatenbanken (`.ultradb`, SQLite im
/// selben Schema wie die gebündelte Flipper-IRDB).
///
/// Die Datenbankdateien liegen unter `<support>/catalog/addons/<id>.db`,
/// die Registry (JSON-Liste der [AddonDatabaseInfo]) unter
/// `<support>/catalog/addons.json`. Der Store verwaltet nur Dateien und
/// Registry; das Schließen geöffneter Datenbanken vor dem Löschen ist
/// Sache des Aufrufers bzw. des Repository.
class CatalogAddonStore {
  final Directory supportDirectory;

  CatalogAddonStore(this.supportDirectory);

  Directory get _catalogDirectory =>
      Directory(p.join(supportDirectory.path, 'catalog'));

  Directory get _addonsDirectory =>
      Directory(p.join(_catalogDirectory.path, 'addons'));

  File get _registryFile => File(p.join(_catalogDirectory.path, 'addons.json'));

  File _databaseFile(String id) =>
      File(p.join(_addonsDirectory.path, '$id.db'));

  /// Alle registrierten Zusatzdatenbanken in Registry-Reihenfolge.
  ///
  /// Fehlt die Registry-Datei, ist das Ergebnis leer; eine defekte
  /// Registry gilt ebenfalls als leer, statt den Start zu verhindern.
  Future<List<AddonDatabaseInfo>> list() => _readInfos();

  /// Importiert [bytes] als neue Zusatzdatenbank.
  ///
  /// Die Datei wird validiert (SQLite-Format, Tabellen und Meta-Zähler
  /// vorhanden und größer als null) und unter `catalog/addons/<id>.db`
  /// gespeichert; der Registry-Eintrag ist aktiv (`enabled = true`).
  /// Wirft eine [CatalogAddonException], wenn [bytes] keine gültige
  /// Ultra-Datenbank ist.
  Future<AddonDatabaseInfo> importBytes(
    String fileName,
    List<int> bytes,
  ) async {
    const invalidMessage =
        'Die Datei ist keine gültige Ultra-Datenbank (.ultradb).';
    const sqliteHeader = 'SQLite format 3\u0000';
    if (bytes.length < sqliteHeader.length ||
        String.fromCharCodes(bytes.take(sqliteHeader.length)) != sqliteHeader) {
      throw const CatalogAddonException(invalidMessage);
    }

    await _addonsDirectory.create(recursive: true);
    await _catalogDirectory.create(recursive: true);

    final existing = await _readInfos();
    final now = DateTime.now();
    var id = 'addon_${now.millisecondsSinceEpoch}';
    var counter = 0;
    while (existing.any((entry) => entry.id == id) ||
        await _databaseFile(id).exists()) {
      counter++;
      id = 'addon_${now.millisecondsSinceEpoch}_$counter';
    }

    final tempFile = File(p.join(_addonsDirectory.path, '$id.tmp'));
    final targetFile = _databaseFile(id);

    final String label;
    final int brandCount;
    final int deviceCount;
    final int signalCount;
    CatalogDatabase? validationDatabase;
    try {
      await tempFile.writeAsBytes(bytes, flush: true);
      validationDatabase = CatalogDatabase.openFile(tempFile.path);
      final db = validationDatabase.db;
      final tableRows = db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tables = <String>{
        for (final row in tableRows) row['name'] as String,
      };
      const requiredTables = <String>{'meta', 'brands', 'devices', 'signals'};
      if (!requiredTables.every(tables.contains)) {
        throw const CatalogAddonException(invalidMessage);
      }
      final metaRows = db.select('SELECT key, value FROM meta');
      final meta = <String, String>{
        for (final row in metaRows)
          row['key'] as String: row['value'] as String,
      };
      int metaCount(String key) => int.tryParse(meta[key] ?? '') ?? 0;
      int actualCount(String table) =>
          db.select('SELECT COUNT(*) AS c FROM $table').first['c'] as int;
      // Meta-Zähler übernehmen, wenn gesetzt; sonst die tatsächlichen
      // Zeilenzahlen als Fallback nutzen.
      final metaBrands = metaCount('brand_count');
      final metaDevices = metaCount('device_count');
      final metaSignals = metaCount('signal_count');
      brandCount = metaBrands > 0 ? metaBrands : actualCount('brands');
      deviceCount = metaDevices > 0 ? metaDevices : actualCount('devices');
      signalCount = metaSignals > 0 ? metaSignals : actualCount('signals');
      if (brandCount <= 0 || deviceCount <= 0 || signalCount <= 0) {
        throw const CatalogAddonException(invalidMessage);
      }
      final metaLabel = (meta['source_name'] ?? meta['source'] ?? '').trim();
      label = metaLabel.isNotEmpty ? metaLabel : _labelFromFileName(fileName);
    } catch (_) {
      validationDatabase?.dispose();
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {
        // Aufräumen ist best-effort; die Fehlermeldung bleibt gleich.
      }
      throw const CatalogAddonException(invalidMessage);
    }
    validationDatabase.dispose();

    try {
      await tempFile.rename(targetFile.path);
    } catch (_) {
      throw const CatalogAddonException(
        'Die Datenbank konnte nicht gespeichert werden.',
      );
    }

    final info = AddonDatabaseInfo(
      id: id,
      fileName: fileName,
      label: label,
      enabled: true,
      brandCount: brandCount,
      deviceCount: deviceCount,
      signalCount: signalCount,
      addedAt: now,
    );
    existing.add(info);
    await _writeInfos(existing);
    return info;
  }

  /// Schaltet eine Zusatzdatenbank ein oder aus (Registry schreiben).
  /// Unbekannte Kennungen werden ignoriert.
  Future<void> setEnabled(String id, bool enabled) async {
    final infos = await _readInfos();
    final index = infos.indexWhere((entry) => entry.id == id);
    if (index < 0) return;
    final old = infos[index];
    infos[index] = AddonDatabaseInfo(
      id: old.id,
      fileName: old.fileName,
      label: old.label,
      enabled: enabled,
      brandCount: old.brandCount,
      deviceCount: old.deviceCount,
      signalCount: old.signalCount,
      addedAt: old.addedAt,
    );
    await _writeInfos(infos);
  }

  /// Löscht die Datenbankdatei und den Registry-Eintrag zu [id].
  ///
  /// Eine möglicherweise noch geöffnete Datenbank muss der Aufrufer
  /// vorher schließen (das Repository tut dies beim Ersetzen der
  /// Zusatzquellen). Unbekannte Kennungen werden ignoriert.
  Future<void> remove(String id) async {
    try {
      final file = _databaseFile(id);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Die Registry wird trotzdem bereinigt, damit die Datenbank in
      // der App nicht mehr auftaucht.
    }
    final infos = await _readInfos();
    final before = infos.length;
    infos.removeWhere((entry) => entry.id == id);
    if (infos.length != before) await _writeInfos(infos);
  }

  /// Öffnet alle aktivierten, vorhandenen Zusatzdatenbanken
  /// schreibgeschützt in Registry-Reihenfolge.
  ///
  /// Eine einzelne defekte oder fehlende Datenbank wird übersprungen,
  /// statt alle übrigen zu verhindern.
  Future<List<AddonOpenedDatabase>> openEnabled() async {
    final result = <AddonOpenedDatabase>[];
    for (final info in await _readInfos()) {
      if (!info.enabled) continue;
      final file = _databaseFile(info.id);
      if (!await file.exists()) continue;
      CatalogDatabase? database;
      try {
        database = CatalogDatabase.openFile(file.path);
        final tableRows = database.db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        );
        final tables = <String>{
          for (final row in tableRows) row['name'] as String,
        };
        const requiredTables = <String>{'meta', 'brands', 'devices', 'signals'};
        if (!requiredTables.every(tables.contains)) {
          database.dispose();
          continue;
        }
        result.add(
          AddonOpenedDatabase(
            id: info.id,
            label: info.label.isNotEmpty
                ? info.label
                : _labelFromFileName(info.fileName),
            database: database,
          ),
        );
        database = null; // Eigentum geht an den Aufrufer über.
      } catch (_) {
        database?.dispose();
      }
    }
    return result;
  }

  /// Dateiname ohne Verzeichnis und Endung (Anzeige-Label-Fallback).
  static String _labelFromFileName(String fileName) {
    final stem = p.basenameWithoutExtension(p.basename(fileName));
    return stem.isEmpty ? fileName : stem;
  }

  Future<List<AddonDatabaseInfo>> _readInfos() async {
    try {
      if (!await _registryFile.exists()) return <AddonDatabaseInfo>[];
      final content = await _registryFile.readAsString();
      if (content.trim().isEmpty) return <AddonDatabaseInfo>[];
      final decoded = jsonDecode(content);
      final List<dynamic> raw;
      if (decoded is List) {
        raw = decoded;
      } else if (decoded is Map && decoded['addons'] is List) {
        raw = decoded['addons'] as List<dynamic>;
      } else {
        return <AddonDatabaseInfo>[];
      }
      final result = <AddonDatabaseInfo>[];
      for (final entry in raw) {
        if (entry is! Map) continue;
        final info = _infoFromMap(Map<String, dynamic>.from(entry));
        if (info != null) result.add(info);
      }
      return result;
    } catch (_) {
      // Defekte Registry = leer statt Crash.
      return <AddonDatabaseInfo>[];
    }
  }

  AddonDatabaseInfo? _infoFromMap(Map<String, dynamic> map) {
    final id = map['id']?.toString() ?? '';
    if (id.isEmpty) return null;
    final fileName = map['fileName']?.toString() ?? '$id.db';
    var label = map['label']?.toString() ?? '';
    if (label.isEmpty) label = _labelFromFileName(fileName);
    return AddonDatabaseInfo(
      id: id,
      fileName: fileName,
      label: label,
      enabled: map['enabled'] == true,
      brandCount: _intValue(map['brandCount']),
      deviceCount: _intValue(map['deviceCount']),
      signalCount: _intValue(map['signalCount']),
      addedAt:
          DateTime.tryParse(map['addedAt']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  static int _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  Future<void> _writeInfos(List<AddonDatabaseInfo> infos) async {
    await _catalogDirectory.create(recursive: true);
    final data = <String, Object?>{
      'addons': <Map<String, Object?>>[
        for (final info in infos)
          <String, Object?>{
            'id': info.id,
            'fileName': info.fileName,
            'label': info.label,
            'enabled': info.enabled,
            'brandCount': info.brandCount,
            'deviceCount': info.deviceCount,
            'signalCount': info.signalCount,
            'addedAt': info.addedAt.toIso8601String(),
          },
      ],
    };
    await _registryFile.writeAsString(jsonEncode(data), flush: true);
  }
}
