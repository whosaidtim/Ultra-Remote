import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/util/formatting.dart';

void main() {
  group('formatCount', () {
    test('gruppiert Tausender mit Punkten', () {
      expect(formatCount(0), '0');
      expect(formatCount(843), '843');
      expect(formatCount(2043), '2.043');
      expect(formatCount(37638), '37.638');
      expect(formatCount(1234567), '1.234.567');
      expect(formatCount(-2043), '-2.043');
    });
  });

  group('formatCarrierRange', () {
    test('zeigt gleiche Unter- und Obergrenze als Einzelwert', () {
      expect(formatCarrierRange(30000, 30000), '30 kHz');
      expect(formatCarrierRange(38000, 38000), '38 kHz');
      expect(formatCarrierRange(56000, 56000), '56 kHz');
    });

    test('zeigt Bereiche mit Gedankenstrich', () {
      expect(formatCarrierRange(30000, 40000), '30–40 kHz');
      expect(formatCarrierRange(32500, 40000), '32,5–40 kHz');
    });
  });

  group('formatDurationMs', () {
    test('formatiert Sekunden auf Deutsch, auch unter einer Sekunde', () {
      expect(formatDurationMs(0), '0 s');
      expect(formatDurationMs(200), '0,2 s');
      expect(formatDurationMs(400), '0,4 s');
      expect(formatDurationMs(900), '0,9 s');
      expect(formatDurationMs(1000), '1 s');
      expect(formatDurationMs(1500), '1,5 s');
      expect(formatDurationMs(2000), '2 s');
      expect(formatDurationMs(20000), '20 s');
    });
  });
}
