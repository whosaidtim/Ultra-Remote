import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../backend/models/gradient_spec.dart';
import '../../backend/models/ir_key.dart';
import '../../backend/util/button_naming.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'ir_button_tile.dart';

/// Kleinste Spaltenzahl des Tastenrasters (siehe auch
/// `RemoteRepository.clampGridColumns` im Backend, das denselben
/// Bereich 2–12 erzwingt).
const int kMinKeyGridColumns = 2;

/// Größte Spaltenzahl des Tastenrasters.
///
/// Die Spaltenzahl (2–12) legt die Zellengröße des Hintergrundrasters
/// fest; eine Zelle ist zugleich eine Raster-Einheit der Freiform-
/// Koordinaten (`freeX`/`freeY`/`freeW`/`freeH` einer Taste, siehe
/// [KeyFreeformRect]). Tasten, die noch keine Freiform-Koordinaten
/// haben (`freeX == null`), leben im ganzzahligen Raster
/// (`gridRow`/`gridColumn`/`colSpan`/`rowSpan`) und werden unter sich
/// nach der Home-Screen-Verdrängungsregel ([resolveKeyLayout]/
/// [normalizeKeyPlacements]) überlappungsfrei angeordnet. Sobald eine
/// solche Taste frei gezogen oder per Pinch in der Größe verändert
/// wird, wandelt der Editor sie in eine Freiform-Taste um und
/// speichert ihre Lage in Raster-Einheiten (auf ganze Punkte
/// gerundet) – verschiebbar in jedem Pixel, ohne Zell-Sprung. Das
/// feine Hintergrundraster (Minor-Linien alle Viertelzelle,
/// Major-Linien je Zelle, siehe `_EditorGridPainter`) bleibt reine
/// Orientierung für die freie Platzierung.
const int kMaxKeyGridColumns = 12;

/// Begrenzt eine Spaltenzahl auf den erlaubten Bereich (2–12).
int clampKeyGridColumns(int gridColumns) =>
    gridColumns.clamp(kMinKeyGridColumns, kMaxKeyGridColumns).toInt();

/// Position und Größe einer Taste im Raster einer Fernbedienung.
///
/// [row]/[column] sind 0-basierte Rasterkoordinaten (Zeile/Spalte der
/// linken oberen Ecke), [colSpan]/[rowSpan] die Ausdehnung in Zellen.
/// `rowSpan` wird auf 1–3 und [colSpan] auf die Spaltenzahl begrenzt.
class KeyGridPlacement {
  final int row;
  final int column;
  final int colSpan;
  final int rowSpan;

  const KeyGridPlacement({
    required this.row,
    required this.column,
    this.colSpan = 1,
    this.rowSpan = 1,
  });

  int get endRow => row + rowSpan;
  int get endColumn => column + colSpan;

  /// Alle von dieser Platzierung belegten Rasterzellen (als `Offset` mit
  /// `dx` = Spalte, `dy` = Zeile).
  Iterable<Offset> get cells sync* {
    for (var r = row; r < endRow; r++) {
      for (var c = column; c < endColumn; c++) {
        yield Offset(c.toDouble(), r.toDouble());
      }
    }
  }

  bool intersects(KeyGridPlacement other) =>
      row < other.endRow &&
      other.row < endRow &&
      column < other.endColumn &&
      other.column < endColumn;

  KeyGridPlacement copyWith({
    int? row,
    int? column,
    int? colSpan,
    int? rowSpan,
  }) => KeyGridPlacement(
    row: row ?? this.row,
    column: column ?? this.column,
    colSpan: colSpan ?? this.colSpan,
    rowSpan: rowSpan ?? this.rowSpan,
  );

  @override
  bool operator ==(Object other) =>
      other is KeyGridPlacement &&
      other.row == row &&
      other.column == column &&
      other.colSpan == colSpan &&
      other.rowSpan == rowSpan;

  @override
  int get hashCode => Object.hash(row, column, colSpan, rowSpan);

  @override
  String toString() =>
      'KeyGridPlacement(row: $row, column: $column, colSpan: $colSpan, rowSpan: $rowSpan)';
}

/// Klemmt [placement] in ein Raster mit [gridColumns] Spalten:
/// Zeile ≥ 0, Spalte 0 bis `gridColumns - colSpan`, `colSpan` 1 bis
/// `gridColumns`, `rowSpan` 1 bis 3.
KeyGridPlacement clampKeyGridPlacement(
  KeyGridPlacement placement,
  int gridColumns,
) {
  final columns = clampKeyGridColumns(gridColumns);
  final colSpan = placement.colSpan.clamp(1, columns).toInt();
  final rowSpan = placement.rowSpan.clamp(1, 3).toInt();
  final column = placement.column.clamp(0, columns - colSpan).toInt();
  final row = math.max(0, placement.row);
  return KeyGridPlacement(
    row: row,
    column: column,
    colSpan: colSpan,
    rowSpan: rowSpan,
  );
}

/// Liefert die (geklampte) Rasterplatzierung einer Taste aus ihren
/// gespeicherten Rasterfeldern.
KeyGridPlacement placementForKey(IrKey key, int gridColumns) =>
    clampKeyGridPlacement(
      KeyGridPlacement(
        row: key.gridRow,
        column: key.gridColumn,
        colSpan: key.colSpan,
        rowSpan: key.rowSpan,
      ),
      gridColumns,
    );

/// Freie Lage und Größe einer Taste in Raster-Einheiten (eine Einheit
/// = eine Rasterzelle): [freeX]/[freeY] sind die linke obere Ecke,
/// [freeW]/[freeH] die Ausdehnung. Das ist die Editor-Spiegelung der
/// gleichnamigen Felder von `IrKey` (Backend-API: `freeX`/`freeY`/
/// `freeW`/`freeH`, `null` = Raster-Modus, Getter `hasFreeformLayout`
/// und `effectiveX`/`effectiveY`/`effectiveW`/`effectiveH`); der
/// Editor-Screen speichert ein solches Rechteck per
/// `RemoteRepository.updateKeyFreeformLayout`.
class KeyFreeformRect {
  final double freeX;
  final double freeY;
  final double freeW;
  final double freeH;

  const KeyFreeformRect({
    required this.freeX,
    required this.freeY,
    required this.freeW,
    required this.freeH,
  });

  double get endX => freeX + freeW;
  double get endY => freeY + freeH;

  KeyFreeformRect copyWith({
    double? freeX,
    double? freeY,
    double? freeW,
    double? freeH,
  }) => KeyFreeformRect(
    freeX: freeX ?? this.freeX,
    freeY: freeY ?? this.freeY,
    freeW: freeW ?? this.freeW,
    freeH: freeH ?? this.freeH,
  );

  /// Näherungsvergleich (Standard-Toleranz ein Hundertstel Rastereinheit,
  /// also die Speicher-Rundung) für Vorschau-/Gespeichert-Vergleiche.
  bool approxEquals(KeyFreeformRect other, [double epsilon = 0.011]) =>
      (freeX - other.freeX).abs() <= epsilon &&
      (freeY - other.freeY).abs() <= epsilon &&
      (freeW - other.freeW).abs() <= epsilon &&
      (freeH - other.freeH).abs() <= epsilon;

  @override
  bool operator ==(Object other) =>
      other is KeyFreeformRect &&
      other.freeX == freeX &&
      other.freeY == freeY &&
      other.freeW == freeW &&
      other.freeH == freeH;

  @override
  int get hashCode => Object.hash(freeX, freeY, freeW, freeH);

  @override
  String toString() =>
      'KeyFreeformRect(freeX: $freeX, freeY: $freeY, freeW: $freeW, freeH: $freeH)';
}

/// Rastet alle vier Werte eines Freiform-Rechtecks auf ganze Punkte
/// ein (1 Punkt = 0,25 Raster-Einheiten, Viertelraster) – so werden
/// Zug-/Pinch-Ergebnisse gespeichert: nur exakte Punkt-Werte, nie
/// krumme Werte wie 3,9 Punkte. Größen mindestens 1 Punkt (0,25),
/// Positionen mindestens 0. Die Drag-Live-Vorschau bleibt
/// kontinuierlich; die Pinch-Vorschau rastet sichtbar ein.
KeyFreeformRect roundKeyFreeformRect(KeyFreeformRect rect) {
  double snap(double value) => (value * 4).round() / 4;
  double snapPosition(double value) {
    final snapped = snap(value);
    return snapped < 0 ? 0 : snapped;
  }

  double snapSize(double value) {
    final snapped = snap(value);
    return snapped < 0.25 ? 0.25 : snapped;
  }

  return KeyFreeformRect(
    freeX: snapPosition(rect.freeX),
    freeY: snapPosition(rect.freeY),
    freeW: snapSize(rect.freeW),
    freeH: snapSize(rect.freeH),
  );
}

