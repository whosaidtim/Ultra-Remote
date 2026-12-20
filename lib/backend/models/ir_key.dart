import 'ir_code.dart';

/// Form (Umriss) einer Taste im Tastenraster.
///
/// Die kanonische Kennung ([id]) ist snake_case und wird in Datenbank,
/// Codec und Oberfläche verwendet. Unbekannte oder fehlende Kennungen
/// fallen auf [IrButtonShape.rounded] zurück.
enum IrButtonShape {
  /// Abgerundetes Rechteck (bisheriges Aussehen, Standard).
  rounded('rounded', 'Abgerundet'),

  /// Scharfkantiges Rechteck.
  rect('rect', 'Rechteck'),

  /// Stadium/Kapsel.
  pill('pill', 'Kapsel'),

  /// Kreis/Ellipse, an die Spannen der Taste angepasst.
  circle('circle', 'Kreis'),

  /// Horizontaler Halbkreis (oben oder unten).
  semi('semi', 'Halbkreis'),

  /// Dreieck mit Spitze oben.
  triUp('tri_up', 'Dreieck oben'),

  /// Dreieck mit Spitze unten (Segment zeigt zur Mitte unten).
  triDown('tri_down', 'Dreieck unten'),

  /// Dreieck mit Spitze links.
  triLeft('tri_left', 'Dreieck links'),

  /// Dreieck mit Spitze rechts (Segment zeigt zur Mitte rechts).
  triRight('tri_right', 'Dreieck rechts'),

  /// Raute.
  diamond('diamond', 'Raute'),

  /// Tortensektor als Quadrant: Segment oben rechts (Scheiben-Viertel).
  wedgeUp('wedge_up', 'Sektor oben rechts'),

  /// Tortensektor als Quadrant: Segment unten links (Scheiben-Viertel).
  wedgeDown('wedge_down', 'Sektor unten links'),

  /// Tortensektor als Quadrant: Segment oben links (Scheiben-Viertel).
  wedgeLeft('wedge_left', 'Sektor oben links'),

  /// Tortensektor als Quadrant: Segment unten rechts (Scheiben-Viertel).
  wedgeRight('wedge_right', 'Sektor unten rechts');

  /// In Datenbank und Codec gespeicherte Kennung.
  final String id;

  /// Deutsche Bezeichnung für die Oberfläche.
  final String label;

  const IrButtonShape(this.id, this.label);

  /// Ermittelt die Form zur Kennung; unbekannt/fehlend → [rounded].
  ///
  /// Alias für Altwerte: Die früher vorhandenen Kennungen `'triangle'`
  /// und `'wedge'` (z. B. auf dem Gerät gespeicherte oder in Exporten
  /// enthaltene Tasten) werden weiterhin auf [triUp] bzw. [wedgeUp]
  /// abgebildet statt auf [rounded] zu fallen. [normalize] nutzt diese
  /// Methode und gilt damit mit.
  static IrButtonShape fromId(String? id) {
    if (id == 'triangle') return IrButtonShape.triUp;
    if (id == 'wedge') return IrButtonShape.wedgeUp;
    for (final shape in IrButtonShape.values) {
      if (shape.id == id) return shape;
    }
    return IrButtonShape.rounded;
  }

  /// Normalisiert eine Kennung auf eine kanonische ID
  /// (unbekannt/fehlend → `'rounded'`).
  static String normalize(String? id) => fromId(id).id;
}

/// Eine einzelne Taste einer Fernbedienung mit ihrem IR-Signal.
class IrKey {
  final String id;
  final String remoteId;
  final String label;

  /// Symbolschlüssel (siehe `icon_catalog.dart`); `null` = Standardsymbol.
  final String? iconKey;

  /// Position im Tastenraster (aufsteigend).
  final int position;

  /// Zeile im WYSIWYG-Raster (0-basiert).
  final int gridRow;

  /// Spalte im WYSIWYG-Raster (0-basiert).
  final int gridColumn;

  /// Breite der Taste in Rasterzellen (mindestens 1).
  final int colSpan;

  /// Höhe der Taste in Rasterzellen (mindestens 1).
  final int rowSpan;

  /// Eigene Farbe der Taste als ARGB-Wert; `null` = Standardfarbe.
  final int? colorValue;

