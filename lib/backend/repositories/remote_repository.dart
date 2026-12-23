import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models/ir_code.dart';
import '../models/ir_key.dart';
import '../models/popup_code.dart';
import '../models/remote_device.dart';

/// Repository für Fernbedienungen und ihre Tasten.
class RemoteRepository {
  final AppDatabase _db;
  final Uuid _uuid = const Uuid();

  RemoteRepository(this._db);

  // ---------------------------------------------------------------------
  // Abbildung Datenbankzeile ↔ Domänenmodell
  // ---------------------------------------------------------------------

  /// Erlaubte Anzahl Raster-Spalten einer Fernbedienung (2–12).
  ///
  /// Die Obergrenze von 12 erlaubt ein feineres Raster für die freie
  /// Platzierung einzelner Tasten (z. B. D-Pad-Segmente).
  static const int minGridColumns = 2;
  static const int maxGridColumns = 12;

  /// Begrenzt eine Spaltenzahl auf den erlaubten Bereich (2–12).
  static int clampGridColumns(int value) =>
      value.clamp(minGridColumns, maxGridColumns);

  /// Kachel-Abstand (in dp) einer Fernbedienung: Standard 10, gültig 0–24.
  /// Die Klemmung ist zentral in [RemoteDevice.normalizeKeySpacing]
  /// definiert; Codec und Repository verwenden dieselbe Funktion.
  static const double defaultKeySpacing = RemoteDevice.defaultKeySpacing;
  static const double minKeySpacing = RemoteDevice.minKeySpacing;
  static const double maxKeySpacing = RemoteDevice.maxKeySpacing;

  /// Begrenzt einen Kachel-Abstand auf 0–24 dp; nicht endliche Werte
  /// fallen auf den Standard (10 dp) zurück.
  static double clampKeySpacing(double value) =>
      RemoteDevice.normalizeKeySpacing(value);

  static RemoteDevice mapRemoteRow(RemoteRow row) => RemoteDevice(
        id: row.id,
        name: row.name,
        roomId: row.roomId,
        category: DeviceCategory.fromId(row.category),
        brand: row.brand,
        model: row.model,
        iconKey: row.iconKey,
        isFavorite: row.isFavorite,
        gridColumns: clampGridColumns(row.gridColumns),
        keySpacing: clampKeySpacing(row.keySpacing),
        popupEntries: _parsePopupEntries(row.popupEntriesJson),
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        // Papierkorb: `null` bei aktiven Fernbedienungen (auch für
        // Zeilen, die vor der Migration ohne `deleted_at` angelegt wurden).
        deletedAt: row.deletedAt,
      );

  /// Popup-Einträge aus der JSON-Spalte lesen (tolerant: kaputtes
  /// JSON oder fehlende Spalte → leere Liste).
  static List<PopupEntry> _parsePopupEntries(String? json) {
    if (json == null || json.isEmpty) return const <PopupEntry>[];
    try {
      return popupEntriesFromJsonList(jsonDecode(json));
    } catch (_) {
      return const <PopupEntry>[];
    }
  }

  /// Popup-Einträge für die Spalte codieren (leer → null).
  static String? _encodePopupEntries(List<PopupEntry> entries) =>
      entries.isEmpty
          ? null
          : jsonEncode(<Map<String, dynamic>>[
              for (final entry in entries) entry.toJson(),
            ]);

