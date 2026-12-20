import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../backend/models/ir_key.dart';
import '../../backend/util/button_naming.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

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
  final columns = gridColumns.clamp(2, 6).toInt();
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
  final columns = gridColumns.clamp(2, 6).toInt();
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
  final columns = gridColumns.clamp(2, 6).toInt();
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
  final columns = gridColumns.clamp(2, 6).toInt();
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

/// Laufzeit-Vorschau eines Erscheinungsbilds (Text/Symbol/Farbe) für eine
/// Taste, z. B. während der Eingabe im Bearbeitungs-Panel. Sobald der
/// gespeicherte Wert der Vorschau entspricht, wird sie verworfen.
class KeyAppearanceOverride {
  final String label;
  final String? iconKey;
  final int? colorValue;

  const KeyAppearanceOverride({
    required this.label,
    required this.iconKey,
    required this.colorValue,
  });
}

/// WYSIWYG-Raster-Vorschau einer Fernbedienung für den Editor.
///
/// Zeichnet jede Taste an ihrer Rasterzelle ([IrKey.gridRow]/
/// [gridColumn]/[colSpan]/[rowSpan]) in einem Raster mit [gridColumns]
/// Spalten; freie Zellen bleiben leer. Interaktion:
/// - Tippen wählt eine Taste aus ([onSelected]).
/// - Langdruck-Ziehen verschiebt eine Taste auf eine Zielzelle; andere
///   Tasten weichen nach der Home-Screen-Regel aus ([resolveKeyLayout]).
/// - Die gewählte Taste zeigt Resize-Griffe rechts/unten und in der
///   rechten unteren Ecke (live während des Ziehens der Griffe).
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

  int get _columns => widget.gridColumns.clamp(2, 6).toInt();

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
    }
    if (_resizingId != null &&
        !widget.keys.any((key) => key.id == _resizingId)) {
      _resizingId = null;
      _resizeBase = null;
    }
  }

  void _setDropCell(Offset? cell) {
    if (_dropCell == cell) return;
    setState(() => _dropCell = cell);
  }

  /// Beendet einen Drop: Zielzelle auflösen, Verdrängung anwenden und die
  /// geänderten Platzierungen als lokale Vorschau + per Callback melden.
  void _commitDrop(String draggedId, Offset targetCell) {
    final placements = _effectivePlacements();
    final span = placements[draggedId];
    if (span == null) return;
    final target = clampKeyGridPlacement(
      KeyGridPlacement(
        row: targetCell.dy.toInt(),
        column: targetCell.dx.toInt(),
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
    final target = base.copyWith(colSpan: colSpan, rowSpan: rowSpan);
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

  void _finishResize() {
    final id = _resizingId;
    if (id == null) return;
    final changes = _changedFromProps(_effectivePlacements());
    setState(() {
      _resizingId = null;
      _resizeBase = null;
      _resizeAccumX = 0;
      _resizeAccumY = 0;
    });
    if (changes.isNotEmpty) {
      Haptics.press();
      widget.onLayoutChanged(changes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placements = _effectivePlacements();

    return Semantics(
      label:
          'Raster-Vorschau der Fernbedienung, '
          '${widget.keys.length} Tasten, $_columns Spalten. '
          'Lang drücken und ziehen zum Verschieben.',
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

          // Gewählte Taste zuletzt zeichnen, damit ihre Griffe obenauf liegen.
          final renderKeys = <IrKey>[
            for (final key in widget.keys)
              if (key.id != widget.selectedKeyId) key,
            for (final key in widget.keys)
              if (key.id == widget.selectedKeyId) key,
          ];

          return SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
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
                if (_draggingId != null &&
                    _dropCell != null &&
                    _dragSpan != null)
                  Positioned(
                    left: leftFor(
                      _dropCell!.dx.toInt().clamp(
                        0,
                        columns - _dragSpan!.colSpan,
                      ),
                    ),
                    top: topFor(_dropCell!.dy.toInt()),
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
        return DecoratedBox(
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

    final visual = _tileVisual(key, placement, selected: selected);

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
            });
            widget.onSelected(key.id);
          },
          onDraggableCanceled: (velocity, offset) {
            if (_draggingId == key.id) {
              setState(() {
                _draggingId = null;
                _dropCell = null;
                _dragSpan = null;
              });
            }
          },
          onDragEnd: (details) {
            if (_draggingId == key.id) {
              setState(() {
                _draggingId = null;
                _dropCell = null;
                _dragSpan = null;
              });
            }
          },
          feedback: SizedBox(
            width: tileWidth,
            height: tileHeight,
            child: Material(
              color: Colors.transparent,
              elevation: 6,
              shadowColor: scheme.shadow.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(18),
              child: _tileVisual(key, placement, selected: true),
            ),
          ),
          childWhenDragging: Opacity(
            opacity: 0.35,
            child: _tileVisual(key, placement, selected: selected),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: InkWell(
                  onTap: () {
                    Haptics.tap();
                    widget.onSelected(key.id);
                  },
                  borderRadius: BorderRadius.circular(18),
                  child: visual,
                ),
              ),
              if (selected && !isDragging) ...<Widget>[
                // Breiten-Griff (rechte Mitte).
                Positioned(
                  right: -11,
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
                  bottom: -11,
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
                  right: -11,
                  bottom: -11,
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
    final size = small ? 24.0 : 28.0;
    return Tooltip(
      message: small ? 'Breite und Höhe anpassen' : 'Größe anpassen',
      child: Container(
        width: size + 10,
        height: size + 10,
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

  /// Die reine Tasten-Darstellung (ohne Handles), wie in der Remote-Ansicht.
  Widget _tileVisual(
    IrKey key,
    KeyGridPlacement placement, {
    required bool selected,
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
    final icon = IconCatalog.keyIcon(iconKey);

    final Color background;
    final Color foreground;
    final Color iconColor;
    if (colorValue != null) {
      final custom = Color(colorValue);
      background = custom;
      final onCustom = custom.computeLuminance() > 0.55
          ? Colors.black
          : Colors.white;
      foreground = onCustom;
      iconColor = onCustom;
    } else if (iconKey == 'power' && !hasOverride) {
      background = scheme.errorContainer;
      foreground = scheme.onErrorContainer;
      iconColor = scheme.onErrorContainer;
    } else {
      background = scheme.surfaceContainerHigh;
      foreground = scheme.onSurface;
      iconColor = scheme.primary;
    }

    final iconSize = (placement.colSpan >= 2 || placement.rowSpan >= 2)
        ? 30.0
        : 24.0;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.4),
          width: selected ? 2.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: iconSize, color: iconColor),
                if (labelText.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 5),
                  Text(
                    labelText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                      color: foreground,
                    ),
                  ),
                ],
              ] else
                Text(
                  labelText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: labelText.trim().length <= 2 ? 22 : 13,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                    color: foreground,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
