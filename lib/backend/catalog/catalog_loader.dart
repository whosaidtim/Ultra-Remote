import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'catalog_addon_store.dart';
import 'catalog_database.dart';
import 'catalog_repository.dart';

/// Fehler, wenn die heruntergeladene Gerätedatenbank noch nicht auf dem
/// Gerät eingerichtet wurde.
class CatalogNotInstalledException implements Exception {
  final String message;

  const CatalogNotInstalledException(
    this.message,
  );

  @override
  String toString() => message;
}

/// Öffnet die per Download eingerichtete Gerätedatenbank aus dem
/// App-Datenverzeichnis (`<support>/catalog/flipper_irdb.db`).
///
/// Die Datenbank wird nicht mehr als Asset mitgeliefert, sondern beim
/// ersten Start per Download aus dem Upstream-Repository gebaut (siehe
/// `CatalogUpdateService`). Fehlt die Datei, wirft [open] eine
/// [CatalogNotInstalledException]; die App startet dann ohne Katalog und
/// richtet ihn über die Download-Einrichtung nach.
class CatalogLoader {
  static const String _databaseFileName = 'flipper_irdb.db';

  /// Dateipfad der Katalogdatenbank im App-Datenverzeichnis
  /// (`<support>/catalog/flipper_irdb.db`).
  static File databaseFileIn(Directory supportDir) =>
      File(p.join(supportDir.path, 'catalog', _databaseFileName));

  /// Öffnet die eingerichtete Katalogdatenbank schreibgeschützt.
  ///
  /// [supportDirectory] kann für Tests überschrieben werden. Wirft eine
  /// [CatalogNotInstalledException], wenn die Datenbankdatei noch nicht
  /// eingerichtet wurde.
  static Future<CatalogDatabase> open({
    Directory? supportDirectory,
  }) async {
    final baseDir = supportDirectory ?? await getApplicationSupportDirectory();
    final dbFile = databaseFileIn(baseDir);
    if (!await dbFile.exists()) {
      throw const CatalogNotInstalledException(
        'Gerätedatenbank ist nicht eingerichtet.',
      );
    }
    return CatalogDatabase.openFile(dbFile.path);
  }

  /// Erzeugt das Fassaden-Repository aus der geöffneten Hauptdatenbank
  /// [mainDb] und den per [CatalogAddonStore.openEnabled] geladenen
  /// aktiven Zusatzdatenbanken aus [supportDir].
  ///
  /// Fehler beim Laden einzelner Zusatzdatenbanken werden übersprungen
  /// statt geworfen, damit ein defektes Addon den Start nicht verhindert.
  static Future<CatalogRepository> buildRepository(
    Directory supportDir,
    CatalogDatabase mainDb,
  ) async {
    final repository = CatalogRepository(mainDb);
    try {
      final addons = await CatalogAddonStore(supportDir).openEnabled();
      if (addons.isNotEmpty) repository.setAddonDatabases(addons);
    } catch (_) {
      // Zusatzdatenbanken sind optional: Fehler hier dürfen den Start
      // mit der Hauptdatenbank nicht verhindern.
    }
    return repository;
  }
}
