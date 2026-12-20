import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
/// Die effektive Feinheit der Platzierung kommt über zwei Wege, ohne
/// das Datenmodell zu ändern: (1) die gespeicherte Spaltenzahl selbst
/// (2–12) – mehr Spalten bedeuten kleinere, feinere Zellen; (2) eine
/// rein visuelle Halbzell-Vorschau beim Ziehen (siehe
/// `_updateHalfCellPreview` im Editor-State): Das Drop-Rechteck
/// rastet in halben Zellen ein und zeigt so feiner an, wohin die Taste
/// springt. Gespeichert werden weiterhin ausschließlich ganzzahlige
/// `gridRow`/`gridColumn`/`colSpan`/`rowSpan` – die nächstgelegene
/// ganze Zelle. Ein internes Unterraster im Datenmodell (z. B. Faktor
/// 3 auf die Spaltenzahl) würde eine Migration bestehender Layouts
/// erfordern und wird bewusst nicht eingeführt. Das feine
/// Hintergrundraster (Minor-Linien alle Viertelzelle, Major-Linien je
/// Zelle, siehe `_EditorGridPainter`) dient der Orientierung beim
/// Ziehen; gezogen und per Pinch skaliert wird immer auf ganze Zellen
/// eingerastet.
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

/// Eine Vorlage-Taste der D-Pad-Anordnung (Diamant + OK).
///
/// Reiner Datenträger ohne Backend-Bezug: Die relativen
/// Rasterkoordinaten ([row]/[column]/[colSpan]/[rowSpan]) beschreiben
/// die Lage innerhalb der Vorlage; der Editor-Screen verankert die
/// Vorlage unterhalb des bestehenden Layouts und legt die Tasten dann
/// per `addKey` + `updateKeyLayout` an. [placeholderCommand] ist ein
/// hexadezimaler NEC-Platzhalter-Befehl (Adresse 00), den der Nutzer
/// über „Signal bearbeiten“ durch das echte Signal ersetzt.
class KeyPresetTemplate {
  final String label;
  final String iconKey;
  final String buttonShape;
  final String placeholderCommand;
  final int row;
  final int column;
  final int colSpan;
  final int rowSpan;

  const KeyPresetTemplate({
    required this.label,
    required this.iconKey,
    required this.buttonShape,
    required this.placeholderCommand,
    required this.row,
    required this.column,
    this.colSpan = 1,
    this.rowSpan = 1,
  });
}

/// D-Pad-Vorlage (Diamant + OK) für ein Raster mit [gridColumns]
/// Spalten, als relative Platzierungen. Gibt `null` zurück, wenn das
/// Raster die Vorlage nicht aufnehmen kann (nur 3 oder 4 Spalten) –
/// der Aufrufer deaktiviert die Aktion dann mit Hinweis.
///
/// Anordnung bei 4 Spalten (Bounding-Boxen überlappungsfrei):
/// ```
/// .  Hoch(2×1)  .
/// Links(1×2) OK-Raute(2×2) Rechts(1×2)
/// .  Runter(2×1) .
/// ```
/// genauer: Hoch Zeile 0, Spalten 1–2; Links Zeilen 1–2, Spalte 0;
/// OK Zeile 1–2/Spalten 1–2 (Raute `diamond`), Rechts Zeile 1–2/
/// Spalte 3, Runter Zeile 3/Spalten 1–2. Richtungs-Tasten sind
/// Dreiecke (`triangle`, Spitze oben; die Richtung zeigt das
/// Pfeil-Symbol), OK ist eine Raute. Bei 3 Spalten die kompakte
/// Plus-Form (alle 1×1, OK als 1×1-Raute in der Mitte).
List<KeyPresetTemplate>? dpadPresetForColumns(int gridColumns) {
  return switch (clampKeyGridColumns(gridColumns)) {
    4 => const <KeyPresetTemplate>[
      KeyPresetTemplate(
        label: 'Hoch',
        iconKey: 'up',
        buttonShape: 'triangle',
        placeholderCommand: '01',
        row: 0,
        column: 1,
        colSpan: 2,
      ),
      KeyPresetTemplate(
        label: 'Links',
        iconKey: 'left',
        buttonShape: 'triangle',
        placeholderCommand: '03',
        row: 1,
        column: 0,
        rowSpan: 2,
      ),
      KeyPresetTemplate(
        label: 'OK',
        iconKey: 'ok',
        buttonShape: 'diamond',
        placeholderCommand: '05',
        row: 1,
        column: 1,
        colSpan: 2,
        rowSpan: 2,
      ),
      KeyPresetTemplate(
        label: 'Rechts',
        iconKey: 'right',
        buttonShape: 'triangle',
        placeholderCommand: '04',
        row: 1,
        column: 3,
        rowSpan: 2,
      ),
      KeyPresetTemplate(
        label: 'Runter',
        iconKey: 'down',
        buttonShape: 'triangle',
        placeholderCommand: '02',
        row: 3,
        column: 1,
        colSpan: 2,
      ),
    ],
    3 => const <KeyPresetTemplate>[
      KeyPresetTemplate(
        label: 'Hoch',
        iconKey: 'up',
        buttonShape: 'triangle',
        placeholderCommand: '01',
        row: 0,
        column: 1,
      ),
      KeyPresetTemplate(
        label: 'Links',
        iconKey: 'left',
        buttonShape: 'triangle',
        placeholderCommand: '03',
        row: 1,
        column: 0,
      ),
      KeyPresetTemplate(
        label: 'OK',
        iconKey: 'ok',
        buttonShape: 'diamond',
        placeholderCommand: '05',
        row: 1,
        column: 1,
      ),
      KeyPresetTemplate(
        label: 'Rechts',
        iconKey: 'right',
        buttonShape: 'triangle',
        placeholderCommand: '04',
        row: 1,
        column: 2,
      ),
      KeyPresetTemplate(
        label: 'Runter',
        iconKey: 'down',
        buttonShape: 'triangle',
        placeholderCommand: '02',
        row: 2,
        column: 1,
      ),
    ],
    _ => null,
  };
}

