import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// Kaseikyo / Panasonic (48 Bit) bei 37 kHz.
///
/// Die Eingabe folgt der Flipper-Notation: `address` sind vier Bytes
/// (z. B. `41 54 32 00` = Genre/Herstellerkennung, Hersteller-ID, ID-Bits),
/// `command` sind zwei Bytes (niedriges Byte zuerst). Der Encoder berechnet
/// Hersteller-Parität und XOR-Prüfbyte automatisch.
///
/// Rahmen: Vorspann 3456/1728 µs, Bit 432 µs Puls mit 432 µs (0) bzw.
/// 1296 µs (1) Pause, jeweils LSB-first pro Byte, Abschluss 432 µs Puls
/// + 74 ms Pause.
class KaseikyoEncoder extends IrProtocolEncoder {
  static const protocolId = 'kaseikyo';

  const KaseikyoEncoder();

  static const int _carrierHz = 37000;
  static const int _unitUs = 432;
  static const int _headerMarkUs = 8 * _unitUs;
  static const int _headerSpaceUs = 4 * _unitUs;
  static const int _zeroSpaceUs = _unitUs;
  static const int _oneSpaceUs = 3 * _unitUs;
  static const int _trailingSpaceUs = 74000;

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'Kaseikyo / Panasonic',
    defaultFrequencyHz: _carrierHz,
    description:
        'Kaseikyo (48 Bit) bei 37 kHz, kompatibel zur Flipper-Notation. '
        'Adresse: 4 Bytes (z. B. „41 54 32 00“), Kommando: 2 Bytes '
        '(niedriges Byte zuerst, z. B. „05 00“). Paritäts- und Prüfbytes '
        'werden automatisch berechnet.',
    fields: <IrFieldDef>[
      IrFieldDef(
        id: 'address',
        label: 'Adresse (4 Bytes, HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 41 54 32 00',
        helperText:
            'Byte 0: Genre (High-Nibble) und Genre (Low-Nibble), Byte 1–2: Hersteller-ID (LSB, MSB), Byte 3: ID-Bits (0–3).',
        maxLength: 11,
      ),
      IrFieldDef(
        id: 'command',
        label: 'Kommando (2 Bytes, HEX)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 05 00',
        helperText:
            'Zwei Bytes, niedriges Byte zuerst (wie in Flipper-.ir-Dateien). Die unteren 10 Bit werden genutzt.',
        maxLength: 5,
      ),
    ],
  );

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final addr = parseHexBytes(params['address'],
        label: 'Adresse (4 Bytes)', byteCount: 4);
    final cmd = parseHexBytes(params['command'],
        label: 'Kommando (2 Bytes)', byteCount: 2);

    final genre1 = (addr[0] >> 4) & 0x0F;
    final genre2 = addr[0] & 0x0F;
    final vendorLsb = addr[1];
    final vendorMsb = addr[2];
    final id2 = addr[3] & 0x03;

    final command16 = cmd[0] | (cmd[1] << 8);
    final command10 = command16 & 0x03FF;

    var vendorParity = (vendorLsb ^ vendorMsb) & 0xFF;
    vendorParity = ((vendorParity & 0x0F) ^ (vendorParity >> 4)) & 0x0F;

    final d0 = vendorLsb;
    final d1 = vendorMsb;
    final d2 = (vendorParity & 0x0F) | ((genre1 & 0x0F) << 4);
    final d3 = (genre2 & 0x0F) | ((command10 & 0x0F) << 4);
    final d4 = ((id2 & 0x03) << 6) | ((command10 >> 4) & 0x3F);
    final d5 = (d2 ^ d3 ^ d4) & 0xFF;

    final pattern = <int>[_headerMarkUs, _headerSpaceUs];
    for (final byte in <int>[d0, d1, d2, d3, d4, d5]) {
      for (final bit in lsbBits(byte, 8)) {
        pattern
          ..add(_unitUs)
          ..add(bit == 0 ? _zeroSpaceUs : _oneSpaceUs);
      }
    }
    pattern
      ..add(_unitUs)
      ..add(_trailingSpaceUs);
    return IrSignal(frequencyHz: _carrierHz, pattern: pattern);
  }
}
