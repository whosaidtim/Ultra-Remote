import '../models/ir_signal.dart';

/// Eingabetyp eines Protokollfeldes (steuert die Darstellung in der UI).
enum IrFieldType {
  /// HEX-Eingabe (z. B. Adresse oder Kommando).
  hex,

  /// Dezimale Ganzzahl.
  intDecimal,

  /// Wahrheitswert (Schalter).
  boolValue,

  /// Auswahl aus [IrFieldDef.options].
  choice,

  /// Freitext.
  text,
}

/// Beschreibung eines einzelnen Eingabefeldes eines IR-Protokolls.
class IrFieldDef {
  final String id;
  final String label;

  /// Kurzer Hinweis, der im Eingabefeld als Platzhalter erscheint.
  final String? hint;

  /// Erläuterung unter dem Eingabefeld.
  final String? helperText;
  final IrFieldType type;
  final bool required;
  final Object? defaultValue;

  /// Erlaubte Wertespanne bei Zahlenfeldern (hex oder dezimal).
  final int? min;
  final int? max;

  /// Maximale Textlänge (in Zeichen) für die Eingabe.
  final int? maxLength;
  final int? maxLines;
  final List<String> options;

  const IrFieldDef({
    required this.id,
    required this.label,
    required this.type,
    this.hint,
    this.helperText,
    this.required = false,
    this.defaultValue,
    this.min,
    this.max,
    this.maxLength,
    this.maxLines = 1,
    this.options = const <String>[],
  });
}

/// Beschreibt ein IR-Protokoll für UI und Registry.
class IrProtocolDefinition {
  /// Eindeutige, technische Kennung (z. B. `nec`, `samsung32`).
  final String id;

  /// Anzeigename in der Oberfläche.
  final String displayName;

  /// Deutsche Kurzbeschreibung (Wellenform, Frequenz, Besonderheiten).
  final String? description;
  final int defaultFrequencyHz;
  final List<IrFieldDef> fields;

  const IrProtocolDefinition({
    required this.id,
    required this.displayName,
    required this.defaultFrequencyHz,
    required this.fields,
    this.description,
  });
}

/// Schnittstelle aller Protokoll-Encoder.
abstract class IrProtocolEncoder {
  const IrProtocolEncoder();

  IrProtocolDefinition get definition;

  String get id => definition.id;

  /// Kodiert die übergebenen Parameter in ein sendbares Signal.
  ///
  /// Wirft [IrValidationException] mit einer deutschen Fehlermeldung, wenn
  /// Eingaben fehlen oder ungültig sind. Mit [preview] = true werden
  /// Zustände wie Toggle-Bits nicht verändert (Vorschau/Test).
  IrSignal encode(Map<String, dynamic> params, {bool preview = false});
}
