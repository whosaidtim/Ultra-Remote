import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// RCA (38 kHz): 4-Bit-Adresse und 8-Bit-Kommando mit Invertierung.
///
/// 24 Bit, LSB-first: Adresse (4), Kommando (8), ~Adresse (4), ~Kommando (8).
/// Vorspann 4000/4000 µs, Puls 500 µs, Pause 1000 µs (0) bzw. 2000 µs (1),
/// Abschlusspuls 500 µs und 8 ms Pause. Entspricht dem Flipper-Protokoll
/// „RCA“.
class RcaEncoder extends IrProtocolEncoder {
  static const protocolId = 'rca';

  const RcaEncoder();

  static const int _carrierHz = 38000;
  static const int _preambleMarkUs = 4000;
  static const int _preambleSpaceUs = 4000;
  static const int _bitMarkUs = 500;
  static const int _zeroSpaceUs = 1000;
  static const int _oneSpaceUs = 2000;
  static const int _gapUs = 8000;

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'RCA',
    defaultFrequencyHz: _carrierHz,
    description:
        'RCA bei 38 kHz mit 4-Bit-Adresse und 8-Bit-Kommando: Adresse, '
        'Kommando, invertierte Adresse und invertiertes Kommando (24 Bit, '
        'LSB-first). Entspricht Flipper „RCA“.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX, 4 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 0F',
        helperText: '4-Bit-Adresse (0–F).',
        maxLength: 2,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 54',
        helperText: '8-Bit-Kommando (00–FF).',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexNibble(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 4),
      ...lsbBits(command, 8),
      ...lsbBits((~address) & 0x0F, 4),
      ...lsbBits((~command) & 0xFF, 8),
    ];

    final pattern = <int>[_preambleMarkUs, _preambleSpaceUs];
    for (final bit in bits) {
      pattern
        ..add(_bitMarkUs)
        ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
    }
    pattern
      ..add(_bitMarkUs)
      ..add(_gapUs);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
