import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// NECx1 und NECx2 (38,4 kHz, Vorspann 4500/4500 µs).
///
/// Eingabe ist ein 32-Bit-Rahmen als HEX (MSB zuerst, wie im Referenzprojekt
/// `android-ir-blaster`). NECx1 sendet einen Rahmen, NECx2 hängt denselben
/// Rahmen ein zweites Mal direkt an.

const int _necxCarrierHz = 38400;
const int _necxPreamble = 4500;
const int _necxBitMark = 562;
const int _necxZeroSpace = 562;
const int _necxOneSpace = 1687;
const int _necxStopMark = 562;
const int _necxFrameUs = 108000;

const IrFieldDef _necxHexField = IrFieldDef(
  id: 'hex',
  label: 'Rahmen (HEX, 32 Bit)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 00FF12ED',
  helperText:
      'Bis zu 8 HEX-Zeichen (32 Bit, MSB zuerst). Kürzere Werte werden links mit Nullen aufgefüllt.',
  maxLength: 10,
);

List<int> _singleNecxFrame(int value) {
  final pattern = <int>[_necxPreamble, _necxPreamble];
  for (final bit in msbBits(value, 32)) {
    pattern
      ..add(_necxBitMark)
      ..add(bit == 0 ? _necxZeroSpace : _necxOneSpace);
  }
  pattern.add(_necxStopMark);
  padToTotal(pattern, _necxFrameUs);
  return pattern;
}

class Necx1Encoder extends IrProtocolEncoder {
  static const protocolId = 'necx1';

  const Necx1Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NECx1',
    defaultFrequencyHz: _necxCarrierHz,
    description:
        'NECx1 mit 38,4 kHz: Vorspann 4500/4500 µs, 32-Bit-Rahmen (MSB zuerst) '
        'mit 562 µs Puls und 562/1687 µs Pause, aufgefüllt auf 108 ms.',
    fields: <IrFieldDef>[_necxHexField],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final frame =
        readHexInt(params, 'hex', label: 'Rahmen (32 Bit)', max: 0xFFFFFFFF);
    return IrSignal(
      frequencyHz: _necxCarrierHz,
      pattern: _singleNecxFrame(frame),
    );
  }
}

class Necx2Encoder extends IrProtocolEncoder {
  static const protocolId = 'necx2';

  const Necx2Encoder();

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'NECx2',
    defaultFrequencyHz: _necxCarrierHz,
    description:
        'NECx2: wie NECx1, der 108-ms-Rahmen wird jedoch ein zweites Mal direkt '
        'angehängt (38,4 kHz).',
    fields: <IrFieldDef>[_necxHexField],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final frame =
        readHexInt(params, 'hex', label: 'Rahmen (32 Bit)', max: 0xFFFFFFFF);
    final single = _singleNecxFrame(frame);
    return IrSignal(
      frequencyHz: _necxCarrierHz,
      pattern: <int>[...single, ...single],
    );
  }
}
