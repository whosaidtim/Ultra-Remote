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
  int get schemaVersion => 7;

  // WICHTIG: Eine Migration darf NIEMALS Tabellen löschen oder Daten
  // zurücksetzen. Das Upgrade ergänzt ausschließlich fehlende Spalten
  // (idempotent, unabhängig vom bisherigen Schema-Stand) – vorhandene
  // Räume, Fernbedienungen, Tasten und Makros bleiben immer erhalten.
  // (Ein früherer Entwicklungsstand hat beim Schemawechsel Tabellen
  // geleert; so etwas darf es nie wieder geben.)
  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (migrator) => migrator.createAll(),
        onUpgrade: _addMissingColumns,
        beforeOpen: (details) async {
          // Fremdschlüssel (Kaskadieren, NULL setzen) aktivieren.
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Ergänzt alle fehlenden Spalten, ohne eine Tabelle oder Zeile zu
  /// verändern. Neue Spalten werden hier einfach zur Liste hinzugefügt.
  Future<void> _addMissingColumns(Migrator migrator, int from, int to) async {
    Future<Set<String>> columnsOf(String table) async {
      final rows = await customSelect('PRAGMA table_info($table)').get();
      return rows.map((row) => row.read<String>('name')).toSet();
    }

    Future<void> addIfMissing(
      String table,
      String column,
      Future<void> Function() add,
    ) async {
      if (!(await columnsOf(table)).contains(column)) {
        await add();
      }
    }

    await addIfMissing(
      'remotes',
      'grid_columns',
      () => migrator.addColumn(remotes, remotes.gridColumns),
    );
    await addIfMissing(
      'remotes',
      'key_spacing',
      () => migrator.addColumn(remotes, remotes.keySpacing),
    );
    await addIfMissing(
      'remotes',
      'deleted_at',
      () => migrator.addColumn(remotes, remotes.deletedAt),
    );
    await addIfMissing(
      'remotes',
      'popup_entries_json',
      () => migrator.addColumn(remotes, remotes.popupEntriesJson),
    );
    await addIfMissing(
      'ir_keys',
      'grid_row',
      () => migrator.addColumn(irKeys, irKeys.gridRow),
    );
    await addIfMissing(
      'ir_keys',
      'grid_column',
      () => migrator.addColumn(irKeys, irKeys.gridColumn),
    );
    await addIfMissing(
      'ir_keys',
      'col_span',
      () => migrator.addColumn(irKeys, irKeys.colSpan),
    );
    await addIfMissing(
      'ir_keys',
      'row_span',
      () => migrator.addColumn(irKeys, irKeys.rowSpan),
    );
    await addIfMissing(
      'ir_keys',
      'color_value',
      () => migrator.addColumn(irKeys, irKeys.colorValue),
    );
    await addIfMissing(
      'ir_keys',
      'button_shape',
      () => migrator.addColumn(irKeys, irKeys.buttonShape),
    );
    await addIfMissing(
      'ir_keys',
      'free_x',
      () => migrator.addColumn(irKeys, irKeys.freeX),
    );
    await addIfMissing(
      'ir_keys',
      'free_y',
      () => migrator.addColumn(irKeys, irKeys.freeY),
    );
    await addIfMissing(
      'ir_keys',
      'free_w',
      () => migrator.addColumn(irKeys, irKeys.freeW),
    );
    await addIfMissing(
      'ir_keys',
      'free_h',
      () => migrator.addColumn(irKeys, irKeys.freeH),
    );
    await addIfMissing(
      'ir_keys',
      'show_label',
      () => migrator.addColumn(irKeys, irKeys.showLabel),
    );
  }
}
