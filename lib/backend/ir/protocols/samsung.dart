import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Samsung32 und Samsung36 (38 kHz).

const int _samsungCarrierHz = 38000;
const int _samsungPreamble = 4500;
const int _samsungBitMark = 550;
const int _samsungZeroSpace = 550;
const int _samsungOneSpace = 1650;

/// Samsung32: Adresse, Adresse, Kommando, ~Kommando (LSB-first).
///
/// Vorspann 4500/4500 µs, Puls 550 µs, Pause 550/1650 µs, Abschlusspuls
/// 550 µs und 46 ms Pause. Entspricht dem Flipper-Protokoll „Samsung32“.
class Samsung32Encoder extends IrProtocolEncoder {
  static const protocolId = 'samsung32';

  const Samsung32Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Samsung32',
    defaultFrequencyHz: _samsungCarrierHz,
    description:
        'Samsung32 mit 8-Bit-Adresse und 8-Bit-Kommando: Adresse, Adresse, '
        'Kommando, invertiertes Kommando (LSB-first) bei 38 kHz.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 07',
        helperText: '8-Bit-Adresse (00–FF).',
        maxLength: 4,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 02',
        helperText: '8-Bit-Kommando (00–FF).',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexByte(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');
    final bits = <int>[
      ...lsbBits(address, 8),
      ...lsbBits(address, 8),
      ...lsbBits(command, 8),
      ...lsbBits((~command) & 0xFF, 8),
    ];
    final pattern = <int>[_samsungPreamble, _samsungPreamble];
    for (final bit in bits) {
      pattern
        ..add(_samsungBitMark)
        ..add(bit == 0 ? _samsungZeroSpace : _samsungOneSpace);
    }
    pattern
      ..add(_samsungBitMark)
      ..add(46000);
    return IrSignal(frequencyHz: _samsungCarrierHz, pattern: pattern);
  }
}

/// Samsung36: 28-Bit-Code (A8 + B8 + C4 + D8) als 7 HEX-Zeichen.
///
/// Bitfolge: A, B, C, D, ~D (36 Bit, MSB-first). Vorspann 4500/4500 µs,
/// erste 16 Bit als PWM (500 µs Puls, 500/1500 µs Pause), dann 500 µs Puls
/// + 4500 µs Pause, restliche 20 Bit, Abschluss 500 µs Puls + 59 ms Pause.
class Samsung36Encoder extends IrProtocolEncoder {
  static const protocolId = 'samsung36';

  const Samsung36Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Samsung36 (28-Bit-Code)',
    defaultFrequencyHz: _samsungCarrierHz,
    description:
        'Samsung36 bei 38 kHz mit 28-Bit-Code: A (8 Bit), B (8 Bit), '
        'C (4 Bit), D (8 Bit), gefolgt von ~D. Eingabe als 7 HEX-Zeichen '
        '(AABBCCD).',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'hex',
        label: 'Code (HEX, 7 Zeichen)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 07010203',
        helperText:
            'Aufbau: A (2 Zeichen), B (2 Zeichen), C (1 Zeichen), D (2 Zeichen).',
        maxLength: 8,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final value =
        readHexInt(params, 'hex', label: 'Code (HEX)', max: 0x0FFFFFFF);
    final a = (value >> 20) & 0xFF;
    final b = (value >> 12) & 0xFF;
    final c = (value >> 8) & 0x0F;
    final d = value & 0xFF;
    final bits = <int>[
      ...msbBits(a, 8),
      ...msbBits(b, 8),
      ...msbBits(c, 4),
      ...msbBits(d, 8),
      ...msbBits((~d) & 0xFF, 8),
    ];

    const mark = 500;
    const zeroSpace = 500;
    const oneSpace = 1500;
    final pattern = <int>[_samsungPreamble, _samsungPreamble];
    void appendBits(Iterable<int> part) {
      for (final bit in part) {
        pattern
          ..add(mark)
          ..add(bit == 0 ? zeroSpace : oneSpace);
      }
    }

    appendBits(bits.sublist(0, 16));
    pattern
      ..add(mark)
      ..add(_samsungPreamble);
    appendBits(bits.sublist(16));
    pattern
      ..add(mark)
      ..add(59000);
    return IrSignal(frequencyHz: _samsungCarrierHz, pattern: pattern);
  }
}
