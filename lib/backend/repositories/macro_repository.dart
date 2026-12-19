import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models/ir_code.dart';
import '../models/macro.dart';

/// Repository für Makros und ihre Schritte.
class MacroRepository {
  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  MacroRepository(this._db);

  static Macro mapMacroRow(MacroRow row) => Macro(
        id: row.id,
        name: row.name,
        iconKey: row.iconKey,
        description: row.description,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  static MacroStep mapStepRow(MacroStepRow row) => MacroStep(
        id: row.id,
        macroId: row.macroId,
        position: row.position,
        label: row.label,
        code: IrCode.fromJson(
          Map<String, dynamic>.from(jsonDecode(row.codeJson) as Map),
        ),
        delayMsAfter: row.delayMsAfter,
      );

  static String validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Der Name des Makros darf nicht leer sein.');
    }
    if (trimmed.length > 120) {
      throw ArgumentError('Der Name des Makros darf höchstens 120 Zeichen lang sein.');
    }
    return trimmed;
  }

  static String validateStepLabel(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Die Bezeichnung des Befehls darf nicht leer sein.');
    }
    if (trimmed.length > 120) {
      throw ArgumentError(
        'Die Bezeichnung des Befehls darf höchstens 120 Zeichen lang sein.',
      );
    }
    return trimmed;
  }

  static int validateDelay(int delayMs) {
    if (delayMs < 0 || delayMs > 600000) {
      throw ArgumentError(
        'Die Pause muss zwischen 0 und 600000 Millisekunden liegen.',
      );
    }
    return delayMs;
  }

  static String? _clean(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // ---------------------------------------------------------------------
  // Lesen
  // ---------------------------------------------------------------------

  Stream<List<Macro>> watchMacros() => _db
      .select(_db.macros)
      .watch()
      .map((rows) => rows.map(mapMacroRow).toList());

  Future<List<Macro>> getMacros() async =>
      (await _db.select(_db.macros).get()).map(mapMacroRow).toList();

  MacroWithSteps? _rowsToMacroWithSteps(List<TypedResult> rows) {
    if (rows.isEmpty) return null;
    final macro = mapMacroRow(rows.first.readTable(_db.macros));
    final steps = <MacroStep>[];
    for (final row in rows) {
      final stepRow = row.readTableOrNull(_db.macroSteps);
      if (stepRow != null) steps.add(mapStepRow(stepRow));
    }
    return MacroWithSteps(macro: macro, steps: steps);
  }

  Stream<MacroWithSteps?> watchMacroWithSteps(String id) {
    final query = _db.select(_db.macros).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.macroSteps, _db.macroSteps.macroId.equalsExp(_db.macros.id)),
    ])
      ..where(_db.macros.id.equals(id))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(_db.macroSteps.position)]);
    return query.watch().map(_rowsToMacroWithSteps);
  }

  /// Alle Makros samt Schritten (reaktiv, nach Namen sortiert).
  Stream<List<MacroWithSteps>> watchAllMacrosWithSteps() {
    final query = _db.select(_db.macros).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.macroSteps, _db.macroSteps.macroId.equalsExp(_db.macros.id)),
    ])
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.macros.name),
        OrderingTerm.asc(_db.macroSteps.position),
      ]);
    return query.watch().map((rows) {
      final result = <String, MacroWithSteps>{};
      for (final row in rows) {
        final macro = mapMacroRow(row.readTable(_db.macros));
        final entry = result.putIfAbsent(
          macro.id,
          () => MacroWithSteps(macro: macro, steps: <MacroStep>[]),
        );
        final stepRow = row.readTableOrNull(_db.macroSteps);
        if (stepRow != null) entry.steps.add(mapStepRow(stepRow));
      }
      return result.values.toList(growable: false);
    });
  }

  Future<MacroWithSteps?> getMacroWithSteps(String id) async {
    final query = _db.select(_db.macros).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.macroSteps, _db.macroSteps.macroId.equalsExp(_db.macros.id)),
    ])
      ..where(_db.macros.id.equals(id))
      ..orderBy(<OrderingTerm>[OrderingTerm.asc(_db.macroSteps.position)]);
    return _rowsToMacroWithSteps(await query.get());
  }

  /// Alle Makros samt Schritten (für Export und Sicherung).
  Future<List<MacroWithSteps>> getAllMacrosWithSteps() async {
    final query = _db.select(_db.macros).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.macroSteps, _db.macroSteps.macroId.equalsExp(_db.macros.id)),
    ])
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.macros.createdAt),
        OrderingTerm.asc(_db.macroSteps.position),
      ]);
    final rows = await query.get();
    final result = <String, MacroWithSteps>{};
    for (final row in rows) {
      final macro = mapMacroRow(row.readTable(_db.macros));
      final entry = result.putIfAbsent(
        macro.id,
        () => MacroWithSteps(macro: macro, steps: <MacroStep>[]),
      );
      final stepRow = row.readTableOrNull(_db.macroSteps);
      if (stepRow != null) entry.steps.add(mapStepRow(stepRow));
    }
    return result.values.toList(growable: false);
  }

  // ---------------------------------------------------------------------
  // Schreiben
  // ---------------------------------------------------------------------

  Future<Macro> createMacro({
    required String name,
    String iconKey = 'movie',
    String? description,
    String? id,
  }) async {
    final now = DateTime.now();
    final macro = Macro(
      id: id ?? _uuid.v4(),
      name: validateName(name),
      iconKey: iconKey,
      description: _clean(description),
      createdAt: now,
      updatedAt: now,
    );
    await _db.into(_db.macros).insert(
          MacrosCompanion.insert(
            id: macro.id,
            name: macro.name,
            iconKey: Value(macro.iconKey),
            description: Value(macro.description),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return macro;
  }

  Future<void> updateMacro(Macro macro) async {
    await (_db.update(_db.macros)..where((t) => t.id.equals(macro.id))).write(
      MacrosCompanion(
        name: Value(validateName(macro.name)),
        iconKey: Value(macro.iconKey),
        description: Value(_clean(macro.description)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deleteMacro(String id) async {
    await (_db.delete(_db.macros)..where((t) => t.id.equals(id))).go();
  }

  /// Ersetzt alle Schritte eines Makros durch die übergebene Liste.
  Future<void> saveSteps(String macroId, List<MacroStep> steps) async {
    await _db.transaction(() async {
      await (_db.delete(_db.macroSteps)..where((t) => t.macroId.equals(macroId)))
          .go();
      for (var i = 0; i < steps.length; i++) {
        final step = steps[i];
        await _db.into(_db.macroSteps).insert(
              MacroStepsCompanion.insert(
                id: step.id,
                macroId: macroId,
                position: i,
                label: validateStepLabel(step.label),
                codeJson: jsonEncode(step.code.toJson()),
                delayMsAfter: Value(validateDelay(step.delayMsAfter)),
              ),
            );
      }
      await (_db.update(_db.macros)..where((t) => t.id.equals(macroId)))
          .write(MacrosCompanion(updatedAt: Value(DateTime.now())));
    });
  }

  /// Fügt ein Makro samt Schritten ein oder ersetzt es (Import/Wiederherstellung).
  Future<void> upsertMacroWithSteps(MacroWithSteps macro) async {
    final m = macro.macro;
    await _db.transaction(() async {
      await _db.into(_db.macros).insertOnConflictUpdate(
            MacrosCompanion.insert(
              id: m.id,
              name: validateName(m.name),
              iconKey: Value(m.iconKey),
              description: Value(_clean(m.description)),
              createdAt: m.createdAt,
              updatedAt: m.updatedAt,
            ),
          );
      await (_db.delete(_db.macroSteps)..where((t) => t.macroId.equals(m.id))).go();
      for (var i = 0; i < macro.steps.length; i++) {
        final step = macro.steps[i];
        await _db.into(_db.macroSteps).insert(
              MacroStepsCompanion.insert(
                id: step.id,
                macroId: m.id,
                position: i,
                label: validateStepLabel(step.label),
                codeJson: jsonEncode(step.code.toJson()),
                delayMsAfter: Value(validateDelay(step.delayMsAfter)),
              ),
            );
      }
    });
  }
}
