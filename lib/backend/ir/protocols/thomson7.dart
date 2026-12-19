import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Thomson7 (33 kHz): 4-Bit-Adresse, Toggle-Bit und 7-Bit-Kommando.
///
/// Puls 460 µs, Pause 2000 µs (0) bzw. 4600 µs (1). Jeder Rahmen wird auf
/// 80 ms aufgefüllt und zweimal gesendet. Das Toggle-Bit wechselt
/// automatisch bei jedem neuen Kommando.
class Thomson7Encoder extends IrProtocolEncoder {
  static const protocolId = 'thomson7';

  static const int _carrierHz = 33000;
  static const int _markUs = 460;
  static const int _zeroSpaceUs = 2000;
  static const int _oneSpaceUs = 4600;
  static const int _frameUs = 80000;

  final ToggleBitTracker _toggle = ToggleBitTracker();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Thomson7',
    defaultFrequencyHz: _carrierHz,
    description:
        'Thomson7 bei 33 kHz: 4-Bit-Adresse, Toggle-Bit und 7-Bit-Kommando '
        '(MSB zuerst). Puls 460 µs, Pause 2000/4600 µs, Rahmen zweimal '
        'à 80 ms. Toggle-Bit automatisch.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX, 4 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 0A',
        helperText: '4-Bit-Adresse (0–F).',
        maxLength: 2,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX, 7 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 35',
        helperText: '7-Bit-Kommando (00–7F).',
        maxLength: 2,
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
    final address = readHexNibble(params, 'address', label: 'Adresse');
    final command =
        readHexInt(params, 'command', label: 'Kommando (7 Bit)', max: 0x7F);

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
      protocolLabel: 'Thomson7',
    );

    final bits = <int>[
      ...msbBits(address, 4),
      toggle ? 1 : 0,
      ...msbBits(command, 7),
    ];

    final frame = <int>[];
    for (final bit in bits) {
      frame
        ..add(_markUs)
        ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
    }
    frame.add(_markUs);
    padToTotal(frame, _frameUs);

    return IrSignal(
      frequencyHz: _carrierHz,
      pattern: <int>[...frame, ...frame],
    );
  }
}
