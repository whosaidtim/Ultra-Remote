import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'catalog_database.dart';
import 'catalog_schema.dart';

/// Kopiert die gebündelte Katalogdatenbank beim ersten Start (bzw. nach
/// einem Katalog-Update) in das App-Datenverzeichnis und öffnet sie.
///
/// Die lokal gecachte Datenbank kann durch einen Download neuer sein als
/// die gebündelte Asset-Version (siehe `CatalogUpdateService`). Deshalb
/// wird nur kopiert, wenn die Datei fehlt oder die gecachte Version kleiner
/// ist als die gebündelte Version – eine neuere heruntergeladene Datenbank
/// wird nie von der älteren Asset-Version überschrieben.
class CatalogLoader {
  static const String _markerFileName = 'catalog_version.txt';
  static const String _databaseFileName = 'flipper_irdb.db';

  /// Dateipfad der Katalogdatenbank im App-Datenverzeichnis
  /// (`<support>/catalog/flipper_irdb.db`).
  static File databaseFileIn(Directory supportDir) =>
      File(p.join(supportDir.path, 'catalog', _databaseFileName));

  /// Dateipfad der Marker-Datei mit der gecachten Katalogversion
  /// (`<support>/catalog/catalog_version.txt`).
  static File markerFileIn(Directory supportDir) =>
      File(p.join(supportDir.path, 'catalog', _markerFileName));

  /// Öffnet den gebündelten Katalog.
  ///
  /// [bundle] und [supportDirectory] können für Tests überschrieben werden.
  static Future<CatalogDatabase> open({
    AssetBundle? bundle,
    Directory? supportDirectory,
  }) async {
    final baseDir = supportDirectory ?? await getApplicationSupportDirectory();
    final catalogDir = Directory(p.join(baseDir.path, 'catalog'));
    await catalogDir.create(recursive: true);

    final dbFile = databaseFileIn(baseDir);
    final markerFile = markerFileIn(baseDir);

    final bundledVersion = int.tryParse(CatalogSchema.catalogVersion) ?? 0;
    var cachedVersion = 0;
    if (await markerFile.exists()) {
      cachedVersion =
          int.tryParse((await markerFile.readAsString()).trim()) ?? 0;
    }

    final needsCopy =
        !await dbFile.exists() || cachedVersion < bundledVersion;

    if (needsCopy) {
      final data = await (bundle ?? rootBundle).load(CatalogSchema.assetPath);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await dbFile.writeAsBytes(bytes, flush: true);
      await markerFile.writeAsString('$bundledVersion', flush: true);
    }

    return CatalogDatabase.openFile(dbFile.path);
  }
}
