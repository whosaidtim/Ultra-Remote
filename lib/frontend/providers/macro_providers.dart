import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/macros/macro_engine.dart';
import '../../backend/models/macro.dart';
import 'app_providers.dart';

/// Alle Makros samt Schritten, alphabetisch sortiert (reaktiv).
final macrosProvider = StreamProvider<List<MacroWithSteps>>((ref) {
  return ref.watch(macroRepositoryProvider).watchAllMacrosWithSteps().map((list) {
    final sorted = List<MacroWithSteps>.of(list)
      ..sort(
        (a, b) => a.macro.name.toLowerCase().compareTo(b.macro.name.toLowerCase()),
      );
    return sorted;
  });
});

/// Ein Makro samt Schritten (reaktiv).
final macroWithStepsProvider =
    StreamProvider.family<MacroWithSteps?, String>(
  (ref, macroId) =>
      ref.watch(macroRepositoryProvider).watchMacroWithSteps(macroId),
);

/// Zustand der Makro-Ausführung.
class MacroRunState {
  final String? macroId;
  final String? macroName;
  final bool running;

  /// Index des aktuell ausgeführten Schritts (0-basiert).
  final int currentIndex;
  final int totalSteps;
  final String? currentLabel;

  /// `true`, sobald der Durchlauf beendet ist (erfolgreich oder abgebrochen).
  final bool finished;
  final bool cancelled;
  final bool hasError;

  /// Abschlussmeldung (deutsch) nach dem Durchlauf.
  final String? message;

  const MacroRunState({
    this.macroId,
    this.macroName,
    this.running = false,
    this.currentIndex = 0,
    this.totalSteps = 0,
    this.currentLabel,
    this.finished = false,
    this.cancelled = false,
    this.hasError = false,
    this.message,
  });

  const MacroRunState.idle()
      : macroId = null,
        macroName = null,
        running = false,
        currentIndex = 0,
        totalSteps = 0,
        currentLabel = null,
        finished = false,
        cancelled = false,
        hasError = false,
        message = null;

  MacroRunState copyWith({
    String? macroId,
    String? macroName,
    bool? running,
    int? currentIndex,
    int? totalSteps,
    String? currentLabel,
    bool? finished,
    bool? cancelled,
    bool? hasError,
    String? message,
  }) {
    return MacroRunState(
      macroId: macroId ?? this.macroId,
      macroName: macroName ?? this.macroName,
      running: running ?? this.running,
      currentIndex: currentIndex ?? this.currentIndex,
      totalSteps: totalSteps ?? this.totalSteps,
      currentLabel: currentLabel ?? this.currentLabel,
      finished: finished ?? this.finished,
      cancelled: cancelled ?? this.cancelled,
      hasError: hasError ?? this.hasError,
      message: message,
    );
  }
}

/// Steuert die Ausführung von Makros über die [MacroEngine].
class MacroRunController extends Notifier<MacroRunState> {
  MacroEngine? _engine;

  @override
  MacroRunState build() {
    ref.onDispose(() => _engine?.cancel());
    return const MacroRunState.idle();
  }

  /// Startet das Makro [macroId].
  Future<void> start(String macroId) async {
    _engine?.cancel();
    final repository = ref.read(macroRepositoryProvider);
    final macro = await repository.getMacroWithSteps(macroId);
    if (!ref.mounted) return;
    if (macro == null) {
      state = MacroRunState(
        macroId: macroId,
        finished: true,
        hasError: true,
        message: 'Dieses Makro wurde nicht gefunden.',
      );
      return;
    }
    if (macro.steps.isEmpty) {
      state = MacroRunState(
        macroId: macroId,
        macroName: macro.macro.name,
        finished: true,
        hasError: true,
        message: 'Dieses Makro enthält noch keine Schritte.',
      );
      return;
    }

    final engine = MacroEngine(send: ref.read(irTransmitterProvider).transmit);
    _engine = engine;
    state = MacroRunState(
      macroId: macroId,
      macroName: macro.macro.name,
      running: true,
      currentIndex: 0,
      totalSteps: macro.steps.length,
      currentLabel: macro.steps.first.label,
    );

    final result = await engine.run(
      macro,
      onProgress: (progress) {
        if (!ref.mounted) return;
        state = state.copyWith(
          currentIndex: progress.stepIndex,
          currentLabel: progress.step.label,
        );
      },
    );
    if (!ref.mounted) return;
    state = state.copyWith(
      running: false,
      finished: true,
      cancelled: result.cancelled,
      hasError: result.hasError,
      message: result.hasError
          ? result.errorMessage
          : result.cancelled
              ? 'Makro abgebrochen.'
              : 'Makro abgeschlossen.',
      currentIndex: result.executedSteps > 0 ? result.executedSteps - 1 : 0,
    );
  }

  /// Bricht das laufende Makro ab.
  void stop() {
    _engine?.cancel();
  }

  /// Setzt den Zustand zurück (z. B. beim Verlassen des Lauf-Bildschirms).
  void reset() {
    _engine?.cancel();
    _engine = null;
    state = const MacroRunState.idle();
  }
}

final macroRunProvider =
    NotifierProvider<MacroRunController, MacroRunState>(MacroRunController.new);