  /// Form der Taste als Kennung aus [IrButtonShape] (z. B. `'rounded'`
  /// für das abgerundete Rechteck, der Standard).
  ///
  /// Gespeichert wird bewusst die String-Kennung, damit Datenbank und
  /// Codec stringbasiert bleiben; zur Auswertung [IrButtonShape.fromId]
  /// auf diesen Wert anwenden.
  final String buttonShape;

  /// Freiform-Position: linke Kante in Spalten-Einheiten (Ursprung
  /// (0, 0) oben links des Rasters, z. B. 1.5 = anderthalb Spalten von
  /// links); `null` = kein Freiform-Layout, das ganzzahlige Raster aus
  /// [gridColumn]/[gridRow] gilt.
  final double? freeX;

  /// Freiform-Position: obere Kante in Zeilen-Einheiten; `null` = kein
  /// Freiform-Layout (siehe [freeX]).
  final double? freeY;

  /// Freiform-Breite in Spalten-Einheiten (z. B. 1.25); `null` = aus
  /// [colSpan] ableiten.
  final double? freeW;

  /// Freiform-Höhe in Zeilen-Einheiten; `null` = aus [rowSpan] ableiten.
  final double? freeH;

  /// Ob die Bezeichnung der Taste angezeigt wird (Standard `true`).
  final bool showLabel;

  /// Das gesendete IR-Signal.
  final IrCode code;
  final DateTime createdAt;

  /// Form als Enum-Wert (äquivalent zu `IrButtonShape.fromId(buttonShape)`).
  IrButtonShape get shape => IrButtonShape.fromId(buttonShape);

  /// `true`, wenn eine Freiform-Position gesetzt ist (`freeX` und
  /// `freeY` beide nicht `null`).
  bool get hasFreeformLayout => freeX != null && freeY != null;

  /// Effektive linke Kante: [freeX], sonst [gridColumn] als Wert.
  double get effectiveX => freeX ?? gridColumn.toDouble();

  /// Effektive obere Kante: [freeY], sonst [gridRow] als Wert.
  double get effectiveY => freeY ?? gridRow.toDouble();

  /// Effektive Breite: [freeW], sonst [colSpan] als Wert.
  double get effectiveW => freeW ?? colSpan.toDouble();

  /// Effektive Höhe: [freeH], sonst [rowSpan] als Wert.
  double get effectiveH => freeH ?? rowSpan.toDouble();

  const IrKey({
    required this.id,
    required this.remoteId,
    required this.label,
    required this.position,
    required this.code,
    required this.createdAt,
    this.iconKey,
    this.gridRow = 0,
    this.gridColumn = 0,
    this.colSpan = 1,
    this.rowSpan = 1,
    this.colorValue,
    this.buttonShape = 'rounded',
    this.freeX,
    this.freeY,
    this.freeW,
    this.freeH,
    this.showLabel = true,
  });

  /// Kopie mit Änderungen. Mit [clearFreeform] = `true` werden
  /// `freeX`/`freeY`/`freeW`/`freeH` auf `null` zurückgesetzt (ganzzahliges
  /// Raster gilt wieder); das hat Vorrang vor den `free*`-Parametern.
  IrKey copyWith({
    String? label,
    String? iconKey,
    bool clearIcon = false,
    int? position,
    int? gridRow,
    int? gridColumn,
    int? colSpan,
    int? rowSpan,
    int? colorValue,
    bool clearColor = false,
    String? buttonShape,
    double? freeX,
    double? freeY,
    double? freeW,
    double? freeH,
    bool clearFreeform = false,
    bool? showLabel,
    IrCode? code,
  }) {
    return IrKey(
      id: id,
      remoteId: remoteId,
      label: label ?? this.label,
      iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
      position: position ?? this.position,
      gridRow: gridRow ?? this.gridRow,
      gridColumn: gridColumn ?? this.gridColumn,
      colSpan: colSpan ?? this.colSpan,
      rowSpan: rowSpan ?? this.rowSpan,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      buttonShape:
          IrButtonShape.normalize(buttonShape ?? this.buttonShape),
      freeX: clearFreeform ? null : (freeX ?? this.freeX),
      freeY: clearFreeform ? null : (freeY ?? this.freeY),
      freeW: clearFreeform ? null : (freeW ?? this.freeW),
      freeH: clearFreeform ? null : (freeH ?? this.freeH),
      showLabel: showLabel ?? this.showLabel,
      code: code ?? this.code,
      createdAt: createdAt,
    );
  }
}
