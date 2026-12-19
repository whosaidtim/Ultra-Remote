import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models/room.dart';

/// Repository für Räume / Ordner auf dem Startbildschirm.
class RoomRepository {
  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  RoomRepository(this._db);

  /// Wandelt eine Datenbankzeile in das Domänenmodell um.
  static Room mapRow(RoomRow row) => Room(
        id: row.id,
        name: row.name,
        iconKey: row.iconKey,
        colorValue: row.colorValue,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  /// Prüft und bereinigt einen Raumnamen.
  static String validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Der Name des Raums darf nicht leer sein.');
    }
    if (trimmed.length > 80) {
      throw ArgumentError('Der Name des Raums darf höchstens 80 Zeichen lang sein.');
    }
    return trimmed;
  }

  Stream<List<Room>> watchRooms() =>
      _db.select(_db.rooms).watch().map((rows) => rows.map(mapRow).toList());

  Future<List<Room>> getRooms() async =>
      (await _db.select(_db.rooms).get()).map(mapRow).toList();

  Stream<Room?> watchRoom(String id) =>
      (_db.select(_db.rooms)..where((t) => t.id.equals(id)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : mapRow(row));

  Future<Room?> getRoom(String id) async {
    final row = await (_db.select(_db.rooms)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : mapRow(row);
  }

  /// Legt einen neuen Raum an.
  Future<Room> createRoom({
    required String name,
    String iconKey = 'other',
    int? colorValue,
  }) async {
    final now = DateTime.now();
    final room = Room(
      id: _uuid.v4(),
      name: validateName(name),
      iconKey: iconKey,
      colorValue: colorValue,
      createdAt: now,
      updatedAt: now,
    );
    await _db.into(_db.rooms).insert(
          RoomsCompanion.insert(
            id: room.id,
            name: room.name,
            iconKey: Value(room.iconKey),
            colorValue: Value(room.colorValue),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return room;
  }

  /// Speichert Änderungen an einem Raum (Name, Symbol, Farbe).
  Future<void> updateRoom(Room room) async {
    final name = validateName(room.name);
    await (_db.update(_db.rooms)..where((t) => t.id.equals(room.id))).write(
      RoomsCompanion(
        name: Value(name),
        iconKey: Value(room.iconKey),
        colorValue: Value(room.colorValue),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Fügt einen Raum ein oder ersetzt ihn, falls die ID bereits existiert
  /// (für Import und Wiederherstellung).
  Future<void> upsertRoom(Room room) async {
    final name = validateName(room.name);
    await _db.into(_db.rooms).insertOnConflictUpdate(
          RoomsCompanion.insert(
            id: room.id,
            name: name,
            iconKey: Value(room.iconKey),
            colorValue: Value(room.colorValue),
            createdAt: room.createdAt,
            updatedAt: room.updatedAt,
          ),
        );
  }

  /// Löscht einen Raum. Enthaltene Fernbedienungen bleiben erhalten und
  /// erscheinen danach direkt auf dem Startbildschirm.
  Future<void> deleteRoom(String id) async {
    await _db.transaction(() async {
      await (_db.update(_db.remotes)..where((t) => t.roomId.equals(id))).write(
        const RemotesCompanion(roomId: Value<String?>(null)),
      );
      await (_db.delete(_db.sortSettings)
            ..where((t) => t.scopeKey.equals('room:$id')))
          .go();
      await (_db.delete(_db.rooms)..where((t) => t.id.equals(id))).go();
    });
  }
}
