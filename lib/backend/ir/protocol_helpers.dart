import 'ir_validation_exception.dart';

/// Gemeinsame Hilfsfunktionen für Protokoll-Encoder: Validierung, Bitfolgen
/// und Timing-Aufbau.

/// Liest einen HEX-Wert aus [params] und prüft ihn gegen [min]..[max].
///
/// Wirft [IrValidationException] mit einer deutschen Meldung, wenn der Wert
/// fehlt, kein gültiges HEX ist oder außerhalb des Bereichs liegt.
int readHexInt(
  Map<String, dynamic> params,
  String key, {
  required String label,
  int min = 0,
  required int max,
}) {
  final raw = params[key];
  if (raw == null || (raw is String && raw.trim().isEmpty)) {
    throw IrValidationException('Für „$label“ fehlt ein Wert.');
  }
  final int value;
  if (raw is int) {
    value = raw;
  } else if (raw is String) {
    var text = raw.trim();
    if (text.toLowerCase().startsWith('0x')) {
      text = text.substring(2);
    }
    if (text.isEmpty || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(text)) {
      throw IrValidationException(
        '„$label“ ist kein gültiger HEX-Wert. Erlaubt sind nur die Zeichen 0–9 und A–F.',
      );
    }
    final parsed = int.tryParse(text, radix: 16);
    if (parsed == null) {
      throw IrValidationException('„$label“ ist zu groß für einen HEX-Wert.');
    }
    value = parsed;
  } else {
    throw IrValidationException('„$label“ muss ein HEX-Wert sein.');
  }
  if (value < min || value > max) {
    final minHex = min.toRadixString(16).toUpperCase().padLeft(2, '0');
    final maxHex = max.toRadixString(16).toUpperCase().padLeft(2, '0');
    throw IrValidationException(
      '„$label“ muss zwischen 0x$minHex und 0x$maxHex liegen '
      '(eingegeben: 0x${value.toRadixString(16).toUpperCase()}).',
    );
  }
  return value;
}

/// Liest ein HEX-Byte (0x00–0xFF).
int readHexByte(Map<String, dynamic> params, String key,
        {required String label}) =>
    readHexInt(params, key, label: label, max: 0xFF);

/// Liest ein HEX-Nibble (0x0–0xF).
int readHexNibble(Map<String, dynamic> params, String key,
        {required String label}) =>
    readHexInt(params, key, label: label, max: 0x0F);

/// Liest eine dezimale Ganzzahl aus [params].
int readDecimalInt(
  Map<String, dynamic> params,
  String key, {
  required String label,
  int min = 0,
  required int max,
}) {
  final raw = params[key];
  if (raw == null || (raw is String && raw.trim().isEmpty)) {
    throw IrValidationException('Für „$label“ fehlt ein Wert.');
  }
  final int value;
  if (raw is int) {
    value = raw;
  } else if (raw is String) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) {
      throw IrValidationException(
        '„$label“ muss eine ganze Zahl zwischen $min und $max sein.',
      );
    }
    value = parsed;
  } else {
    throw IrValidationException('„$label“ muss eine ganze Zahl sein.');
  }
  if (value < min || value > max) {
    throw IrValidationException(
      '„$label“ muss zwischen $min und $max liegen (eingegeben: $value).',
    );
  }
  return value;
}

/// Zerlegt eine HEX-Zeichenkette (optional mit Leerzeichen gruppiert) in
/// Bytes. Kürzere Eingaben werden links mit Nullbytes aufgefüllt.
///
/// Beispiel: `"41 54 32 00"` oder `"41543200"` mit [byteCount] = 4 ergibt
/// `[0x41, 0x54, 0x32, 0x00]`.
List<int> parseHexBytes(
  Object? raw, {
  required String label,
  required int byteCount,
}) {
  if (raw == null || (raw is String && raw.trim().isEmpty)) {
    throw IrValidationException('Für „$label“ fehlt ein Wert.');
  }
  if (raw is! String) {
    throw IrValidationException('„$label“ muss als HEX-Wert eingegeben werden.');
  }
  final compact = raw.replaceAll(RegExp(r'\s+'), '');
  if (compact.isEmpty ||
      compact.length > byteCount * 2 ||
      !RegExp(r'^[0-9a-fA-F]+$').hasMatch(compact)) {
    throw IrValidationException(
      '„$label“ muss aus höchstens ${byteCount * 2} HEX-Zeichen bestehen '
      '(0–9, A–F; Leerzeichen zur Gruppierung sind erlaubt).',
    );
  }
  final padded = compact.padLeft(byteCount * 2, '0');
  return <int>[
    for (var i = 0; i < byteCount; i++)
      int.parse(padded.substring(i * 2, i * 2 + 2), radix: 16),
  ];
}

/// Bitfolge eines Wertes, niedrigstwertiges Bit zuerst (LSB-first).
List<int> lsbBits(int value, int count) =>
    <int>[for (var i = 0; i < count; i++) (value >> i) & 1];

