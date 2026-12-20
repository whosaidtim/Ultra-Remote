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

/// Kuratierte „Beliebte Marken“ für den fest angehefteten Bereich oben im
/// TV-Killer – exakt diese 12 Marken, alphabetisch sortiert.
const List<String> popularTvBrandNames = <String>[
  'Hisense',
  'Kendo',
  'LG',
  'NEC',
  'Panasonic',
  'Philips',
  'Samsung',
  'Sharp',
  'Sony',
  'TCL',
  'Toshiba',
  'Xiaomi',
];

/// Eine „Beliebte Marke“ mit der Anzahl ihrer Power-Codes im kombinierten
/// Katalog (kuratierte tvkill-Muster + Datenbank-Code).
///
/// Fehlt eine Marke im Katalog (z. B. Xiaomi ohne TV-Power-Code in der
/// Datenbank), bleibt sie trotzdem in der Liste – mit `powerCodeCount == 0`
/// und `existsInCatalog == false`; die UI kann sie dann deaktiviert anzeigen.
class PopularTvBrand {
  /// Markenkennung wie in [TvKillerBrand.id] (Kleinschreibung des Namens),
  /// kompatibel zu `TvKillerState.selectedBrandIds`.
  final String brandId;
  final String name;

  /// Anzahl der Power-Codes dieser Marke im kombinierten Katalog.
  final int powerCodeCount;

  /// `true`, wenn die Marke mit mindestens einem Code im Katalog vorkommt.
  final bool existsInCatalog;

  const PopularTvBrand({
    required this.brandId,
    required this.name,
    required this.powerCodeCount,
    required this.existsInCatalog,
  });
}

/// Leitet die beliebten Marken aus einem [TvKillerCatalog] ab: immer genau
/// die 12 kuratierten Namen, alphabetisch (Kleinschreibung) sortiert, mit
/// der Code-Anzahl der jeweils passenden Katalog-Marke (0, falls fehlend).
List<PopularTvBrand> popularTvBrandsForCatalog(TvKillerCatalog catalog) {
  final byId = <String, TvKillerBrand>{
    for (final brand in catalog.brands) brand.id: brand,
  };
  final result = <PopularTvBrand>[];
  for (final name in popularTvBrandNames) {
    // Brand-IDs im Katalog sind der kleingeschriebene Markenname
    // (siehe TvKillerCatalog.build: curated.id.toLowerCase() bzw.
    // entry.brand.trim().toLowerCase()).
    final brandId = name.toLowerCase();
    final brand = byId[brandId];
    result.add(
      PopularTvBrand(
        brandId: brandId,
        name: name,
        powerCodeCount: brand?.codes.length ?? 0,
        existsInCatalog: brand != null && brand.codes.isNotEmpty,
      ),
    );
  }
  result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return List<PopularTvBrand>.unmodifiable(result);
}

/// Die 12 „Beliebten Marken“ mit Power-Code-Anzahl aus dem kombinierten
/// TV-Killer-Katalog. Die `brandId`s passen zu `selectedBrandIds`, sodass
/// Auswahl (z. B. per `toggleBrand`) unverändert funktioniert.
final popularTvBrandsProvider = Provider<List<PopularTvBrand>>((ref) {
  return popularTvBrandsForCatalog(ref.watch(tvKillerCatalogProvider));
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
