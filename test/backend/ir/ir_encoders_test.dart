import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/ir/protocols/denon.dart';
import 'package:ultra_remote/backend/ir/protocols/jvc.dart';
import 'package:ultra_remote/backend/ir/protocols/kaseikyo.dart';
import 'package:ultra_remote/backend/ir/protocols/marantz.dart';
import 'package:ultra_remote/backend/ir/protocols/nec_family.dart';
import 'package:ultra_remote/backend/ir/protocols/pioneer.dart';
import 'package:ultra_remote/backend/ir/protocols/rc5.dart';
import 'package:ultra_remote/backend/ir/protocols/rc6.dart';
import 'package:ultra_remote/backend/ir/protocols/rca.dart';
import 'package:ultra_remote/backend/ir/protocols/samsung.dart';
import 'package:ultra_remote/backend/ir/protocols/sharp.dart';
import 'package:ultra_remote/backend/ir/protocols/sirc.dart';
import 'package:ultra_remote/backend/ir/protocols/thomson7.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';

/// Prüft grundlegende Eigenschaften eines Timing-Musters.
void expectValidPattern(List<int> pattern, {int? expectedFrequency}) {
  expect(pattern.length, greaterThanOrEqualTo(2));
  expect(pattern.length.isEven, isTrue, reason: 'Muster muss mit Pause enden');
  expect(pattern.every((value) => value > 0), isTrue);
}

/// Liest Pulse-Distance-Bits (Puls konstant, Pause unterscheidet 0/1) aus
/// einem Muster ab [startIndex].
List<int> decodePulseDistanceBits(
  List<int> pattern, {
  required int startIndex,
  required int bitCount,
  required int oneSpace,
}) {
  final bits = <int>[];
  for (var i = 0; i < bitCount; i++) {
    final spaceIndex = startIndex + i * 2 + 1;
    bits.add(pattern[spaceIndex] == oneSpace ? 1 : 0);
  }
  return bits;
}

int bitsToIntLsb(List<int> bits) {
  var value = 0;
  for (var i = 0; i < bits.length; i++) {
    if (bits[i] == 1) value |= 1 << i;
  }
  return value;
}

List<int> bytesFromLsbBits(List<int> bits) {
  final bytes = <int>[];
  for (var i = 0; i + 8 <= bits.length; i += 8) {
    bytes.add(bitsToIntLsb(bits.sublist(i, i + 8)));
  }
  return bytes;
}

