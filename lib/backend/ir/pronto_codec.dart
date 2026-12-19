import '../models/ir_code.dart';
import '../models/ir_signal.dart';
import 'ir_validation_exception.dart';

/// Parser und Validierung für Pronto-Hex-Codes.
///
/// Unterstützt werden Raw-Codes (Header `0000`) und gelernte Raw-Codes
/// (Header `0100`). Der Header besteht aus vier 16-Bit-Wörtern:
/// Typ, Frequenzteiler, Anzahl Once-Paare, Anzahl Repeat-Paare. Die
/// Trägerfrequenz ergibt sich zu `1 MHz / (Teiler * 0,241246)`, die
/// Timing-Werte sind Vielfache der Trägerperiode.
class ProntoCodec {
  static const double _prontoClock = 0.241246;
  static const int _minFrequencyHz = 10000;
  static const int _maxFrequencyHz = 100000;
  static const int _minWords = 6;

  /// Parst einen Pronto-Hex-String in ein sendbares Signal.
  static IrSignal parse(String input) {
    final words = _tokenize(input);
    final type = words[0];
    if (type != 0x0000 && type != 0x0100) {
      final hex = type.toRadixString(16).toUpperCase().padLeft(4, '0');
      throw IrValidationException(
        'Nicht unterstütztes Pronto-Format (0x$hex). Unterstützt werden '
        'Raw-Codes (0000) und gelernte Raw-Codes (0100).',
      );
    }
    final freqWord = words[1];
    if (freqWord == 0) {
      throw const IrValidationException(
        'Ungültiger Frequenzcode im Pronto-Header (0000).',
      );
    }
    final oncePairs = words[2];
    final repeatPairs = words[3];
    if (oncePairs == 0) {
      throw const IrValidationException(
        'Der Pronto-Code enthält keine Puls-/Pausenpaare.',
      );
    }
    final durationWords = (oncePairs + repeatPairs) * 2;
    final requiredWords = 4 + durationWords;
    if (words.length < requiredWords) {
      throw IrValidationException(
        'Der Pronto-Code ist unvollständig: Erwartet werden $requiredWords '
        'Wörter, gefunden wurden ${words.length}.',
      );
    }

    final carrierPeriodUs = freqWord * _prontoClock;
    final frequencyHz = (1000000.0 / carrierPeriodUs).round();
    if (frequencyHz < _minFrequencyHz || frequencyHz > _maxFrequencyHz) {
      throw IrValidationException(
        'Die Trägerfrequenz aus dem Pronto-Code ($frequencyHz Hz) liegt '
        'außerhalb des unterstützten Bereichs ($_minFrequencyHz–'
        '$_maxFrequencyHz Hz).',
      );
    }

    final pattern = <int>[];
    for (var i = 4; i < requiredWords; i++) {
      final word = words[i];
      if (word == 0) {
        throw IrValidationException(
          'Ungültiger Timing-Wert (0000) an Position ${i + 1}.',
        );
      }
      final durationUs = (word * carrierPeriodUs).round();
      if (durationUs <= 0) {
        throw IrValidationException(
          'Ungültiger Timing-Wert an Position ${i + 1}: Die Dauer ist 0 µs.',
        );
      }
      pattern.add(durationUs);
    }
    if (pattern.length < 2 || pattern.length.isOdd) {
      throw const IrValidationException(
        'Der Pronto-Code enthält kein gültiges Puls-/Pausenmuster.',
      );
    }
    return IrSignal(frequencyHz: frequencyHz, pattern: pattern);
  }

  /// Erzeugt aus einem Pronto-Hex-String einen `IrCode` (inkl. geparster
  /// Frequenz und Timing-Muster).
  static IrCode createCode(String input) {
    final signal = parse(input);
    return IrCode.pronto(
      prontoHex: normalize(input),
      frequencyHz: signal.frequencyHz,
      pattern: signal.pattern,
    );
  }

  /// Vereinheitlicht Schreibweise (Großbuchstaben, einfache Leerzeichen).
  static String normalize(String input) => _tokenize(input)
      .map((word) => word.toRadixString(16).toUpperCase().padLeft(4, '0'))
      .join(' ');

  static List<int> _tokenize(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const IrValidationException('Der Pronto-Code ist leer.');
    }
    final tokens = trimmed.split(RegExp(r'\s+'));
    if (tokens.length < _minWords) {
      throw IrValidationException(
        'Der Pronto-Code ist zu kurz (${tokens.length} Wörter). Erwartet '
        'werden mindestens $_minWords Wörter mit je 4 HEX-Zeichen.',
      );
    }
    final words = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (!RegExp(r'^[0-9a-fA-F]{4}$').hasMatch(token)) {
        throw IrValidationException(
          'Ungültiges Wort „$token“ an Position ${i + 1}: Erwartet werden '
          'HEX-Blöcke mit genau 4 Zeichen (z. B. 0000 006D 0022 0002 …).',
        );
      }
      words.add(int.parse(token, radix: 16));
    }
    return words;
  }
}
