import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/ir/pronto_codec.dart';
import 'package:ultra_remote/backend/ir/raw_signal_codec.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';

void main() {
  group('ProntoCodec', () {
    test('parst Raw-Codes (0000) mit Frequenz und Timings', () {
      // Teiler 0x006D = 109 → ca. 38029 Hz; 0x0010 = 16 Perioden, 0x0020 = 32.
      final signal = ProntoCodec.parse('0000 006D 0001 0000 0010 0020');
      expect(signal.frequencyHz, 38029);
      expect(signal.pattern, <int>[421, 841]);
    });

    test('parst gelernte Raw-Codes (0100) inklusive Repeat-Sequenz', () {
      final signal =
          ProntoCodec.parse('0100 006D 0001 0001 0010 0020 0030 0040');
      expect(signal.pattern, <int>[421, 841, 1262, 1683]);
    });

    test('normalisiert Schreibweise und erzeugt einen IrCode', () {
      final code = ProntoCodec.createCode('0000 006d 0001 0000 0010 0020');
      expect(code.format, IrCodeFormat.pronto);
      expect(code.prontoHex, '0000 006D 0001 0000 0010 0020');
      expect(code.frequencyHz, 38029);
      expect(code.pattern, <int>[421, 841]);
    });

    test('lehnt ungültige Eingaben mit klaren Meldungen ab', () {
      expect(
        () => ProntoCodec.parse('   '),
        throwsA(isA<IrValidationException>()
            .having((e) => e.message, 'message', contains('leer'))),
      );
      expect(
        () => ProntoCodec.parse('0000 006D 0001'),
        throwsA(isA<IrValidationException>()
            .having((e) => e.message, 'message', contains('zu kurz'))),
      );
      expect(
        () => ProntoCodec.parse('0000 006G 0001 0000 0010 0020'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('Ungültiges Wort'),
        )),
      );
      expect(
        () => ProntoCodec.parse('5000 006D 0001 0000 0010 0020'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('Nicht unterstütztes Pronto-Format'),
        )),
      );
      expect(
        () => ProntoCodec.parse('0000 0000 0001 0000 0010 0020'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('Frequenzcode'),
        )),
      );
      expect(
        () => ProntoCodec.parse('0000 006D 0002 0000 0010 0020'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('unvollständig'),
        )),
      );
      expect(
        () => ProntoCodec.parse('0000 006D 0001 0000 0010 0000'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('Timing-Wert'),
        )),
      );
    });
  });

  group('RawSignalCodec', () {
    test('parst Leerzeichen, Kommas, Semikolons und Zeilenumbrüche', () {
      final pattern =
          RawSignalCodec.parsePattern('9000, 4500; 560 560\n560,1687 [560 560]');
      expect(pattern, <int>[9000, 4500, 560, 560, 560, 1687, 560, 560]);
    });

    test('unterstützt HEX-Werte und Kommentare', () {
      final pattern = RawSignalCodec.parsePattern('''
        # NEC-Vorspann
        9000 4500 // Puls und Pause
        0x232 0x232
      ''');
      expect(pattern, <int>[9000, 4500, 562, 562]);
    });

    test('parst Trägerfrequenzen mit Einheiten', () {
      expect(RawSignalCodec.parseFrequency('38000'), 38000);
      expect(RawSignalCodec.parseFrequency('38 kHz'), 38000);
      expect(RawSignalCodec.parseFrequency('38.5kHz'), 38500);
      expect(RawSignalCodec.parseFrequency('36000 Hz'), 36000);
      expect(RawSignalCodec.parseFrequency(null, allowDefault: true), 38000);
      expect(
        () => RawSignalCodec.parseFrequency('5 kHz'),
        throwsA(isA<IrValidationException>()),
      );
      expect(
        () => RawSignalCodec.parseFrequency('bald'),
        throwsA(isA<IrValidationException>()),
      );
    });

    test('lehnt fehlerhafte Pulsfolgen mit klaren Meldungen ab', () {
      expect(
        () => RawSignalCodec.parsePattern('   '),
        throwsA(isA<IrValidationException>()
            .having((e) => e.message, 'message', contains('leer'))),
      );
      expect(
        () => RawSignalCodec.parsePattern('9000'),
        throwsA(isA<IrValidationException>()
            .having((e) => e.message, 'message', contains('mindestens'))),
      );
      expect(
        () => RawSignalCodec.parsePattern('9000 4500 560'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('ungerade'),
        )),
      );
      expect(
        () => RawSignalCodec.parsePattern('9000 4500 560 abc'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('Ungültiger Wert „abc“'),
        )),
      );
      expect(
        () => RawSignalCodec.parsePattern('9000 4500 0 560'),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('außerhalb des erlaubten Bereichs'),
        )),
      );
      expect(
        () => RawSignalCodec.parsePattern(List.filled(1026, '500').join(' ')),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          contains('zu lang'),
        )),
      );
    });

    test('erzeugt einen Raw-IrCode aus Formulareingaben', () {
      final code = RawSignalCodec.createCode(
        frequencyInput: '38 kHz',
        patternInput: '9000 4500 560 560',
      );
      expect(code.format, IrCodeFormat.raw);
      expect(code.frequencyHz, 38000);
      expect(code.pattern, <int>[9000, 4500, 560, 560]);
    });
  });
}