/// Fallback-Text für eine Taste ohne eigene Bezeichnung.
///
/// Regel (Export-Kompatibilität): Jede Taste hat immer einen nicht-leeren
/// Text (`label`) – der spätere Flipper-Export nutzt genau diesen Text.
/// Leert der Nutzer das Textfeld, wird hier aus dem Symbol-Schlüssel ein
/// deutscher Text abgeleitet (z. B. `power` → „Ein/Aus“ über
/// [IconCatalog]/[ButtonNaming]); ohne Symbol lautet der Fallback „Taste“.
String buttonFallbackLabel(String? iconKey) {
  if (iconKey != null && iconKey.isNotEmpty) {
    for (final option in <IconOption>[
      ...IconCatalog.keyIcons,
      ...IconCatalog.deviceIcons,
      ...IconCatalog.roomIcons,
      ...IconCatalog.macroIcons,
    ]) {
      if (option.key == iconKey) return option.label;
    }
    final named = ButtonNaming.describe(iconKey).label;
    if (named.trim().isNotEmpty) return named.trim();
  }
  return 'Taste';
}

bool _rectIsFree(
  int row,
  int column,
  int colSpan,
  int rowSpan,
  Set<Offset> occupied,
) {
  for (var r = row; r < row + rowSpan; r++) {
    for (var c = column; c < column + colSpan; c++) {
      if (occupied.contains(Offset(c.toDouble(), r.toDouble()))) return false;
    }
  }
  return true;
}

/// Sucht ab ([startRow], [startColumn]) in Leserichtung (Zeile für Zeile,
/// links nach rechts) die erste freie Zelle für ein Rechteck der Größe
/// [colSpan] × [rowSpan], das nirgends [occupied] berührt.
KeyGridPlacement findFreeKeyPlacement({
  required int startRow,
  required int startColumn,
  required int colSpan,
  required int rowSpan,
  required int gridColumns,
  required Set<Offset> occupied,
}) {
  final columns = clampKeyGridColumns(gridColumns);
  final spanCols = math.min(colSpan.clamp(1, columns).toInt(), columns);
  final spanRows = rowSpan.clamp(1, 3).toInt();
  final firstColumn = startColumn.clamp(0, columns - spanCols).toInt();
  var row = math.max(0, startRow);
  // Die Suche ist endlich: spätestens unterhalb aller belegten Zellen ist
  // alles frei. Die Obergrenze schützt nur vor Programmierfehlern.
  while (row < startRow + 10000) {
    final startCol = row == startRow ? firstColumn : 0;
    for (var col = startCol; col <= columns - spanCols; col++) {
      if (_rectIsFree(row, col, spanCols, spanRows, occupied)) {
        return KeyGridPlacement(
          row: row,
          column: col,
          colSpan: spanCols,
          rowSpan: spanRows,
        );
      }
    }
    row++;
  }
  return KeyGridPlacement(
    row: row,
    column: 0,
    colSpan: spanCols,
    rowSpan: spanRows,
  );
}

int _readingOrderCompare(
  int indexA,
  KeyGridPlacement a,
  IrKey keyA,
  int indexB,
  KeyGridPlacement b,
  IrKey keyB,
) {
  final byRow = a.row.compareTo(b.row);
  if (byRow != 0) return byRow;
  final byColumn = a.column.compareTo(b.column);
  if (byColumn != 0) return byColumn;
  final byPosition = keyA.position.compareTo(keyB.position);
  if (byPosition != 0) return byPosition;
  return indexA.compareTo(indexB);
}

/// Bringt [starting] (Standard: die gespeicherten Positionen der [keys])
/// in ein überlappungsfreies Raster: Tasten in Leserichtung behalten ihre
/// Zelle, solange sie frei ist; kollidierende Tasten weichen in die
/// nächste freie Zelle in Leserichtung aus. Das macht Legacy-Tasten ohne
/// Rasterkoordinaten (alle auf 0,0) und eine reduzierte Spaltenzahl
/// (Umbruch + geklampte Spans) ohne Datenverlust anzeigbar.
Map<String, KeyGridPlacement> normalizeKeyPlacements(
  List<IrKey> keys,
  int gridColumns, [
  Map<String, KeyGridPlacement>? starting,
]) {
  final columns = clampKeyGridColumns(gridColumns);
  final desired = <String, KeyGridPlacement>{
    for (final key in keys)
      key.id: clampKeyGridPlacement(
        starting?[key.id] ?? placementForKey(key, columns),
        columns,
      ),
  };
  final indexById = <String, int>{
    for (var i = 0; i < keys.length; i++) keys[i].id: i,
  };
  final ordered = List<IrKey>.of(keys)
    ..sort(
      (a, b) => _readingOrderCompare(
        indexById[a.id]!,
        desired[a.id]!,
        a,
        indexById[b.id]!,
        desired[b.id]!,
        b,
      ),
    );
  final occupied = <Offset>{};
  final placed = <String, KeyGridPlacement>{};
  for (final key in ordered) {
    var placement = desired[key.id]!;
    if (!_rectIsFree(
      placement.row,
      placement.column,
      placement.colSpan,
      placement.rowSpan,
      occupied,
    )) {
      placement = findFreeKeyPlacement(
        startRow: placement.row,
        startColumn: placement.column,
        colSpan: placement.colSpan,
        rowSpan: placement.rowSpan,
        gridColumns: columns,
        occupied: occupied,
      );
    }
    placed[key.id] = placement;
    occupied.addAll(placement.cells);
  }
  // Ergebnis in der ursprünglichen Tastenreihenfolge zurückgeben.
  return <String, KeyGridPlacement>{
    for (final key in keys) key.id: placed[key.id]!,
  };
}

/// Löst eine Platzierungsänderung nach der Home-Screen-Regel auf:
/// Die Taste [movedKeyId] belegt exakt [target] (geklampte Zelle/Spans).
/// Alle anderen Tasten, die dadurch überlappen würden, werden in
/// Leserichtung in die nächsten freien Zellen ab der Zielzelle
/// umverteilt; Tasten außerhalb des Zielbereichs bleiben unverändert.
/// Ergebnis: keine Überlappung, keine Kollision. Wird sowohl beim
/// Ziehen (Zielzelle ändern) als auch beim Resizen (Spans ändern)
/// verwendet.
Map<String, KeyGridPlacement> resolveKeyLayout({
  required List<IrKey> keys,
  required Map<String, KeyGridPlacement> placements,
  required String movedKeyId,
  required KeyGridPlacement target,
  required int gridColumns,
}) {
  final columns = clampKeyGridColumns(gridColumns);
  final base = normalizeKeyPlacements(keys, columns, placements);
  if (!base.containsKey(movedKeyId)) return base;
  final moved = clampKeyGridPlacement(target, columns);

  final indexById = <String, int>{
    for (var i = 0; i < keys.length; i++) keys[i].id: i,
  };
  final displaced =
      keys
          .where(
            (key) => key.id != movedKeyId && base[key.id]!.intersects(moved),
          )
          .toList()
        ..sort(
          (a, b) => _readingOrderCompare(
            indexById[a.id]!,
            base[a.id]!,
            a,
            indexById[b.id]!,
            base[b.id]!,
            b,
          ),
        );
  final displacedIds = displaced.map((key) => key.id).toSet();

  final occupied = <Offset>{
    for (final key in keys)
      if (key.id != movedKeyId && !displacedIds.contains(key.id))
        ...base[key.id]!.cells,
  };
  final result = <String, KeyGridPlacement>{...base, movedKeyId: moved};
  occupied.addAll(moved.cells);
  for (final key in displaced) {
    final original = base[key.id]!;
    final replacement = findFreeKeyPlacement(
      startRow: moved.row,
      startColumn: moved.column,
      colSpan: original.colSpan,
      rowSpan: original.rowSpan,
      gridColumns: columns,
      occupied: occupied,
    );
    result[key.id] = replacement;
    occupied.addAll(replacement.cells);
  }
  return <String, KeyGridPlacement>{
    for (final key in keys) key.id: result[key.id]!,
  };
}

/// Laufzeit-Vorschau eines Erscheinungsbilds (Text/Symbol/Farbe/Form)
/// für eine Taste, z. B. während der Eingabe im Bearbeitungs-Panel.
/// Sobald der gespeicherte Wert der Vorschau entspricht, wird sie
/// verworfen.
class KeyAppearanceOverride {
  final String label;
  final String? iconKey;
  final int? colorValue;

  /// Form-Kennung aus `IrButtonShape` (Standard `'rounded'`).
  final String buttonShape;

  /// Ob die Bezeichnung angezeigt wird (Backend-Feld `showLabel` der
  /// Taste, Standard `true`); `false` zeigt im Editor nur das Symbol
  /// (bzw. eine leere Taste). Der gespeicherte [label]-Text bleibt
  /// davon unberührt und ist weiterhin der Export-Fallback.
  final bool showLabel;

  const KeyAppearanceOverride({
    required this.label,
    required this.iconKey,
    required this.colorValue,
    this.buttonShape = 'rounded',
    this.showLabel = true,
  });
}

