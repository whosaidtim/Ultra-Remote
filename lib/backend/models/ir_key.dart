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
  });

  IrKey copyWith({
    String? label,
    String? iconKey,
    bool clearIcon = false,
    int? position,
    IrCode? code,
  }) {
    return IrKey(
      id: id,
      remoteId: remoteId,
      label: label ?? this.label,
      iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
      position: position ?? this.position,
      code: code ?? this.code,
      createdAt: createdAt,
    );
  }
}
