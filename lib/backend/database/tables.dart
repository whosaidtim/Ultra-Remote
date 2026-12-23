import 'package:drift/drift.dart';

/// Drift-Tabellen der App-Datenbank.
///
/// Die erzeugten Zeilenklassen heißen `…Row`, damit sie nicht mit den
/// Domänenmodellen in `lib/backend/models/` kollidieren.

/// Räume auf dem Startbildschirm.
@DataClassName('RoomRow')
class Rooms extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  TextColumn get iconKey => text().withDefault(const Constant('other'))();
  IntColumn get colorValue => integer().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Fernbedienungen (optional einem Raum zugeordnet).
@DataClassName('RemoteRow')
class Remotes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get roomId =>
      text().nullable().references(Rooms, #id, onDelete: KeyAction.setNull)();
  TextColumn get category => text().withDefault(const Constant('other'))();
  TextColumn get brand => text().nullable()();
  TextColumn get model => text().nullable()();
  TextColumn get iconKey => text().withDefault(const Constant('remote'))();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  /// Anzahl der Spalten im Tastenraster des WYSIWYG-Editors.
  IntColumn get gridColumns => integer().withDefault(const Constant(4))();

  /// Abstand zwischen den Tasten (Kacheln) in dp (0–24, Standard 10).
  RealColumn get keySpacing => real().withDefault(const Constant(10.0))();

  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  /// Papierkorb-Zeitpunkt (Soft-Delete); `null` = aktiv.
  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// Popup-Tasten dieser Fernbedienung als JSON-Liste
  /// (`PopupEntry`-Objekte, siehe `popup_code.dart`); `null`/fehlt =
  /// kein Popup. Die Einträge erscheinen nicht im Tastenraster,
  /// sondern nur im Popup (Ziffernblock oder freie Belegung).
  TextColumn get popupEntriesJson => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Einzelne Tasten einer Fernbedienung inklusive IR-Signal (JSON).
@DataClassName('IrKeyRow')
class IrKeys extends Table {
  TextColumn get id => text()();
  TextColumn get remoteId =>
      text().references(Remotes, #id, onDelete: KeyAction.cascade)();
  TextColumn get label => text().withLength(min: 1, max: 80)();
  TextColumn get iconKey => text().nullable()();
  IntColumn get position => integer()();

  // Layout des WYSIWYG-Editors: Rasterposition und -größe
  // sowie eine optionale eigene Farbe (ARGB) je Taste.
  IntColumn get gridRow => integer().withDefault(const Constant(0))();
  IntColumn get gridColumn => integer().withDefault(const Constant(0))();
  IntColumn get colSpan => integer().withDefault(const Constant(1))();
  IntColumn get rowSpan => integer().withDefault(const Constant(1))();
  IntColumn get colorValue => integer().nullable()();

  // Form der Taste: Kennung aus `IrButtonShape`
  // (z. B. 'rounded', 'rect', 'pill', 'circle', 'semi', 'triangle',
  // 'tri_up'/'tri_down'/'tri_left'/'tri_right', 'diamond', 'wedge');
  // Standard ist 'rounded'.
  TextColumn get buttonShape =>
      text().withDefault(const Constant('rounded'))();

  // Freiform-Platzierung: Position/Größe in Raster-Einheiten
  // (z. B. 1.5 Spalten von links, 1.25 Spalten breit); NULL = ganzzahliges
  // Raster aus gridRow/gridColumn/colSpan/rowSpan gilt.
  RealColumn get freeX => real().nullable()();
  RealColumn get freeY => real().nullable()();
  RealColumn get freeW => real().nullable()();
  RealColumn get freeH => real().nullable()();

  // Bezeichnung ein-/ausblendbar je Taste (Standard sichtbar).
  BoolColumn get showLabel => boolean().withDefault(const Constant(true))();

  TextColumn get codeJson => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Makros (mehrere IR-Befehle nacheinander).
@DataClassName('MacroRow')
class Macros extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 120)();
  TextColumn get iconKey => text().withDefault(const Constant('movie'))();
  TextColumn get description => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Schritte eines Makros (Befehl + Pause danach).
@DataClassName('MacroStepRow')
class MacroSteps extends Table {
  TextColumn get id => text()();
  TextColumn get macroId =>
      text().references(Macros, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get label => text().withLength(min: 1, max: 120)();
  TextColumn get codeJson => text()();
  IntColumn get delayMsAfter => integer().withDefault(const Constant(500))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Sortier-Einstellungen pro Kategorie (Startbildschirm, Räume).
@DataClassName('SortSettingRow')
class SortSettings extends Table {
  TextColumn get scopeKey => text()();
  TextColumn get sortMode => text().withDefault(const Constant('az'))();
  TextColumn get customOrderJson => text().withDefault(const Constant('[]'))();

  @override
  Set<Column<Object>> get primaryKey => {scopeKey};
}
