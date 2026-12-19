import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'catalog_database.dart';
import 'catalog_schema.dart';

/// Kopiert die gebündelte Katalogdatenbank beim ersten Start (bzw. nach
/// einem Katalog-Update) in das App-Datenverzeichnis und öffnet sie.
class CatalogLoader {
  static const String _markerFileName = 'catalog_version.txt';
  static const String _databaseFileName = 'flipper_irdb.db';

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

    final dbFile = File(p.join(catalogDir.path, _databaseFileName));
    final markerFile = File(p.join(catalogDir.path, _markerFileName));

    var needsCopy = !await dbFile.exists();
    if (!needsCopy) {
      final marker = await markerFile.exists()
          ? (await markerFile.readAsString()).trim()
          : '';
      if (marker != CatalogSchema.catalogVersion) needsCopy = true;
    }

    if (needsCopy) {
      final data = await (bundle ?? rootBundle).load(CatalogSchema.assetPath);
      final bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await dbFile.writeAsBytes(bytes, flush: true);
      await markerFile.writeAsString(CatalogSchema.catalogVersion, flush: true);
    }

    return CatalogDatabase.openFile(dbFile.path);
  }
}
