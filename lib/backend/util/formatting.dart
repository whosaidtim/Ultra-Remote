/// Formatiert eine Dauer in Millisekunden auf Deutsch (z. B. `1,5 s`, `0,4 s`).
String formatDurationMs(int milliseconds) {
  // Ganze Sekunden ohne ",0" anzeigen (z. B. `2 s` statt `2,0 s`, `0 s` für 0).
  // Werte unter einer Sekunde bleiben Sekunden mit einer Dezimalstelle
  // (z. B. `0,4 s` statt `400 ms`).
  if (milliseconds % 1000 == 0) return '${milliseconds ~/ 1000} s';
  final seconds = milliseconds / 1000;
  final text = seconds.toStringAsFixed(1).replaceAll('.', ',');
  return '$text s';
}

/// Formatiert eine ganze Zahl mit Tausenderpunkten (z. B. `37638` → `37.638`).
String formatCount(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    if (i > 0 && remaining % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}

/// Formatiert einen Trägerfrequenzbereich: `30 kHz` bei gleicher Unter- und
/// Obergrenze, sonst `30–40 kHz`.
String formatCarrierRange(int minHz, int maxHz) {
  String format(int hz) {
    final khz = hz / 1000;
    if (khz == khz.roundToDouble()) return '${khz.round()}';
    return khz.toStringAsFixed(1).replaceAll('.', ',');
  }

  if (minHz == maxHz) return '${format(minHz)} kHz';
  return '${format(minHz)}–${format(maxHz)} kHz';
}