/// Ob die D-Pad-Vorlage im aktuellen Raster angeboten werden kann.
bool supportsDpadPreset(int gridColumns) =>
    dpadPresetForColumns(gridColumns) != null;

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

  const KeyAppearanceOverride({
    required this.label,
    required this.iconKey,
    required this.colorValue,
    this.buttonShape = 'rounded',
  });
}

/// WYSIWYG-Raster-Vorschau einer Fernbedienung für den Editor.
///
/// Zeichnet jede Taste an ihrer Rasterzelle ([IrKey.gridRow]/
/// [gridColumn]/[colSpan]/[rowSpan]) in einem Raster mit [gridColumns]
/// Spalten; freie Zellen bleiben leer. Interaktion:
/// - Tippen wählt eine Taste aus ([onSelected]); Tippen auf eine freie
///   Zelle hebt die Auswahl wieder auf.
/// - Langdruck-Ziehen verschiebt eine Taste auf eine Zielzelle; andere
///   Tasten weichen nach der Home-Screen-Regel aus ([resolveKeyLayout]).
///   Während des Ziehens zeigt eine Geister-Vorschau die exakte
///   Zielposition aller verdrängten Tasten. Das Drop-Rechteck rastet
///   dabei in halben Zellen ein (nur Anzeige, `_dropPreviewHalf`);
///   gespeichert wird die nächstgelegene ganze Zelle.
/// - Die gewählte Taste zeigt große Resize-Griffe rechts/unten und in
///   der rechten unteren Ecke (live während des Ziehens der Griffe) und
///   lässt sich zusätzlich per Zwei-Finger-Pinch in der Geste skalieren
///   (horizontal → Breite, vertikal → Höhe).
///
/// Geänderte Platzierungen werden erst beim Loslassen über
/// [onLayoutChanged] gemeldet (nur Tasten, deren Platzierung sich
/// gegenüber den übergebenen [keys] geändert hat); die Vorschau selbst
/// arbeitet mit lokalem State und zeichnet pro Drag-Schritt höchstens
/// einmal neu. Zellen sind per [RepaintBoundary] isoliert.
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

  const RemoteLayoutEditor({
    super.key,
    required this.keys,
    required this.gridColumns,
    required this.selectedKeyId,
    required this.onSelected,
    required this.onLayoutChanged,
    this.appearanceOverrides = const <String, KeyAppearanceOverride>{},
  });

  @override
  State<RemoteLayoutEditor> createState() => _RemoteLayoutEditorState();
}

class _RemoteLayoutEditorState extends State<RemoteLayoutEditor> {
  static const double _spacing = 10;

  /// Schlüssel des Canvas (`SizedBox` um den Stack), um die globale
  /// Pointer-Position beim Ziehen in Canvas-Koordinaten umzurechnen
  /// (siehe [_updateHalfCellPreview]).
  final GlobalKey _canvasKey = GlobalKey();