/// WYSIWYG-Raster-Vorschau einer Fernbedienung für den Editor.
///
/// Zeichnet jede Taste in einem Raster mit [gridColumns] Spalten:
/// Raster-Tasten an ihrer Zelle ([IrKey.gridRow]/[gridColumn]/
/// [colSpan]/[rowSpan]), Freiform-Tasten an ihren exakten
/// Freiform-Koordinaten ([IrKey.effectiveX]/[effectiveY]/[effectiveW]/
/// [effectiveH]). Interaktion:
/// - Tippen wählt eine Taste NUR aus ([onSelected], Highlight) –
///   das Bearbeitungs-Panel öffnet sich dadurch nicht. Dazu tippt
///   der Nutzer auf das Stift-Overlay der gewählten Taste
///   ([onEditRequested]); Tippen auf eine freie Zelle hebt die
///   Auswahl wieder auf.
/// - Langdruck-Ziehen verschiebt eine Taste FREI: Sie folgt dem
///   Zeiger kontinuierlich in Freiform-Koordinaten (kein Zell-Sprung;
///   das Feedback des Draggables und das Drop-Rechteck zeigen die
///   exakte Lage). Beim Loslassen werden `freeX`/`freeY` in
///   Raster-Einheiten auf ganze Punkte (Viertelraster) eingerastet über
///   [onFreeformLayoutChanged] gemeldet; eine Raster-Taste wird
///   dabei in eine Freiform-Taste umgewandelt (Start-Rechteck aus
///   ihrer Zelle). Freiform-Tasten nimmt die Verdrängungslogik nie
///   aus und verschiebt sie nicht; Raster-Tasten behalten unter sich
///   die Home-Screen-Verdrängung ([resolveKeyLayout]/
/// [normalizeKeyPlacements]) bei Normalisierung/Spaltenwechsel.
/// - Die Größe ändert sich per Zwei-Finger-Pinch ÜBERALL im Canvas
///   (Pointer-Tracking per `Listener` auf Canvas-Ebene, keine
///   Kachel-Geste und keine Resize-Griffe): Zwei Finger irgendwo im
///   Raster skalieren die gewählte Taste – horizontaler Zeiger-
///   Abstand → Breite, vertikaler → Höhe (Live-Vorschau in Freiform-
///   Koordinaten, Speichern beim Ende der Geste).
///
/// Geänderte Freiform-Rechtecke werden erst beim Loslassen über
/// [onFreeformLayoutChanged] gemeldet (nur Tasten, deren Rechteck
/// sich gegenüber den übergebenen [keys] geändert hat); die Vorschau
/// selbst arbeitet mit lokalem State und zeichnet pro Drag-Schritt
/// höchstens einmal neu. Zellen sind per [RepaintBoundary] isoliert.
/// [onLayoutChanged] bleibt als (derzeit nicht genutzte) Kompatibilitäts-
/// Schnittstelle für ganzzahlige Platzierungen erhalten.
class RemoteLayoutEditor extends StatefulWidget {
  final List<IrKey> keys;
  final int gridColumns;
  final String? selectedKeyId;
  final ValueChanged<String?> onSelected;

  /// Neue Platzierungen nach einem Drop oder Resize-Ende
  /// (Tasten-ID → Platzierung). Der Aufrufer speichert sie per
  /// `RemoteRepository.updateKeyLayout` je Taste.
  final void Function(Map<String, KeyGridPlacement> changedPlacements)
  onLayoutChanged;

  /// Anzeige-Überschreibungen für die Live-Vorschau (Panel-Entwürfe).
  final Map<String, KeyAppearanceOverride> appearanceOverrides;

  /// Explizite „Bearbeiten“-Einladung: wird aufgerufen, wenn der
  /// Nutzer auf das Stift-Overlay der gewählten Taste tippt. Tippen
  /// auf eine Taste selbst meldet nur [onSelected] (Auswahl ohne
  /// Panel). Fehlt der Rückruf, wird kein Stift-Overlay gezeigt.
  final ValueChanged<String>? onEditRequested;

  /// Neue Freiform-Rechtecke nach einem freien Drag oder Pinch-Ende
  /// (Tasten-ID → Rechteck, auf ganze Punkte (Viertelraster) eingerastet). Der
  /// Aufrufer speichert sie per
  /// `RemoteRepository.updateKeyFreeformLayout`. Fehlt der Rückruf,
  /// bleibt es bei der lokalen Vorschau (z. B. reine Anzeige).
  final void Function(Map<String, KeyFreeformRect> changedRects)?
  onFreeformLayoutChanged;

  /// Löscht eine komplett leere Raster-Zeile (Rückruf mit der
  /// Zeile in Raster-Einheiten): Der Aufrufer verschiebt alle
  /// Tasten darunter um eine Zeile nach oben. Fehlt der
  /// Rückruf, werden keine Lösch-Knöpfe an leeren Zeilen gezeigt.
  final ValueChanged<int>? onDeleteEmptyRow;

  /// Abstand zwischen den Kacheln in dp (0–24, Standard 10). Derselbe
  /// Wert gilt als Außenrand des Canvas an allen vier Seiten, damit
  /// die Tasten gleichmäßig mit Rand zum Canvas-Rand stehen und sich
  /// bei Werten über 0 nicht direkt berühren.
  final double keySpacing;

  const RemoteLayoutEditor({
    super.key,
    required this.keys,
    required this.gridColumns,
    this.keySpacing = 10,
    required this.selectedKeyId,
    required this.onSelected,
    required this.onLayoutChanged,
    this.appearanceOverrides = const <String, KeyAppearanceOverride>{},
    this.onEditRequested,
    this.onFreeformLayoutChanged,
    this.onDeleteEmptyRow,
  });

  @override
  State<RemoteLayoutEditor> createState() => _RemoteLayoutEditorState();
}

class _RemoteLayoutEditorState extends State<RemoteLayoutEditor> {
  /// Aktueller Kachel-Abstand (in dp, auf 0–24 geklemmt) – zugleich der
  /// Außenrand des Canvas an allen vier Seiten.
  double get _spacing => widget.keySpacing.clamp(0.0, 24.0).toDouble();

  /// Ob eine Taste als Sektor-Segment (`wedge*`) dargestellt wird –
  /// wirksame Form wie in [_tileVisual] (Live-Überschreibung schlägt
  /// den gespeicherten Wert). Nur Anzeige: Solche Kacheln bluten beim
  /// Rendern um je den halben Abstand aus (siehe `build`/`_buildTile`),
  /// damit benachbarte Segmente lückenlos aneinanderstoßen; alle
  /// Einheiten- und Drop-Berechnungen bleiben unverändert.
  bool _isWedgeKey(IrKey key) {
    final shape =
        widget.appearanceOverrides[key.id]?.buttonShape ?? key.buttonShape;
    return shape.startsWith('wedge');
  }

  /// Schlüssel des Canvas (`SizedBox` um den Stack), um die globale
  /// Pointer-Position beim Ziehen in Canvas-Koordinaten umzurechnen
  /// (siehe [_freeRectFromGlobal]).
  final GlobalKey _canvasKey = GlobalKey();

  /// Beim ersten Drag-Update festgehaltene Griffposition relativ zur
  /// linken oberen Ecke der gezogenen Taste (in Canvas-Koordinaten),
  /// damit aus der Pointer-Position die Ankerkante der Taste folgt.
  Offset? _dragGrabOffset;

  /// Optimistische Freiform-Rechtecke (Live-Pinch bzw. bis die
  /// gespeicherten Tasten nach einem Drag/Pinch nachziehen). Eine
  /// Raster-Taste mit Eintrag hier wird wie eine Freiform-Taste
  /// gezeichnet und aus der Raster-Normalisierung herausgenommen.
  final Map<String, KeyFreeformRect> _freeformOverrides =
      <String, KeyFreeformRect>{};

  String? _draggingId;

  /// Ganzzahlige Zelle unter dem Zeiger (nur Kandidaten-Hervorhebung
  /// der Zellen-`DragTarget`s und Fallback beim Loslassen).
  Offset? _dropCell;

  /// Start-Rechteck der gezogenen Taste (Breite/Höhe bleiben beim
  /// freien Ziehen erhalten) und dessen kontinuierlich folgende
  /// Vorschau (ohne Zell-Snapping) während des Drags.
  KeyFreeformRect? _dragBaseRect;
  KeyFreeformRect? _freeDragPreviewRect;

  double _cellWidth = 0;
  double _cellHeight = 0;

  /// Zwischengespeicherte Schatten-Maske (gemeinsame Außen-
  /// Silhouette aller Tasten, siehe `irButtonArrangementSilhouette`
  /// in `ir_button_tile.dart`) samt Signatur aus Rechtecken und
  /// Formen: Die Maske wird nur neu berechnet, wenn sich Layout
  /// oder Formen ändern – nicht bei jedem Drag-Vorschau-Frame
  /// (die Vorschau läuft über die getrennte Drag-Geometrie).
  String? _shadowMaskSignature;
  Path? _shadowMaskPath;
  Path? _shadowMaskHolesPath;

