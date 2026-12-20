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
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            // Schema v1 → v2 (WYSIWYG-Layout): Neue Spalten mit ihren
            // Standardwerten ergänzen. Vorhandene Tasten behalten ihre
            // `position`; `grid_row`/`grid_column` stehen bei Altzeilen
            // zunächst auf 0. Die Anzeige nutzt in diesem Fall einen
            // Fallback (Position → Zelle), wenn alle Spalten 0 sind.
            await migrator.addColumn(remotes, remotes.gridColumns);
            await migrator.addColumn(irKeys, irKeys.gridRow);
            await migrator.addColumn(irKeys, irKeys.gridColumn);
            await migrator.addColumn(irKeys, irKeys.colSpan);
            await migrator.addColumn(irKeys, irKeys.rowSpan);
            await migrator.addColumn(irKeys, irKeys.colorValue);
          }
          if (from < 3) {
            // Schema v2 → v3 (Button-Form): Spalte `button_shape` mit
            // Standard 'rounded' ergänzen; vorhandene Tasten behalten
            // damit das bisherige abgerundete Aussehen.
            await migrator.addColumn(irKeys, irKeys.buttonShape);
          }
        },
        beforeOpen: (details) async {
          // Fremdschlüssel (Kaskadieren, NULL setzen) aktivieren.
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}