  /// Halbzellig eingerastete Vorschau-Zelle (gebrochene Koordinaten:
  /// z. B. `dx = 1.5`) für das Drop-Rechteck während eines Drags.
  /// Rein visuell – gespeichert wird immer die nächstgelegene ganze
  /// Zelle ([_dropCell] aus den Zellen-`DragTarget`s).
  Offset? _dropPreviewHalf;

  /// Beim ersten Drag-Update festgehaltene Griffposition relativ zur
  /// linken oberen Ecke der gezogenen Taste (in Canvas-Koordinaten),
  /// damit aus der Pointer-Position die Ankerkante der Taste folgt.
  Offset? _dragGrabOffset;

  /// Optimistische Platzierungen, bis die gespeicherten Tasten nachziehen.
  Map<String, KeyGridPlacement> _overrides = <String, KeyGridPlacement>{};

  String? _draggingId;
  Offset? _dropCell;
  KeyGridPlacement? _dragSpan;

  String? _resizingId;
  KeyGridPlacement? _resizeBase;
  double _resizeAccumX = 0;
  double _resizeAccumY = 0;
  double _cellWidth = 0;
  double _cellHeight = 0;

  /// `true` während eines aktiven Zwei-Finger-Pinch-Resizes (siehe
  /// [_beginPinchResize]). Die Pinch-Geste läuft über dieselben
  /// Felder wie das Ziehen der Resize-Griffe, damit beide Wege
  /// dieselbe Live-Vorschau und dasselbe Speichern beim Loslassen
  /// verwenden.
  bool _pinchActive = false;

  int get _columns => clampKeyGridColumns(widget.gridColumns);

  Map<String, KeyGridPlacement> _propPlacements() => <String, KeyGridPlacement>{
    for (final key in widget.keys) key.id: placementForKey(key, _columns),
  };

  Map<String, KeyGridPlacement> _effectivePlacements() =>
      normalizeKeyPlacements(widget.keys, _columns, <String, KeyGridPlacement>{
        ..._propPlacements(),
        ..._overrides,
      });

  Map<String, KeyGridPlacement> _changedFromProps(
    Map<String, KeyGridPlacement> resolved,
  ) {
    final props = _propPlacements();
    return <String, KeyGridPlacement>{
      for (final key in widget.keys)
        if (resolved[key.id] != null && resolved[key.id] != props[key.id])
          key.id: resolved[key.id]!,
    };
  }

  @override
  void didUpdateWidget(RemoteLayoutEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Übernahmen verwerfen, sobald die gespeicherten Tasten sie erreicht
    // haben; unbekannte Tasten (gelöscht) fallen ebenfalls heraus.
    final props = _propPlacements();
    _overrides.removeWhere(
      (id, placement) => !props.containsKey(id) || props[id] == placement,
    );
    if (_draggingId != null &&
        !widget.keys.any((key) => key.id == _draggingId)) {
      _draggingId = null;
      _dropCell = null;
      _dragSpan = null;
      _dropPreviewHalf = null;
      _dragGrabOffset = null;
    }
    if (_resizingId != null &&
        !widget.keys.any((key) => key.id == _resizingId)) {
      _resizingId = null;
      _resizeBase = null;
      _pinchActive = false;
    }
  }

  void _setDropCell(Offset? cell) {
    if (_dropCell == cell) return;
    setState(() => _dropCell = cell);
  }

  /// Halbzell-Snap nur für die Vorschau: Rechnet die globale
  /// Pointer-Position in eine Canvas-Position um, zieht die beim
  /// Drag-Start festgehaltene Griffposition ab (die Taste bleibt an
  /// derselben Stelle gepackt) und rastet die Ankerkante auf halbe
  /// Zellen ein. Das Ergebnis landet in [_dropPreviewHalf] und
  /// verschiebt nur das Drop-Rechteck – Commit und Verdrängung
  /// arbeiten weiter mit der ganzen Zelle aus den `DragTarget`s
  /// ([_dropCell]), die beim Loslassen als nächstgelegene Zelle
  /// gespeichert wird. Das feine Hintergrundraster (Viertelzellen)
  /// hilft dabei, die halben Schritte optisch zu treffen.
  void _updateHalfCellPreview(Offset globalPointerPosition) {
    final span = _dragSpan;
    if (_draggingId == null || span == null) return;
    if (_cellWidth <= 0 || _cellHeight <= 0) return;
    final renderObject = _canvasKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return;
    final local = renderObject.globalToLocal(globalPointerPosition);
    final pitchX = _cellWidth + _spacing;
    final pitchY = _cellHeight + _spacing;
    // Erster Aufruf nach Drag-Start: Griffposition relativ zur
    // linken oberen Ecke der Taste festhalten (die Taste selbst
    // steht am Drag noch auf ihrer Ausgangszelle).
    final grabOffset = _dragGrabOffset ??= Offset(
      local.dx - span.column * pitchX,
      local.dy - span.row * pitchY,
    );
    final anchor = local - grabOffset;
    final halfColumn = ((anchor.dx / pitchX) * 2).round() / 2;
    final halfRow = ((anchor.dy / pitchY) * 2).round() / 2;
    final preview = Offset(
      halfColumn.clamp(0.0, (_columns - span.colSpan).toDouble()),
      math.max(0.0, halfRow),
    );
    if (preview == _dropPreviewHalf) return;
    setState(() => _dropPreviewHalf = preview);
  }

