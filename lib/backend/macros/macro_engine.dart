import '../ir/ir_encoder_registry.dart';
import '../ir/ir_validation_exception.dart';
import '../models/macro.dart';
import '../platform/ir_transmitter.dart';
import '../util/ir_callbacks.dart';

/// Fortschritt während der Ausführung eines Makros.
class MacroProgress {
  final int stepIndex;
  final int totalSteps;
  final MacroStep step;

  const MacroProgress({
    required this.stepIndex,
    required this.totalSteps,
    required this.step,
  });
}

/// Ergebnis eines Makro-Durchlaufs.
class MacroRunResult {
  final bool completed;
  final bool cancelled;
  final int executedSteps;

  /// Deutsche Fehlermeldung, falls ein Schritt fehlgeschlagen ist.
  final String? errorMessage;

  const MacroRunResult({
    required this.completed,
    required this.cancelled,
    required this.executedSteps,
    this.errorMessage,
  });

  bool get hasError => errorMessage != null;
}

/// Führt die Schritte eines Makros nacheinander aus.
///
/// Zwischen den Schritten wartet die Engine die jeweils konfigurierte Pause
/// ab. Die Wartezeit ist unterbrechbar: [cancel] stoppt das Makro innerhalb
/// weniger Millisekunden.
class MacroEngine {
  final IrSignalSender send;
  final DelayFunction delay;
  final IrEncoderRegistry registry;

  bool _cancelled = false;

  MacroEngine({
    required this.send,
    DelayFunction? delay,
    IrEncoderRegistry? registry,
  })  : delay = delay ?? defaultDelay,
        registry = registry ?? IrEncoderRegistry.instance;

  bool get isCancelled => _cancelled;

  /// Bricht ein laufendes Makro ab.
  void cancel() {
    _cancelled = true;
  }

  /// Führt [macro] aus und meldet jeden Schritt über [onProgress].
  Future<MacroRunResult> run(
    MacroWithSteps macro, {
    void Function(MacroProgress progress)? onProgress,
  }) async {
    _cancelled = false;
    final steps = macro.steps;
    var executed = 0;

    for (var i = 0; i < steps.length; i++) {
      if (_cancelled) {
        return MacroRunResult(
          completed: false,
          cancelled: true,
          executedSteps: executed,
        );
      }
      final step = steps[i];
      onProgress?.call(
        MacroProgress(stepIndex: i, totalSteps: steps.length, step: step),
      );
      try {
        final signal = registry.compile(step.code);
        await send(signal);
      } on IrValidationException catch (error) {
        return MacroRunResult(
          completed: false,
          cancelled: false,
          executedSteps: executed,
          errorMessage:
              'Schritt ${i + 1} („${step.label}“): ${error.message}',
        );
      } on IrTransmissionException catch (error) {
        return MacroRunResult(
          completed: false,
          cancelled: false,
          executedSteps: executed,
          errorMessage:
              'Schritt ${i + 1} („${step.label}“): ${error.message}',
        );
      } catch (error) {
        return MacroRunResult(
          completed: false,
          cancelled: false,
          executedSteps: executed,
          errorMessage:
              'Schritt ${i + 1} („${step.label}“): Senden fehlgeschlagen.',
        );
      }
      executed++;

      if (step.delayMsAfter > 0) {
        final finished = await interruptibleDelay(
          Duration(milliseconds: step.delayMsAfter),
          delay,
          () => _cancelled,
        );
        if (!finished) {
          return MacroRunResult(
            completed: false,
            cancelled: true,
            executedSteps: executed,
          );
        }
      }
    }

    return MacroRunResult(
      completed: !_cancelled,
      cancelled: _cancelled,
      executedSteps: executed,
    );
  }
}