  /// Aktive Zeiger im Canvas (lokale Positionen, je `pointerId`) für den
  /// Zwei-Finger-Pinch über die GANZE Canvas-Fläche: Sobald eine Taste
  /// gewählt ist, skalieren die ersten beiden Zeiger deren Größe –
  /// egal, wo im Raster sie aufsetzen. Ein dritter Finger wird
  /// ignoriert (siehe [_canvasPinchPointerIds]).
  final Map<int, Offset> _activePointers = <int, Offset>{};

  /// `true` während eines aktiven Canvas-Pinch-Resizes (siehe
  /// [_beginCanvasPinch]); [_canvasPinchBaseRect] hält das Freiform-
  /// Rechteck vom Gestenstart fest, auf das die Skalierung angewendet
  /// wird, [_canvasPinchPointerIds] die beiden beteiligten Zeiger.
  bool _canvasPinchActive = false;
  String? _canvasPinchingId;
  KeyFreeformRect? _canvasPinchBaseRect;
  List<int> _canvasPinchPointerIds = const <int>[];
  double _canvasPinchStartDx = 0;
  double _canvasPinchStartDy = 0;

  /// Kleinste Größe beim Pinch-/Stepper-Resizen in Raster-Einheiten
  /// (Viertelraster) und größte Höhe (bisheriges Maximum der
  /// Pinch-Klemmung, entsprechend `rowSpan`-Grenze 3).
  static const double _pinchMinSize = 0.25;
  static const double _pinchMaxHeight = 3.0;

  int get _columns => clampKeyGridColumns(widget.gridColumns);

  /// Ganzzahlige Platzierungen NUR der Raster-Tasten (ohne Freiform-
  /// Tasten und ohne Tasten mit Freiform-Override): Sie werden unter
  /// sich wie bisher überlappungsfrei normalisiert. Freiform-Tasten
  /// sind frei platziert und werden von der Verdrängung nie verschoben.
  Map<String, KeyGridPlacement> _rasterPlacements() {
    final rasterKeys = widget.keys
        .where(
          (key) =>
              !key.hasFreeformLayout && !_freeformOverrides.containsKey(key.id),
        )
        .toList();
    return normalizeKeyPlacements(rasterKeys, _columns);
  }

  IrKey? _keyById(String? id) {
    if (id == null) return null;
    for (final key in widget.keys) {
      if (key.id == id) return key;
    }
    return null;
  }

  /// Gespeichertes (nicht optimistisches) Rechteck einer Taste:
  /// Freiform-Werte oder – bei Raster-Tasten – ihre normalisierte Zelle.
  KeyFreeformRect _savedRectFor(
    IrKey key,
    Map<String, KeyGridPlacement> rasterPlacements,
  ) {
    if (key.hasFreeformLayout) {
      return KeyFreeformRect(
        freeX: key.effectiveX,
        freeY: key.effectiveY,
        freeW: key.effectiveW,
        freeH: key.effectiveH,
      );
    }
    final placement =
        rasterPlacements[key.id] ?? placementForKey(key, _columns);
    return KeyFreeformRect(
      freeX: placement.column.toDouble(),
      freeY: placement.row.toDouble(),
      freeW: placement.colSpan.toDouble(),
      freeH: placement.rowSpan.toDouble(),
    );
  }

  /// Aktuell anzuzeigendes Rechteck: Live-Override schlägt gespeicherten
  /// Wert (Pinch-Vorschau bzw. eben abgelegte freie Lage).
  KeyFreeformRect _rectFor(
    IrKey key,
    Map<String, KeyGridPlacement> rasterPlacements,
  ) {
    return _freeformOverrides[key.id] ?? _savedRectFor(key, rasterPlacements);
  }

  /// Klemmt ein Live-Zielrechteck (Drag/Pinch) ins Raster: Breite
  /// 0,4 bis zur rechten Kante, Höhe 0,4 bis 3 Zeilen (wie die bisherige
  /// `rowSpan`-Grenze), Position ab (0, 0) und links/rechts im Raster.
  KeyFreeformRect _clampLiveRect(KeyFreeformRect rect) {
    final width = rect.freeW.clamp(0.4, _columns.toDouble()).toDouble();
    final height = rect.freeH.clamp(0.4, 3.0).toDouble();
    final x = rect.freeX
        .clamp(0.0, (_columns - width).clamp(0.0, _columns.toDouble()))
        .toDouble();
    final y = math.max(0.0, rect.freeY);
    return KeyFreeformRect(freeX: x, freeY: y, freeW: width, freeH: height);
  }

  /// Klemmt ein Pinch-Zielrechteck: Breite 0,25 bis zur Spaltenzahl,
  /// Höhe 0,25 bis zum bisherigen Pinch-Maximum (3 Zeilen), Anker ist
  /// die linke/obere Kante – die Lage wird nur ins Raster geschoben,
  /// damit die gewählte Taste nicht über den rechten Rand ragt.
  KeyFreeformRect _clampPinchRect(KeyFreeformRect rect) {
    final width = rect.freeW
        .clamp(_pinchMinSize, _columns.toDouble())
        .toDouble();
    final height = rect.freeH.clamp(_pinchMinSize, _pinchMaxHeight).toDouble();
    final x = rect.freeX
        .clamp(0.0, (_columns - width).clamp(0.0, _columns.toDouble()))
        .toDouble();
    final y = math.max(0.0, rect.freeY);
    return KeyFreeformRect(freeX: x, freeY: y, freeW: width, freeH: height);
  }

  @override
  void didUpdateWidget(RemoteLayoutEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Freiform-Overrides verwerfen, sobald die gespeicherten Tasten sie
    // erreicht haben (gerundeter Vergleich); unbekannte Tasten
    // (gelöscht) fallen ebenfalls heraus. Für den Vergleich werden die
    // gespeicherten Rechtecke ohne Overrides herangezogen.
    final allRasterPlacements = normalizeKeyPlacements(
      widget.keys.where((k) => !k.hasFreeformLayout).toList(),
      _columns,
    );
    final saved = <String, KeyFreeformRect>{
      for (final key in widget.keys)
        key.id: _savedRectFor(key, allRasterPlacements),
    };
    _freeformOverrides.removeWhere((id, rect) {
      final stored = saved[id];
      return stored == null ||
          roundKeyFreeformRect(rect).approxEquals(roundKeyFreeformRect(stored));
    });
    if (_draggingId != null && _keyById(_draggingId) == null) {
      _draggingId = null;
      _dropCell = null;
      _dragBaseRect = null;
      _freeDragPreviewRect = null;
      _dragGrabOffset = null;
    }
    if (_canvasPinchingId != null && _keyById(_canvasPinchingId) == null) {
      _canvasPinchingId = null;
      _canvasPinchBaseRect = null;
      _canvasPinchPointerIds = const <int>[];
      _canvasPinchActive = false;
    }
  }

  void _setDropCell(Offset? cell) {
    if (_dropCell == cell) return;
    setState(() => _dropCell = cell);
  }

  /// Rechnet eine globale Pointer-Position in ein freies Ziel-Rechteck
  /// um: globale Position → Canvas-Lokalposition, minus die beim
  /// Drag-Start festgehaltene Griffposition (die Taste bleibt an
  /// derselben Stelle gepackt), durch die Zell-Schritte geteilt.
  /// KEIN Einrasten – die Taste folgt dem Zeiger in jedem Pixel;
  /// gerundet wird erst beim Speichern. Gibt `null` zurück, wenn das
  /// Canvas (noch) nicht vermessen werden kann.
  KeyFreeformRect? _freeRectFromGlobal(
    Offset globalPointerPosition,
    KeyFreeformRect base,
  ) {
    if (_cellWidth <= 0 || _cellHeight <= 0) return null;
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return null;
    final local = renderObject.globalToLocal(globalPointerPosition);
    final pitchX = _cellWidth + _spacing;
    final pitchY = _cellHeight + _spacing;
    // Erster Aufruf nach Drag-Start: Griffposition relativ zur
    // linken oberen Ecke der Taste festhalten (die Taste selbst
    // steht am Drag noch auf ihrer Ausgangslage). Die Pixel-Lage der
    // Taste beginnt erst nach dem Außenrand (`_spacing`), daher wird
    // der Rand hier vor der Pitch-Umrechnung abgezogen.
    final grabOffset = _dragGrabOffset ??= Offset(
      local.dx - (_spacing + base.freeX * pitchX),
      local.dy - (_spacing + base.freeY * pitchY),
    );
    final anchor = local - grabOffset;
    return _clampLiveRect(
      KeyFreeformRect(
        freeX: (anchor.dx - _spacing) / pitchX,
        freeY: (anchor.dy - _spacing) / pitchY,
        freeW: base.freeW,
        freeH: base.freeH,
      ),
    );
  }

