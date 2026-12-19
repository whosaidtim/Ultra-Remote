import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// NEC-Familie: NEC, NEC2, NECext und NEC42.
///
/// Geteiltes Timing (38 kHz): Vorspann 9000/4500 µs, Puls 562 µs, Pause
/// 562 µs (0) bzw. 1687 µs (1), Abschlusspuls 562 µs, Rahmen auf 108 ms
/// aufgefüllt. Die Bits werden LSB-first übertragen.

const int _necCarrierHz = 38000;
const int _necPreambleMark = 9000;
const int _necPreambleSpace = 4500;
const int _necBitMark = 562;
const int _necZeroSpace = 562;
const int _necOneSpace = 1687;
const int _necStopMark = 562;
const int _necFrameUs = 108000;

List<int> _buildNecFrame(List<int> bits) {
  final pattern = <int>[_necPreambleMark, _necPreambleSpace];
  for (final bit in bits) {
    pattern
      ..add(_necBitMark)
      ..add(bit == 0 ? _necZeroSpace : _necOneSpace);
  }
  pattern.add(_necStopMark);
  padToTotal(pattern, _necFrameUs);
  return pattern;
}

const IrFieldDef _addressByteField = IrFieldDef(
  id: 'address',
  label: 'Adresse (HEX)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 04',
  helperText: '8-Bit-Adresse (00–FF).',
  maxLength: 4,
);

const IrFieldDef _commandByteField = IrFieldDef(
  id: 'command',
  label: 'Kommando (HEX)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 08',
  helperText: '8-Bit-Kommando (00–FF). Die invertierten Bytes ergänzt der Encoder automatisch.',
  maxLength: 4,
);

/// Standard-NEC: Adresse, ~Adresse, Kommando, ~Kommando.
class NecEncoder extends IrProtocolEncoder {
  static const protocolId = 'nec';

  const NecEncoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NEC',
    defaultFrequencyHz: _necCarrierHz,
    description:
        'Standard-NEC mit 8-Bit-Adresse und 8-Bit-Kommando. Überträgt Adresse, '
        'invertierte Adresse, Kommando und invertiertes Kommando (LSB-first) '
        'bei 38 kHz.',
    fields: <IrFieldDef>[_addressByteField, _commandByteField],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexByte(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 8),
      ...lsbBits((~address) & 0xFF, 8),
      ...lsbBits(command, 8),
      ...lsbBits((~command) & 0xFF, 8),
    ];
    return IrSignal(frequencyHz: _necCarrierHz, pattern: _buildNecFrame(bits));
  }
}

/// NEC2: gleiches Timing wie NEC (eigenständige Kennung für Kompatibilität
/// mit dem Referenzprojekt).
class Nec2Encoder extends IrProtocolEncoder {
  static const protocolId = 'nec2';

  const Nec2Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NEC2',
    defaultFrequencyHz: _necCarrierHz,
    description:
        'NEC2 – verwendet dasselbe Rahmenformat und Timing wie NEC '
        '(8-Bit-Adresse, 8-Bit-Kommando, 38 kHz).',
    fields: <IrFieldDef>[_addressByteField, _commandByteField],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexByte(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 8),
      ...lsbBits((~address) & 0xFF, 8),
      ...lsbBits(command, 8),
      ...lsbBits((~command) & 0xFF, 8),
    ];
    return IrSignal(frequencyHz: _necCarrierHz, pattern: _buildNecFrame(bits));
  }
}

/// NECext (erweitertes NEC, entspricht dem Flipper-Protokoll „NECext“):
/// 16-Bit-Adresse, 8-Bit-Kommando, invertiertes Kommando.
class NecExtendedEncoder extends IrProtocolEncoder {
  static const protocolId = 'necext';

  const NecExtendedEncoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NECext (16-Bit-Adresse)',
    defaultFrequencyHz: _necCarrierHz,
    description:
        'Erweitertes NEC mit 16-Bit-Adresse und 8-Bit-Kommando. Überträgt '
        'Adresse (niedriges Byte zuerst), Kommando und invertiertes Kommando '
        '(LSB-first) bei 38 kHz. Entspricht Flipper „NECext“.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX, 16 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 7201',
        helperText: '16-Bit-Adresse (0000–FFFF).',
        maxLength: 6,
      ),
      _commandByteField,
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexInt(params, 'address',
        label: 'Adresse (16 Bit)', max: 0xFFFF);
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 16),
      ...lsbBits(command, 8),
      ...lsbBits((~command) & 0xFF, 8),
    ];
    return IrSignal(frequencyHz: _necCarrierHz, pattern: _buildNecFrame(bits));
  }
}

/// NEC42 (entspricht dem Flipper-Protokoll „NEC42“): 13-Bit-Adresse,
/// 8-Bit-Kommando, jeweils gefolgt von ihrer Invertierung (42 Bit).
class Nec42Encoder extends IrProtocolEncoder {
  static const protocolId = 'nec42';

  const Nec42Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NEC42 (13-Bit-Adresse)',
    defaultFrequencyHz: _necCarrierHz,
    description:
        'NEC42 mit 13-Bit-Adresse und 8-Bit-Kommando. Überträgt Adresse, '
        'invertierte Adresse, Kommando und invertiertes Kommando (42 Bit, '
        'LSB-first) bei 38 kHz. Entspricht Flipper „NEC42“.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX, 13 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 0051',
        helperText: '13-Bit-Adresse (0000–1FFF).',
        maxLength: 4,
      ),
      _commandByteField,
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address =
        readHexInt(params, 'address', label: 'Adresse (13 Bit)', max: 0x1FFF);
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 13),
      ...lsbBits((~address) & 0x1FFF, 13),
      ...lsbBits(command, 8),
      ...lsbBits((~command) & 0xFF, 8),
    ];
    return IrSignal(frequencyHz: _necCarrierHz, pattern: _buildNecFrame(bits));
  }
}