void main() {
  group('NEC-Familie', () {
    test('NEC kodiert Adresse, ~Adresse, Kommando und ~Kommando', () {
      final signal = const NecEncoder().encode(
        <String, dynamic>{'address': '04', 'command': '08'},
      );
      expect(signal.frequencyHz, 38000);
      expectValidPattern(signal.pattern);
      expect(signal.totalDurationUs, 108000);
      expect(signal.pattern[0], 9000);
      expect(signal.pattern[1], 4500);
      expect(signal.pattern[2], 562);

      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 32,
        oneSpace: 1687,
      );
      expect(bytesFromLsbBits(bits), <int>[0x04, 0xFB, 0x08, 0xF7]);
    });

    test('NEC akzeptiert 0x-Präfix und Zahlenwerte', () {
      final a = const NecEncoder().encode(
        <String, dynamic>{'address': '0x04', 'command': 8},
      );
      final b = const NecEncoder().encode(
        <String, dynamic>{'address': '04', 'command': '08'},
      );
      expect(a.pattern, b.pattern);
    });

    test('NECext überträgt 16-Bit-Adresse und Kommando mit Invertierung', () {
      final signal = const NecExtendedEncoder().encode(
        <String, dynamic>{'address': '7201', 'command': '1E'},
      );
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 32,
        oneSpace: 1687,
      );
      expect(bytesFromLsbBits(bits), <int>[0x01, 0x72, 0x1E, 0xE1]);
      expect(signal.totalDurationUs, 108000);
    });

    test('NEC42 überträgt 13-Bit-Adresse, Kommando und Invertierungen', () {
      final signal = const Nec42Encoder().encode(
        <String, dynamic>{'address': '0051', 'command': '20'},
      );
      expectValidPattern(signal.pattern);
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 42,
        oneSpace: 1687,
      );
      expect(bitsToIntLsb(bits.sublist(0, 13)), 0x51);
      expect(bitsToIntLsb(bits.sublist(13, 26)), 0x1FAE); // ~0x51 & 0x1FFF
      expect(bitsToIntLsb(bits.sublist(26, 34)), 0x20);
      expect(bitsToIntLsb(bits.sublist(34, 42)), 0xDF);
      expect(signal.totalDurationUs, 108000);
    });

    test('NEC lehnt ungültige Eingaben mit deutschen Meldungen ab', () {
      expect(
        () => const NecEncoder().encode(<String, dynamic>{'address': '04'}),
        throwsA(
          isA<IrValidationException>().having(
            (e) => e.message,
            'message',
            contains('Kommando'),
          ),
        ),
      );
      expect(
        () => const NecEncoder()
            .encode(<String, dynamic>{'address': 'ZZ', 'command': '08'}),
        throwsA(
          isA<IrValidationException>().having(
            (e) => e.message,
            'message',
            contains('kein gültiger HEX-Wert'),
          ),
        ),
      );
      expect(
        () => const NecEncoder()
            .encode(<String, dynamic>{'address': '100', 'command': '08'}),
        throwsA(isA<IrValidationException>()),
      );
    });
  });

  group('Samsung', () {
    test('Samsung32 sendet Adresse doppelt und Kommando invertiert', () {
      final signal = const Samsung32Encoder().encode(
        <String, dynamic>{'address': '07', 'command': '02'},
      );
      expect(signal.frequencyHz, 38000);
      expectValidPattern(signal.pattern);
      expect(signal.pattern.sublist(0, 2), <int>[4500, 4500]);
      expect(signal.pattern.sublist(signal.pattern.length - 2),
          <int>[550, 46000]);
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 32,
        oneSpace: 1650,
      );
      expect(bytesFromLsbBits(bits), <int>[0x07, 0x07, 0x02, 0xFD]);
    });

    test('Samsung36 nutzt zwei PWM-Blöcke mit 4500-µs-Trennzeichen', () {
      final signal = const Samsung36Encoder().encode(
        <String, dynamic>{'hex': '07010203'},
      );
      expectValidPattern(signal.pattern);
      expect(signal.pattern.sublist(0, 2), <int>[4500, 4500]);
      expect(signal.pattern[2 + 16 * 2], 500);
      expect(signal.pattern[2 + 16 * 2 + 1], 4500);
      expect(signal.pattern.sublist(signal.pattern.length - 2),
          <int>[500, 59000]);
      // 36 PWM-Bits plus zwei Vorspann-/Trenn-/Abschlusspaare.
      expect(signal.pattern.length, 2 + 36 * 2 + 2 + 2);
    });
  });

  group('RC5 / RC5X', () {
    test('RC5 erzeugt 114-ms-Rahmen und wechselt das Toggle-Bit', () {
      final encoder = Rc5Encoder();
      final first = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '0C',
        'toggle': 'automatisch',
      });
      expect(first.frequencyHz, 36000);
      expectValidPattern(first.pattern);
      expect(first.totalDurationUs, 114000);

      final second = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '0C',
        'toggle': 'automatisch',
      });
      // Zweites Kommando: Toggle-Bit ist gekippt → anderes Muster.
      expect(second.pattern, isNot(equals(first.pattern)));

      // Wiederholung behält das Toggle-Bit bei.
      final third = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '0C',
        'toggle': 'automatisch',
        '_repeat': true,
      });
      expect(third.pattern, equals(second.pattern));
    });

    test('Vorschau verändert den Toggle-Zustand nicht', () {
      final encoder = Rc5Encoder();
      final params = <String, dynamic>{
        'address': '05',
        'command': '10',
        'toggle': 'automatisch',
      };
      final preview = encoder.encode(params, preview: true);
      final real = encoder.encode(params);
      expect(real.pattern, preview.pattern);
    });

    test('RC5X unterstützt 7-Bit-Kommandos', () {
      final encoder = Rc5xEncoder();
      final a = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '4C',
        'toggle': '0',
      });
      final b = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '0C',
        'toggle': '0',
      });
      expect(a.totalDurationUs, 114000);
      expect(a.pattern, isNot(equals(b.pattern)));
      expect(
        () => encoder.encode(<String, dynamic>{
          'address': '00',
          'command': '80',
          'toggle': '0',
        }),
        throwsA(isA<IrValidationException>()),
      );
    });
  });

  group('RC6', () {
    test('RC6 beginnt mit Vorspann 2666/889 und endet mit 2666 µs Pause',
        () {
      final encoder = Rc6Encoder();
      final signal = encoder.encode(<String, dynamic>{
        'address': '20',
        'command': '0C',
        'toggle': '0',
      });
      expect(signal.frequencyHz, 36000);
      expectValidPattern(signal.pattern);
      expect(signal.pattern[0], 2666);
      expect(signal.pattern[1], 889);
      expect(signal.pattern.last, 2666);
    });

    test('RC6-Toggle wechselt automatisch und respektiert Vorgaben', () {
      final encoder = Rc6Encoder();
      final a = encoder.encode(<String, dynamic>{'address': '20', 'command': '0C'});
      final b = encoder.encode(<String, dynamic>{'address': '20', 'command': '0C'});
      expect(a.pattern, isNot(equals(b.pattern)));
      final forced = encoder.encode(<String, dynamic>{
        'address': '20',
        'command': '0C',
        'toggle': '1',
      });
      final forcedAgain = encoder.encode(<String, dynamic>{
        'address': '20',
        'command': '0C',
        'toggle': '1',
      });
      expect(forced.pattern, forcedAgain.pattern);
    });
  });

  group('Sony SIRC', () {
    test('SIRC-12 sendet drei 45-ms-Rahmen mit LSB-first-Bits', () {
      final signal = const Sirc12Encoder().encode(
        <String, dynamic>{'address': '01', 'command': '15'},
      );
      expect(signal.frequencyHz, 40000);
      expect(signal.totalDurationUs, 135000);
      expect(signal.pattern.sublist(0, 2), <int>[2400, 600]);
      // Kommando 0x15 = 0b0010101 (LSB-first: 1,0,1,0,1,0,0),
      // Adresse 0x01 (LSB-first: 1,0,0,0,0).
      final marks = <int>[
        for (var i = 2; i < 26; i += 2) signal.pattern[i],
      ];
      expect(marks, <int>[
        1200, 600, 1200, 600, 1200, 600, 600, // Kommando
        1200, 600, 600, 600, 600, // Adresse
      ]);
      // Drei identische Rahmen.
      const frameLength = 26;
      expect(
        signal.pattern.sublist(frameLength, frameLength * 2),
        signal.pattern.sublist(0, frameLength),
      );
      expect(
        signal.pattern.sublist(frameLength * 2),
        signal.pattern.sublist(0, frameLength),
      );
    });

    test('SIRC-15 und SIRC-20 prüfen ihre Adressgrenzen', () {
      expect(
        const Sirc15Encoder()
            .encode(<String, dynamic>{'address': '30', 'command': '15'})
            .totalDurationUs,
        135000,
      );
      expect(
        () => const Sirc15Encoder()
            .encode(<String, dynamic>{'address': '100', 'command': '15'}),
        throwsA(isA<IrValidationException>()),
      );
      final s20 = const Sirc20Encoder()
          .encode(<String, dynamic>{'address': '1A07', 'command': '32'});
      expect(s20.totalDurationUs, 135000);
      expect(
        () => const Sirc20Encoder()
            .encode(<String, dynamic>{'address': '2000', 'command': '32'}),
        throwsA(isA<IrValidationException>()),
      );
    });
  });

  group('Kaseikyo', () {
    test('Kaseikyo berechnet Paritäts- und Prüfbytes', () {
      final signal = const KaseikyoEncoder().encode(
        <String, dynamic>{'address': '41 54 32 00', 'command': '05 00'},
      );
      expect(signal.frequencyHz, 37000);
      expectValidPattern(signal.pattern);
      expect(signal.pattern.sublist(0, 2), <int>[3456, 1728]);
      // 48 Datenbits, danach Abschlusspuls 432 + 74000 µs Pause.
      expect(signal.pattern.length, 2 + 48 * 2 + 2);
      expect(signal.pattern.sublist(signal.pattern.length - 2),
          <int>[432, 74000]);
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 48,
        oneSpace: 1296,
      );
      expect(
        bytesFromLsbBits(bits),
        <int>[0x54, 0x32, 0x40, 0x51, 0x00, 0x11],
      );
    });
  });

  group('Weitere Protokolle', () {
    test('JVC, Sharp und Denon liefern gültige Muster', () {
      final jvc = const JvcEncoder()
          .encode(<String, dynamic>{'hex': '10EF'});
      expect(jvc.frequencyHz, 38000);
      expectValidPattern(jvc.pattern);
      expect(jvc.pattern.sublist(0, 2), <int>[8400, 4200]);
      expect(jvc.pattern.sublist(jvc.pattern.length - 2), <int>[525, 21000]);

      final sharp = const SharpEncoder()
          .encode(<String, dynamic>{'hex': '5AA0'});
      expectValidPattern(sharp.pattern);
      expect(sharp.pattern.sublist(sharp.pattern.length - 2),
          <int>[280, 43560]);

      final denon = const DenonEncoder()
          .encode(<String, dynamic>{'hex': '1A20'});
      expectValidPattern(denon.pattern);
      expect(denon.pattern.sublist(denon.pattern.length - 2),
          <int>[280, 43560]);
    });

    test('Marantz unterstützt Erweiterung und Toggle', () {
      final encoder = MarantzEncoder();
      final a = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '10',
        'extension': '00',
        'toggle': '0',
      });
      expect(a.frequencyHz, 36000);
      expectValidPattern(a.pattern);
      expect(a.totalDurationUs, 114000);
      // Ohne Erweiterung wird 0 verwendet.
      final b = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '10',
        'toggle': '0',
      });
      expect(a.pattern, b.pattern);
      // Andere Erweiterung → anderes Muster.
      final c = encoder.encode(<String, dynamic>{
        'address': '00',
        'command': '10',
        'extension': '3F',
        'toggle': '0',
      });
      expect(c.pattern, isNot(equals(a.pattern)));
    });

    test('Pioneer sendet den Rahmen zweimal', () {
      final signal = const PioneerEncoder().encode(
        <String, dynamic>{'address': 'A5', 'command': '1C'},
      );
      expect(signal.frequencyHz, 40000);
      expectValidPattern(signal.pattern);
      expect(signal.pattern.sublist(0, 2), <int>[8500, 4225]);
      final half = signal.pattern.length ~/ 2;
      expect(signal.pattern.sublist(half), signal.pattern.sublist(0, half));
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 32,
        oneSpace: 1500,
      );
      expect(bytesFromLsbBits(bits), <int>[0xA5, 0x5A, 0x1C, 0xE3]);
    });

    test('RCA kodiert 4-Bit-Adresse und 8-Bit-Kommando mit Invertierung', () {
      final signal = const RcaEncoder().encode(
        <String, dynamic>{'address': '0F', 'command': '54'},
      );
      expect(signal.frequencyHz, 38000);
      expectValidPattern(signal.pattern);
      expect(signal.pattern.sublist(0, 2), <int>[4000, 4000]);
      final bits = decodePulseDistanceBits(
        signal.pattern,
        startIndex: 2,
        bitCount: 24,
        oneSpace: 2000,
      );
      expect(bitsToIntLsb(bits.sublist(0, 4)), 0x0F);
      expect(bitsToIntLsb(bits.sublist(4, 12)), 0x54);
      expect(bitsToIntLsb(bits.sublist(12, 16)), 0x00);
      expect(bitsToIntLsb(bits.sublist(16, 24)), 0xAB);
    });

    test('Thomson7 sendet zwei 80-ms-Rahmen', () {
      final signal = Thomson7Encoder().encode(
        <String, dynamic>{
          'address': '0A',
          'command': '35',
          'toggle': '0',
        },
      );
      expect(signal.frequencyHz, 33000);
      expectValidPattern(signal.pattern);
      expect(signal.totalDurationUs, 160000);
      final half = signal.pattern.length ~/ 2;
      expect(signal.pattern.sublist(half), signal.pattern.sublist(0, half));
    });
  });

  group('Registry', () {
    test('enthält ein breites Protokoll-Set', () {
      final registry = IrEncoderRegistry.instance;
      expect(registry.encoders.length, greaterThanOrEqualTo(20));
      for (final id in <String>[
        'nec',
        'nec2',
        'necext',
        'nec42',
        'necx1',
        'necx2',
        'samsung32',
        'samsung36',
        'rc5',
        'rc5x',
        'rc6',
        'sirc12',
        'sirc15',
        'sirc20',
        'kaseikyo',
        'jvc',
        'sharp',
        'denon',
        'marantz',
        'pioneer',
        'rca',
        'thomson7',
      ]) {
        expect(registry.supports(id), isTrue, reason: 'Protokoll $id fehlt');
      }
    });

    test('jede Definition hat deutsche Beschreibung und gültige Felder', () {
      for (final definition in IrEncoderRegistry.instance.definitions) {
        expect(definition.displayName, isNotEmpty);
        expect(definition.description, isNotNull);
        expect(definition.fields, isNotEmpty);
        for (final field in definition.fields) {
          expect(field.label, isNotEmpty);
        }
      }
    });

    test('kompiliert Protokoll-, Pronto- und Raw-Codes', () {
      final registry = IrEncoderRegistry.instance;

      final proto = registry.compile(
        const IrCode.protocol(
          protocolId: 'nec',
          params: <String, dynamic>{'address': '04', 'command': '08'},
        ),
      );
      expect(proto.frequencyHz, 38000);

      final raw = registry.compile(
        const IrCode.raw(
          frequencyHz: 38000,
          pattern: <int>[9000, 4500, 560, 560],
        ),
      );
      expect(raw.pattern, <int>[9000, 4500, 560, 560]);

      expect(
        () => registry.compile(
          const IrCode.protocol(protocolId: 'gibtsnicht', params: {}),
        ),
        throwsA(
          isA<IrValidationException>().having(
            (e) => e.message,
            'message',
            contains('Unbekanntes IR-Protokoll'),
          ),
        ),
      );
      expect(
        () => registry.compile(
          const IrCode.raw(frequencyHz: 38000, pattern: <int>[9000, 4500, 560]),
        ),
        throwsA(isA<IrValidationException>()),
      );
    });

    test('IrCode übersteht JSON-Serialisierung', () {
      final codes = <IrCode>[
        const IrCode.protocol(
          protocolId: 'samsung32',
          params: <String, dynamic>{'address': '07', 'command': '02'},
        ),
        const IrCode.pronto(
          prontoHex: '0000 006D 0001 0000 0010 0020',
          frequencyHz: 38029,
          pattern: <int>[421, 841],
        ),
        const IrCode.raw(frequencyHz: 38000, pattern: <int>[9000, 4500]),
      ];
      for (final code in codes) {
        final restored = IrCode.fromJson(code.toJson());
        expect(restored.format, code.format);
        expect(restored.toJson(), code.toJson());
      }
      expect(
        () => IrCode.fromJson(<String, dynamic>{'format': 'quatsch'}),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
