import 'dart:async';

import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import '../models/ir_signal.dart';

/// Von der Hardware unterstützter Trägerfrequenzbereich.
class IrCarrierRange {
  final int minHz;
  final int maxHz;

  const IrCarrierRange({required this.minHz, required this.maxHz});

  @override
  String toString() => '$minHz–$maxHz Hz';
}

/// Ergebnis der Hardware-Prüfung (`ConsumerIrManager.hasIrEmitter()`).
class IrHardwareInfo {
  final bool hasIrEmitter;
  final List<IrCarrierRange> carrierRanges;

  const IrHardwareInfo({
    required this.hasIrEmitter,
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
      final has = await _channel.invokeMethod<bool>('hasIrEmitter') ?? false;
      if (!has) return IrHardwareInfo.none;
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
      return IrHardwareInfo(hasIrEmitter: true, carrierRanges: ranges);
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

/// Simuliert das Senden im Demo-Modus (Geräte ohne IR-Blaster).
class DemoIrTransmitter {
  static const int _maxHistory = 50;

  final List<IrSignal> _history = <IrSignal>[];
  final StreamController<IrSignal> _controller =
      StreamController<IrSignal>.broadcast();
  int _sentCount = 0;

  /// Broadcast-Stream aller simulierten Signale.
  Stream<IrSignal> get signals => _controller.stream;

  /// Die zuletzt simulierten Signale (maximal 50).
  List<IrSignal> get history => List<IrSignal>.unmodifiable(_history);

  IrSignal? get lastSignal => _history.isEmpty ? null : _history.last;

  /// Anzahl aller simulierten Sendevorgänge.
  int get sentCount => _sentCount;

  Future<void> transmit(IrSignal signal) async {
    _sentCount++;
    _history.add(signal);
    if (_history.length > _maxHistory) _history.removeAt(0);
    _controller.add(signal);
  }
}

/// Entscheidet je nach Hardware-Status und Einstellung, ob echt gesendet
/// oder simuliert wird.
class IrGateway {
  final IrTransmitter transmitter;
  final DemoIrTransmitter demo;
  final IrHardwareInfo hardware;
  final DemoModePreference preference;

  IrGateway({
    required this.transmitter,
    required this.demo,
    required this.hardware,
    required this.preference,
  });

  bool get hasIrHardware => hardware.hasIrEmitter;

  /// `true`, wenn Sendevorgänge nur simuliert werden.
  bool get isDemoMode =>
      preference == DemoModePreference.on ||
      (preference == DemoModePreference.auto && !hardware.hasIrEmitter);

  /// `true`, wenn der Demo-Modus zwangsweise aktiviert wurde, obwohl ein
  /// IR-Blaster vorhanden ist.
  bool get isDemoForced => preference == DemoModePreference.on && hasIrHardware;

  /// `true`, wenn weder IR-Blaster noch Demo-Modus verfügbar sind.
  bool get isUnavailable =>
      !isDemoMode && !hasIrHardware;

  /// Sendet [signal] oder simuliert es im Demo-Modus.
  Future<void> send(IrSignal signal) async {
    if (isDemoMode) {
      await demo.transmit(signal);
      return;
    }
    if (!hasIrHardware) {
      throw const IrTransmissionException(
        'Auf diesem Gerät ist kein IR-Blaster verfügbar. Aktiviere in den '
        'Einstellungen den Demo-Modus, um die App ohne Hardware zu testen.',
      );
    }
    await transmitter.transmit(signal);
  }
}
