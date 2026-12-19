/// Formatiert eine Dauer in Millisekunden auf Deutsch (z. B. `1,5 s`, `450 ms`).
String formatDurationMs(int milliseconds) {
  if (milliseconds < 1000) return '$milliseconds ms';
  final seconds = milliseconds / 1000;
  if (seconds == seconds.roundToDouble()) return '${seconds.round()} s';
  final text = seconds.toStringAsFixed(1).replaceAll('.', ',');
  return '$text s';
}
