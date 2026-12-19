import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// JVC (38 kHz): 16-Bit-Code in Sende-Reihenfolge.
///
/// Vorspann 8400/4200 µs, danach 16 Bit (MSB zuerst) mit 525 µs Puls und
/// 525 µs (0) bzw. 1575 µs (1) Pause, Abschlusspuls 525 µs und 21 ms Pause.
/// Wie im Referenzprojekt enthält die HEX-Eingabe bereits die Wire-Bits.
class JvcEncoder extends IrProtocolEncoder {
  static const protocolId = 'jvc';

  const JvcEncoder();

  static const int _carrierHz = 38000;
  static const int _preambleMarkUs = 8400;
  static const int _preambleSpaceUs = 4200;
  static const int _bitMarkUs = 525;
  static const int _zeroSpaceUs = 525;
  static const int _oneSpaceUs = 1575;
  static const int _finalSpaceUs = 21000;

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'JVC',
    defaultFrequencyHz: _carrierHz,
    description:
        'JVC bei 38 kHz: 16-Bit-Code (4 HEX-Zeichen) in Sende-Reihenfolge, '
        'Vorspann 8400/4200 µs, Puls 525 µs, Pause 525/1575 µs.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'hex',
        label: 'Code (HEX, 16 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 10EF',
        helperText: '16-Bit-Code in Sende-Reihenfolge (MSB zuerst).',
        maxLength: 4,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final value = readHexInt(params, 'hex', label: 'Code (16 Bit)', max: 0xFFFF);
    final pattern = <int>[_preambleMarkUs, _preambleSpaceUs];
    for (final bit in msbBits(value, 16)) {
      pattern
        ..add(_bitMarkUs)
        ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
    }
    pattern
      ..add(_bitMarkUs)
      ..add(_finalSpaceUs);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
