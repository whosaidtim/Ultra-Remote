import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Sony SIRC (12, 15 und 20 Bit) bei 40 kHz.
///
/// Rahmen: Vorspann 2400/600 µs, danach 7 Kommando-Bits und 5, 8 bzw. 13
/// Adress-Bits (LSB-first). Ein `1`-Bit ist ein 1200-µs-Puls, ein `0`-Bit
/// ein 600-µs-Puls, gefolgt von jeweils 600 µs Pause. Jeder Rahmen wird auf
/// 45 ms aufgefüllt und dreimal gesendet (wie bei Flipper und im
/// Referenzprojekt).

const int _sircCarrierHz = 40000;
const int _sircPreambleMark = 2400;
const int _sircPreambleSpace = 600;
const int _sircOneMark = 1200;
const int _sircZeroMark = 600;
const int _sircBitSpace = 600;
const int _sircFrameUs = 45000;
const int _sircFrames = 3;

abstract class _SircBaseEncoder extends IrProtocolEncoder {
  final int addressBits;
  final int bitCount;
  final int maxAddress;

  const _SircBaseEncoder({
    required this.addressBits,
    required this.bitCount,
  }) : maxAddress = (1 << addressBits) - 1;

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address =
        readHexInt(params, 'address', label: 'Adresse', max: maxAddress);
    final command =
        readHexInt(params, 'command', label: 'Kommando', max: 0x7F);

    final bits = <int>[
      ...lsbBits(command, 7),
      ...lsbBits(address, addressBits),
    ];

    final frame = <int>[_sircPreambleMark, _sircPreambleSpace];
    for (final bit in bits) {
      frame
        ..add(bit == 1 ? _sircOneMark : _sircZeroMark)
        ..add(_sircBitSpace);
    }
    // Die letzte Pause entfällt; stattdessen wird der Rahmen auf 45 ms
    // aufgefüllt.
    frame.removeLast();
    padToTotal(frame, _sircFrameUs);

    final pattern = <int>[];
    for (var i = 0; i < _sircFrames; i++) {
      pattern.addAll(frame);
    }
    return IrSignal(frequencyHz: _sircCarrierHz, pattern: pattern);
  }
}

const IrFieldDef _commandField = IrFieldDef(
  id: 'command',
  label: 'Kommando (HEX, 7 Bit)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 15',
  helperText: '7-Bit-Kommando (00–7F).',
  maxLength: 2,
);

const IrProtocolDefinition _sirc12Definition = IrProtocolDefinition(
  id: 'sirc12',
  displayName: 'Sony SIRC-12',
  defaultFrequencyHz: _sircCarrierHz,
  description:
      'Sony SIRC mit 5-Bit-Adresse und 7-Bit-Kommando (12 Bit) bei 40 kHz. '
      'Drei Rahmen à 45 ms. Entspricht Flipper „SIRC“.',
  fields: <IrFieldDef>[
    IrFieldDef(
      id: 'address',
      label: 'Adresse (HEX, 5 Bit)',
      type: IrFieldType.hex,
      required: true,
      hint: 'z. B. 01',
      helperText: '5-Bit-Adresse (00–1F).',
      maxLength: 4,
    ),
    _commandField,
  ],
);

const IrProtocolDefinition _sirc15Definition = IrProtocolDefinition(
  id: 'sirc15',
  displayName: 'Sony SIRC-15',
  defaultFrequencyHz: _sircCarrierHz,
  description:
      'Sony SIRC mit 8-Bit-Adresse und 7-Bit-Kommando (15 Bit) bei 40 kHz. '
      'Drei Rahmen à 45 ms. Entspricht Flipper „SIRC15“.',
  fields: <IrFieldDef>[
    IrFieldDef(
      id: 'address',
      label: 'Adresse (HEX, 8 Bit)',
      type: IrFieldType.hex,
      required: true,
      hint: 'z. B. 30',
      helperText: '8-Bit-Adresse (00–FF).',
      maxLength: 4,
    ),
    _commandField,
  ],
);

const IrProtocolDefinition _sirc20Definition = IrProtocolDefinition(
  id: 'sirc20',
  displayName: 'Sony SIRC-20',
  defaultFrequencyHz: _sircCarrierHz,
  description:
      'Sony SIRC mit 13-Bit-Adresse und 7-Bit-Kommando (20 Bit) bei 40 kHz. '
      'Drei Rahmen à 45 ms. Entspricht Flipper „SIRC20“.',
  fields: <IrFieldDef>[
    IrFieldDef(
      id: 'address',
      label: 'Adresse (HEX, 13 Bit)',
      type: IrFieldType.hex,
      required: true,
      hint: 'z. B. 1A07',
      helperText: '13-Bit-Adresse (0000–1FFF).',
      maxLength: 4,
    ),
    _commandField,
  ],
);

/// Sony SIRC-12: 5-Bit-Adresse, 7-Bit-Kommando (12 Bit).
class Sirc12Encoder extends _SircBaseEncoder {
  static const protocolId = 'sirc12';

  const Sirc12Encoder() : super(addressBits: 5, bitCount: 12);

  @override
  IrProtocolDefinition get definition => _sirc12Definition;
}

/// Sony SIRC-15: 8-Bit-Adresse, 7-Bit-Kommando (15 Bit).
class Sirc15Encoder extends _SircBaseEncoder {
  static const protocolId = 'sirc15';

  const Sirc15Encoder() : super(addressBits: 8, bitCount: 15);

  @override
  IrProtocolDefinition get definition => _sirc15Definition;
}

/// Sony SIRC-20: 13-Bit-Adresse, 7-Bit-Kommando (20 Bit).
class Sirc20Encoder extends _SircBaseEncoder {
  static const protocolId = 'sirc20';

  const Sirc20Encoder() : super(addressBits: 13, bitCount: 20);

  @override
  IrProtocolDefinition get definition => _sirc20Definition;
}
