import 'package:sqlite3/sqlite3.dart';

/// Dünne Hülle um die schreibgeschützte Katalog-SQLite-Datenbank.
class CatalogDatabase {
  final Database db;

  CatalogDatabase(this.db);

  /// Öffnet eine vorhandene Katalogdatei.
  factory CatalogDatabase.openFile(String path) =>
      CatalogDatabase(sqlite3.open(path, mode: OpenMode.readOnly));

  /// Öffnet eine In-Memory-Datenbank (für Tests).
  factory CatalogDatabase.inMemory() => CatalogDatabase(sqlite3.openInMemory());

  void dispose() => db.close();
}
