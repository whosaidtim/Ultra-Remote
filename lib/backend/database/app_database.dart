import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// Drift-Datenbank von Ultra Remote.
///
/// Speichert Räume, Fernbedienungen, Tasten, Makros und Sortierungen lokal.
/// Der Gerätekatalog liegt in einer eigenen, schreibgeschützten Datei
/// (siehe `catalog_database.dart`).
@DriftDatabase(
  tables: <Type>[Rooms, Remotes, IrKeys, Macros, MacroSteps, SortSettings],
)
class AppDatabase extends _$AppDatabase {
  /// Für Tests oder eigene QueryExecutors (z. B. In-Memory-SQLite).
  AppDatabase(super.e);

  /// Standarddatenbank der App (`ultra_remote.sqlite` im App-Dokumentordner).
  AppDatabase.defaults() : super(driftDatabase(name: 'ultra_remote'));

  @override
  int get schemaVersion => 1;

  // Die App ist noch nicht veröffentlicht; es gibt keine Nutzerdatenbanken
  // und keine alten `.ultraremote`-Dateien, die gelesen werden müssten.
  // Daher wird bewusst kein Migrationspfad gepflegt: Eine Datenbank mit
  // anderem Schema-Stand (z. B. aus der Entwicklung) wird beim Öffnen
  // zurückgesetzt und mit dem aktuellen Schema neu angelegt.
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        // Drift ruft onUpgrade sowohl bei Up- als auch Downgrades auf.
        onUpgrade: _resetSchema,
        beforeOpen: (details) async {
          // Fremdschlüssel (Kaskadieren, NULL setzen) aktivieren.
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Setzt die Datenbank auf ein leeres Schema zurück (siehe [migration]).
  /// Die Tabellen werden kind-zuerst gelöscht, damit die aktivierten
  /// Fremdschlüssel beim Löschen nicht stören.
  Future<void> _resetSchema(Migrator migrator, int from, int to) async {
    for (final table in const <String>[
      'macro_steps',
      'ir_keys',
      'sort_settings',
      'macros',
      'remotes',
      'rooms',
    ]) {
      await migrator.deleteTable(table);
    }
    await migrator.createAll();
  }
}