/// Bitfolge eines Wertes, höchstwertiges Bit zuerst (MSB-first).
List<int> msbBits(int value, int count) =>
    <int>[for (var i = count - 1; i >= 0; i--) (value >> i) & 1];

/// Dreht die Reihenfolge der Bits einer Bitfolge um (z. B. [0,1,1] → [1,1,0]).
List<int> reverseBits(Iterable<int> bits) => bits.toList().reversed.toList();

/// Ergänzt einen Puls und eine Pause an das Muster.
void addMarkSpace(List<int> pattern, int mark, int space) {
  pattern
    ..add(mark)
    ..add(space);
}

/// Hängt einen Puls oder eine Pause an und verschmilzt ihn mit dem vorherigen
/// Eintrag, falls dessen Pegel gleich ist.
///
/// Gerader Index = Puls, ungerader Index = Pause. Eine führende Pause wird
/// ignoriert, da ein Signal mit einem Puls beginnen muss.
void addHalfBit(List<int> pattern, bool isMark, int durationUs) {
  if (durationUs <= 0) return;
  if (pattern.isEmpty) {
    if (!isMark) return;
    pattern.add(durationUs);
    return;
  }
  final lastIsMark = pattern.length.isOdd;
  if (lastIsMark == isMark) {
    pattern[pattern.length - 1] += durationUs;
  } else {
    pattern.add(durationUs);
  }
}

/// Fügt eine Pause hinzu, sodass das Muster insgesamt [targetUs] Mikrosekunden
/// lang ist. Endet das Muster bereits mit einer Pause, wird diese verlängert.
void padToTotal(List<int> pattern, int targetUs) {
  if (pattern.isEmpty) return;
  final used = pattern.fold<int>(0, (sum, value) => sum + value);
  final gap = targetUs - used;
  if (gap <= 0) return;
  if (pattern.length.isEven) {
    pattern[pattern.length - 1] += gap;
  } else {
    pattern.add(gap);
  }
}

/// Codiert Manchester-Halb Bits (RC5-Stil) in ein Timing-Muster.
///
/// Für jedes Bit werden zwei Halb Bits erzeugt: ein `1`-Bit besteht aus
/// Pause → Puls, ein `0`-Bit aus Puls → Pause. Die führende Pause des ersten
/// Bits (Start-Bit = 1) wird nicht gesendet, da die Leitung vorher ruht.
List<int> encodeManchesterHalfBits(List<int> bits, {required int unitUs}) {
  final halfLevels = <bool>[];
  for (final bit in bits) {
    final one = bit == 1;
    halfLevels
      ..add(!one)
      ..add(one);
  }
  final pattern = <int>[];
  if (halfLevels.length < 2) return pattern;
  // Ab der zweiten Hälfte des Start-Bits senden.
  addHalfBit(pattern, halfLevels[1], unitUs);
  for (var i = 2; i < halfLevels.length; i++) {
    addHalfBit(pattern, halfLevels[i], unitUs);
  }
  return pattern;
}

/// Verwaltet das Toggle-Bit zustandsbehafteter Protokolle (RC5, RC6, …).
///
/// Wird kein `toggle`-Parameter übergeben, wechselt das Bit bei jedem neuen
/// Kommando und bleibt bei einer Wiederholung (`_repeat: true`) gleich.
class ToggleBitTracker {
  bool _toggle = false;
  int? _lastPayload;

  /// Ermittelt den Toggle-Wert für [payload].
  ///
  /// Mit [preview] = true bleibt der interne Zustand unverändert.
  bool resolve(
    Map<String, dynamic> params,
    int payload, {
    required bool preview,
    required String protocolLabel,
  }) {
    final raw = params['toggle'];
    if (raw != null) {
      final bool value;
      if (raw is bool) {
        value = raw;
      } else if (raw is int) {
        if (raw != 0 && raw != 1) {
          throw IrValidationException(
            'Das Toggle-Bit von $protocolLabel muss 0 oder 1 sein.',
          );
        }
        value = raw == 1;
      } else if (raw is String) {
        final text = raw.trim().toLowerCase();
        if (text == '1' || text == 'true') {
          value = true;
        } else if (text == '0' || text == 'false') {
          value = false;
        } else {
          throw IrValidationException(
            'Das Toggle-Bit von $protocolLabel muss 0 oder 1 sein.',
          );
        }
      } else {
        throw IrValidationException(
          'Das Toggle-Bit von $protocolLabel muss 0 oder 1 sein.',
        );
      }
      if (!preview) {
        _toggle = value;
        _lastPayload = payload;
      }
      return value;
    }

    final isRepeat = params['_repeat'] == true && _lastPayload == payload;
    final value = isRepeat ? _toggle : !_toggle;
    if (!preview) {
      _toggle = value;
      _lastPayload = payload;
    }
    return value;
  }
}
