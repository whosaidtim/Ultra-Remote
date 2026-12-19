/// Fehler bei der Validierung oder Kodierung eines IR-Signals.
///
/// Die Nachricht ist deutsch und kann direkt in der Oberfläche angezeigt
/// werden.
class IrValidationException implements Exception {
  final String message;

  const IrValidationException(this.message);

  @override
  String toString() => message;
}
