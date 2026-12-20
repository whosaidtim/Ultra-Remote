/// Schema der gebündelten Gerätedatenbank (`assets/catalog/flipper_irdb.db`).
///
/// Die Datenbank wird von `tool/build_catalog.dart` aus der Flipper-IRDB
/// erzeugt und von [CatalogRepository] schreibgeschützt gelesen.
class CatalogSchema {
  /// Schema-Version; bei Änderungen erhöhen.
  static const int version = 1;

  /// Pfad der Katalogdatei im Repository: nur noch Test-Fixture bzw.
  /// Ausgabe des Build-Tools (`tool/build_catalog.dart`); die Datei wird
  /// nicht mehr als App-Asset gebündelt, sondern zur Laufzeit per
  /// Download in das App-Datenverzeichnis gebaut.
  static const String assetPath = 'test/fixtures/flipper_irdb.db';

  /// Version der eingebauten Katalogdatei (bei Neuaufbau erhöhen, damit die
  /// App die Datei beim nächsten Start neu kopiert).
  static const String catalogVersion = '1';

  /// Gibt die CREATE-Anweisungen in Ausführungsreihenfolge zurück.
  static const List<String> createStatements = <String>[
    'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
    'CREATE TABLE brands ('
        'id INTEGER PRIMARY KEY, '
        'name TEXT NOT NULL, '
        'sort_name TEXT NOT NULL)',
    'CREATE TABLE devices ('
        'id INTEGER PRIMARY KEY, '
        'brand_id INTEGER NOT NULL, '
        'name TEXT NOT NULL, '
        'category TEXT NOT NULL, '
        'source_path TEXT NOT NULL)',
    'CREATE TABLE signals ('
        'id INTEGER PRIMARY KEY, '
        'device_id INTEGER NOT NULL, '
        'name TEXT NOT NULL, '
        'canonical TEXT, '
        'format TEXT NOT NULL, '
        'code_json TEXT NOT NULL, '
        'position INTEGER NOT NULL)',
    'CREATE INDEX idx_devices_brand ON devices(brand_id)',
    'CREATE INDEX idx_devices_category ON devices(category)',
    'CREATE INDEX idx_signals_device ON signals(device_id)',
    'CREATE INDEX idx_signals_canonical ON signals(device_id, canonical)',
  ];
}
