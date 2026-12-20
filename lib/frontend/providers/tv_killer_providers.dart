import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/models/app_settings.dart';
import '../../backend/models/catalog_models.dart';
import '../../backend/tv_killer/tv_killer_catalog.dart';
import '../../backend/tv_killer/tv_killer_runner.dart';
import 'app_providers.dart';

/// Kombinierter TV-Killer-Katalog: kuratierte tvkill-Muster zuerst, danach
/// alle Power-Codes der gebündelten Gerätedatenbank.
///
/// Bewusst ein normaler (nicht auto-disposender) [Provider]: Er bleibt über
/// Tab-Wechsel hinweg erhalten und wird nur neu gebaut, wenn das Katalog-
/// Repository wechselt. Die Power-Codes selbst cached [CatalogRepository].
final tvKillerCatalogProvider = Provider<TvKillerCatalog>((ref) {
  final catalog = ref.watch(catalogRepositoryProvider);
  var powerCodes = const <CatalogPowerCode>[];
  if (catalog != null) {
    try {
      powerCodes = catalog.getTvPowerCodes();
    } catch (_) {
      powerCodes = const <CatalogPowerCode>[];
    }
  }
  return TvKillerCatalog.build(catalogPowerCodes: powerCodes);
});

/// Betriebsart des TV-Killers.
enum TvKillerMode {
  /// Sendet nacheinander die Power-Signale aller bekannten TV-Marken.
  universal('Universal'),

  /// Sendet nur die Power-Signale der ausgewählten Marken.
  brands('Marken');

  final String label;

  const TvKillerMode(this.label);
}

/// Zustand des TV-Killer-Modus.
class TvKillerState {
  final TvKillerMode mode;
  final Set<String> selectedBrandIds;
  final bool running;
  final TvKillerProgress? progress;
  final int codesPlanned;
  final bool finished;
  final int sentCodes;
  final int roundsDone;
  final int failedCodes;
  final String? lastMessage;
  final bool lastWasError;

  const TvKillerState({
    this.mode = TvKillerMode.universal,
    this.selectedBrandIds = const <String>{},
    this.running = false,
    this.progress,
    this.codesPlanned = 0,
    this.finished = false,
    this.sentCodes = 0,
    this.roundsDone = 0,
    this.failedCodes = 0,
    this.lastMessage,
    this.lastWasError = false,
  });

  /// Bisher gesendete Codes im aktuellen Durchlauf (live mitgezählt).
  int get liveSentCodes {
    final p = progress;
    if (!running || p == null) return sentCodes;
    return (p.round - 1) * p.total + p.index + 1;
  }

  TvKillerState copyWith({
    TvKillerMode? mode,
    Set<String>? selectedBrandIds,
    bool? running,
    TvKillerProgress? progress,
    bool clearProgress = false,
    int? codesPlanned,
    bool? finished,
    int? sentCodes,
    int? roundsDone,
    int? failedCodes,
    String? lastMessage,
    bool clearLastMessage = false,
    bool? lastWasError,
  }) {
    return TvKillerState(
      mode: mode ?? this.mode,
      selectedBrandIds: selectedBrandIds ?? this.selectedBrandIds,
      running: running ?? this.running,
      progress: clearProgress ? null : (progress ?? this.progress),
      codesPlanned: codesPlanned ?? this.codesPlanned,
      finished: finished ?? this.finished,
      sentCodes: sentCodes ?? this.sentCodes,
      roundsDone: roundsDone ?? this.roundsDone,
      failedCodes: failedCodes ?? this.failedCodes,
      lastMessage: clearLastMessage ? null : (lastMessage ?? this.lastMessage),
      lastWasError: lastWasError ?? this.lastWasError,
    );
  }
}

/// Ermittelt die Codeliste für die aktuelle Auswahl.
List<TvKillerCode> plannedTvKillerCodes(
  TvKillerCatalog catalog,
  TvKillerState state,
  AppSettings settings,
) {
  if (state.mode == TvKillerMode.universal) {
    if (settings.tvKillerIncludeCatalog) return catalog.universalCodes;
    return <TvKillerCode>[
      for (final brand in catalog.brands.where((b) => b.curated))
        ...brand.codes.where((code) => code.source == TvKillerCodeSource.tvkill),
    ];
  }
  return <TvKillerCode>[
    for (final brand in catalog.brands)
      if (state.selectedBrandIds.contains(brand.id)) ...brand.codes,
  ];
}

/// Steuert den TV-Killer (Start, Stopp, Auswahl) unabhängig vom Bildschirm.
class TvKillerController extends Notifier<TvKillerState> {
  TvKillerRunner? _runner;

  @override
  TvKillerState build() {
    ref.onDispose(() => _runner?.stop());
    return const TvKillerState();
  }

  void setMode(TvKillerMode mode) {
    if (state.running || state.mode == mode) return;
    state = state.copyWith(mode: mode, clearLastMessage: true, finished: false);
  }

  void toggleBrand(String brandId) {
    if (state.running) return;
    final next = Set<String>.of(state.selectedBrandIds);
    if (!next.remove(brandId)) next.add(brandId);
    state = state.copyWith(
      selectedBrandIds: next,
      clearLastMessage: true,
      finished: false,
    );
  }

  void setSelectedBrands(Iterable<String> brandIds) {
    if (state.running) return;
    state = state.copyWith(
      selectedBrandIds: Set<String>.of(brandIds),
      clearLastMessage: true,
      finished: false,
    );
  }

  void clearSelection() {
    if (state.running) return;
    state = state.copyWith(selectedBrandIds: const <String>{});
  }

  /// Startet den Durchlauf mit [codes].
  Future<void> start(List<TvKillerCode> codes) async {
    if (state.running || codes.isEmpty) return;
    _runner?.stop();
    final settings = ref.read(effectiveSettingsProvider);
    // Sender einmalig festhalten, damit ein Einstellungswechsel den laufenden
    // Durchlauf nicht stört.
    final transmitter = ref.read(irTransmitterProvider);
    final runner = TvKillerRunner(send: transmitter.transmit);
    _runner = runner;
    state = state.copyWith(
      running: true,
      finished: false,
      clearProgress: true,
      codesPlanned: codes.length,
      sentCodes: 0,
      roundsDone: 0,
      failedCodes: 0,
      clearLastMessage: true,
      lastWasError: false,
    );
    final result = await runner.run(
      codes: codes,
      interval: Duration(milliseconds: settings.tvKillerIntervalMs),
      repeat: settings.tvKillerRepeat,
      onProgress: (progress) {
        if (!ref.mounted) return;
        state = state.copyWith(progress: progress);
      },
    );
    if (!ref.mounted) return;
    final message = result.cancelled
        ? 'TV-Killer gestoppt: ${result.sentCodes} Power-Signale gesendet.'
        : 'Durchlauf abgeschlossen: ${result.sentCodes} Power-Signale in '
            '${result.rounds == 1 ? '1 Runde' : '${result.rounds} Runden'} gesendet.';
    state = state.copyWith(
      running: false,
      finished: true,
      sentCodes: result.sentCodes,
      roundsDone: result.rounds,
      failedCodes: result.failedCodes,
      lastMessage: result.failedCodes > 0
          ? '$message ${result.failedCodes} Codes konnten nicht gesendet werden.'
          : message,
      lastWasError: result.sentCodes == 0 && result.failedCodes > 0,
    );
  }

  /// Bricht den laufenden Durchlauf ab.
  void stop() {
    _runner?.stop();
  }
}

final tvKillerProvider =
    NotifierProvider<TvKillerController, TvKillerState>(TvKillerController.new);
