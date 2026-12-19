import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Marantz / RC5-Erweiterung (36 kHz, Manchester mit 889 µs Halb-Bit).
///
/// Rahmen: Start-Bit, Feld-Bit, Toggle-Bit, 5-Bit-Adresse, 4T-Pause,
/// 6-Bit-Kommando und 6-Bit-Erweiterung. Gesamtdauer 114 ms. Das Toggle-Bit
/// wechselt automatisch bei jedem neuen Kommando.
class MarantzEncoder extends IrProtocolEncoder {
  static const protocolId = 'marantz';

  static const int _carrierHz = 36000;
  static const int _unitUs = 889;
  static const int _frameUs = 114000;

  final ToggleBitTracker _toggle = ToggleBitTracker();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Marantz (RC5-Erweiterung)',
    defaultFrequencyHz: _carrierHz,
    description:
        'Marantz bei 36 kHz: 5-Bit-Adresse, 7-Bit-Kommando und 6-Bit-'
        'Erweiterung, Manchester-kodiert mit 889 µs Halb-Bit und 4T-Pause '
        'vor dem Kommando. Toggle-Bit automatisch.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (HEX, 5 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 00',
        helperText: '5-Bit-Adresse (00–1F).',
        maxLength: 2,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX, 7 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 10',
        helperText: '7-Bit-Kommando (00–7F).',
        maxLength: 2,
      ),
      IrFieldDef(
        id: 'extension',
        label: 'Erweiterung (HEX, 6 Bit)',
        type: IrFieldType.hex,
        hint: 'z. B. 00',
        defaultValue: '00',
        helperText: '6-Bit-Erweiterung (00–3F), optional – Standard ist 00.',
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
    final address = readHexInt(params, 'address', label: 'Adresse', max: 0x1F);
    final command =
        readHexInt(params, 'command', label: 'Kommando', max: 0x7F);
    final rawExtension = params['extension'];
    final extension = (rawExtension == null ||
            (rawExtension is String && rawExtension.trim().isEmpty))
        ? 0
        : readHexInt(params, 'extension',
            label: 'Erweiterung (6 Bit)', max: 0x3F);

    var toggleParams = params;
    final rawToggle = params['toggle'];
    if (rawToggle is String && rawToggle.trim().toLowerCase() == 'automatisch') {
      toggleParams = Map<String, dynamic>.from(params)..remove('toggle');
    }
    final payload = (address << 13) | (command << 6) | extension;
    final toggle = _toggle.resolve(
      toggleParams,
      payload,
      preview: preview,
      protocolLabel: 'Marantz',
    );

    final pattern = <int>[];
    // Zweite Hälfte des Start-Bits (die erste Hälfte ist die Ruhepause).
    addHalfBit(pattern, true, _unitUs);
    void appendBits(int value, int count) {
      for (final bit in msbBits(value, count)) {
        final one = bit == 1;
        addHalfBit(pattern, !one, _unitUs);
        addHalfBit(pattern, one, _unitUs);
      }
    }

    appendBits(command < 0x40 ? 1 : 0, 1);
    appendBits(toggle ? 1 : 0, 1);
    appendBits(address, 5);
    addHalfBit(pattern, false, 4 * _unitUs);
    appendBits(command & 0x3F, 6);
    appendBits(extension, 6);
    padToTotal(pattern, _frameUs);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
