import '../../models/ir_signal.dart';
import '../protocol_definition.dart';
import '../protocol_helpers.dart';

/// RC5 und RC5X (36 kHz, Manchester-kodiert, 889 µs pro Halb-Bit).
///
/// Rahmen: Start-Bit (1), Feld-Bit (S1), Toggle-Bit, 5-Bit-Adresse und
/// 6-Bit-Kommando – insgesamt 14 Bit. Bei RC5X kommen 7 Kommando-Bits zum
/// Einsatz: Kommandos ab 0x40 setzen S1 = 0, das höchste Kommandobit liegt
/// dann an der Stelle von S2 (wie im Referenzprojekt und in Flipper-IRDB).
/// Das Toggle-Bit wechselt automatisch bei jedem neuen Kommando.

const int _rc5CarrierHz = 36000;
const int _rc5UnitUs = 889;
const int _rc5FrameUs = 114000;

const IrFieldDef _rc5AddressField = IrFieldDef(
  id: 'address',
  label: 'Adresse (HEX, 5 Bit)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 00',
  helperText: '5-Bit-Systemadresse (00–1F).',
  maxLength: 2,
);

const IrFieldDef _rc5CommandField = IrFieldDef(
  id: 'command',
  label: 'Kommando (HEX)',
  type: IrFieldType.hex,
  required: true,
  hint: 'z. B. 0C',
  helperText: '6-Bit-Kommando (00–3F).',
  maxLength: 2,
);

const IrFieldDef _rc5ToggleField = IrFieldDef(
  id: 'toggle',
  label: 'Toggle-Bit',
  type: IrFieldType.choice,
  options: <String>['automatisch', '0', '1'],
  defaultValue: 'automatisch',
  helperText:
      'Automatisch wechselt das Bit bei jedem neuen Kommando; bei Wiederholungen bleibt es gleich.',
);

abstract class _Rc5BaseEncoder extends IrProtocolEncoder {
  final int maxCommand;
  final ToggleBitTracker _toggle = ToggleBitTracker();

  _Rc5BaseEncoder(this.maxCommand);

  @override
  IrSignal encode(Map<String, dynamic> params, {bool preview = false}) {
    final address =
        readHexInt(params, 'address', label: 'Adresse', max: 0x1F);
    final command =
        readHexInt(params, 'command', label: 'Kommando', max: maxCommand);

    final fieldBit = command < 0x40 ? 1 : 0;
    final payload = (fieldBit << 11) | (address << 6) | (command & 0x3F);
    final toggleParams = _normalizeToggleParam(params);
    final toggle = _toggle.resolve(
      toggleParams,
      payload,
      preview: preview,
      protocolLabel: 'RC5',
    );

    final payloadBits = msbBits(payload, 12);
    final bits = <int>[
      1, // Start-Bit
      payloadBits[0], // Feld-Bit S1
      toggle ? 1 : 0,
      ...payloadBits.sublist(1),
    ];

    final pattern = encodeManchesterHalfBits(bits, unitUs: _rc5UnitUs);
    padToTotal(pattern, _rc5FrameUs);
    return IrSignal(frequencyHz: _rc5CarrierHz, pattern: pattern);
  }

  /// Wandelt die Auswahl `automatisch` in `null` um (Encoder entscheidet).
  Map<String, dynamic> _normalizeToggleParam(Map<String, dynamic> params) {
    final raw = params['toggle'];
    if (raw == null) return params;
    if (raw is String && raw.trim().toLowerCase() == 'automatisch') {
      final copy = Map<String, dynamic>.from(params);
      copy.remove('toggle');
      return copy;
    }
    return params;
  }
}

class Rc5Encoder extends _Rc5BaseEncoder {
  static const protocolId = 'rc5';

  Rc5Encoder() : super(0x3F);

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'RC5',
    defaultFrequencyHz: _rc5CarrierHz,
    description:
        'RC5 (Philips) mit 5-Bit-Adresse und 6-Bit-Kommando, Manchester-'
        'kodiert bei 36 kHz, 14 Bit pro Rahmen, Toggle-Bit automatisch.',
    fields: <IrFieldDef>[
      _rc5AddressField,
      _rc5CommandField,
      _rc5ToggleField,
    ],
  );
}

class Rc5xEncoder extends _Rc5BaseEncoder {
  static const protocolId = 'rc5x';

  Rc5xEncoder() : super(0x7F);

  @override
  final IrProtocolDefinition definition = const IrProtocolDefinition(
    id: protocolId,
    displayName: 'RC5X',
    defaultFrequencyHz: _rc5CarrierHz,
    description:
        'RC5X mit 5-Bit-Adresse und 7-Bit-Kommando (00–7F). Kommandos ab 0x40 '
        'nutzen S2 als zusätzliches Kommandobit (Feld-Bit S1 = 0). '
        'Manchester-kodiert bei 36 kHz.',
    fields: <IrFieldDef>[
      _rc5AddressField,
      IrFieldDef(
        id: 'command',
        label: 'Kommando (HEX, 7 Bit)',
        type: IrFieldType.hex,
        required: true,
        hint: 'z. B. 10 oder 4C',
        helperText: '7-Bit-Kommando (00–7F).',
        maxLength: 2,
      ),
      _rc5ToggleField,
    ],
  );
}
