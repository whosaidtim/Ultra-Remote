import '../models/ir_signal.dart';

/// Funktion, die ein fertig kodiertes Signal sendet.
typedef IrSignalSender = Future<void> Function(IrSignal signal);

/// Funktion, die eine Pause abwartet (für Tests austauschbar).
typedef DelayFunction = Future<void> Function(Duration duration);

/// Standard-Pause über `Future.delayed`.
Future<void> defaultDelay(Duration duration) => Future<void>.delayed(duration);

/// Wartet [total] in kleinen Schritten und bricht ab, sobald [isCancelled]
/// `true` liefert. Gibt `false` zurück, wenn abgebrochen wurde.
Future<bool> interruptibleDelay(
  Duration total,
  DelayFunction delay,
  bool Function() isCancelled, {
  Duration slice = const Duration(milliseconds: 25),
}) async {
  var remaining = total.inMilliseconds;
  final sliceMs = slice.inMilliseconds;
  while (remaining > 0) {
    if (isCancelled()) return false;
    final step = remaining < sliceMs ? remaining : sliceMs;
    await delay(Duration(milliseconds: step));
    remaining -= step;
  }
  return !isCancelled();
}