  /// Kontinuierliche Drag-Vorschau: Das Drop-Rechteck folgt dem Finger
  /// exakt (kein Halbzell-Sprung mehr). Das eigentliche Feedback des
  /// `LongPressDraggable` bewegt die Taste selbst mit – beide nutzen
  /// dieselbe Griffposition, landen also deckungsgleich ab.
  void _updateFreeDragPreview(Offset globalPointerPosition) {
    final base = _dragBaseRect;
    if (_draggingId == null || base == null) return;
    final preview = _freeRectFromGlobal(globalPointerPosition, base);
    if (preview == null || preview == _freeDragPreviewRect) return;
    setState(() => _freeDragPreviewRect = preview);
  }

  /// Setzt den Drag-Zustand zurück (Abbruch oder nach erfolgreichem
  /// Drop; beim Drop wird vorher in [_commitFreeDrop] gespeichert).
  void _clearDragState([String? id]) {
    if (id != null && _draggingId != id) return;
    setState(() {
      _draggingId = null;
      _dropCell = null;
      _dragBaseRect = null;
      _freeDragPreviewRect = null;
      _dragGrabOffset = null;
    });
  }

  /// Beendet einen freien Drop: exakte Freiform-Lage (auf ganze
  /// Punkte eingerastet) als lokale Vorschau übernehmen, die
  /// Taste auswählen (Panel bleibt geschlossen) und das Rechteck
  /// per [onFreeformLayoutChanged] melden – der Aufrufer speichert
  /// es per `updateKeyFreeformLayout`. Eine Raster-Taste wird damit
  /// beim ersten freien Ziehen in eine Freiform-Taste umgewandelt;
  /// Verdrängung findet beim freien Ablegen nicht statt (Raster-
  /// Tasten behalten ihre normalisierte Lage unter sich).
  void _commitFreeDrop(String draggedId, {Offset? globalPointer}) {
    final key = _keyById(draggedId);
    if (key == null) return;
    final rasterPlacements = _rasterPlacements();
    final saved = _savedRectFor(key, rasterPlacements);
    final base = _dragBaseRect ?? saved;
    KeyFreeformRect? target = _freeDragPreviewRect;
    if (globalPointer != null) {
      target = _freeRectFromGlobal(globalPointer, base) ?? target;
    }
    target ??= _dropCell == null
        ? saved
        : _clampLiveRect(
            KeyFreeformRect(
              freeX: _dropCell!.dx,
              freeY: _dropCell!.dy,
              freeW: base.freeW,
              freeH: base.freeH,
            ),
          );
    final rounded = roundKeyFreeformRect(
      _clampLiveRect(
        KeyFreeformRect(
          freeX: target.freeX,
          freeY: target.freeY,
          freeW: base.freeW,
          freeH: base.freeH,
        ),
      ),
    );
    final changed = !rounded.approxEquals(roundKeyFreeformRect(saved));
    setState(() {
      if (changed) {
        _freeformOverrides[draggedId] = rounded;
      } else {
        _freeformOverrides.remove(draggedId);
      }
      _draggingId = null;
      _dropCell = null;
      _dragBaseRect = null;
      _freeDragPreviewRect = null;
      _dragGrabOffset = null;
    });
    // Auswahl ohne Panel: Der Aufrufer schließt das Panel bei
    // `onSelected`; geöffnet wird es nur über das Stift-Overlay.
    widget.onSelected(draggedId);
    if (changed) {
      Haptics.press();
      widget.onFreeformLayoutChanged?.call(<String, KeyFreeformRect>{
        draggedId: rounded,
      });
    }
  }

  // -------------------------------------------------------------------
  // Pinch-to-Resize ÜBERALL im Canvas (Pointer-Tracking per Listener)
  //
  // Sobald eine Taste gewählt ist und kein Drag läuft, skalieren zwei
  // Finger IRGENDWO im Raster (auch auf leeren Zellen oder anderen
  // Tasten) die gewählte Taste: Finger auseinander = größer (Breite
  // über den horizontalen, Höhe über den vertikalen Abstand der
  // beiden Zeiger), zusammen = kleiner. Die Geste wird bewusst nicht
  // über einen GestureDetector/Scale-Recognizer geführt, sondern per
  // rohem Pointer-Tracking auf Canvas-Ebene – so gibt es keine
  // Arena-Kämpfe mit Tap, Langdruck-Drag oder Scrollen der Kinder,
  // und es muss kein Finger die Taste selbst treffen. Andere Tasten
  // werden durch die Geste weder ausgewählt noch verschoben.
  // -------------------------------------------------------------------

  /// Zeiger-Abstieg im Canvas: Position merken und ab dem zweiten
  /// Finger das Pinch-Resize der gewählten Taste vorbereiten.
  void _handleCanvasPointerDown(PointerDownEvent event) {
    _activePointers[event.pointer] = event.localPosition;
    if (_activePointers.length >= 2) _beginCanvasPinch();
  }

  /// Zeiger-Bewegung im Canvas: Position fortschreiben und – falls ein
  /// Pinch läuft – die Vorschau der gewählten Taste nachführen.
  /// Ein erst nachträglich hinzukommender zweiter Zeiger startet das
  /// Pinch hier ebenfalls (falls die Auswahl seither gesetzt wurde).
  void _handleCanvasPointerMove(PointerMoveEvent event) {
    if (!_activePointers.containsKey(event.pointer)) return;
    _activePointers[event.pointer] = event.localPosition;
    if (!_canvasPinchActive) {
      if (_activePointers.length >= 2) _beginCanvasPinch();
      return;
    }
    _updateCanvasPinch();
  }

