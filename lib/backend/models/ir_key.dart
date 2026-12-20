import 'ir_code.dart';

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

  /// Das gesendete IR-Signal.
  final IrCode code;
  final DateTime createdAt;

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
      code: code ?? this.code,
      createdAt: createdAt,
    );
  }
}
