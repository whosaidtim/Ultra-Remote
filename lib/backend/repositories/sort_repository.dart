import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../models/sort_mode.dart';
import '../models/sort_setting.dart';

/// Persistente Sortier-Einstellungen pro Kategorie.
///
/// Kategorien werden über einen Schlüssel benannt:
/// - `home_rooms` – Räume auf dem Startbildschirm
/// - `home_remotes` – Fernbedienungen auf dem Startbildschirm
/// - `room:<id>` – Fernbedienungen innerhalb eines Raums
class SortRepository {
  static const String homeRoomsScope = 'home_rooms';
  static const String homeRemotesScope = 'home_remotes';

  static String roomScope(String roomId) => 'room:$roomId';

  final AppDatabase _db;

  SortRepository(this._db);

  static SortSetting _mapRow(String scopeKey, SortSettingRow? row) {
    if (row == null) return SortSetting(scopeKey: scopeKey);
    return SortSetting(
      scopeKey: scopeKey,
      mode: SortMode.fromId(row.sortMode),
      customOrder: SortSetting.decodeOrder(row.customOrderJson),
    );
  }

  Stream<SortSetting> watchSetting(String scopeKey) =>
      (_db.select(_db.sortSettings)..where((t) => t.scopeKey.equals(scopeKey)))
          .watchSingleOrNull()
          .map((row) => _mapRow(scopeKey, row));

  Future<SortSetting> getSetting(String scopeKey) async {
    final row = await (_db.select(_db.sortSettings)
          ..where((t) => t.scopeKey.equals(scopeKey)))
        .getSingleOrNull();
    return _mapRow(scopeKey, row);
  }

  Future<void> _upsert(SortSetting setting) async {
    await _db.into(_db.sortSettings).insertOnConflictUpdate(
          SortSettingsCompanion.insert(
            scopeKey: setting.scopeKey,
            sortMode: Value(setting.mode.id),
            customOrderJson: Value(SortSetting.encodeOrder(setting.customOrder)),
          ),
        );
  }

  /// Ändert die Sortierart einer Kategorie; die benutzerdefinierte
  /// Reihenfolge bleibt erhalten.
  Future<void> setMode(String scopeKey, SortMode mode) async {
    final current = await getSetting(scopeKey);
    await _upsert(current.copyWith(mode: mode));
  }

  /// Speichert die benutzerdefinierte Reihenfolge (Liste von IDs).
  Future<void> saveCustomOrder(String scopeKey, List<String> orderedIds) async {
    final current = await getSetting(scopeKey);
    await _upsert(current.copyWith(customOrder: List<String>.of(orderedIds)));
  }

  /// Speichert Reihenfolge und schaltet auf benutzerdefinierte Sortierung um.
  Future<void> saveCustomOrderAndActivate(
    String scopeKey,
    List<String> orderedIds,
  ) async {
    final current = await getSetting(scopeKey);
    await _upsert(
      current.copyWith(mode: SortMode.custom, customOrder: List<String>.of(orderedIds)),
    );
  }
}