  /// Beendet einen Drop: Zielzelle auflösen, Verdrängung anwenden und die
  /// geänderten Platzierungen als lokale Vorschau + per Callback melden.
  void _commitDrop(String draggedId, Offset targetCell) {
    final placements = _effectivePlacements();
    final span = placements[draggedId];
    if (span == null) return;
    // Ganzzahlig auf die nächstgelegene Zelle gespeichert: Die
    // Halbzell-Vorschau (`_dropPreviewHalf`) ist reine Anzeige; ein
    // gebrochener Zielwert würde hier ohnehin gerundet.
    final target = clampKeyGridPlacement(
      KeyGridPlacement(
        row: targetCell.dy.round(),
        column: targetCell.dx.round(),
        colSpan: span.colSpan,
        rowSpan: span.rowSpan,
      ),
      _columns,
    );
    final resolved = resolveKeyLayout(
      keys: widget.keys,
      placements: placements,
      movedKeyId: draggedId,
      target: target,
      gridColumns: _columns,
    );
    final changes = _changedFromProps(resolved);
    setState(() {
      _overrides = changes;
      _draggingId = null;
      _dropCell = null;
      _dragSpan = null;
      _dropPreviewHalf = null;
      _dragGrabOffset = null;
    });
    widget.onSelected(draggedId);
    if (changes.isNotEmpty) {
      Haptics.press();
      widget.onLayoutChanged(changes);
    }
  }

  void _beginResize(String keyId) {
    final base = _effectivePlacements()[keyId];
    if (base == null) return;
    _resizingId = keyId;
    _resizeBase = base;
    _resizeAccumX = 0;
    _resizeAccumY = 0;
  }

  /// Wendet ein Resize-Ziel [target] für Taste [id] live an: Die
  /// Verdrängung läuft über dieselbe Home-Screen-Regel
  /// ([resolveKeyLayout]) wie beim Ziehen; gespeichert wird erst
  /// beim Loslassen in [_finishResize].
  void _applyResizeTarget(String id, KeyGridPlacement target) {
    final resolved = resolveKeyLayout(
      keys: widget.keys,
      placements: _effectivePlacements(),
      movedKeyId: id,
      target: target,
      gridColumns: _columns,
    );
    final changes = _changedFromProps(resolved);
    setState(() => _overrides = changes);
  }

  void _updateResize({required bool allowX, required bool allowY}) {
    final id = _resizingId;
    final base = _resizeBase;
    if (id == null || base == null) return;
    var colSpan = base.colSpan;
    var rowSpan = base.rowSpan;
    if (allowX && _cellWidth > 0) {
      final steps = (_resizeAccumX / _cellWidth).round();
      colSpan = (base.colSpan + steps).clamp(1, _columns - base.column).toInt();
    }
    if (allowY && _cellHeight > 0) {
      final steps = (_resizeAccumY / _cellHeight).round();
      rowSpan = (base.rowSpan + steps).clamp(1, 3).toInt();
    }
    if (colSpan == base.colSpan && rowSpan == base.rowSpan) return;
    _applyResizeTarget(id, base.copyWith(colSpan: colSpan, rowSpan: rowSpan));
  }

  void _finishResize() {
    final id = _resizingId;
    if (id == null) return;
    final changes = _changedFromProps(_effectivePlacements());
    setState(() {
      _resizingId = null;
      _resizeBase = null;
      _resizeAccumX = 0;
      _resizeAccumY = 0;
      _pinchActive = false;
    });
    if (changes.isNotEmpty) {
      Haptics.press();
      widget.onLayoutChanged(changes);
    }
  }

  // -------------------------------------------------------------------
  // Pinch-to-Resize (Zwei-Finger-Geste auf der gewählten Taste)
  // -------------------------------------------------------------------

