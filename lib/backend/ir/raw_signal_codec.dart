import '../models/ir_code.dart';
import 'ir_validation_exception.dart';

/// Parser und Validierung für rohe Pulsfolgen (Raw-Timings).
///
/// Akzeptiert Werte in Mikrosekunden, getrennt durch Leerzeichen, Kommas,
/// Semikolons oder Zeilenumbrüche. HEX-Werte mit `0x`-Präfix sind erlaubt,
/// Kommentare beginnen mit `#` oder `//`. Eckige Klammern um die Liste
/// werden ignoriert.
class RawSignalCodec {
  static const int defaultFrequencyHz = 38000;
  static const int minFrequencyHz = 10000;
  static const int maxFrequencyHz = 100000;
  static const int minDurationUs = 1;
  static const int maxDurationUs = 1000000;
  static const int minEntries = 2;
  static const int maxEntries = 1024;

  /// Parst die Trägerfrequenz aus einer Eingabe wie `38000`, `38000 Hz`
  /// oder `38 kHz`.
  static int parseFrequency(Object? raw, {bool allowDefault = false}) {
    if (raw == null || (raw is String && raw.trim().isEmpty)) {
      if (allowDefault) return defaultFrequencyHz;
      throw const IrValidationException('Für die Trägerfrequenz fehlt ein Wert.');
    }
    if (raw is int) {
      _checkFrequencyRange(raw);
      return raw;
    }
    if (raw is! String) {
      throw const IrValidationException(
        'Die Trägerfrequenz muss eine Zahl in Hertz sein (z. B. 38000).',
      );
    }
    var text = raw.trim().toLowerCase().replaceAll(' ', '');
    var factor = 1;
    if (text.endsWith('khz')) {
      factor = 1000;
      text = text.substring(0, text.length - 3);
    } else if (text.endsWith('hz')) {
      text = text.substring(0, text.length - 2);
    }
    final value = double.tryParse(text);
    if (value == null) {
      throw IrValidationException(
        'Die Trägerfrequenz „$raw“ ist ungültig. Erwartet wird eine Zahl '
        'zwischen $minFrequencyHz und $maxFrequencyHz Hz (z. B. 38000).',
      );
    }
    final hz = (value * factor).round();
    _checkFrequencyRange(hz);
    return hz;
  }

  static void _checkFrequencyRange(int hz) {
    if (hz < minFrequencyHz || hz > maxFrequencyHz) {
      throw IrValidationException(
        'Die Trägerfrequenz muss zwischen $minFrequencyHz und '
        '$maxFrequencyHz Hz liegen (eingegeben: $hz Hz).',
      );
    }
  }

  /// Parst und validiert eine Pulsfolge in Mikrosekunden.
  static List<int> parsePattern(String input) {
    // Kommentare entfernen (# bis Zeilenende, // bis Zeilenende).
    final cleaned = input
        .replaceAll(RegExp(r'//[^\n]*'), ' ')
        .replaceAll(RegExp(r'#[^\n]*'), ' ')
        .replaceAll(RegExp(r'[\[\]\(\)]'), ' ');
    final tokens = cleaned
        .split(RegExp(r'[\s,;]+'))
        .where((token) => token.isNotEmpty)
        .toList();

    if (tokens.isEmpty) {
      throw const IrValidationException(
        'Die Pulsfolge ist leer. Gib mindestens zwei Werte in Mikrosekunden '
        'ein (z. B. „9000 4500 560 560 …“).',
      );
    }
    if (tokens.length < minEntries) {
      throw const IrValidationException(
        'Die Pulsfolge muss mindestens aus einem Puls und einer Pause '
        'bestehen (z. B. „9000 4500“).',
      );
    }
    if (tokens.length > maxEntries) {
      throw IrValidationException(
        'Die Pulsfolge ist zu lang (${tokens.length} Werte). Erlaubt sind '
        'höchstens $maxEntries Werte.',
      );
    }

    final pattern = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final value = _parseInteger(token);
      if (value == null) {
        throw IrValidationException(
          'Ungültiger Wert „$token“ an Position ${i + 1}. Erlaubt sind ganze '
          'Zahlen in Mikrosekunden (z. B. 9000 oder 0x2328).',
        );
      }
      if (value < minDurationUs || value > maxDurationUs) {
        throw IrValidationException(
          'Der Wert an Position ${i + 1} ($value µs) liegt außerhalb des '
          'erlaubten Bereichs von $minDurationUs bis $maxDurationUs µs.',
        );
      }
      pattern.add(value);
    }

    if (pattern.length.isOdd) {
      throw IrValidationException(
        'Die Pulsfolge enthält ${pattern.length} Werte, also eine ungerade '
        'Anzahl. Erwartet werden Puls/Pause-Paare – füge am Ende eine Pause '
        'hinzu oder entferne den letzten Wert.',
      );
    }
    return pattern;
  }

  static int? _parseInteger(String token) {
    if (RegExp(r'^0[xX][0-9a-fA-F]+$').hasMatch(token)) {
      return int.tryParse(token.substring(2), radix: 16);
    }
    if (RegExp(r'^\d+$').hasMatch(token)) {
      return int.tryParse(token);
    }
    return null;
  }

  /// Erzeugt aus Formulareingaben einen Raw-`IrCode`.
  static IrCode createCode({
    required Object? frequencyInput,
    required String patternInput,
  }) {
    final frequency = parseFrequency(frequencyInput);
    final pattern = parsePattern(patternInput);
    return IrCode.raw(frequencyHz: frequency, pattern: pattern);
  }
}
