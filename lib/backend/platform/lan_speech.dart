import 'dart:async';

import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../lan/lan_device.dart';

/// Lokale Spracherkennung für die LAN-Fernbedienung.
///
/// Ehrliches Verhalten: Es wird nur lokal erkannt (Android
/// `SpeechRecognizer` über `speech_to_text`) und der erkannte
/// Text an das Gerät geschickt – kein vorgetäuschter
/// Assistant-Strom an den TV. Nicht verfügbar/keine Erlaubnis
/// wird als deutsche Fehlermeldung sichtbar gemacht.
abstract interface class LanSpeechService {
  /// Hört einmal zu und liefert den final erkannten Text
  /// (`null`, wenn nichts erkannt wurde).
  Future<String?> listenOnce();
}

/// [LanSpeechService] über das `speech_to_text`-Paket.
class SpeechToTextLanSpeechService implements LanSpeechService {
  final stt.SpeechToText _speechEngine;

  SpeechToTextLanSpeechService([stt.SpeechToText? engine])
    : _speechEngine = engine ?? stt.SpeechToText();

  @override
  Future<String?> listenOnce() async {
    var available = false;
    try {
      available = await _speechEngine.initialize(
        onError: (SpeechRecognitionError error) {},
      );
    } catch (_) {
      available = false;
    }
    if (!available) {
      throw const LanRemoteException(
        'Spracherkennung ist auf diesem Gerät nicht verfügbar. '
        'Bitte die Tastatur verwenden.',
      );
    }
    final completer = Completer<String?>();
    var completed = false;
    void completeOnce(String? value) {
      if (completed) return;
      completed = true;
      completer.complete(value);
    }

    await _speechEngine.listen(
      onResult: (SpeechRecognitionResult result) {
        if (result.finalResult) {
          completeOnce(
            result.recognizedWords.trim().isEmpty
                ? null
                : result.recognizedWords.trim(),
          );
        }
      },
    );
    try {
      return await completer.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => null,
      );
    } finally {
      await _speechEngine.stop();
    }
  }
}
