import 'ir_code.dart';

/// Ein Makro: führt mehrere IR-Befehle mit Pausen nacheinander aus.
class Macro {
  final String id;
  final String name;
  final String iconKey;
  final String? description;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Macro({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.createdAt,
    required this.updatedAt,
    this.description,
  });

  Macro copyWith({
    String? name,
    String? iconKey,
    String? description,
    bool clearDescription = false,
    DateTime? updatedAt,
  }) {
    return Macro(
      id: id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      description: clearDescription ? null : (description ?? this.description),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Ein einzelner Befehl innerhalb eines Makros.
///
/// Der Befehl speichert eine Kopie des IR-Signals, damit das Makro auch dann
/// funktioniert, wenn die ursprüngliche Fernbedienung oder Taste gelöscht
/// wurde. [delayMsAfter] ist die Pause nach diesem Befehl in Millisekunden.
class MacroStep {
  final String id;
  final String macroId;
  final int position;
  final String label;
  final IrCode code;
  final int delayMsAfter;

  const MacroStep({
    required this.id,
    required this.macroId,
    required this.position,
    required this.label,
    required this.code,
    required this.delayMsAfter,
  });

  MacroStep copyWith({
    int? position,
    String? label,
    IrCode? code,
    int? delayMsAfter,
  }) {
    return MacroStep(
      id: id,
      macroId: macroId,
      position: position ?? this.position,
      label: label ?? this.label,
      code: code ?? this.code,
      delayMsAfter: delayMsAfter ?? this.delayMsAfter,
    );
  }
}

/// Makro samt geordneter Schrittliste.
class MacroWithSteps {
  final Macro macro;
  final List<MacroStep> steps;

  const MacroWithSteps({required this.macro, required this.steps});

  /// Gesamtdauer inklusive aller Pausen in Millisekunden.
  int get estimatedDurationMs =>
      steps.fold<int>(0, (sum, step) => sum + step.delayMsAfter);
}