  /// Zeiger-Ende/Abbruch im Canvas: Zeiger verwerfen und das Pinch
  /// beenden, sobald weniger als zwei Finger übrig sind (Speichern
  /// erst hier, am Gestenende).
  void _handleCanvasPointerUp(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_canvasPinchActive && _activePointers.length < 2) {
      _finishCanvasPinch();
    }
  }

  /// Startet das Canvas-Pinch für die aktuell gewählte Taste und hält
  /// deren Freiform-Rechteck als Basis samt der Start-Abstände der
  /// beiden ersten Zeiger fest. Ohne Auswahl oder während eines
  /// Drags passiert nichts (die Geste wird einfach ignoriert).
  void _beginCanvasPinch() {
    if (_canvasPinchActive || _draggingId != null) return;
    final keyId = widget.selectedKeyId;
    if (keyId == null) return;
    final key = _keyById(keyId);
    if (key == null || _activePointers.length < 2) return;
    final ids = _activePointers.keys.take(2).toList(growable: false);
    if (ids.length < 2) return;
    final first = _activePointers[ids[0]]!;
    final second = _activePointers[ids[1]]!;
    _canvasPinchPointerIds = ids;
    _canvasPinchStartDx = (second.dx - first.dx).abs();
    _canvasPinchStartDy = (second.dy - first.dy).abs();
    _canvasPinchBaseRect = _rectFor(key, _rasterPlacements());
    _canvasPinchingId = keyId;
    _canvasPinchActive = true;
    Haptics.press();
  }

  /// Bildet die aktuellen Zeiger-Abstände auf die Basis-Breite/-Höhe
  /// ab: Breite × |dx|/|dx0|, Höhe × |dy|/|dy0| (bei zu kleinem
  /// Start-Abstand Faktor 1). Anker ist die linke obere Ecke; nur die
  /// ersten beiden Zeiger zählen, weitere Finger werden ignoriert.
  /// Die Live-Vorschau läuft ungerundet über [_freeformOverrides];
  /// gespeichert wird erst beim Gestenende in [_finishCanvasPinch].
  void _updateCanvasPinch() {
    final id = _canvasPinchingId;
    final base = _canvasPinchBaseRect;
    if (!_canvasPinchActive || id == null || base == null) return;
    if (_canvasPinchPointerIds.length < 2) return;
    final first = _activePointers[_canvasPinchPointerIds[0]];
    final second = _activePointers[_canvasPinchPointerIds[1]];
    if (first == null || second == null) return;
    final dx = (second.dx - first.dx).abs();
    final dy = (second.dy - first.dy).abs();
    final scaleX = _canvasPinchStartDx > 1 ? dx / _canvasPinchStartDx : 1.0;
    final scaleY = _canvasPinchStartDy > 1 ? dy / _canvasPinchStartDy : 1.0;
    // Live-Vorschau rastet auf ganze Punkte ein (sichtbares
    // Einrasten statt krummer Zwischenwerte); gespeichert wird
    // beim Gestenende derselbe Punkt-Stand.
    final live = roundKeyFreeformRect(
      _clampPinchRect(
        KeyFreeformRect(
          freeX: base.freeX,
          freeY: base.freeY,
          freeW: base.freeW * scaleX,
          freeH: base.freeH * scaleY,
        ),
      ),
    );
    if (live == _freeformOverrides[id]) return;
    setState(() => _freeformOverrides[id] = live);
  }

  /// Beendet das Canvas-Pinch: Rechteck auf ganze Punkte
  /// runden und per [onFreeformLayoutChanged] melden (Aufrufer
  /// speichert per `updateKeyFreeformLayout`). Unveränderte Größe
  /// meldet nichts und lässt die Taste im bisherigen Modus.
  void _finishCanvasPinch() {
    if (!_canvasPinchActive) return;
    final id = _canvasPinchingId;
    final live = id == null ? null : _freeformOverrides[id];
    _canvasPinchActive = false;
    _canvasPinchingId = null;
    _canvasPinchBaseRect = null;
    _canvasPinchPointerIds = const <int>[];
    if (id == null || live == null) return;
    final key = _keyById(id);
    if (key == null) return;
    final rounded = roundKeyFreeformRect(_clampPinchRect(live));
    final savedRounded = roundKeyFreeformRect(
      _savedRectFor(key, _rasterPlacements()),
    );
    final changed = !rounded.approxEquals(savedRounded);
    setState(() {
      if (changed) {
        _freeformOverrides[id] = rounded;
      } else {
        _freeformOverrides.remove(id);
      }
    });
    if (changed) {
      Haptics.press();
      widget.onFreeformLayoutChanged?.call(<String, KeyFreeformRect>{
        id: rounded,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rasterPlacements = _rasterPlacements();
    final rects = <String, KeyFreeformRect>{
      for (final key in widget.keys) key.id: _rectFor(key, rasterPlacements),
    };

    return Semantics(
      label:
          'Raster-Vorschau der Fernbedienung, '
          '${widget.keys.length} Tasten, $_columns Spalten. '
          'Tippen wählt eine Taste aus, das Stift-Symbol auf der '
          'gewählten Taste öffnet die Bearbeitung. '
          'Lang drücken und ziehen verschiebt die Taste frei. '
          'Zwei Finger irgendwo im Raster verändern die Größe der '
          'gewählten Taste.',
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = _columns;
          // Zellmaß: Rand links+rechts (2 × Abstand) plus die
          // Zwischenräume (columns − 1) × Abstand abziehen, Rest durch
          // die Spaltenzahl teilen. Der Außenrand (`_spacing`) gilt
          // damit auf allen vier Seiten gleichmäßig.
          final cellWidth = width > 0
              ? (width - _spacing * (columns + 1)) / columns
              : 64.0;
          final cellHeight = cellWidth;
          _cellWidth = cellWidth;
          _cellHeight = cellHeight;

          var usedRows = 1;
          for (final rect in rects.values) {
            usedRows = math.max(usedRows, rect.endY.ceil());
          }
          // Auch die laufende Drag-Vorschau kann über das bisherige
          // Layout hinausragen – das Canvas wächst dann mit, statt
          // dass die Vorschau abgeschnitten wird.
          final previewRect = _draggingId == null ? null : _freeDragPreviewRect;
          if (previewRect != null) {
            usedRows = math.max(usedRows, previewRect.endY.ceil());
          }
          // Eine zusätzliche leere Zeile als Drop-Ziel am Ende anbieten.
          final displayRows = widget.keys.isEmpty ? 1 : usedRows + 1;
          // Gesamthöhe: Außenrand oben+unten (2 × Abstand) plus Zeilen
          // und ihre Zwischenräume.
          final height =
              _spacing * 2 +
              displayRows * cellHeight +
              (displayRows - 1) * _spacing;

          // Freiform-Geometrie: Außenrand + Einheiten × Zellschritt
          // (Zelle + Abstand); die eigene Breite/Höhe zieht einen
          // Abstand ab, damit ganzzahlige Rechtecke exakt auf den
          // Rasterzellen liegen (das ist die Kachelgröße selbst,
          // kein Rand – unverändert).
          double leftFor(double units) =>
              _spacing + units * (cellWidth + _spacing);
          double topFor(double units) =>
              _spacing + units * (cellHeight + _spacing);
          double widthFor(double units) =>
              math.max(8.0, units * (cellWidth + _spacing) - _spacing);
          double heightFor(double units) =>
              math.max(8.0, units * (cellHeight + _spacing) - _spacing);

          // Gewählte Taste zuletzt zeichnen, damit ihr Stift-Overlay
          // und ihr Auswahlrahmen obenauf liegen.
          final renderKeys = <IrKey>[
            for (final key in widget.keys)
              if (key.id != widget.selectedKeyId) key,
            for (final key in widget.keys)
              if (key.id == widget.selectedKeyId) key,
          ];

          // Gemeinsame Außen-Silhouette aller Tasten als
          // Schatten-Maske (nur Hellmodus): Jede Taste begrenzt
          // ihren Schatten damit auf den Außenbereich der
          // Anordnung – Schatten liegen nie auf Tasten (Nachbarn,
          // Nähte, Mittelloch), sondern nur nach außen. Die
          // Rechtecke entsprechen exakt den unten aufgebauten
          // `Positioned`-Maßen (inkl. Sektor-Ausblutung).
          Path? shadowMaskPath;
          Path? shadowMaskHolesPath;
          if (scheme.brightness == Brightness.light && renderKeys.isNotEmpty) {
            final shapes = <({Rect rect, ShapeBorder border})>[];
            final signature = StringBuffer('$columns|$cellWidth|$_spacing');
            for (final key in renderKeys) {
              final rect = rects[key.id];
              if (rect == null) continue;
              final wedge = _isWedgeKey(key);
              final shape = IrButtonShape.normalize(
                widget.appearanceOverrides[key.id]?.buttonShape ??
                    key.buttonShape,
              );
              final tileRect = Rect.fromLTWH(
                leftFor(rect.freeX) - (wedge ? _spacing / 2 : 0.0),
                topFor(rect.freeY) - (wedge ? _spacing / 2 : 0.0),
                widthFor(rect.freeW) + (wedge ? _spacing : 0.0),
                heightFor(rect.freeH) + (wedge ? _spacing : 0.0),
              );
              shapes.add((
                rect: tileRect,
                border: irButtonTileShapeBorder(shape, compact: false),
              ));
              signature.write(
                '|${key.id}:${tileRect.left},${tileRect.top},'
                '${tileRect.width},${tileRect.height},$shape',
              );
            }
            final sig = signature.toString();
            if (sig == _shadowMaskSignature && _shadowMaskPath != null) {
              shadowMaskPath = _shadowMaskPath;
              shadowMaskHolesPath = _shadowMaskHolesPath;
            } else {
              final mask = irButtonArrangementSilhouette(shapes);
              shadowMaskPath = mask.silhouette;
              shadowMaskHolesPath = mask.holes;
              _shadowMaskSignature = sig;
              _shadowMaskPath = shadowMaskPath;
              _shadowMaskHolesPath = shadowMaskHolesPath;
            }
          }

          return SizedBox(
            key: _canvasKey,
            height: height,
            // Rohe Pointer-Ebene für das Zwei-Finger-Pinch über die
            // ganze Canvas-Fläche (`translucent`, damit Tap und
            // Langdruck-Drag der Kinder normal weiterlaufen).
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _handleCanvasPointerDown,
              onPointerMove: _handleCanvasPointerMove,
              onPointerUp: _handleCanvasPointerUp,
              onPointerCancel: _handleCanvasPointerUp,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  // Feines zweistufiges Hintergrundraster (nur Editor,
                  // nicht die Remote-Ansicht): Minor-Linien alle
                  // Viertelzelle, Major-Linien je ganze Zelle, Farben
                  // ausschließlich aus dem ColorScheme (modernes
                  // Material You statt Blueprint-Blau). Rein zeichnerisch
                  // (IgnorePointer) – Drag-/Drop-Erkennung unverändert.
                  // Die Linien folgen exakt den Zellrändern inkl.
                  // Abstand und skalieren daher mit der Spaltenzahl.
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _EditorGridPainter(
                            columns: columns,
                            rows: displayRows,
                            cellWidth: cellWidth,
                            cellHeight: cellHeight,
                            spacing: _spacing,
                            margin: _spacing,
                            minorColor: scheme.onSurfaceVariant.withValues(
                              alpha: 0.14,
                            ),
                            majorColor: scheme.primary.withValues(alpha: 0.24),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Leere Zellen inkl. Drop-Ziele unter den Tasten.
                  for (var row = 0; row < displayRows; row++)
                    for (var column = 0; column < columns; column++)
                      Positioned(
                        left: leftFor(column.toDouble()),
                        top: topFor(row.toDouble()),
                        width: cellWidth,
                        height: cellHeight,
                        child: RepaintBoundary(
                          child: _buildCellTarget(
                            context,
                            scheme,
                            Offset(column.toDouble(), row.toDouble()),
                          ),
                        ),
                      ),
                  // Kleines rotes X an jeder komplett leeren Zeile
                  // (nur mit Rückruf): löscht die Zeile, alle
                  // Tasten darunter rutschen hoch.
                  if (widget.onDeleteEmptyRow != null)
                    for (var row = 0; row < usedRows; row++)
                      if (_isRowEmpty(row, rects, previewRect))
                        Positioned(
                          left: width - 38,
                          top: topFor(row.toDouble()) + (cellHeight - 26) / 2,
                          width: 26,
                          height: 26,
                          child: Tooltip(
                            message: 'Leere Zeile löschen',
                            child: Semantics(
                              label: 'Leere Zeile löschen',
                              button: true,
                              child: InkWell(
                                onTap: () {
                                  Haptics.tap();
                                  widget.onDeleteEmptyRow!(row);
                                },
                                customBorder: const CircleBorder(),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: scheme.errorContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.close,
                                    size: 15,
                                    color: scheme.onErrorContainer,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                  // Drop-Vorschau: freies Rechteck der gezogenen Taste,
                  // exakt unter dem Zeiger (kein Zell-Sprung). Die
                  // gezogene Taste selbst zeigt das Draggable-Feedback.
                  if (previewRect != null)
                    Positioned(
                      left: leftFor(previewRect.freeX),
                      top: topFor(previewRect.freeY),
                      width: widthFor(previewRect.freeW),
                      height: heightFor(previewRect.freeH),
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: scheme.primary, width: 2),
                          ),
                        ),
                      ),
                    ),
                  // Die Tasten selbst (Raster- und Freiform-Lage je
                  // über ihr aufgelöstes Rechteck in Raster-Einheiten).
                  // Sektor-Kacheln (`wedge*`) bluten dabei reine Anzeige:
                  // je halber Abstand nach außen (left/top − Abstand/2,
                  // Breite/Höhe + Abstand), sodass Nachbar-Segmente
                  // lückenlos aneinanderstoßen, während alle anderen
                  // Formen den Abstand behalten. Die Raster-Logik
                  // (Positionen, Drag, Drop, Snapping in Einheiten) und
                  // die Ghost-/Drop-Outline oben bleiben unverändert.
                  for (final key in renderKeys)
                    if (rects.containsKey(key.id))
                      Positioned(
                        left:
                            leftFor(rects[key.id]!.freeX) -
                            (_isWedgeKey(key) ? _spacing / 2 : 0.0),
                        top:
                            topFor(rects[key.id]!.freeY) -
                            (_isWedgeKey(key) ? _spacing / 2 : 0.0),
                        width:
                            widthFor(rects[key.id]!.freeW) +
                            (_isWedgeKey(key) ? _spacing : 0.0),
                        height:
                            heightFor(rects[key.id]!.freeH) +
                            (_isWedgeKey(key) ? _spacing : 0.0),
                        child: RepaintBoundary(
                          child: _buildTile(
                            context,
                            scheme,
                            key: key,
                            rect: rects[key.id]!,
                            cellWidth: cellWidth,
                            cellHeight: cellHeight,
                            shadowMaskPath: shadowMaskPath,
                            shadowMaskHolesPath: shadowMaskHolesPath,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Ob die Raster-Zeile [row] von keiner Taste (und nicht von
  /// der laufenden Drag-Vorschau) bedeckt wird – nur solche
  /// Zeilen bekommen den Lösch-Knopf.
  bool _isRowEmpty(
    int row,
    Map<String, KeyFreeformRect> rects,
    KeyFreeformRect? preview,
  ) {
    bool covers(KeyFreeformRect rect) =>
        rect.freeY < row + 1 && rect.freeY + rect.freeH > row;
    if (preview != null && covers(preview)) return false;
    return !rects.values.any(covers);
  }

  Widget _buildCellTarget(
    BuildContext context,
    ColorScheme scheme,
    Offset cell,
  ) {
    final isCandidate = _draggingId != null && _dropCell == cell;
    return DragTarget<String>(
      onMove: (details) => _setDropCell(cell),
      onLeave: (data) {
        if (_dropCell == cell) _setDropCell(null);
      },
      onAcceptWithDetails: (details) =>
          _commitFreeDrop(details.data, globalPointer: details.offset),
      builder: (context, candidateData, rejectedData) {
        // Tippen auf eine freie Zelle hebt die Auswahl auf (und damit
        // das Bearbeitungs-Panel). Der Tap-Detektor stört weder das
        // Scrollen (Bewegung bricht den Tap ab) noch das Ziehen
        // (während eines Drags ist er deaktiviert).
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _draggingId == null && widget.selectedKeyId != null
              ? () => widget.onSelected(null)
              : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: isCandidate
                  ? scheme.primaryContainer.withValues(alpha: 0.45)
                  : scheme.surfaceContainerLow.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isCandidate
                    ? scheme.primary
                    : scheme.outlineVariant.withValues(alpha: 0.55),
                width: isCandidate ? 2 : 1,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTile(
    BuildContext context,
    ColorScheme scheme, {
    required IrKey key,
    required KeyFreeformRect rect,
    required double cellWidth,
    required double cellHeight,
    required Path? shadowMaskPath,
    required Path? shadowMaskHolesPath,
  }) {
    final selected = key.id == widget.selectedKeyId;
    final isDragging = key.id == _draggingId;
    // Sektor-Kacheln (`wedge*`) wie beim Rendern in `build` um je den
    // halben Abstand ausbluten lassen – hier die Drag-Feedback-Größe
    // konsistent um den vollen Abstand vergrößern (siehe [_isWedgeKey]).
    final wedgeExtra = _isWedgeKey(key) ? _spacing : 0.0;
    final tileWidth =
        math.max(8.0, rect.freeW * (cellWidth + _spacing) - _spacing) +
        wedgeExtra;
    final tileHeight =
        math.max(8.0, rect.freeH * (cellHeight + _spacing) - _spacing) +
        wedgeExtra;
    // Zelle der linken oberen Ecke (nur Kandidaten-Hervorhebung).
    final cornerCell = Offset(
      rect.freeX.floorToDouble(),
      rect.freeY.floorToDouble(),
    );
    // Obere linke Kachel-Ecke in Canvas-Koordinaten – Ursprung der
    // Schatten-Maske für diese Taste (siehe `build`).
    final shadowOrigin = Offset(
      _spacing + rect.freeX * (cellWidth + _spacing) - wedgeExtra / 2,
      _spacing + rect.freeY * (cellHeight + _spacing) - wedgeExtra / 2,
    );

    final visual = _tileVisual(
      key,
      selected: selected,
      shadowMaskPath: shadowMaskPath,
      shadowMaskHolesPath: shadowMaskHolesPath,
      shadowMaskOrigin: shadowOrigin,
    );

    return DragTarget<String>(
      onMove: (details) => _setDropCell(cornerCell),
      onLeave: (data) {
        if (_dropCell == cornerCell) _setDropCell(null);
      },
      // Freier Drop: Die exakte Zeigerposition (nicht die Zelle
      // dieser Taste) bestimmt die abgelegte Freiform-Lage.
      onAcceptWithDetails: (details) =>
          _commitFreeDrop(details.data, globalPointer: details.offset),
      builder: (context, candidateData, rejectedData) {
        return LongPressDraggable<String>(
          data: key.id,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragStarted: () {
            Haptics.press();
            setState(() {
              _draggingId = key.id;
              _dropCell = cornerCell;
              _dragBaseRect = rect;
              _freeDragPreviewRect = rect;
              _dragGrabOffset = null;
            });
            // Ziehen wählt nur aus – das Panel bleibt geschlossen.
            widget.onSelected(key.id);
          },
          // Freie Vorschau folgt dem Finger kontinuierlich in
          // Freiform-Koordinaten (siehe `_updateFreeDragPreview`).
          onDragUpdate: (details) =>
              _updateFreeDragPreview(details.globalPosition),
          onDraggableCanceled: (velocity, offset) => _clearDragState(key.id),
          onDragEnd: (details) {
            // Nach erfolgreichem Drop wurde der Zustand bereits in
            // `_commitFreeDrop` geleert; hier nur noch aufräumen,
            // falls der Drop außerhalb aller Ziele endete.
            _clearDragState(key.id);
          },
          feedback: SizedBox(
            width: tileWidth,
            height: tileHeight,
            child: _tileVisual(key, selected: true),
          ),
          childWhenDragging: AbsorbPointer(
            child: Opacity(
              opacity: 0.35,
              child: _tileVisual(
                key,
                selected: selected,
                shadowMaskPath: shadowMaskPath,
                shadowMaskHolesPath: shadowMaskHolesPath,
                shadowMaskOrigin: shadowOrigin,
              ),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              // Kein Scale-Detektor mehr auf der Kachel: Das
              // Zwei-Finger-Pinch läuft über die ganze Canvas-Fläche
              // (Pointer-Tracking per `Listener` in `build`, siehe
              // [_beginCanvasPinch]) – die Finger müssen die gewählte
              // Taste nicht treffen. Tippen, Langdruck-Ziehen und
              // Scrollen bleiben unverändert.
              Positioned.fill(child: visual),
              // Explizite Bearbeiten-Einladung auf der gewählten
              // Taste: Erst dieses Stift-Overlay öffnet das Panel –
              // Tippen auf die Taste selbst wählt nur aus.
              if (selected && !isDragging && widget.onEditRequested != null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: _buildEditButton(scheme, key.id),
                ),
            ],
          ),
        );
      },
    );
  }

  /// Kleines Stift-Overlay (36 dp, kreisförmig) oben rechts auf der
  /// gewählten Taste. Tippen meldet [onEditRequested]; die Tap-Geste
  /// der Taste darunter (nur Auswahl) bleibt dadurch unberührt, weil
  /// das Overlay als oberstes Stack-Kind die Treffer zuerst erhält.
  Widget _buildEditButton(ColorScheme scheme, String keyId) {
    return Tooltip(
      message: 'Taste bearbeiten',
      child: SizedBox(
        width: 36,
        height: 36,
        child: Material(
          color: scheme.primary,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptics.tap();
              widget.onEditRequested!(keyId);
            },
            child: Icon(Icons.edit, size: 17, color: scheme.onPrimary),
          ),
        ),
      ),
    );
  }

  /// Die reine Tasten-Darstellung – bewusst dieselbe Komponente wie
  /// in der Remote-Ansicht (`IrButtonTile`), damit Farbe, Symbol,
  /// Text (bzw. ausgeblendete Bezeichnung, `showLabel`), Form
  /// (`buttonShape`, Zeichen-Logik in `ir_button_tile.dart`) im
  /// Editor exakt wie später in der Ansicht aussehen. Die Auswahl
  /// wird als Rahmen darübergelegt.
  Widget _tileVisual(
    IrKey key, {
    required bool selected,
    Path? shadowMaskPath,
    Path? shadowMaskHolesPath,
    Offset? shadowMaskOrigin,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final override = widget.appearanceOverrides[key.id];
    final hasOverride = override != null;
    final labelText = hasOverride
        ? override.label
        : (key.label.trim().isEmpty
              ? buttonFallbackLabel(key.iconKey)
              : key.label);
    final iconKey = hasOverride ? override.iconKey : key.iconKey;
    final colorValue = hasOverride ? override.colorValue : key.colorValue;
    final shape = IrButtonShape.normalize(
      hasOverride ? override.buttonShape : key.buttonShape,
    );
    final showLabel = hasOverride ? override.showLabel : key.showLabel;
    // Farbverlauf kommt aus den Code-Parametern (Live-Overrides
    // des Panels kennen ihn nicht; gespeichert wird er sofort).
    final gradient = gradientSpecOf(key.code);

    final tile = IrButtonTile(
      label: labelText,
      iconKey: iconKey,
      showLabel: showLabel,
      // Eine gesetzte Farbe schlägt in IrButtonTile die Akzentfarbe –
      // wie bisher bekommt die Power-Taste ohne Override (und ohne
      // eigene Farbe) ihre Hervorhebung.
      accent: iconKey == 'power' && !hasOverride,
      colorValue: colorValue,
      gradientColors: gradient?.colors.map((value) => Color(value)).toList(),
      gradientRing: gradient?.style == GradientStyle.ring,
      buttonShape: shape,
      shadowMaskPath: shadowMaskPath,
      shadowMaskHolesPath: shadowMaskHolesPath,
      shadowMaskOrigin: shadowMaskOrigin,
      onTap: () {
        Haptics.tap();
        widget.onSelected(key.id);
      },
    );
    if (!selected) return tile;

    // Auswahl-Rahmen über der Taste. Bei den Sonderformen (Dreieck,
    // Raute, Sektor) ist der Rahmen eine abgerundete Annäherung – die
    // gewählte Taste ist zusätzlich über das Stift-Overlay eindeutig.
    final frameRadius = switch (shape) {
      'rect' => BorderRadius.circular(4),
      'pill' || 'circle' => BorderRadius.circular(999),
      _ => BorderRadius.circular(18),
    };
    return Stack(
      children: <Widget>[
        Positioned.fill(child: tile),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: frameRadius,
                border: Border.all(color: scheme.primary, width: 2.5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Zeichnet das feine zweistufige Hintergrundraster des Editors
/// (nur Canvas, nicht die Remote-Ansicht).
///
/// Minor-Linien: an allen Punkte-Positionen (Viertel des Pitch =
/// Zelle + Abstand, 4 Unterteilungen je Schritt) in dezenter
/// `onSurfaceVariant`-Färbung mit niedriger Alpha – Frei-Positionen
/// in halben Schritten rasten dadurch exakt auf Linien ein.
/// Major-Linien: an beiden Zellrändern (links und rechts bzw.
/// oben und unten) jeder Zelle, etwas stärker in der
/// Primary-Farbe des ColorSchemes – modernes Material You
/// statt hartcodiertem «Blueprint»-Blau. Die Linien folgen den
/// tatsächlichen Zellpositionen inklusive Abstand (`spacing`) und
/// Außenrand (`margin` = derselbe Abstand an allen vier Seiten),
/// daher skaliert das Raster bei jedem Spaltenwechsel exakt mit
/// Zellgröße und -lage mit. Gezeichnet wird hinter den (semi-transparenten)
/// Zellen, sodass die feine Unterteilung auch durch die Tastenfelder
/// dezent hindurchscheint und beim Ziehen die Orientierung stützt.
/// Die Hit-Tests bleiben unberührt (das Widget sitzt unter einem
/// `IgnorePointer`).
class _EditorGridPainter extends CustomPainter {
  final int columns;
  final int rows;
  final double cellWidth;
  final double cellHeight;
  final double spacing;

  /// Außenrand des Canvas auf allen Seiten (gleicher Wert wie
  /// [spacing]); die erste Major-Linie liegt um diesen Rand versetzt.
  final double margin;
  final Color minorColor;
  final Color majorColor;

  const _EditorGridPainter({
    required this.columns,
    required this.rows,
    required this.cellWidth,
    required this.cellHeight,
    required this.spacing,
    required this.margin,
    required this.minorColor,
    required this.majorColor,
  });

  /// Unterteilungen je Zelle für die Minor-Linien (alle 1/4 Zelle).
  static const int _subdivisions = 4;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || cellWidth <= 0 || cellHeight <= 0) return;
    final minorPaint = Paint()
      ..color = minorColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final majorPaint = Paint()
      ..color = majorColor
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    // Linien nur innerhalb des Rasterbereichs zeichnen: Die
    // Randstreifen (margin an allen vier Seiten) bleiben frei,
    // damit der Abstand/Padding als leere Fläche sichtbar wird
    // statt von Linien durchzogen zu wirken.
    final rightEdge = margin + columns * cellWidth + (columns - 1) * spacing;
    final bottomEdge = margin + rows * cellHeight + (rows - 1) * spacing;
    canvas.clipRect(Rect.fromLTRB(margin, margin, rightEdge, bottomEdge));

    // Vertikale Linien: Minor-Linien an den PUNKTE-Positionen
    // (Viertel des Pitch = Zelle + Abstand), damit Frei-
    // Positionen (z. B. x = 1,5) exakt auf Linien einrasten.
    // Major-Linien an BEIDEN Zellkanten (links und rechts) jeder
    // Spalte, damit das Linienraster deckungsgleich mit den
    // Zellumrissen ist (vorher fehlten die rechten Kanten
    // interner Zellen – Versatz-Eindruck rechts/unten).
    final pitchX = cellWidth + spacing;
    final pitchY = cellHeight + spacing;
    for (var column = 0; column < columns; column++) {
      final left = margin + column * pitchX;
      for (var step = 0; step < _subdivisions; step++) {
        final x = left + step * pitchX / _subdivisions;
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          step == 0 ? majorPaint : minorPaint,
        );
      }
      canvas.drawLine(
        Offset(left + cellWidth, 0),
        Offset(left + cellWidth, size.height),
        majorPaint,
      );
    }

    // Horizontale Linien analog (Punkte-Pitch + beide Kanten).
    for (var row = 0; row < rows; row++) {
      final top = margin + row * pitchY;
      for (var step = 0; step < _subdivisions; step++) {
        final y = top + step * pitchY / _subdivisions;
        canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          step == 0 ? majorPaint : minorPaint,
        );
      }
      canvas.drawLine(
        Offset(0, top + cellHeight),
        Offset(size.width, top + cellHeight),
        majorPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_EditorGridPainter oldDelegate) =>
      oldDelegate.columns != columns ||
      oldDelegate.rows != rows ||
      oldDelegate.cellWidth != cellWidth ||
      oldDelegate.cellHeight != cellHeight ||
      oldDelegate.spacing != spacing ||
      oldDelegate.margin != margin ||
      oldDelegate.minorColor != minorColor ||
      oldDelegate.majorColor != majorColor;
}
