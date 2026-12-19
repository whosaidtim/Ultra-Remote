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

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        beforeOpen: (details) async {
          // Fremdschlüssel (Kaskadieren, NULL setzen) aktivieren.
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
