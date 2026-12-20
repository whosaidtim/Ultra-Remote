import 'package:flutter/services.dart';

import '../models/ir_signal.dart';

/// Von der Hardware unterstützter Trägerfrequenzbereich.
class IrCarrierRange {
  final int minHz;
  final int maxHz;

  const IrCarrierRange({required this.minHz, required this.maxHz});

  @override
  String toString() => '$minHz–$maxHz Hz';
}

/// Ergebnis der Hardware-Prüfung (IR-Sender und IR-Empfänger).
class IrHardwareInfo {
  final bool hasIrEmitter;

  /// Bestmögliche Erkennung eines IR-Empfängers (Android bietet dafür keine
  /// offizielle API; geprüft werden Hersteller-Features und Kernel-Geräte).
  final bool hasIrReceiver;
  final List<IrCarrierRange> carrierRanges;

  const IrHardwareInfo({
    required this.hasIrEmitter,
    this.hasIrReceiver = false,
    this.carrierRanges = const <IrCarrierRange>[],
  });

  static const IrHardwareInfo none = IrHardwareInfo(hasIrEmitter: false);

  /// Prüft, ob die Frequenz im unterstützten Bereich liegt (unbekannte
  /// Bereiche gelten als unterstützt).
  bool supportsFrequency(int frequencyHz) {
    if (carrierRanges.isEmpty) return true;
    return carrierRanges.any(
      (range) => frequencyHz >= range.minHz && frequencyHz <= range.maxHz,
    );
  }
}

/// Fehler beim Senden eines IR-Signals (deutsche Meldung).
class IrTransmissionException implements Exception {
  final String message;

  const IrTransmissionException(this.message);

  @override
  String toString() => message;
}

/// Platform-Channel-Client für den nativen IR-Blaster
/// (`de.whosaidtim.ultraremote/ir` → `ConsumerIrManager`).
class IrTransmitter {
  static const String channelName = 'de.whosaidtim.ultraremote/ir';

  final MethodChannel _channel;

  IrTransmitter({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  /// Fragt ab, ob ein IR-Blaster vorhanden ist und welche Frequenzen er
  /// unterstützt. Auf nicht-Android-Plattformen (und in Tests ohne Mock)
  /// liefert die Methode „kein IR-Blaster“.
  Future<IrHardwareInfo> probeHardware() async {
    try {
      final hasEmitter = await _channel.invokeMethod<bool>('hasIrEmitter') ?? false;
      var hasReceiver = false;
      try {
        hasReceiver = await _channel.invokeMethod<bool>('hasIrReceiver') ?? false;
      } on PlatformException {
        hasReceiver = false;
      } on MissingPluginException {
        hasReceiver = false;
      }
      if (!hasEmitter) {
        return IrHardwareInfo(hasIrEmitter: false, hasIrReceiver: hasReceiver);
      }
      var ranges = const <IrCarrierRange>[];
      try {
        final raw = await _channel.invokeMethod<List<dynamic>>(
          'getCarrierFrequencies',
        );
        ranges = <IrCarrierRange>[
          for (final entry in raw ?? const <dynamic>[])
            if (entry is Map &&
                entry['min'] is num &&
                entry['max'] is num)
              IrCarrierRange(
                minHz: (entry['min'] as num).toInt(),
                maxHz: (entry['max'] as num).toInt(),
              ),
        ];
      } on PlatformException {
        // Die Frequenzliste ist optional; der IR-Blaster funktioniert auch ohne.
      } on MissingPluginException {
        // Siehe unten.
      }
      return IrHardwareInfo(
        hasIrEmitter: true,
        hasIrReceiver: hasReceiver,
        carrierRanges: ranges,
      );
    } on MissingPluginException {
      return IrHardwareInfo.none;
    } on PlatformException {
      return IrHardwareInfo.none;
    }
  }

  /// Sendet [signal] über den nativen IR-Blaster.
  Future<void> transmit(IrSignal signal) async {
    try {
      await _channel.invokeMethod<void>('transmit', <String, dynamic>{
        'frequencyHz': signal.frequencyHz,
        'pattern': signal.pattern,
      });
    } on MissingPluginException {
      throw const IrTransmissionException(
        'Die native IR-Schnittstelle ist auf diesem Gerät nicht verfügbar.',
      );
    } on PlatformException catch (error) {
      throw IrTransmissionException(_friendlyMessage(error));
    }
  }

  String _friendlyMessage(PlatformException error) {
    if (error.code == 'IR_NOT_AVAILABLE') {
      return 'Auf diesem Gerät ist kein IR-Blaster verfügbar.';
    }
    final detail = error.message;
    if (detail == null || detail.isEmpty) {
      return 'Das IR-Signal konnte nicht gesendet werden.';
    }
    return 'Das IR-Signal konnte nicht gesendet werden: $detail';
  }
}
