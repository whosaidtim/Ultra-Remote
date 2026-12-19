import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models/ir_code.dart';
import '../models/ir_key.dart';
import '../models/remote_device.dart';

/// Repository für Fernbedienungen und ihre Tasten.
class RemoteRepository {
  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  RemoteRepository(this._db);

  // ---------------------------------------------------------------------
  // Abbildung Datenbankzeile ↔ Domänenmodell
  // ---------------------------------------------------------------------

  static RemoteDevice mapRemoteRow(RemoteRow row) => RemoteDevice(
        id: row.id,
        name: row.name,
        roomId: row.roomId,
        category: DeviceCategory.fromId(row.category),
        brand: row.brand,
        model: row.model,
        iconKey: row.iconKey,
        isFavorite: row.isFavorite,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
      );

  static IrKey mapKeyRow(IrKeyRow row) => IrKey(
        id: row.id,
        remoteId: row.remoteId,
        label: row.label,
        iconKey: row.iconKey,
        position: row.position,
        code: IrCode.fromJson(
          Map<String, dynamic>.from(jsonDecode(row.codeJson) as Map),
        ),
        createdAt: row.createdAt,
      );

  static String validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Der Name der Fernbedienung darf nicht leer sein.');
    }
    if (trimmed.length > 120) {
      throw ArgumentError(
        'Der Name der Fernbedienung darf höchstens 120 Zeichen lang sein.',
      );
    }
    return trimmed;
  }

  static String validateKeyLabel(String label) {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Die Bezeichnung der Taste darf nicht leer sein.');
    }
    if (trimmed.length > 80) {
      throw ArgumentError(
        'Die Bezeichnung der Taste darf höchstens 80 Zeichen lang sein.',
      );
    }
    return trimmed;
  }

  static String? _clean(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  // ---------------------------------------------------------------------
  // Fernbedienungen lesen
  // ---------------------------------------------------------------------

  Stream<List<RemoteDevice>> watchRemotes() => _db
      .select(_db.remotes)
      .watch()
      .map((rows) => rows.map(mapRemoteRow).toList());

  Stream<List<RemoteDevice>> watchRemotesInRoom(String roomId) =>
      (_db.select(_db.remotes)..where((t) => t.roomId.equals(roomId)))
          .watch()
          .map((rows) => rows.map(mapRemoteRow).toList());

  Stream<List<RemoteDevice>> watchFavorites() =>
      (_db.select(_db.remotes)..where((t) => t.isFavorite.equals(true)))
          .watch()
          .map((rows) => rows.map(mapRemoteRow).toList());

  Future<List<RemoteDevice>> getRemotes() async =>
      (await _db.select(_db.remotes).get()).map(mapRemoteRow).toList();

  Stream<RemoteDevice?> watchRemote(String id) =>
      (_db.select(_db.remotes)..where((t) => t.id.equals(id)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : mapRemoteRow(row));

  Future<RemoteDevice?> getRemote(String id) async {
    final row = await (_db.select(_db.remotes)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    return row == null ? null : mapRemoteRow(row);
  }

  // ---------------------------------------------------------------------
  // Fernbedienungen samt Tasten
  // ---------------------------------------------------------------------

  RemoteWithKeys? _rowsToRemoteWithKeys(List<TypedResult> rows) {
    if (rows.isEmpty) return null;
    final device = mapRemoteRow(rows.first.readTable(_db.remotes));
    final keys = <IrKey>[];
    for (final row in rows) {
      final keyRow = row.readTableOrNull(_db.irKeys);
      if (keyRow != null) keys.add(mapKeyRow(keyRow));
    }
    return RemoteWithKeys(device: device, keys: keys);
  }

  /// Beobachtet eine Fernbedienung samt Tasten (reaktiv).
  Stream<RemoteWithKeys?> watchRemoteWithKeys(String id) {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.id.equals(id))
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.irKeys.position),
      ]);
    return query.watch().map(_rowsToRemoteWithKeys);
  }

  Future<RemoteWithKeys?> getRemoteWithKeys(String id) async {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.id.equals(id))
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.irKeys.position),
      ]);
    return _rowsToRemoteWithKeys(await query.get());
  }

  /// Liefert alle Fernbedienungen samt Tasten (für Export und Sicherung).
  Future<List<RemoteWithKeys>> getAllRemotesWithKeys() async {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.remotes.createdAt),
        OrderingTerm.asc(_db.irKeys.position),
      ]);
    final rows = await query.get();
    final result = <String, RemoteWithKeys>{};
    for (final row in rows) {
      final device = mapRemoteRow(row.readTable(_db.remotes));
      final entry = result.putIfAbsent(
        device.id,
        () => RemoteWithKeys(device: device, keys: <IrKey>[]),
      );
      final keyRow = row.readTableOrNull(_db.irKeys);
      if (keyRow != null) {
        entry.keys.add(mapKeyRow(keyRow));
      }
    }
    return result.values.toList(growable: false);
  }

  // ---------------------------------------------------------------------
  // Fernbedienungen schreiben
  // ---------------------------------------------------------------------

  /// Legt eine neue Fernbedienung an.
  Future<RemoteDevice> createRemote({
    required String name,
    DeviceCategory category = DeviceCategory.other,
    String? iconKey,
    String? brand,
    String? model,
    String? roomId,
    bool isFavorite = false,
    String? id,
  }) async {
    final now = DateTime.now();
    final device = RemoteDevice(
      id: id ?? _uuid.v4(),
      name: validateName(name),
      roomId: roomId,
      category: category,
      brand: _clean(brand),
      model: _clean(model),
      iconKey: iconKey ?? category.iconKey,
      isFavorite: isFavorite,
      createdAt: now,
      updatedAt: now,
    );
    await _db.into(_db.remotes).insert(
          RemotesCompanion.insert(
            id: device.id,
            name: device.name,
            roomId: Value(device.roomId),
            category: Value(device.category.id),
            brand: Value(device.brand),
            model: Value(device.model),
            iconKey: Value(device.iconKey),
            isFavorite: Value(device.isFavorite),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return device;
  }

  /// Speichert Änderungen an einer Fernbedienung.
  Future<void> updateRemote(RemoteDevice device) async {
    final name = validateName(device.name);
    await (_db.update(_db.remotes)..where((t) => t.id.equals(device.id))).write(
      RemotesCompanion(
        name: Value(name),
        roomId: Value(device.roomId),
        category: Value(device.category.id),
        brand: Value(_clean(device.brand)),
        model: Value(_clean(device.model)),
        iconKey: Value(device.iconKey),
        isFavorite: Value(device.isFavorite),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Löscht eine Fernbedienung samt ihrer Tasten.
  Future<void> deleteRemote(String id) async {
    await (_db.delete(_db.remotes)..where((t) => t.id.equals(id))).go();
  }

  /// Heftet eine Fernbedienung an bzw. löst die Anheftung.
  Future<void> setFavorite(String id, bool isFavorite) async {
    await (_db.update(_db.remotes)..where((t) => t.id.equals(id))).write(
      RemotesCompanion(
        isFavorite: Value(isFavorite),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Verschiebt eine Fernbedienung in einen Raum (`null` = Startbildschirm).
  Future<void> moveToRoom(String id, String? roomId) async {
    await (_db.update(_db.remotes)..where((t) => t.id.equals(id))).write(
      RemotesCompanion(
        roomId: Value(roomId),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> _touchRemote(String id) async {
    await (_db.update(_db.remotes)..where((t) => t.id.equals(id)))
        .write(RemotesCompanion(updatedAt: Value(DateTime.now())));
  }

  // ---------------------------------------------------------------------
  // Tasten
  // ---------------------------------------------------------------------

  Stream<List<IrKey>> watchKeys(String remoteId) {
    final query = _db.select(_db.irKeys)
      ..where((t) => t.remoteId.equals(remoteId))
      ..orderBy(<OrderClauseGenerator<$IrKeysTable>>[
        (t) => OrderingTerm.asc(t.position),
      ]);
    return query.watch().map((rows) => rows.map(mapKeyRow).toList());
  }

  Future<List<IrKey>> getKeys(String remoteId) async {
    final query = _db.select(_db.irKeys)
      ..where((t) => t.remoteId.equals(remoteId))
      ..orderBy(<OrderClauseGenerator<$IrKeysTable>>[
        (t) => OrderingTerm.asc(t.position),
      ]);
    final rows = await query.get();
    return rows.map(mapKeyRow).toList();
  }

  IrKeysCompanion _keyCompanion(IrKey key, {required int position}) =>
      IrKeysCompanion.insert(
        id: key.id,
        remoteId: key.remoteId,
        label: validateKeyLabel(key.label),
        iconKey: Value(_clean(key.iconKey)),
        position: position,
        codeJson: jsonEncode(key.code.toJson()),
        createdAt: key.createdAt,
      );

  /// Fügt eine Taste am Ende des Rasters hinzu.
  Future<IrKey> addKey({
    required String remoteId,
    required String label,
    String? iconKey,
    required IrCode code,
  }) async {
    final trimmed = validateKeyLabel(label);
    return _db.transaction(() async {
      final existing = await getKeys(remoteId);
      final position = existing.isEmpty
          ? 0
          : existing.map((key) => key.position).reduce((a, b) => a > b ? a : b) + 1;
      final key = IrKey(
        id: _uuid.v4(),
        remoteId: remoteId,
        label: trimmed,
        iconKey: _clean(iconKey),
        position: position,
        code: code,
        createdAt: DateTime.now(),
      );
      await _db.into(_db.irKeys).insert(_keyCompanion(key, position: position));
      await _touchRemote(remoteId);
      return key;
    });
  }

  /// Speichert eine geänderte Taste.
  Future<void> updateKey(IrKey key) async {
    await _db.transaction(() async {
      await (_db.update(_db.irKeys)..where((t) => t.id.equals(key.id))).write(
        IrKeysCompanion(
          label: Value(validateKeyLabel(key.label)),
          iconKey: Value(_clean(key.iconKey)),
          position: Value(key.position),
          codeJson: Value(jsonEncode(key.code.toJson())),
        ),
      );
      await _touchRemote(key.remoteId);
    });
  }

  /// Löscht eine Taste und schließt die Lücke im Raster.
  Future<void> deleteKey(String id) async {
    await _db.transaction(() async {
      final row = await (_db.select(_db.irKeys)..where((t) => t.id.equals(id)))
          .getSingleOrNull();
      if (row == null) return;
      await (_db.delete(_db.irKeys)..where((t) => t.id.equals(id))).go();
      await _compactPositions(row.remoteId);
      await _touchRemote(row.remoteId);
    });
  }

  Future<void> _compactPositions(String remoteId) async {
    final keys = await getKeys(remoteId);
    for (var i = 0; i < keys.length; i++) {
      if (keys[i].position == i) continue;
      await (_db.update(_db.irKeys)..where((t) => t.id.equals(keys[i].id)))
          .write(IrKeysCompanion(position: Value(i)));
    }
  }

  /// Speichert eine neue Reihenfolge der Tasten (per Drag & Drop).
  Future<void> reorderKeys(String remoteId, List<String> orderedIds) async {
    await _db.transaction(() async {
      final existing = await getKeys(remoteId);
      final byId = <String, IrKey>{for (final key in existing) key.id: key};
      final ordered = <IrKey>[];
      for (final id in orderedIds) {
        final key = byId.remove(id);
        if (key != null) ordered.add(key);
      }
      // Nicht genannte Tasten bleiben in ihrer bisherigen Reihenfolge hinten.
      ordered.addAll(existing.where((key) => byId.containsKey(key.id)));
      for (var i = 0; i < ordered.length; i++) {
        if (ordered[i].position == i) continue;
        await (_db.update(_db.irKeys)..where((t) => t.id.equals(ordered[i].id)))
            .write(IrKeysCompanion(position: Value(i)));
      }
      await _touchRemote(remoteId);
    });
  }

  // ---------------------------------------------------------------------
  // Import / Wiederherstellung
  // ---------------------------------------------------------------------

  /// Fügt eine vollständige Fernbedienung ein oder ersetzt sie, falls die ID
  /// bereits existiert. Räume werden dabei nicht verändert; eine unbekannte
  /// Raumzuordnung wird entfernt (`roomId = null`).
  Future<void> upsertRemoteWithKeys(RemoteWithKeys remote) async {
    final device = remote.device;
    await _db.transaction(() async {
      final roomExists = device.roomId != null &&
          await (_db.select(_db.rooms)..where((t) => t.id.equals(device.roomId!)))
                  .getSingleOrNull() !=
              null;
      await _db.into(_db.remotes).insertOnConflictUpdate(
            RemotesCompanion.insert(
              id: device.id,
              name: validateName(device.name),
              roomId: Value(roomExists ? device.roomId : null),
              category: Value(device.category.id),
              brand: Value(_clean(device.brand)),
              model: Value(_clean(device.model)),
              iconKey: Value(device.iconKey),
              isFavorite: Value(device.isFavorite),
              createdAt: device.createdAt,
              updatedAt: device.updatedAt,
            ),
          );
      await (_db.delete(_db.irKeys)
            ..where((t) => t.remoteId.equals(device.id)))
          .go();
      final keys = List<IrKey>.of(remote.keys);
      for (var i = 0; i < keys.length; i++) {
        final key = keys[i];
        await _db.into(_db.irKeys).insert(
              IrKeysCompanion.insert(
                id: key.id,
                remoteId: device.id,
                label: validateKeyLabel(key.label),
                iconKey: Value(_clean(key.iconKey)),
                position: i,
                codeJson: jsonEncode(key.code.toJson()),
                createdAt: key.createdAt,
              ),
            );
      }
    });
  }
}