  static IrKey mapKeyRow(IrKeyRow row) => IrKey(
        id: row.id,
        remoteId: row.remoteId,
        label: row.label,
        iconKey: row.iconKey,
        position: row.position,
        gridRow: row.gridRow < 0 ? 0 : row.gridRow,
        gridColumn: row.gridColumn < 0 ? 0 : row.gridColumn,
        colSpan: row.colSpan < 1 ? 1 : row.colSpan,
        rowSpan: row.rowSpan < 1 ? 1 : row.rowSpan,
        colorValue: row.colorValue,
        // Unbekannte Form-Kennungen fallen auf 'rounded' zurück.
        buttonShape: IrButtonShape.normalize(row.buttonShape),
        freeX: _sanitizeFreePosition(row.freeX),
        freeY: _sanitizeFreePosition(row.freeY),
        freeW: _sanitizeFreeSize(row.freeW),
        freeH: _sanitizeFreeSize(row.freeH),
        showLabel: row.showLabel,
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

  // Alle normalen Lese-Queries filtern gelöschte (Papierkorb-)Zeilen
  // aus (`deletedAt IS NULL`); der Papierkorb selbst wird ausschließlich
  // über [getTrashedRemotesWithKeys] gelesen.
  Stream<List<RemoteDevice>> watchRemotes() => (_db.select(_db.remotes)
        ..where((t) => t.deletedAt.isNull()))
      .watch()
      .map((rows) => rows.map(mapRemoteRow).toList());

  Stream<List<RemoteDevice>> watchRemotesInRoom(String roomId) =>
      (_db.select(_db.remotes)
            ..where((t) => t.roomId.equals(roomId) & t.deletedAt.isNull()))
          .watch()
          .map((rows) => rows.map(mapRemoteRow).toList());

  Stream<List<RemoteDevice>> watchFavorites() =>
      (_db.select(_db.remotes)
            ..where((t) => t.isFavorite.equals(true) & t.deletedAt.isNull()))
          .watch()
          .map((rows) => rows.map(mapRemoteRow).toList());

  Future<List<RemoteDevice>> getRemotes() async =>
      (await (_db.select(_db.remotes)..where((t) => t.deletedAt.isNull())).get())
          .map(mapRemoteRow)
          .toList();

  Stream<RemoteDevice?> watchRemote(String id) =>
      (_db.select(_db.remotes)
            ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
          .watchSingleOrNull()
          .map((row) => row == null ? null : mapRemoteRow(row));

  Future<RemoteDevice?> getRemote(String id) async {
    final row = await (_db.select(_db.remotes)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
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
  /// Im Papierkorb liegende Fernbedienungen liefern `null`.
  Stream<RemoteWithKeys?> watchRemoteWithKeys(String id) {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.id.equals(id) & _db.remotes.deletedAt.isNull())
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.irKeys.gridRow),
        OrderingTerm.asc(_db.irKeys.gridColumn),
        OrderingTerm.asc(_db.irKeys.position),
      ]);
    return query.watch().map(_rowsToRemoteWithKeys);
  }

