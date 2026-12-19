import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Denon (38 kHz): 13-Bit-Nutzdaten (5 Bit Adresse + 8 Bit Kommando).
///
/// Die HEX-Eingabe (4 Zeichen) enthält die 13 Wire-Bits MSB zuerst; die
/// letzten drei Bit bleiben ungenutzt (wie im Referenzprojekt). Gesendet
/// werden drei Blöcke: normal, invertiertes Kommando, normal – jeweils mit
/// 280 µs Puls und 860/1720 µs Pause sowie Abschlusspause von 43,56 ms.
class DenonEncoder extends IrProtocolEncoder {
  static const protocolId = 'denon';

  const DenonEncoder();

  static const int _carrierHz = 38000;
  static const int _markUs = 280;
  static const int _zeroSpaceUs = 860;
  static const int _oneSpaceUs = 1720;
  static const int _tailGapUs = 43560;

  static const List<int> _pre = <int>[
    _markUs, _zeroSpaceUs,
    _markUs, _zeroSpaceUs,
    _markUs, _tailGapUs,
  ];
  static const List<int> _post = <int>[
    _markUs, _oneSpaceUs,
    _markUs, _oneSpaceUs,
    _markUs, _tailGapUs,
  ];

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Denon',
    defaultFrequencyHz: _carrierHz,
    description:
        'Denon bei 38 kHz: 13-Bit-Code (4 HEX-Zeichen, 5 Bit Adresse + '
        '8 Bit Kommando, MSB zuerst). Normaler Block, invertierter Block '
        'und normaler Block mit je 43,56 ms Abschlusspause.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'hex',
        label: 'Code (HEX, 4 Zeichen)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 1A20',
        helperText:
            '4 HEX-Zeichen in Sende-Reihenfolge; die ersten 13 Bit sind Adresse und Kommando.',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final value = readHexInt(params, 'hex', label: 'Code (HEX)', max: 0xFFFF);
    final bits13 = msbBits(value, 16).sublist(0, 13);
    final first5 = bits13.sublist(0, 5);
    final next8 = bits13.sublist(5);
    final normal = <int>[...first5, ...next8];
    final inverted = <int>[
      ...first5,
      ...next8.map((bit) => bit == 0 ? 1 : 0),
    ];

    final pattern = <int>[];
    void appendBits(List<int> bits) {
      for (final bit in bits) {
        pattern
          ..add(_markUs)
          ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
      }
    }

    appendBits(normal);
    pattern.addAll(_pre);
    appendBits(inverted);
    pattern.addAll(_post);
    appendBits(normal);
    pattern.addAll(_pre);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
