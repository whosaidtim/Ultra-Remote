import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Sharp (38 kHz): 15-Bit-Rahmen mit Kommando-Invertierung und Prüfblock.
///
/// Die HEX-Eingabe (4 Zeichen) enthält die ersten 13 Wire-Bits in
/// Sende-Reihenfolge (wie im Referenzprojekt). Der Encoder sendet drei
/// Blöcke: normal, invertiertes Kommando, normal, jeweils mit den
/// Sharp-typischen Pausen- und Prüfbits.
class SharpEncoder extends IrProtocolEncoder {
  static const protocolId = 'sharp';

  const SharpEncoder();

  static const int _carrierHz = 38000;

  // Bausteine: [Puls, Pause] in Mikrosekunden.
  static const List<int> _bitZero = <int>[280, 860];
  static const List<int> _bitOne = <int>[280, 1720];
  static const List<int> _tail = <int>[280, 43560];
  static const List<int> _blockD = <int>[280, 1720, 280, 860, ..._tail];
  static const List<int> _blockE = <int>[280, 860, 280, 1720, ..._tail];

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Sharp',
    defaultFrequencyHz: _carrierHz,
    description:
        'Sharp bei 38 kHz: 15-Bit-Rahmen (13 Bit Adresse/Kommando plus '
        'Prüfbits), gesendet als Normal-, Invertiert- und Normal-Block. '
        'Eingabe: 4 HEX-Zeichen in Sende-Reihenfolge (13 Wire-Bits).',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'hex',
        label: 'Code (HEX, 13 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 5AA0',
        helperText: '4 HEX-Zeichen; die ersten 13 Bit sind Adresse und Kommando.',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final value = readHexInt(params, 'hex', label: 'Code (HEX)', max: 0xFFFF);
    final first13 = msbBits(value, 16).sublist(0, 13);
    final second13 = <int>[
      ...first13.sublist(0, 5),
      ...first13.sublist(5).map((bit) => bit == 0 ? 1 : 0),
    ];

    final pattern = <int>[];
    void appendBits(List<int> bits) {
      for (final bit in bits) {
        pattern.addAll(bit == 0 ? _bitZero : _bitOne);
      }
    }

    appendBits(first13);
    pattern.addAll(_blockD);
    appendBits(second13);
    pattern.addAll(_blockE);
    appendBits(first13);
    pattern.addAll(_blockD);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