  /// Liefert eine Fernbedienung samt Tasten; im Papierkorb → `null`.
  Future<RemoteWithKeys?> getRemoteWithKeys(String id) async {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.id.equals(id) & _db.remotes.deletedAt.isNull())
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.irKeys.gridRow),
        OrderingTerm.asc(_db.irKeys.gridColumn),
        OrderingTerm.asc(_db.irKeys.position),
      ]);
    return _rowsToRemoteWithKeys(await query.get());
  }

  /// Liefert alle aktiven Fernbedienungen samt Tasten (für Export und
  /// Sicherung; Papierkorb-Zeilen sind ausgeschlossen).
  Future<List<RemoteWithKeys>> getAllRemotesWithKeys() async {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.deletedAt.isNull())
      ..orderBy(<OrderingTerm>[
        OrderingTerm.asc(_db.remotes.createdAt),
        OrderingTerm.asc(_db.irKeys.gridRow),
        OrderingTerm.asc(_db.irKeys.gridColumn),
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

  /// Liefert alle im Papierkorb liegenden Fernbedienungen samt Tasten,
  /// neueste (zuletzt gelöschte) zuerst.
  Future<List<RemoteWithKeys>> getTrashedRemotesWithKeys() async {
    final query = _db.select(_db.remotes).join(<Join<HasResultSet, dynamic>>[
      leftOuterJoin(_db.irKeys, _db.irKeys.remoteId.equalsExp(_db.remotes.id)),
    ])
      ..where(_db.remotes.deletedAt.isNotNull())
      ..orderBy(<OrderingTerm>[
        OrderingTerm.desc(_db.remotes.deletedAt),
        OrderingTerm.asc(_db.irKeys.gridRow),
        OrderingTerm.asc(_db.irKeys.gridColumn),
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
    int gridColumns = 4,
    double keySpacing = RemoteDevice.defaultKeySpacing,
    List<PopupEntry> popupEntries = const <PopupEntry>[],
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
      gridColumns: clampGridColumns(gridColumns),
      keySpacing: clampKeySpacing(keySpacing),
      popupEntries: popupEntries,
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
            gridColumns: Value(device.gridColumns),
            keySpacing: Value(device.keySpacing),
            popupEntriesJson: Value(_encodePopupEntries(device.popupEntries)),
            createdAt: now,
            updatedAt: now,
            // Neue Fernbedienungen starten aktiv (nicht im Papierkorb).
            deletedAt: const Value(null),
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
        gridColumns: Value(clampGridColumns(device.gridColumns)),
        keySpacing: Value(clampKeySpacing(device.keySpacing)),
        popupEntriesJson: Value(_encodePopupEntries(device.popupEntries)),
        updatedAt: Value(DateTime.now()),
        // Papierkorb-Status aus dem Modell übernehmen, damit ein
        // Bearbeiten den Soft-Delete nicht versehentlich aufhebt/setzt.
        deletedAt: Value(device.deletedAt),
      ),
    );
  }

  /// Stellt die Anzahl der Raster-Spalten einer Fernbedienung ein
  /// (wird auf 2–12 begrenzt, siehe [maxGridColumns]). Bestehende
  /// Tastenlayouts bleiben unverändert.
  Future<void> setRemoteGridColumns(String remoteId, int columns) async {
    final clamped = clampGridColumns(columns);
    await (_db.update(_db.remotes)..where((t) => t.id.equals(remoteId))).write(
      RemotesCompanion(
        gridColumns: Value(clamped),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Stellt den Kachel-Abstand (zwischen den Tasten und als Außenrand)
  /// einer Fernbedienung ein. Der Wert wird auf 0–24 dp begrenzt
  /// (siehe [maxKeySpacing]); nicht endliche Werte fallen auf den
  /// Standard (10 dp) zurück. Die Fernbedienung wird dabei berührt
  /// (`updatedAt` wie in [setRemoteGridColumns]).
  Future<void> setRemoteKeySpacing(String remoteId, double spacing) async {
    final clamped = clampKeySpacing(spacing);
    await (_db.update(_db.remotes)..where((t) => t.id.equals(remoteId))).write(
      RemotesCompanion(
        keySpacing: Value(clamped),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Ersetzt die Popup-Tasten einer Fernbedienung (frei
  /// belegbares Popup, siehe `popup_code.dart`). Eine leere
  /// Liste entfernt das Popup (der schwebende Button in der
  /// Remote-Ansicht verschwindet dann).
  Future<void> setPopupEntries(
    String remoteId,
    List<PopupEntry> entries,
  ) async {
    await (_db.update(_db.remotes)..where((t) => t.id.equals(remoteId))).write(
      RemotesCompanion(
        popupEntriesJson: Value(_encodePopupEntries(entries)),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Löscht eine Fernbedienung endgültig samt ihrer Tasten
  /// (Fremdschlüssel-Kaskade auf `ir_keys`, wie bisher).
  Future<void> deleteRemote(String id) async {
    await (_db.delete(_db.remotes)..where((t) => t.id.equals(id))).go();
  }

  /// Verschiebt eine Fernbedienung in den Papierkorb (Soft-Delete):
  /// `deletedAt` = jetzt, die Zeile und ihre Tasten bleiben erhalten.
  Future<void> softDeleteRemote(String id) async {
    final now = DateTime.now();
    await (_db.update(_db.remotes)..where((t) => t.id.equals(id))).write(
      RemotesCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Stellt eine im Papierkorb liegende Fernbedienung wieder her:
  /// `deletedAt` = null.
  Future<void> restoreRemote(String id) async {
    final now = DateTime.now();
    await (_db.update(_db.remotes)..where((t) => t.id.equals(id))).write(
      RemotesCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(now),
      ),
    );
  }

  /// Leert den Papierkorb: Löscht alle gelöschten Fernbedienungen hart
  /// (Fremdschlüssel-Kaskade auf `ir_keys`, wie bei [deleteRemote]).
  Future<void> emptyTrash() async {
    await _db.transaction(() async {
      await (_db.delete(_db.remotes)
            ..where((t) => t.deletedAt.isNotNull()))
          .go();
    });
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
        (t) => OrderingTerm.asc(t.gridRow),
        (t) => OrderingTerm.asc(t.gridColumn),
        (t) => OrderingTerm.asc(t.position),
      ]);
    return query.watch().map((rows) => rows.map(mapKeyRow).toList());
  }

  Future<List<IrKey>> getKeys(String remoteId) async {
    final query = _db.select(_db.irKeys)
      ..where((t) => t.remoteId.equals(remoteId))
      ..orderBy(<OrderClauseGenerator<$IrKeysTable>>[
        (t) => OrderingTerm.asc(t.gridRow),
        (t) => OrderingTerm.asc(t.gridColumn),
        (t) => OrderingTerm.asc(t.position),
      ]);
    final rows = await query.get();
    return rows.map(mapKeyRow).toList();
  }

  static int _sanitizeNonNegative(int value) => value < 0 ? 0 : value;

  static int _sanitizeSpan(int value) => value < 1 ? 1 : value;

  /// Freiform-Werte rasten auf ganze Punkte ein: 1 Punkt = 0,25
  /// Raster-Einheiten (Viertelraster). Es werden nur exakte
  /// Punkt-Werte gespeichert (z. B. 1,0 statt 0,97), damit Anzeige
  /// (Punkte) und tatsächliche Größe immer übereinstimmen und
  /// z. B. 4×4 Punkte eine Zelle exakt ausfüllen.
  static double _snapToPoint(double value) => (value * 4).round() / 4;

  /// Freiform-Position bereinigen: ungültig (NaN/∞) → `null` (Raster gilt),
  /// negativ → 0, sonst auf den nächsten Punkt einrasten.
  static double? _sanitizeFreePosition(double? value) {
    if (value == null || !value.isFinite) return null;
    if (value < 0) return 0;
    return _snapToPoint(value);
  }

  /// Freiform-Größe bereinigen: ungültig oder ≤ 0 → `null`
  /// (aus `colSpan`/`rowSpan` ableiten), sonst auf den nächsten
  /// Punkt einrasten (mindestens 1 Punkt = 0,25).
  static double? _sanitizeFreeSize(double? value) {
    if (value == null || !value.isFinite || value <= 0) return null;
    final snapped = _snapToPoint(value);
    return snapped < 0.25 ? 0.25 : snapped;
  }

  IrKeysCompanion _keyCompanion(IrKey key, {required int position}) =>
      IrKeysCompanion.insert(
        id: key.id,
        remoteId: key.remoteId,
        label: validateKeyLabel(key.label),
        iconKey: Value(_clean(key.iconKey)),
        position: position,
        gridRow: Value(_sanitizeNonNegative(key.gridRow)),
        gridColumn: Value(_sanitizeNonNegative(key.gridColumn)),
        colSpan: Value(_sanitizeSpan(key.colSpan)),
        rowSpan: Value(_sanitizeSpan(key.rowSpan)),
        colorValue: Value(key.colorValue),
        buttonShape: Value(IrButtonShape.normalize(key.buttonShape)),
        freeX: Value(_sanitizeFreePosition(key.freeX)),
        freeY: Value(_sanitizeFreePosition(key.freeY)),
        freeW: Value(_sanitizeFreeSize(key.freeW)),
        freeH: Value(_sanitizeFreeSize(key.freeH)),
        showLabel: Value(key.showLabel),
        codeJson: jsonEncode(key.code.toJson()),
        createdAt: key.createdAt,
      );

  /// Fügt eine Taste hinzu.
  ///
  /// Ohne explizite Layout-Angaben landet die neue Taste in der
  /// ersten freien Zelle in Leserichtung (Zeile für Zeile von links,
  /// siehe [_findFirstFreePlacement]) – nicht in einer neuen Zeile
  /// ganz unten; die fortlaufende `position` bleibt als
  /// Sortier-Fallback erhalten.
  /// Die optionalen Layout-Parameter erlauben das sofortige Anlegen mit
  /// Position, Größe, Farbe und Form ([buttonShape], Kennung aus
  /// `IrButtonShape`, Standard `'rounded'`). Neue Tasten starten ohne
  /// Freiform-Layout (`freeX`/`freeY`/`freeW`/`freeH` = `null`);
  /// [showLabel] ist optional (Standard `true`).
  Future<IrKey> addKey({
    required String remoteId,
    required String label,
    String? iconKey,
    required IrCode code,
    int? gridRow,
    int? gridColumn,
    int? colSpan,
    int? rowSpan,
    int? colorValue,
    String buttonShape = 'rounded',
    bool showLabel = true,
  }) async {
    final trimmed = validateKeyLabel(label);
    return _db.transaction(() async {
      final existing = await getKeys(remoteId);
      final position = existing.isEmpty
          ? 0
          : existing.map((key) => key.position).reduce((a, b) => a > b ? a : b) + 1;
      final remoteRow = await (_db.select(
        _db.remotes,
      )..where((t) => t.id.equals(remoteId))).getSingleOrNull();
      final columns = clampGridColumns(remoteRow?.gridColumns ?? 4);
      final spanCols = _sanitizeSpan(colSpan ?? 1).clamp(1, columns);
      final spanRows = _sanitizeSpan(rowSpan ?? 1);
      final (int placedRow, int placedCol) =
          (gridRow != null && gridColumn != null)
          ? (
              _sanitizeNonNegative(gridRow),
              _sanitizeNonNegative(
                gridColumn,
              ).clamp(0, columns - spanCols),
            )
          : _findFirstFreePlacement(existing, columns, spanCols, spanRows);
      final key = IrKey(
        id: _uuid.v4(),
        remoteId: remoteId,
        label: trimmed,
        iconKey: _clean(iconKey),
        position: position,
        gridRow: placedRow,
        gridColumn: placedCol,
        colSpan: spanCols,
        rowSpan: spanRows,
        colorValue: colorValue,
        buttonShape: IrButtonShape.normalize(buttonShape),
        showLabel: showLabel,
        code: code,
        createdAt: DateTime.now(),
      );
      await _db.into(_db.irKeys).insert(_keyCompanion(key, position: position));
      await _touchRemote(remoteId);
      return key;
    });
  }

  /// Erste freie Zelle in Leserichtung (Zeile für Zeile, von links)
  /// für eine neue Taste der Größe [colSpan]×[rowSpan].
  ///
  /// Belegung aus den effektiven Rechtecken der vorhandenen Tasten
  /// (Freiform gilt mit seinen Bruchteilen, sonst das ganzzahlige
  /// Raster); bloßes Berühren an Kanten gilt nicht als Überlappung.
  /// Die Suche läuft bis zur ersten Zeile unterhalb aller
  /// vorhandenen Tasten – dort ist immer frei.
  static (int, int) _findFirstFreePlacement(
    List<IrKey> existing,
    int columns,
    int colSpan,
    int rowSpan,
  ) {
    final occupied = <({double x, double y, double w, double h})>[];
    var maxEndRow = 0.0;
    for (final key in existing) {
      final endY = key.effectiveY + key.effectiveH;
      if (endY > maxEndRow) maxEndRow = endY;
      occupied.add((
        x: key.effectiveX,
        y: key.effectiveY,
        w: key.effectiveW,
        h: key.effectiveH,
      ));
    }
    bool overlaps(int col, int row) {
      final left = col.toDouble();
      final top = row.toDouble();
      final right = left + colSpan;
      final bottom = top + rowSpan;
      for (final o in occupied) {
        if (left < o.x + o.w && o.x < right && top < o.y + o.h && o.y < bottom) {
          return true;
        }
      }
      return false;
    }

    final lastRow = maxEndRow.ceil();
    for (var row = 0; row <= lastRow; row++) {
      for (var col = 0; col <= columns - colSpan; col++) {
        if (!overlaps(col, row)) return (row, col);
      }
    }
    return (lastRow + 1, 0);
  }

  /// Speichert eine geänderte Taste inklusive Layout (ganzzahlig und
  /// Freiform), Farbe, Form und Bezeichnungssichtbarkeit.
  Future<void> updateKey(IrKey key) async {
    await _db.transaction(() async {
      await (_db.update(_db.irKeys)..where((t) => t.id.equals(key.id))).write(
        IrKeysCompanion(
          label: Value(validateKeyLabel(key.label)),
          iconKey: Value(_clean(key.iconKey)),
          position: Value(key.position),
          gridRow: Value(_sanitizeNonNegative(key.gridRow)),
          gridColumn: Value(_sanitizeNonNegative(key.gridColumn)),
          colSpan: Value(_sanitizeSpan(key.colSpan)),
          rowSpan: Value(_sanitizeSpan(key.rowSpan)),
          colorValue: Value(key.colorValue),
          buttonShape: Value(IrButtonShape.normalize(key.buttonShape)),
          freeX: Value(_sanitizeFreePosition(key.freeX)),
          freeY: Value(_sanitizeFreePosition(key.freeY)),
          freeW: Value(_sanitizeFreeSize(key.freeW)),
          freeH: Value(_sanitizeFreeSize(key.freeH)),
          showLabel: Value(key.showLabel),
          codeJson: Value(jsonEncode(key.code.toJson())),
        ),
      );
      await _touchRemote(key.remoteId);
    });
  }

  /// Speichert nur das Layout einer Taste (Position und Größe im Raster).
  ///
  /// Setzt dabei die Freiform-Felder (`freeX`/`freeY`/`freeW`/`freeH`)
  /// auf `null` zurück, sodass anschließend wieder das ganzzahlige
  /// Raster maßgeblich ist.
  ///
  /// Die Spannen müssen mindestens 1 sein. `colSpan` wird auf die
  /// Spaltenzahl der Fernbedienung begrenzt, soweit sie sich ermitteln
  /// lässt (und auf die bis zum rechten Rasterrand verbleibenden Zellen).
  Future<void> updateKeyLayout(
    String keyId, {
    required int gridRow,
    required int gridColumn,
    int colSpan = 1,
    int rowSpan = 1,
  }) async {
    if (gridRow < 0) {
      throw ArgumentError('Die Zeile der Taste darf nicht negativ sein.');
    }
    if (gridColumn < 0) {
      throw ArgumentError('Die Spalte der Taste darf nicht negativ sein.');
    }
    if (colSpan < 1) {
      throw ArgumentError('Die Breite der Taste muss mindestens 1 betragen.');
    }
    if (rowSpan < 1) {
      throw ArgumentError('Die Höhe der Taste muss mindestens 1 betragen.');
    }
    await _db.transaction(() async {
      final row = await (_db.select(_db.irKeys)..where((t) => t.id.equals(keyId)))
          .getSingleOrNull();
      if (row == null) return;
      var effectiveColSpan = colSpan;
      final remote = await getRemote(row.remoteId);
      if (remote != null) {
        final columns = clampGridColumns(remote.gridColumns);
        effectiveColSpan = effectiveColSpan.clamp(1, columns);
        if (gridColumn < columns) {
          effectiveColSpan =
              effectiveColSpan.clamp(1, columns - gridColumn);
        }
      }
      await (_db.update(_db.irKeys)..where((t) => t.id.equals(keyId))).write(
        IrKeysCompanion(
          gridRow: Value(gridRow),
          gridColumn: Value(gridColumn),
          colSpan: Value(effectiveColSpan),
          rowSpan: Value(rowSpan),
          // Raster-Modus ist wieder maßgeblich: Freiform zurücksetzen.
          freeX: const Value(null),
          freeY: const Value(null),
          freeW: const Value(null),
          freeH: const Value(null),
        ),
      );
      await _touchRemote(row.remoteId);
    });
  }

  /// Speichert nur das Freiform-Layout einer Taste (Position und Größe
  /// in Raster-Einheiten, z. B. `freeX` 1.5 = anderthalb Spalten von
  /// links). `null`-Werte sind erlaubt und bedeuten: Position/Größe aus
  /// dem ganzzahligen Raster (`gridRow`/`gridColumn`/`colSpan`/`rowSpan`)
  /// ableiten; alle `null` = zurück zum reinen Raster-Modus.
  ///
  /// Wirft [ArgumentError] (deutsche Meldung), wenn ein gesetzter
  /// Wert ungültig ist: `freeX`/`freeY` müssen endlich und ≥ 0 sein,
  /// `freeW`/`freeH` endlich und > 0.
  Future<void> updateKeyFreeformLayout(
    String keyId, {
    required double? freeX,
    required double? freeY,
    double? freeW,
    double? freeH,
  }) async {
    if (freeX != null && (!freeX.isFinite || freeX < 0)) {
      throw ArgumentError(
        'Die horizontale Position (freeX) der Taste darf nicht negativ sein.',
      );
    }
    if (freeY != null && (!freeY.isFinite || freeY < 0)) {
      throw ArgumentError(
        'Die vertikale Position (freeY) der Taste darf nicht negativ sein.',
      );
    }
    if (freeW != null && (!freeW.isFinite || freeW <= 0)) {
      throw ArgumentError(
        'Die Breite (freeW) der Taste muss größer als 0 sein.',
      );
    }
    if (freeH != null && (!freeH.isFinite || freeH <= 0)) {
      throw ArgumentError(
        'Die Höhe (freeH) der Taste muss größer als 0 sein.',
      );
    }
    await _db.transaction(() async {
      final row = await (_db.select(_db.irKeys)..where((t) => t.id.equals(keyId)))
          .getSingleOrNull();
      if (row == null) return;
      await (_db.update(_db.irKeys)..where((t) => t.id.equals(keyId))).write(
        IrKeysCompanion(
          freeX: Value(_sanitizeFreePosition(freeX)),
          freeY: Value(_sanitizeFreePosition(freeY)),
          freeW: Value(_sanitizeFreeSize(freeW)),
          freeH: Value(_sanitizeFreeSize(freeH)),
        ),
      );
      await _touchRemote(row.remoteId);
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
  ///
  /// Neben der fortlaufenden `position` wird das Rasterlayout sequenziell
  /// neu befüllt: Taste an Index `i` landet in Zeile `i ~/ gridColumns`
  /// und Spalte `i % gridColumns` der Fernbedienung (Spannen werden auf
  /// 1×1 zurückgesetzt, damit sich die Zellen nicht überlappen).
  Future<void> reorderKeys(String remoteId, List<String> orderedIds) async {
    await _db.transaction(() async {
      final existing = await getKeys(remoteId);
      final remote = await getRemote(remoteId);
      final columns = clampGridColumns(remote?.gridColumns ?? 4);
      final byId = <String, IrKey>{for (final key in existing) key.id: key};
      final ordered = <IrKey>[];
      for (final id in orderedIds) {
        final key = byId.remove(id);
        if (key != null) ordered.add(key);
      }
      // Nicht genannte Tasten bleiben in ihrer bisherigen Reihenfolge hinten.
      ordered.addAll(existing.where((key) => byId.containsKey(key.id)));
      for (var i = 0; i < ordered.length; i++) {
        final gridRow = i ~/ columns;
        final gridColumn = i % columns;
        final key = ordered[i];
        if (key.position == i &&
            key.gridRow == gridRow &&
            key.gridColumn == gridColumn &&
            key.colSpan == 1 &&
            key.rowSpan == 1) {
          continue;
        }
        await (_db.update(_db.irKeys)..where((t) => t.id.equals(key.id)))
            .write(
          IrKeysCompanion(
            position: Value(i),
            gridRow: Value(gridRow),
            gridColumn: Value(gridColumn),
            colSpan: const Value(1),
            rowSpan: const Value(1),
          ),
        );
      }
      await _touchRemote(remoteId);
    });
  }

  // ---------------------------------------------------------------------
  // Import / Wiederherstellung
  // ---------------------------------------------------------------------

  /// Fügt eine vollständige Fernbedienung ein oder ersetzt sie, falls die ID
  /// bereits existiert. Räume werden dabei nicht verändert; eine unbekannte
  /// Raumzuordnung wird entfernt (`roomId = null`). Eine im Papierkorb
  /// liegende Fernbedienung mit gleicher ID wird dabei zurück ins Leben
  /// geholt (`deletedAt` wird explizit auf `null` gesetzt).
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
              gridColumns: Value(clampGridColumns(device.gridColumns)),
              keySpacing: Value(clampKeySpacing(device.keySpacing)),
              popupEntriesJson: Value(
                _encodePopupEntries(device.popupEntries),
              ),
              createdAt: device.createdAt,
              updatedAt: device.updatedAt,
              // Import holt eine im Papierkorb liegende Remote mit
              // gleicher ID zurück ins Leben.
              deletedAt: const Value(null),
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
                gridRow:
                    Value(_sanitizeNonNegative(key.gridRow)),
                gridColumn:
                    Value(_sanitizeNonNegative(key.gridColumn)),
                colSpan: Value(_sanitizeSpan(key.colSpan)),
                rowSpan: Value(_sanitizeSpan(key.rowSpan)),
                colorValue: Value(key.colorValue),
                buttonShape:
                    Value(IrButtonShape.normalize(key.buttonShape)),
                freeX: Value(_sanitizeFreePosition(key.freeX)),
                freeY: Value(_sanitizeFreePosition(key.freeY)),
                freeW: Value(_sanitizeFreeSize(key.freeW)),
                freeH: Value(_sanitizeFreeSize(key.freeH)),
                showLabel: Value(key.showLabel),
                codeJson: jsonEncode(key.code.toJson()),
                createdAt: key.createdAt,
              ),
            );
      }
    });
  }
}
