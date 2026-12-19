import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// RC6 (Modus 0, 36 kHz): Start-Bit, Modus 000, doppelt breites
/// Toggle-/Trailer-Bit, 8-Bit-Adresse und 8-Bit-Kommando (LSB-first).
///
/// Vorspann 2666 µs Puls + 889 µs Pause, Halb-Bit 444 µs, Manchester-
/// kodiert, abschließend 2666 µs Pause. Das Toggle-Bit wechselt automatisch
/// bei jedem neuen Kommando.
class Rc6Encoder extends IrProtocolEncoder {
  static const protocolId = 'rc6';

  static const int _carrierHz = 36000;
  static const int _leaderMarkUs = 2666;
  static const int _leaderSpaceUs = 889;
  static const int _halfBitUs = 444;
  static const int _trailingSpaceUs = 2666;

  final ToggleBitTracker _toggle = ToggleBitTracker();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'RC6',
    defaultFrequencyHz: _carrierHz,
    description:
        'RC6 Modus 0 (Philips) mit 8-Bit-Adresse und 8-Bit-Kommando. '
        'Start-Bit, Modus 000, doppelt breites Toggle-Bit, Manchester-kodiert '
        'bei 36 kHz. Toggle-Bit automatisch.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 20',
        helperText: '8-Bit-Adresse (00–FF).',
        maxLength: 4,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 0C',
        helperText: '8-Bit-Kommando (00–FF).',
        maxLength: 4,
      ),
      IrFieldDef(
        id: 'toggle',
        label: 'Toggle-Bit',
        type: IrFieldType.choice,
        options: <String>['automatisch', '0', '1'],
        defaultValue: 'automatisch',
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address = readHexByte(params, 'address', label: 'Adresse');
    final command = readHexByte(params, 'command', label: 'Kommando');

    var toggleParams = params;
    final rawToggle = params['toggle'];
    if (rawToggle is String && rawToggle.trim().toLowerCase() == 'automatisch') {
      toggleParams = Map<String, dynamic>.from(params)..remove('toggle');
    }
    final payload = (address << 8) | command;
    final toggle = _toggle.resolve(
      toggleParams,
      payload,
      preview: preview,
      protocolLabel: 'RC6',
    );

    final bits = <int>[
      1, // Start-Bit
      0, 0, 0, // Modus 0
      toggle ? 1 : 0, // Trailer-/Toggle-Bit (doppelte Breite)
      ...lsbBits(address, 8),
      ...lsbBits(command, 8),
    ];

    final pattern = <int>[];
    addHalfBit(pattern, true, _leaderMarkUs);
    addHalfBit(pattern, false, _leaderSpaceUs);
    for (var i = 0; i < bits.length; i++) {
      final half = i == 4 ? 2 * _halfBitUs : _halfBitUs;
      final one = bits[i] == 1;
      addHalfBit(pattern, one, half);
      addHalfBit(pattern, !one, half);
    }
    addHalfBit(pattern, false, _trailingSpaceUs);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
