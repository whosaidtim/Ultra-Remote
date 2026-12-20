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

  /// Dreieck.
  triangle('triangle', 'Dreieck'),

  /// Raute.
  diamond('diamond', 'Raute'),

  /// Torten-/Sektorform für D-Pad-Segmente.
  wedge('wedge', 'Sektor');

  /// In Datenbank und Codec gespeicherte Kennung.
  final String id;

  /// Deutsche Bezeichnung für die Oberfläche.
  final String label;

  const IrButtonShape(this.id, this.label);

  /// Ermittelt die Form zur Kennung; unbekannt/fehlend → [rounded].
  static IrButtonShape fromId(String? id) {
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

  /// Das gesendete IR-Signal.
  final IrCode code;
  final DateTime createdAt;

  /// Form als Enum-Wert (äquivalent zu `IrButtonShape.fromId(buttonShape)`).
  IrButtonShape get shape => IrButtonShape.fromId(buttonShape);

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
  });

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
      code: code ?? this.code,
      createdAt: createdAt,
    );
  }
}