  /// Startet ein Pinch-Resize für [keyId]. Gelöscht wird erst in
  /// [_finishResize] (beim Ende der Geste), damit das Speichern in
  /// beiden Resize-Wegen identisch ist.
  void _beginPinchResize(String keyId) {
    _beginResize(keyId);
    if (_resizeBase == null) return;
    _pinchActive = true;
    Haptics.press();
    if (widget.selectedKeyId != keyId) widget.onSelected(keyId);
  }

  /// Bildet die Skalierungsfaktoren der Pinch-Geste auf Zellen ab:
  /// Die aktuelle Pixelbreite/-höhe der Taste wird mit
  /// `horizontalScale`/`verticalScale` (`ScaleUpdateDetails`, in
  /// dieser Flutter-Fassung verfügbar) multipliziert und auf die
  /// nächstgelegene ganze Zellenzahl eingerastet. So entscheidet
  /// dieselbe „halbe Zelle“-Schwelle wie beim Griff-Ziehen, und
  /// seitliches Auseinanderziehen verbreitert, senkrechtes erhöht
  /// die Höhe – unabhängig voneinander.
  void _updatePinchResize(ScaleUpdateDetails details) {
    final id = _resizingId;
    final base = _resizeBase;
    if (!_pinchActive || id == null || base == null) return;
    if (details.pointerCount < 2) return;
    var colSpan = base.colSpan;
    var rowSpan = base.rowSpan;
    final horizontalScale = details.horizontalScale;
    if (horizontalScale.isFinite && horizontalScale > 0 && _cellWidth > 0) {
      final baseWidth =
          base.colSpan * _cellWidth + (base.colSpan - 1) * _spacing;
      final targetWidth = baseWidth * horizontalScale;
      colSpan = ((targetWidth + _spacing) / (_cellWidth + _spacing))
          .round()
          .clamp(1, _columns - base.column)
          .toInt();
    }
    final verticalScale = details.verticalScale;
    if (verticalScale.isFinite && verticalScale > 0 && _cellHeight > 0) {
      final baseHeight =
          base.rowSpan * _cellHeight + (base.rowSpan - 1) * _spacing;
      final targetHeight = baseHeight * verticalScale;
      rowSpan = ((targetHeight + _spacing) / (_cellHeight + _spacing))
          .round()
          .clamp(1, 3)
          .toInt();
    }
    if (colSpan == base.colSpan && rowSpan == base.rowSpan) return;
    _applyResizeTarget(id, base.copyWith(colSpan: colSpan, rowSpan: rowSpan));
  }

