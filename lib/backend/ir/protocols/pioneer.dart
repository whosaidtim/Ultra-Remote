import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Pioneer (40 kHz): Adresse, ~Adresse, Kommando, ~Kommando (LSB-first).
///
/// Vorspann 8500/4225 µs, Puls 500 µs, Pause 500/1500 µs, Abschlusspuls
/// 500 µs und 26 ms Pause. Der Rahmen wird zweimal gesendet (wie bei
/// Flipper). Entspricht dem Flipper-Protokoll „Pioneer“.
class PioneerEncoder extends IrProtocolEncoder {
  static const protocolId = 'pioneer';

  const PioneerEncoder();

  static const int _carrierHz = 40000;
  static const int _preambleMarkUs = 8500;
  static const int _preambleSpaceUs = 4225;
  static const int _bitMarkUs = 500;
  static const int _zeroSpaceUs = 500;
  static const int _oneSpaceUs = 1500;
  static const int _gapUs = 26000;

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Pioneer',
    defaultFrequencyHz: _carrierHz,
    description:
        'Pioneer bei 40 kHz mit 8-Bit-Adresse und 8-Bit-Kommando: Adresse, '
        'invertierte Adresse, Kommando, invertiertes Kommando (LSB-first), '
        'zweimal gesendet. Entspricht Flipper „Pioneer“.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. A5',
        helperText: '8-Bit-Adresse (00–FF).',
        maxLength: 4,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 1C',
        helperText: '8-Bit-Kommando (00–FF).',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexByte(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bytes = <int>[
      address,
      (~address) & 0xFF,
      command,
      (~command) & 0xFF,
    ];

    final frame = <int>[_preambleMarkUs, _preambleSpaceUs];
    for (final byte in bytes) {
      for (final bit in lsbBits(byte, 8)) {
        frame
          ..add(_bitMarkUs)
          ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
      }
    }
    frame
      ..add(_bitMarkUs)
      ..add(_gapUs);

    return IrSignal(
      frequencyHz: _carrierHz,
      pattern: <int>[...frame, ...frame],
    );
  }
}
