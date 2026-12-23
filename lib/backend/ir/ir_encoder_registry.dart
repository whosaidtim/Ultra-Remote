import '../models/ir_code.dart';
import '../models/ir_signal.dart';
import 'ir_validation_exception.dart';
import 'protocol_definition.dart';
import 'protocols/denon.dart';
import 'protocols/jvc.dart';
import 'protocols/kaseikyo.dart';
import 'protocols/marantz.dart';
import 'protocols/nec_family.dart';
import 'protocols/necx.dart';
import 'protocols/pioneer.dart';
import 'protocols/rc5.dart';
import 'protocols/rc6.dart';
import 'protocols/rca.dart';
import 'protocols/samsung.dart';
import 'protocols/sharp.dart';
import 'protocols/sirc.dart';
import 'protocols/thomson7.dart';

/// Zentrale Registry aller IR-Protokoll-Encoder.
///
/// Sie ist zugleich die einzige Stelle, die einen `IrCode` in ein sendbares
/// `IrSignal` übersetzt – egal ob Protokoll, Pronto-Hex oder Raw-Timings.
class IrEncoderRegistry {
  static final IrEncoderRegistry instance = IrEncoderRegistry._();

  final Map<String, IrProtocolEncoder> _encoders;

  factory IrEncoderRegistry() => instance;

  IrEncoderRegistry._()
    : _encoders = <String, IrProtocolEncoder>{
        for (final encoder in _createEncoders()) encoder.id: encoder,
      };

  static List<IrProtocolEncoder> _createEncoders() => <IrProtocolEncoder>[
    NecEncoder(),
    Nec2Encoder(),
    NecExtendedEncoder(),
    Nec42Encoder(),
    Necx1Encoder(),
    Necx2Encoder(),
    Samsung32Encoder(),
    Samsung36Encoder(),
    Rc5Encoder(),
    Rc5xEncoder(),
    Rc6Encoder(),
    Sirc12Encoder(),
    Sirc15Encoder(),
    Sirc20Encoder(),
    KaseikyoEncoder(),
    JvcEncoder(),
    SharpEncoder(),
    DenonEncoder(),
    MarantzEncoder(),
    PioneerEncoder(),
    RcaEncoder(),
    Thomson7Encoder(),
  ];

  /// Alle verfügbaren Encoder in Anzeige-Reihenfolge.
  List<IrProtocolEncoder> get encoders =>
      _encoders.values.toList(growable: false);

  /// Alle Protokoll-Definitionen (für Auswahl und Formulare).
  List<IrProtocolDefinition> get definitions =>
      encoders.map((encoder) => encoder.definition).toList(growable: false);

  IrProtocolEncoder? encoderFor(String protocolId) => _encoders[protocolId];

  IrProtocolDefinition? definitionFor(String protocolId) =>
      _encoders[protocolId]?.definition;

  bool supports(String protocolId) => _encoders.containsKey(protocolId);

  /// Kompiliert einen Code in ein sendbares Signal.
  ///
  /// Wirft [IrValidationException] bei unbekanntem Protokoll oder ungültigem
  /// Timing-Muster. Mit [preview] = true bleiben Toggle-Zustände unverändert.
  IrSignal compile(IrCode code, {bool preview = false}) {
    switch (code.format) {
      case IrCodeFormat.protocol:
        final protocolId = code.protocolId;
        final encoder = protocolId == null ? null : _encoders[protocolId];
        if (encoder == null) {
          throw IrValidationException(
            'Unbekanntes IR-Protokoll „${protocolId ?? '?'}“.',
          );
        }
        return encoder.encode(code.params, preview: preview);
      case IrCodeFormat.pronto:
      case IrCodeFormat.raw:
        final frequencyHz = code.frequencyHz;
        final pattern = code.pattern;
        if (frequencyHz == null ||
            frequencyHz < 10000 ||
            frequencyHz > 100000) {
          throw const IrValidationException(
            'Die Trägerfrequenz muss zwischen 10000 und 100000 Hz liegen.',
          );
        }
        if (pattern == null ||
            pattern.length < 2 ||
            pattern.length.isOdd ||
            pattern.any((value) => value <= 0)) {
          throw const IrValidationException(
            'Das Timing-Muster ist ungültig: Erwartet werden mindestens zwei '
            'positive Werte in Puls/Pause-Paaren.',
          );
        }
        return IrSignal(frequencyHz: frequencyHz, pattern: pattern);
      case IrCodeFormat.popup:
        throw const IrValidationException(
          'Eine Popup-Taste sendet nicht direkt – tippe sie an '
          'und wähle einen Eintrag aus dem Popup aus.',
        );
      case IrCodeFormat.timer:
        throw const IrValidationException(
          'Eine Timer-Taste wird erst nach Ablauf der Wartezeit '
          'gesendet – tippe sie an, um den Timer zu starten.',
        );
    }
  }
}