  /// Beendet das Pinch-Resize und speichert (wie [_finishResize]).
  /// Der Scale-Recognizer meldet auch das Ende der vorausgehenden
  /// Ein-Finger-Phase; ohne aktives Pinch ist das hier ein No-Op.
  void _finishPinchResize() {
    if (!_pinchActive) return;
    _finishResize();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placements = _effectivePlacements();

    return Semantics(
      label:
          'Raster-Vorschau der Fernbedienung, '
          '${widget.keys.length} Tasten, $_columns Spalten. '
          'Lang drücken und ziehen zum Verschieben. '
          'Zwei Finger auf einer gewählten Taste verändern ihre Größe.',
      container: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = _columns;
          final cellWidth = width > 0
              ? (width - _spacing * (columns - 1)) / columns
              : 64.0;
          final cellHeight = cellWidth;
          _cellWidth = cellWidth;
          _cellHeight = cellHeight;

          var usedRows = 1;
          for (final placement in placements.values) {
            usedRows = math.max(usedRows, placement.endRow);
          }
          // Eine zusätzliche leere Zeile als Drop-Ziel am Ende anbieten.
          final displayRows = widget.keys.isEmpty ? 1 : usedRows + 1;
          final height =
              displayRows * cellHeight + (displayRows - 1) * _spacing;

          double leftFor(int column) => column * (cellWidth + _spacing);
          double topFor(int row) => row * (cellHeight + _spacing);
          double widthFor(int colSpan) =>
              colSpan * cellWidth + (colSpan - 1) * _spacing;
          double heightFor(int rowSpan) =>
              rowSpan * cellHeight + (rowSpan - 1) * _spacing;

          // Exakte Drag-Vorschau: die nach der Verdrängungs-Regel
          // aufgelöste Zielbelegung der aktuellen Drop-Zelle. Nur als
          // Geister-Overlay gezeichnet (siehe unten) – die echten,
          // interaktiven Tasten bleiben an ihren gespeicherten Zellen,
          // damit sich die Drop-Erkennung nicht selbst beeinflusst.
          Map<String, KeyGridPlacement>? dragPreview;
          final draggingId = _draggingId;
          final dropCell = _dropCell;
          final dragSpan = _dragSpan;
          if (draggingId != null && dropCell != null && dragSpan != null) {
            final target = clampKeyGridPlacement(
              KeyGridPlacement(
                row: dropCell.dy.round(),
                column: dropCell.dx.round(),
                colSpan: dragSpan.colSpan,
                rowSpan: dragSpan.rowSpan,
              ),
              columns,
            );
            dragPreview = resolveKeyLayout(
              keys: widget.keys,
              placements: placements,
              movedKeyId: draggingId,
              target: target,
              gridColumns: columns,
            );
          }

          // Gewählte Taste zuletzt zeichnen, damit ihre Griffe obenauf liegen.
          final renderKeys = <IrKey>[
            for (final key in widget.keys)
              if (key.id != widget.selectedKeyId) key,
            for (final key in widget.keys)
              if (key.id == widget.selectedKeyId) key,
          ];

          // Position der Drop-Vorschau in (ggf. gebrochenen) Zellen:
          // die halbzelig eingerastete Vorschau, falls vorhanden,
          // sonst die ganze Zielzelle aus den DragTargets. Nur die
          // Anzeige nutzt die Halbschritte – gespeichert wird die
          // ganze Zelle (siehe `_commitDrop`).
          Offset? previewCell;
          if (_draggingId != null && _dropCell != null && _dragSpan != null) {
            final half = _dropPreviewHalf;
            if (half != null) {
              previewCell = half;
            } else {
              previewCell = Offset(
                _dropCell!.dx
                    .round()
                    .clamp(0, columns - _dragSpan!.colSpan)
                    .toDouble(),
                _dropCell!.dy.round().toDouble(),
              );
            }
          }

          return SizedBox(
            key: _canvasKey,
            height: height,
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
                      left: leftFor(column),
                      top: topFor(row),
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
                // Drop-Vorschau (Rechteck der gezogenen Taste an der Zielzelle).
                if (previewCell != null &&
                    _draggingId != null &&
                    _dragSpan != null)
                  Positioned(
                    left: previewCell.dx * (cellWidth + _spacing),
                    top: previewCell.dy * (cellHeight + _spacing),
                    width: widthFor(_dragSpan!.colSpan),
                    height: heightFor(_dragSpan!.rowSpan),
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
                // Die Tasten selbst.
                for (final key in renderKeys)
                  if (placements.containsKey(key.id))
                    Positioned(
                      left: leftFor(placements[key.id]!.column),
                      top: topFor(placements[key.id]!.row),
                      width: widthFor(placements[key.id]!.colSpan),
                      height: heightFor(placements[key.id]!.rowSpan),
                      child: RepaintBoundary(
                        child: _buildTile(
                          context,
                          scheme,
                          key: key,
                          placement: placements[key.id]!,
                          cellWidth: cellWidth,
                          cellHeight: cellHeight,
                        ),
                      ),
                    ),
                // Geister-Vorschau der verdrängten Nachbarn: zeigt exakt,
                // wohin jede weichende Taste beim Loslassen springt.
                // Rein visuell (IgnorePointer) oberhalb der Tasten.
                if (dragPreview != null)
                  for (final key in widget.keys)
                    if (key.id != draggingId &&
                        dragPreview[key.id] != null &&
                        dragPreview[key.id] != placements[key.id])
                      Positioned(
                        left: leftFor(dragPreview[key.id]!.column),
                        top: topFor(dragPreview[key.id]!.row),
                        width: widthFor(dragPreview[key.id]!.colSpan),
                        height: heightFor(dragPreview[key.id]!.rowSpan),
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: 0.5,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer.withValues(
                                  alpha: 0.5,
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: scheme.primary,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
              ],
            ),
          );
        },
      ),
    );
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
      onAcceptWithDetails: (details) => _commitDrop(details.data, cell),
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
    required KeyGridPlacement placement,
    required double cellWidth,
    required double cellHeight,
  }) {
    final selected = key.id == widget.selectedKeyId;
    final isDragging = key.id == _draggingId;
    final tileWidth =
        placement.colSpan * cellWidth + (placement.colSpan - 1) * _spacing;
    final tileHeight =
        placement.rowSpan * cellHeight + (placement.rowSpan - 1) * _spacing;

    final visual = _tileVisual(key, selected: selected);

    return DragTarget<String>(
      onMove: (details) {
        final span = _dragSpan;
        if (span == null) return;
        // Drop-Zelle ist die verankerte Ecke unter dem Finger bzw. – beim
        // Ablegen auf einer großen Taste – deren linke obere Zelle.
        _setDropCell(
          Offset(placement.column.toDouble(), placement.row.toDouble()),
        );
      },
      onLeave: (data) {
        if (_dropCell ==
            Offset(placement.column.toDouble(), placement.row.toDouble())) {
          _setDropCell(null);
        }
      },
      onAcceptWithDetails: (details) => _commitDrop(
        details.data,
        Offset(placement.column.toDouble(), placement.row.toDouble()),
      ),
      builder: (context, candidateData, rejectedData) {
        return LongPressDraggable<String>(
          data: key.id,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          onDragStarted: () {
            Haptics.press();
            setState(() {
              _draggingId = key.id;
              _dropCell = Offset(
                placement.column.toDouble(),
                placement.row.toDouble(),
              );
              _dragSpan = placement;
              _dropPreviewHalf = Offset(
                placement.column.toDouble(),
                placement.row.toDouble(),
              );
              _dragGrabOffset = null;
            });
            widget.onSelected(key.id);
          },
          // Halbzell-Vorschau folgt dem Finger feiner als die
          // Zellen-DragTargets (siehe `_updateHalfCellPreview`).
          onDragUpdate: (details) =>
              _updateHalfCellPreview(details.globalPosition),
          onDraggableCanceled: (velocity, offset) {
            if (_draggingId == key.id) {
              setState(() {
                _draggingId = null;
                _dropCell = null;
                _dragSpan = null;
                _dropPreviewHalf = null;
                _dragGrabOffset = null;
              });
            }
          },
          onDragEnd: (details) {
            if (_draggingId == key.id) {
              setState(() {
                _draggingId = null;
                _dropCell = null;
                _dragSpan = null;
                _dropPreviewHalf = null;
                _dragGrabOffset = null;
              });
            }
          },
          feedback: SizedBox(
            width: tileWidth,
            height: tileHeight,
            child: _tileVisual(key, selected: true),
          ),
          childWhenDragging: AbsorbPointer(
            child: Opacity(
              opacity: 0.35,
              child: _tileVisual(key, selected: selected),
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                // Pinch-to-Resize nur auf der gewählten Taste: Der
                // Scale-Detektor wird nur dann eingehängt, wenn die
                // Taste gewählt ist – Tippen, Langdruck-Ziehen und
                // Scrollen auf allen anderen Tasten bleiben dadurch
                // unverändert. Während der Geste zählt nur die
                // Zwei-Finger-Phase (siehe _updatePinchResize).
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: selected && !isDragging
                      ? (details) {
                          if (details.pointerCount >= 2) {
                            _beginPinchResize(key.id);
                          }
                        }
                      : null,
                  onScaleUpdate: selected && !isDragging
                      ? _updatePinchResize
                      : null,
                  onScaleEnd: selected && !isDragging
                      ? (_) => _finishPinchResize()
                      : null,
                  child: visual,
                ),
              ),
              if (selected && !isDragging) ...<Widget>[
                // Breiten-Griff (rechte Mitte).
                Positioned(
                  right: -18,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (_) => _beginResize(key.id),
                      onPanUpdate: (details) {
                        _resizeAccumX += details.delta.dx;
                        _updateResize(allowX: true, allowY: false);
                      },
                      onPanEnd: (_) => _finishResize(),
                      onPanCancel: _finishResize,
                      child: _resizeHandle(Icons.keyboard_arrow_right),
                    ),
                  ),
                ),
                // Höhen-Griff (untere Mitte).
                Positioned(
                  bottom: -18,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (_) => _beginResize(key.id),
                      onPanUpdate: (details) {
                        _resizeAccumY += details.delta.dy;
                        _updateResize(allowX: false, allowY: true);
                      },
                      onPanEnd: (_) => _finishResize(),
                      onPanCancel: _finishResize,
                      child: _resizeHandle(Icons.keyboard_arrow_down),
                    ),
                  ),
                ),
                // Ecken-Griff (beide Achsen).
                Positioned(
                  right: -16,
                  bottom: -16,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) => _beginResize(key.id),
                    onPanUpdate: (details) {
                      _resizeAccumX += details.delta.dx;
                      _resizeAccumY += details.delta.dy;
                      _updateResize(allowX: true, allowY: true);
                    },
                    onPanEnd: (_) => _finishResize(),
                    onPanCancel: _finishResize,
                    child: _resizeHandle(Icons.open_in_full, small: true),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _resizeHandle(IconData icon, {bool small = false}) {
    final scheme = Theme.of(context).colorScheme;
    // Sichtbare Scheibe 32 dp (Ecke 28 dp), Trefferbereich volle
    // 44 dp – die Griffe sind Alternative zum Pinch und müssen
    // auch mit dem Finger sicher zu treffen sein.
    final size = small ? 28.0 : 32.0;
    return Tooltip(
      message: small ? 'Breite und Höhe anpassen' : 'Größe anpassen',
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: scheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: scheme.onPrimary, width: 1.5),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.3),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Icon(icon, size: size - 6, color: scheme.onPrimary),
        ),
      ),
    );
  }

  /// Die reine Tasten-Darstellung (ohne Handles) – bewusst dieselbe
  /// Komponente wie in der Remote-Ansicht (`IrButtonTile`), damit
  /// Farbe, Symbol, Text und Form (`buttonShape`, Zeichen-Logik in
  /// `ir_button_tile.dart`) im Editor exakt wie später in der Ansicht
  /// aussehen. Die Auswahl wird als Rahmen darübergelegt.
  Widget _tileVisual(IrKey key, {required bool selected}) {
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

    final tile = IrButtonTile(
      label: labelText,
      iconKey: iconKey,
      // Eine gesetzte Farbe schlägt in IrButtonTile die Akzentfarbe –
      // wie bisher bekommt die Power-Taste ohne Override (und ohne
      // eigene Farbe) ihre Hervorhebung.
      accent: iconKey == 'power' && !hasOverride,
      colorValue: colorValue,
      buttonShape: shape,
      onTap: () {
        Haptics.tap();
        widget.onSelected(key.id);
      },
    );
    if (!selected) return tile;

    // Auswahl-Rahmen über der Taste. Bei den Sonderformen (Dreieck,
    // Raute, Sektor) ist der Rahmen eine abgerundete Annäherung – die
    // gewählte Taste ist zusätzlich über Griffe und Panel eindeutig.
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
/// Minor-Linien: alle Viertelzellen (4 Unterteilungen je Zelle) in
/// dezenter `onSurfaceVariant`-Färbung mit niedriger Alpha.
/// Major-Linien: je ganze Zelle (an den Zellrändern) etwas stärker
/// in der Primary-Farbe des ColorSchemes – modernes Material You
/// statt hartcodiertem «Blueprint»-Blau. Die Linien folgen den
/// tatsächlichen Zellpositionen inklusive Abstand (`spacing`), daher
/// skaliert das Raster bei jedem Spaltenwechsel exakt mit Zellgröße
/// und -lage mit. Gezeichnet wird hinter den (semi-transparenten)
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
  final Color minorColor;
  final Color majorColor;

  const _EditorGridPainter({
    required this.columns,
    required this.rows,
    required this.cellWidth,
    required this.cellHeight,
    required this.spacing,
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

    // Vertikale Linien: je Spalte Viertel-Schritte innerhalb der
    // Zelle, die Zellkante als Major-Linie. Dazu die rechte Kante
    // der letzten Spalte, damit das Raster geschlossen wirkt.
    for (var column = 0; column < columns; column++) {
      final left = column * (cellWidth + spacing);
      for (var step = 0; step < _subdivisions; step++) {
        final x = left + step * cellWidth / _subdivisions;
        canvas.drawLine(
          Offset(x, 0),
          Offset(x, size.height),
          step == 0 ? majorPaint : minorPaint,
        );
      }
    }
    final rightEdge = columns * cellWidth + (columns - 1) * spacing;
    canvas.drawLine(Offset(rightEdge, 0), Offset(rightEdge, size.height), majorPaint);

    // Horizontale Linien analog (Zeilen × Viertel-Schritte).
    for (var row = 0; row < rows; row++) {
      final top = row * (cellHeight + spacing);
      for (var step = 0; step < _subdivisions; step++) {
        final y = top + step * cellHeight / _subdivisions;
        canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          step == 0 ? majorPaint : minorPaint,
        );
      }
    }
    final bottomEdge = rows * cellHeight + (rows - 1) * spacing;
    canvas.drawLine(Offset(0, bottomEdge), Offset(size.width, bottomEdge), majorPaint);
  }

  @override
  bool shouldRepaint(_EditorGridPainter oldDelegate) =>
      oldDelegate.columns != columns ||
      oldDelegate.rows != rows ||
      oldDelegate.cellWidth != cellWidth ||
      oldDelegate.cellHeight != cellHeight ||
      oldDelegate.spacing != spacing ||
      oldDelegate.minorColor != minorColor ||
      oldDelegate.majorColor != majorColor;
}
