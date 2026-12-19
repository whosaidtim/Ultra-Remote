import '../ir/ir_encoder_registry.dart';
import '../ir/ir_validation_exception.dart';
import '../util/ir_callbacks.dart';
import 'tv_killer_catalog.dart';

/// Fortschrittsmeldung des TV-Killers (wird vor jedem Senden aufgerufen).
class TvKillerProgress {
  /// Index des aktuellen Codes innerhalb der Codeliste (0-basiert).
  final int index;

  /// Gesamtzahl der Codes in der Codeliste.
  final int total;

  /// Aktueller Durchlauf (1-basiert; bei Wiederholung > 1).
  final int round;

  final TvKillerCode code;

  const TvKillerProgress({
    required this.index,
    required this.total,
    required this.round,
    required this.code,
  });
}

/// Ergebnis eines TV-Killer-Durchlaufs.
class TvKillerRunResult {
  /// Anzahl erfolgreich gesendeter Codes.
  final int sentCodes;

  /// Anzahl begonnener Durchläufe.
  final int rounds;

  /// `true`, wenn der Durchlauf abgebrochen wurde.
  final bool cancelled;

  /// Anzahl übersprungener Codes (z. B. wegen ungültiger Daten).
  final int failedCodes;

  const TvKillerRunResult({
    required this.sentCodes,
    required this.rounds,
    required this.cancelled,
    this.failedCodes = 0,
  });
}

/// Sendet Power-Codes nacheinander mit konfigurierbarem Intervall.
///
/// Unterstützt den Universal-Modus (alle Codes) und den Marken-Modus
/// (Teilmenge) sowie einen optionalen Wiederholungsmodus.
class TvKillerRunner {
  final IrSignalSender send;
  final DelayFunction delay;
  final IrEncoderRegistry registry;

  bool _cancelled = false;

  TvKillerRunner({
    required this.send,
    DelayFunction? delay,
    IrEncoderRegistry? registry,
  })  : delay = delay ?? defaultDelay,
        registry = registry ?? IrEncoderRegistry.instance;

  bool get isCancelled => _cancelled;

  /// Bricht den laufenden Durchlauf ab.
  void stop() {
    _cancelled = true;
  }

  /// Startet den Durchlauf über [codes].
  ///
  /// Mit [repeat] = true werden die Codes wiederholt gesendet, bis [stop]
  /// aufgerufen wird. Zwischen zwei Codes wird [interval] gewartet.
  Future<TvKillerRunResult> run({
    required List<TvKillerCode> codes,
    required Duration interval,
    required bool repeat,
    void Function(TvKillerProgress progress)? onProgress,
  }) async {
    _cancelled = false;
    if (codes.isEmpty) {
      return const TvKillerRunResult(sentCodes: 0, rounds: 0, cancelled: false);
    }

    var sent = 0;
    var failed = 0;
    var rounds = 0;

    for (var round = 1; repeat || round == 1; round++) {
      rounds = round;
      for (var i = 0; i < codes.length; i++) {
        if (_cancelled) {
          return TvKillerRunResult(
            sentCodes: sent,
            rounds: rounds,
            cancelled: true,
            failedCodes: failed,
          );
        }
        final code = codes[i];
        onProgress?.call(
          TvKillerProgress(index: i, total: codes.length, round: round, code: code),
        );
        // Der Fortschritts-Callback darf den Durchlauf abbrechen.
        if (_cancelled) {
          return TvKillerRunResult(
            sentCodes: sent,
            rounds: rounds,
            cancelled: true,
            failedCodes: failed,
          );
        }
        try {
          final signal = registry.compile(code.code);
          await send(signal);
          sent++;
        } on IrValidationException {
          failed++;
        } catch (_) {
          failed++;
        }

        final isLastCodeOfRun = !repeat && i == codes.length - 1;
        if (interval > Duration.zero && !isLastCodeOfRun) {
          final finished = await interruptibleDelay(
            interval,
            delay,
            () => _cancelled,
          );
          if (!finished) {
            return TvKillerRunResult(
              sentCodes: sent,
              rounds: rounds,
              cancelled: true,
              failedCodes: failed,
            );
          }
        }
      }
    }

    return TvKillerRunResult(
      sentCodes: sent,
      rounds: rounds,
      cancelled: _cancelled,
      failedCodes: failed,
    );
  }
}
