import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/tv_killer/tv_killer_catalog.dart';
import '../../../backend/util/formatting.dart';
import '../../providers/app_providers.dart';
import '../../providers/tv_killer_providers.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';

/// TV-Killer-Modus: Universal- und Marken-Modus mit Intervall, Wiederholung,
/// Fortschrittsanzeige und Stopp-Schaltfläche.
class TvKillerScreen extends ConsumerStatefulWidget {
  const TvKillerScreen({super.key});

  @override
  ConsumerState<TvKillerScreen> createState() => _TvKillerScreenState();
}

class _TvKillerScreenState extends ConsumerState<TvKillerScreen> {
  final TextEditingController _brandSearch = TextEditingController();
  String _search = '';
  double? _intervalDraft;
  // Intervall-Slider: standardmäßig aufgeklappt (damit er gefunden wird)
  // und bleibt nach dem Auswählen (`onChangeEnd`) ausgeklappt. Einzige
  // Ein-/Ausklapp-Steuerung ist der manuelle Pfeil-Toggle. Keine Persistenz.
  bool _intervalExpanded = true;
  Timer? _searchDebounce;

  // Anzeige-Sortierung nur für den Abschnitt „Beliebte Marken“ (nicht
  // persistent; Auswahl und Cache bleiben unberührt).
  PopularBrandSortMode _popularSortMode = PopularBrandSortMode.manufacturer;

  // Cache für teure Aggregation (Coderlisten/Zusammenfassungen): wird nur
  // neu berechnet, wenn sich Katalog, Modus, Auswahl oder Einstellungen
  // ändern – nicht bei jedem Rebuild (z. B. Fortschritts-Updates).
  TvKillerCatalog? _cachedCatalog;
  TvKillerMode? _cachedMode;
  Set<String>? _cachedSelection;
  List<TvKillerCode> _cachedCodes = const <TvKillerCode>[];
  int _cachedCuratedCount = 0;
  int _cachedCuratedCodeCount = 0;
  int _cachedCatalogCodeCount = 0;
  List<TvKillerBrand> _cachedBrandList = const <TvKillerBrand>[];
  List<PopularTvBrand> _cachedPopularBrands = const <PopularTvBrand>[];
  List<TvKillerBrand> _cachedOtherBrands = const <TvKillerBrand>[];
  String _cachedQuery = '__initial__';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _brandSearch.dispose();
    super.dispose();
  }

  // Debounce: erst nach 200 ms ruhiger Eingabe neu filtern.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      setState(() => _search = value);
    });
  }

  void _start(List<TvKillerCode> codes) {
    Haptics.heavy();
    ref.read(tvKillerProvider.notifier).start(codes);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final state = ref.watch(tvKillerProvider);
    final controller = ref.read(tvKillerProvider.notifier);
    final catalog = ref.watch(tvKillerCatalogProvider);
    final popularBrandsAll = ref.watch(popularTvBrandsProvider);
    final settings = ref.watch(effectiveSettingsProvider);
    final settingsController = ref.read(settingsProvider.notifier);
    final query = _search.trim().toLowerCase();

    // Nur bei relevanten Änderungen neu aggregieren; Fortschritts-Updates
    // (laufender TV-Killer) lösen sonst alle 114+ Marken neu aus.
    final selectionChanged =
        !identical(_cachedSelection, state.selectedBrandIds) &&
        _cachedSelection != state.selectedBrandIds;
    if (!identical(_cachedCatalog, catalog) ||
        _cachedMode != state.mode ||
        selectionChanged ||
        _cachedQuery != query) {
      _cachedCatalog = catalog;
      _cachedMode = state.mode;
      _cachedSelection = state.selectedBrandIds;
      _cachedQuery = query;
      _cachedCodes = plannedTvKillerCodes(catalog, state);
      final curated = catalog.brands.where((b) => b.curated).toList();
      _cachedCuratedCount = curated.length;
      _cachedCuratedCodeCount = curated.fold<int>(
        0,
        (sum, brand) =>
            sum +
            brand.codes
                .where((c) => c.source == TvKillerCodeSource.tvkill)
                .length,
      );
      _cachedCatalogCodeCount = catalog.universalCodes
          .where((c) => c.source == TvKillerCodeSource.catalog)
          .length;
      _cachedBrandList = catalog.brands
          .where((b) => query.isEmpty || b.name.toLowerCase().contains(query))
          .toList();
      final popularIds = popularBrandsAll.map((b) => b.brandId).toSet();
      _cachedPopularBrands = popularBrandsAll
          .where((b) => query.isEmpty || b.name.toLowerCase().contains(query))
          .toList();
      _cachedOtherBrands =
          _cachedBrandList.where((b) => !popularIds.contains(b.id)).toList()
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
    }
    final codes = _cachedCodes;
    final curatedBrandsCount = _cachedCuratedCount;
    final tvkillOnlyCount = _cachedCuratedCodeCount;
    final catalogCodeCount = _cachedCatalogCodeCount;
    final brandList = _cachedBrandList;
    // Reine Anzeige-Sortierung der beliebten Marken aus dem (ungeänderten)
    // Cache – die übrigen Marken bleiben alphabetisch (siehe Cache oben).
    final popularBrands = sortPopularTvBrands(
      _cachedPopularBrands,
      _popularSortMode,
    );
    final otherBrands = _cachedOtherBrands;

    // Slider-Maximum ist 2 s: gespeicherte Werte darüber werden hier auf
    // 2000 ms geklemmt (der Slider akzeptiert keine Werte über seinem Max).
    final intervalMs =
        (_intervalDraft ?? settings.tvKillerIntervalMs.toDouble()).clamp(
          200.0,
          2000.0,
        );

    // Tastatur offen (z. B. beim Tippen ins Suchfeld „Marke suchen“):
    // Die persistente Leiste verschwindet dann komplett, statt über der
    // Tastatur zu liegen. Im laufenden Modus bleibt sie immer sichtbar
    // (die Tastatur hat dann keinen Fokus).
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 80;
    final hideControlBar = keyboardVisible && !state.running;

    // Auswahl-Zusammenfassung in der persistenten Leiste (oberhalb des
    // Start-Buttons) statt in der Marken-Karte. Im Universal-Modus steht
    // dort dezent dieselbe Größenordnung („X Power-Codes · Y Marken“),
    // damit sie direkt am Start-Button sichtbar bleibt; die Umfang-Karte
    // oben zeigt ergänzend die Aufschlüsselung.
    final summaryText = state.mode == TvKillerMode.brands
        ? '${state.selectedBrandIds.length} Marken ausgewählt · '
              '${codes.length} Power-Codes'
        : '${codes.length} Power-Codes · ${catalog.brands.length} Marken';
    final summaryIsError = state.mode == TvKillerMode.brands && codes.isEmpty;

    // Modus-Karte: Im Universal-Modus mit Beschreibung im scrollbaren
    // Bereich; im Marken-Modus kompakt nur mit der Auswahl. Dort scrollt
    // sie gemeinsam mit der Marken-Karte als ein Seitenbereich nach oben
    // (siehe `CustomScrollView` unten).
    final modeCard = _KillerCard(
      title: 'Modus',
      icon: Icons.tune,
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<TvKillerMode>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<TvKillerMode>>[
              ButtonSegment<TvKillerMode>(
                value: TvKillerMode.universal,
                icon: Icon(Icons.public),
                label: Text('Universal'),
              ),
              ButtonSegment<TvKillerMode>(
                value: TvKillerMode.brands,
                icon: Icon(Icons.sell_outlined),
                label: Text('Marken'),
              ),
            ],
            selected: <TvKillerMode>{state.mode},
            onSelectionChanged: state.running
                ? null
                : (selection) {
                    Haptics.tap();
                    controller.setMode(selection.first);
                  },
          ),
        ),
        if (state.mode == TvKillerMode.universal) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            'Universal sendet bei jedem Start automatisch alle Power-Codes aller Marken: zuerst die kuratierten TV-Kill-Muster, danach sämtliche Codes aus der Datenbank. So ist die Chance am größten, dass der Fernseher reagiert.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    // Universal-Zusammenfassung (nur im scrollbaren Universal-Inhalt).
    final universalCard = _KillerCard(
      title: 'Umfang',
      icon: Icons.tv,
      children: <Widget>[
        Text(
          '${catalog.brands.length} Marken · ${codes.length} Power-Codes pro Runde',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          '$tvkillOnlyCount kuratierte TV-Kill-Muster aus $curatedBrandsCount Marken · '
          '$catalogCodeCount Datenbank-Codes',
          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
        ),
      ],
    );

    // Marken-Karte als durchgehende Dekoration über mehrere Slivers: Sie
    // ist kein einziges `Card`-Widget mehr (dessen Höhe begrenzt wäre),
    // sondern wird unten in der `CustomScrollView` per `DecoratedSliver`
    // über Kopf und alle Marken-Abschnitte gezeichnet – Farbe, Rahmen und
    // Eckenradius kommen aus dem Card-Theme, damit sie wie die
    // `_KillerCard`s darüber/daneben aussieht. Die Auswahl-Zusammenfassung
    // steht nicht hier, sondern in der persistenten Leiste (siehe oben).
    final cardTheme = Theme.of(context).cardTheme;
    final cardShape = cardTheme.shape;
    final BorderRadiusGeometry brandCardRadius =
        cardShape is RoundedRectangleBorder
        ? cardShape.borderRadius
        : BorderRadius.circular(20);
    final brandCardSide = cardShape is RoundedRectangleBorder
        ? cardShape.side
        : BorderSide.none;
    final brandCardDecoration = BoxDecoration(
      color: cardTheme.color ?? scheme.surfaceContainerLow,
      borderRadius: brandCardRadius,
      border: brandCardSide.style != BorderStyle.none
          ? Border.all(color: brandCardSide.color, width: brandCardSide.width)
          : null,
    );

    // Kopf der Marken-Karte (Titel, Suche, Auswahl-Aktionen): Erster
    // Sliver-Abschnitt innerhalb der Karte und scrollt im Marken-Modus
    // mit dem Rest der Seite nach oben – nichts bleibt fixiert.
    final brandCardHeader = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.sell_outlined, size: 17, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                'Marken auswählen',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _brandSearch,
            enabled: !state.running,
            decoration: InputDecoration(
              labelText: 'Marke suchen',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Suche löschen',
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchDebounce?.cancel();
                        _brandSearch.clear();
                        setState(() => _search = '');
                      },
                    ),
            ),
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 6),
          // `Wrap` statt `Row`: Bei normaler Schrift stehen beide
          // Aktionen wie bisher nebeneinander; nur wenn sie nicht in
          // eine Zeile passen (große Schrift/Testschrift Ahem), bricht
          // die zweite Zeile um, statt dass die Zeile überläuft.
          Wrap(
            children: <Widget>[
              TextButton(
                onPressed: state.running
                    ? null
                    : () {
                        Haptics.tap();
                        controller.setSelectedBrands(
                          brandList.map((b) => b.id),
                        );
                      },
                child: Text(
                  query.isEmpty ? 'Alle auswählen' : 'Treffer auswählen',
                ),
              ),
              TextButton(
                onPressed: state.running || state.selectedBrandIds.isEmpty
                    ? null
                    : () {
                        Haptics.tap();
                        controller.clearSelection();
                      },
                child: const Text('Auswahl aufheben'),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('TV-Killer')),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          // Inhalt: Im Universal-Modus scrollt der bisherige Inhalt (Modus
          // + Umfang) als Ganzes (unveränderte `ListView`). Im Marken-Modus
          // ist die gesamte Seite EIN scrollbarer Bereich: Modus-Karte,
          // Marken-Karte (Kopf mit Suche/Aktionen, Abschnitte, Kacheln)
          // sind Slivers in einer `CustomScrollView` – beim Scrollen
          // wandern Modus-Karte und Suchfeld mit nach oben heraus, es gibt
          // keinen inneren separaten Scrollbereich mehr. Die Steuerleiste
          // darunter bleibt fixiert (außer bei offener Tastatur, siehe
          // `hideControlBar`).
          Expanded(
            child: state.mode == TvKillerMode.universal
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    children: <Widget>[modeCard, universalCard],
                  )
                : CustomScrollView(
                    slivers: <Widget>[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        sliver: SliverToBoxAdapter(child: modeCard),
                      ),
                      // Die Marken-Karte optisch als EINE Karte: Ein
                      // `DecoratedSliver` (über `material_ui` verfügbar,
                      // Re-Export von `flutter/widgets`) zeichnet die
                      // Card-Dekoration hinter der gesamten
                      // `SliverMainAxisGroup`. So bleiben Farbe und Rahmen
                      // durchgehend, die Rundung sitzt nur an der echten
                      // Ober- und Unterkante der Karte – keine Lücken und
                      // keine Einzelkarten je Abschnitt. Darum auch kein
                      // `shrinkWrap`-Grid als Notlösung nötig.
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        sliver: DecoratedSliver(
                          decoration: brandCardDecoration,
                          sliver: SliverMainAxisGroup(
                            slivers: <Widget>[
                              SliverToBoxAdapter(child: brandCardHeader),
                              _BrandSlivers(
                                popularBrands: popularBrands,
                                otherBrands: otherBrands,
                                selectedBrandIds: state.selectedBrandIds,
                                running: state.running,
                                sortMode: _popularSortMode,
                                onSortModeChanged: (mode) {
                                  Haptics.tap();
                                  setState(() => _popularSortMode = mode);
                                },
                                onToggle: (id) {
                                  Haptics.tap();
                                  controller.toggleBrand(id);
                                },
                              ),
                              // Unterer Innenabstand der Karte (wie
                              // `Padding` in `_KillerCard`).
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 14),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          // Bei offener Tastatur (Markensuche) wird die Leiste weich auf
          // Höhe 0 animiert und aus dem Baum entfernt – die Liste oben
          // nutzt den frei werdenden Platz. Laufend bleibt sie sichtbar
          // (siehe `hideControlBar`); der interne Morph Start↔Running in
          // der Leiste selbst bleibt davon unberührt.
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: hideControlBar
                ? const SizedBox(width: double.infinity, height: 0)
                : _ControlBar(
                    running: state.running,
                    state: state,
                    intervalMs: intervalMs,
                    intervalExpanded: _intervalExpanded,
                    onIntervalExpandedToggle: () =>
                        setState(() => _intervalExpanded = !_intervalExpanded),
                    repeat: settings.tvKillerRepeat,
                    summaryText: summaryText,
                    summaryIsError: summaryIsError,
                    onIntervalChanged: state.running
                        ? null
                        : (value) => setState(() => _intervalDraft = value),
                    onIntervalEnd: state.running
                        ? null
                        : (value) {
                            final rounded = ((value / 100).round() * 100).clamp(
                              200,
                              2000,
                            );
                            // Neuer Wert wird persistiert; der Bereich
                            // bleibt garantiert ausgeklappt (ein-/ausklappen
                            // nur per Pfeil-Toggle, kein Auto-Einklappen).
                            setState(() {
                              _intervalDraft = null;
                              _intervalExpanded = true;
                            });
                            settingsController.apply(
                              (current) =>
                                  current.copyWith(tvKillerIntervalMs: rounded),
                            );
                          },
                    onRepeatToggle: state.running
                        ? null
                        : () {
                            Haptics.tap();
                            settingsController.apply(
                              (current) => current.copyWith(
                                tvKillerRepeat: !current.tvKillerRepeat,
                              ),
                            );
                          },
                    onStart: codes.isEmpty ? null : () => _start(codes),
                    onStop: () {
                      Haptics.heavy();
                      controller.stop();
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Eine Marken-Zeile der zweispaltigen Liste: Checkbox links, Name fett,
/// darunter die Anzahl der Power-Codes. Nur das Kästchen links zeigt die Auswahl.
class _BrandTile extends StatelessWidget {
  final String brandId;
  final String name;
  final int powerCodeCount;
  final bool selected;
  final VoidCallback? onTap;

  const _BrandTile({
    required this.brandId,
    required this.name,
    required this.powerCodeCount,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = powerCodeCount;
    final enabled = onTap != null;
    return RepaintBoundary(
      key: ValueKey<String>('tvk-brand-$brandId'),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primaryContainer.withValues(alpha: 0.55)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(
                selected ? Icons.check_box : Icons.check_box_outline_blank,
                size: 22,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      count == 1 ? '1 Power-Code' : '$count Power-Codes',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KillerCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _KillerCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, size: 17, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _RunningContent extends StatelessWidget {
  final TvKillerState state;
  final bool repeatActive;
  final VoidCallback onStop;

  const _RunningContent({
    super.key,
    required this.state,
    required this.repeatActive,
    required this.onStop,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = state.progress;
    final total = state.codesPlanned == 0 ? 1 : state.codesPlanned;
    final double? value = progress == null
        ? null
        : (progress.index + 1) / total;
    final foreground = scheme.onPrimaryContainer;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(Icons.podcasts, color: foreground, size: 20),
            const SizedBox(width: 8),
            Text(
              'TV-Killer läuft',
              style: TextStyle(fontWeight: FontWeight.w800, color: foreground),
            ),
            const Spacer(),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          progress?.code.brandName ?? 'Startet …',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: foreground),
        ),
        const SizedBox(height: 2),
        Text(
          progress == null ? '' : progress.code.statusLine,
          style: TextStyle(
            fontSize: 13,
            color: foreground.withValues(alpha: 0.85),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 8,
            backgroundColor: foreground.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: <Widget>[
            Flexible(
              child: Text(
                progress == null
                    ? 'Vorbereitung …'
                    : 'Code ${progress.index + 1} von ${progress.total}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ),
            const Spacer(),
            if (progress != null && (repeatActive || progress.round > 1))
              Text(
                'Runde ${progress.round}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Bisher gesendet: ${state.liveSentCodes}${repeatActive ? ' · Wiederholung aktiv' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: foreground.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: onStop,
            icon: const Icon(Icons.stop_rounded, size: 26),
            label: const Text(
              'Stopp',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

/// Die Marken-Abschnitte als Slivers der gemeinsamen Seitenliste:
/// zuerst beliebte Marken (mit Sortiermenü), danach alle übrigen.
/// Je Abschnitt eine lazy `SliverList.builder` mit zwei Marken je Zeile –
/// die Kacheln werden erst beim Scrollen gebaut (kein `shrinkWrap`-Grid,
/// das alle ~128 Marken auf einmal layoutet, und keine feste Höhe, die
/// bei der Testschrift Ahem überlaufen könnte).
class _BrandSlivers extends StatelessWidget {
  final List<PopularTvBrand> popularBrands;
  final List<TvKillerBrand> otherBrands;
  final Set<String> selectedBrandIds;
  final bool running;

  /// Aktueller Sortiermodus nur für den Abschnitt „Beliebte Marken“.
  final PopularBrandSortMode sortMode;
  final ValueChanged<PopularBrandSortMode> onSortModeChanged;
  final ValueChanged<String> onToggle;

  const _BrandSlivers({
    required this.popularBrands,
    required this.otherBrands,
    required this.selectedBrandIds,
    required this.running,
    required this.sortMode,
    required this.onSortModeChanged,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final headerStyle = TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
    );

    // Abschnitts-Überschrift als eigener Sliver (seitlicher Abstand wie
    // der Karten-Innenabstand von 16 dp).
    Widget header(String text) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Text(text, style: headerStyle),
      ),
    );

    // Kopfzeile der beliebten Marken mit kompakter Sortier-Auswahl: Sie
    // gilt nur für diesen Abschnitt (die übrigen Marken bleiben A–Z).
    Widget popularHeader() => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Beliebte Marken',
                style: headerStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // `Flexible` begrenzt die Auswahl auf den Rest der Zeile:
            // Bei breiter Testschrift (Ahem) kürzt sich das Label sonst
            // nicht und die Zeile würde überlaufen.
            Flexible(
              child: MenuAnchor(
                // Fest an der unteren rechten Kante des Buttons verankert:
                // Das Menü öffnet immer unterhalb des Buttons (rechts
                // ausgerichtet), unabhängig vom gewählten Modus. Anders als
                // beim bisherigen `PopupMenuButton` mit `initialValue`
                // springt die Position nicht zur gewählten Zeile. Der
                // Controller kommt aus dem `builder` und wird intern vom
                // `MenuAnchor` verwaltet (kein eigenes Dispose nötig); das
                // Häkchen unten ist rein visuell (kein `selected`-Flag).
                style: const MenuStyle(
                  alignment: AlignmentDirectional.bottomEnd,
                  // Breiten-Deckel des Menüs (passend zum Offset
                  // unten): Ohne ihn wäre das Menü breiter als
                  // der Button und liefe über den rechten Rand.
                  maximumSize: WidgetStatePropertyAll<Size?>(
                    Size(304, double.infinity),
                  ),
                ),
                // Abstand zum rechten Bildschirmrand: `bottomEnd`
                // allein schiebt das breite Menü über den Rand,
                // worauf die Framework-Klemmung es bündig an den
                // Screenrand legt. Der Offset von -(304 - 16) dp
                // verschiebt den Menüstart nach links, sodass die
                // rechte Menükante 16 dp vor dem Screenrand endet
                // (Anker-Rechte-Kante = 32 dp vor dem Rand: 16 dp
                // Karten- plus 16 dp Header-Abstand). Bei
                // schmaleren Menüs wird der Abstand größer; ein
                // Überlauf bleibt durch die Klemmung verhindert.
                alignmentOffset: const Offset(-288, 0),
                // Lässt `maximumSize` die Breite wirksam deckeln
                // (sonst rendert das Panel in natürlicher Breite).
                crossAxisUnconstrained: false,
                builder: (context, controller, child) {
                  return Tooltip(
                    message: 'Sortierung der beliebten Marken',
                    child: TextButton(
                      onPressed: () {
                        if (controller.isOpen) {
                          controller.close();
                        } else {
                          controller.open();
                        }
                      },
                      style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: scheme.onSurfaceVariant,
                      ),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  );
                },
                menuChildren: <Widget>[
                  for (final mode in PopularBrandSortMode.values)
                    MenuItemButton(
                      // Schließt das Menü automatisch (`closeOnActivate`
                      // ist Standard); `onSortModeChanged` macht wie
                      // bisher die Haptik und setzt den Modus.
                      onPressed: () => onSortModeChanged(mode),
                      child: Row(
                        children: <Widget>[
                          SizedBox(
                            width: 18,
                            child: mode == sortMode
                                ? Icon(
                                    Icons.check,
                                    size: 18,
                                    color: scheme.primary,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              mode.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.sort,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          sortMode.label,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // Eine Zeile mit zwei Marken: Die Höhe ergibt sich aus den Kacheln
    // selbst (keine feste Grid-Höhe), der untere Abstand je Zeile 6 dp.
    Widget pairRow(Widget first, Widget? second) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          first,
          const SizedBox(width: 8),
          second ?? const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );

    Widget popularTile(PopularTvBrand brand) => Expanded(
      child: _BrandTile(
        brandId: brand.brandId,
        name: brand.name,
        powerCodeCount: brand.powerCodeCount,
        selected: selectedBrandIds.contains(brand.brandId),
        onTap: brand.existsInCatalog && !running
            ? () => onToggle(brand.brandId)
            : null,
      ),
    );

    Widget otherTile(TvKillerBrand brand) => Expanded(
      child: _BrandTile(
        brandId: brand.id,
        name: brand.name,
        powerCodeCount: brand.codes.length,
        selected: selectedBrandIds.contains(brand.id),
        onTap: running ? null : () => onToggle(brand.id),
      ),
    );

    if (popularBrands.isEmpty && otherBrands.isEmpty) {
      return SliverMainAxisGroup(
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                'Keine Marke gefunden.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
        ],
      );
    }

    return SliverMainAxisGroup(
      slivers: <Widget>[
        if (popularBrands.isNotEmpty) ...<Widget>[
          popularHeader(),
          SliverList.builder(
            itemCount: (popularBrands.length + 1) ~/ 2,
            itemBuilder: (context, index) => RepaintBoundary(
              key: ValueKey<String>('tvk-popular-item-$index'),
              child: pairRow(
                popularTile(popularBrands[index * 2]),
                index * 2 + 1 < popularBrands.length
                    ? popularTile(popularBrands[index * 2 + 1])
                    : null,
              ),
            ),
          ),
        ],
        if (otherBrands.isNotEmpty) ...<Widget>[
          header('Alle Marken'),
          SliverList.builder(
            itemCount: (otherBrands.length + 1) ~/ 2,
            itemBuilder: (context, index) => RepaintBoundary(
              key: ValueKey<String>('tvk-other-item-$index'),
              child: pairRow(
                otherTile(otherBrands[index * 2]),
                index * 2 + 1 < otherBrands.length
                    ? otherTile(otherBrands[index * 2 + 1])
                    : null,
              ),
            ),
          ),
        ] else if (popularBrands.isNotEmpty)
          header('Keine weiteren Marken.'),
      ],
    );
  }
}

/// Material-3-Trackform: durchgehende Pill (16 dp hoch, an beiden Enden
/// voll abgerundet) mit Lücke zum Thumb und je einem Stop-Punkt an den
/// Track-Enden – keine Punktreihe über die Teilungen.
/// Aktiv = primary (aus dem Theme), inaktiv = kontrastreiches
/// `onSurfaceVariant` (Alpha 0,5, s. SliderTheme der Steuerleiste) – nicht
/// der Leisten-Hintergrund. Die Endpunkte nutzen die Tick-Farben des Themes
/// (aktiv: `onPrimary` auf primary, inaktiv: Leisten-Hintergrund auf Grau),
/// sodass sie auf beiden Segmenten sichtbar sind.
class _M3SliderTrackShape extends SliderTrackShape {
  const _M3SliderTrackShape();

  @override
  bool get isRounded => true;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 16;
    return Rect.fromCenter(
      center: Offset(
        offset.dx + parentBox.size.width / 2,
        offset.dy + parentBox.size.height / 2,
      ),
      width: parentBox.size.width,
      height: trackHeight,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    if ((sliderTheme.trackHeight ?? 16) <= 0) return;
    final canvas = context.canvas;
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final radius = Radius.circular(trackRect.height / 2);
    // Lücke zwischen den Tracksegmenten und dem Balken-Thumb: Material 3
    // misst die Lücke ab der Thumb-Mitte (`trackGap`, Standard 6 dp).
    final gap = sliderTheme.trackGap ?? 6.0;
    final isLtr = textDirection == TextDirection.ltr;
    final activePaint = Paint()
      ..color =
          ColorTween(
            begin: sliderTheme.disabledActiveTrackColor,
            end: sliderTheme.activeTrackColor,
          ).evaluate(enableAnimation) ??
          sliderTheme.activeTrackColor ??
          Colors.blue;
    final inactivePaint = Paint()
      ..color =
          ColorTween(
            begin: sliderTheme.disabledInactiveTrackColor,
            end: sliderTheme.inactiveTrackColor,
          ).evaluate(enableAnimation) ??
          sliderTheme.inactiveTrackColor ??
          Colors.grey;

    // Segmente links und rechts vom Thumb, durch die Lücke getrennt.
    final leftSegment = Rect.fromLTRB(
      trackRect.left,
      trackRect.top,
      (thumbCenter.dx - gap).clamp(trackRect.left, trackRect.right),
      trackRect.bottom,
    );
    final rightSegment = Rect.fromLTRB(
      (thumbCenter.dx + gap).clamp(trackRect.left, trackRect.right),
      trackRect.top,
      trackRect.right,
      trackRect.bottom,
    );
    final activeSegment = isLtr ? leftSegment : rightSegment;
    final inactiveSegment = isLtr ? rightSegment : leftSegment;
    // Gesamt-Pill als Clip: außen voll abgerundete Enden, innen an der
    // Lücke nahezu gerade Segmentenden (kleiner Innenradius wie in M3).
    const innerRadius = Radius.circular(2);
    RRect segmentRRect(Rect segment, {required bool outerLeft}) {
      return RRect.fromLTRBAndCorners(
        segment.left,
        segment.top,
        segment.right,
        segment.bottom,
        topLeft: outerLeft ? radius : innerRadius,
        bottomLeft: outerLeft ? radius : innerRadius,
        topRight: outerLeft ? innerRadius : radius,
        bottomRight: outerLeft ? innerRadius : radius,
      );
    }

    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(trackRect, radius));
    if (inactiveSegment.width > 0) {
      canvas.drawRRect(
        segmentRRect(inactiveSegment, outerLeft: !isLtr),
        inactivePaint,
      );
    }
    if (activeSegment.width > 0) {
      canvas.drawRRect(
        segmentRRect(activeSegment, outerLeft: isLtr),
        activePaint,
      );
    }
    canvas.restore();

    // Stop-Indikatoren: je ein kleiner Punkt nur an den Track-Enden in der
    // Kontrastfarbe des jeweiligen Segments – keine Punktreihe über die
    // Teilungen. Der Punkt verschwindet, wenn der Thumb darübersteht.
    const stopRadius = 2.0;
    final startDot = Offset(
      isLtr
          ? trackRect.left + trackRect.height / 2
          : trackRect.right - trackRect.height / 2,
      trackRect.center.dy,
    );
    final endDot = Offset(
      isLtr
          ? trackRect.right - trackRect.height / 2
          : trackRect.left + trackRect.height / 2,
      trackRect.center.dy,
    );
    final activeTickPaint = Paint()
      ..color =
          ColorTween(
            begin: sliderTheme.disabledActiveTickMarkColor,
            end: sliderTheme.activeTickMarkColor,
          ).evaluate(enableAnimation) ??
          sliderTheme.activeTickMarkColor ??
          Colors.white;
    final inactiveTickPaint = Paint()
      ..color =
          ColorTween(
            begin: sliderTheme.disabledInactiveTickMarkColor,
            end: sliderTheme.inactiveTickMarkColor,
          ).evaluate(enableAnimation) ??
          sliderTheme.inactiveTickMarkColor ??
          Colors.grey;
    if (isLtr ? thumbCenter.dx > startDot.dx : thumbCenter.dx < startDot.dx) {
      canvas.drawCircle(
        startDot,
        stopRadius,
        isLtr ? activeTickPaint : inactiveTickPaint,
      );
    }
    if (isLtr ? thumbCenter.dx < endDot.dx : thumbCenter.dx > endDot.dx) {
      canvas.drawCircle(
        endDot,
        stopRadius,
        isLtr ? inactiveTickPaint : activeTickPaint,
      );
    }
  }
}

/// Material-3-Thumb: schmaler vertikaler Balken (4 × 44 dp, voll abgerundete
/// Pille) deutlich höher als der Track, in der Theme-Thumbfarbe (primary).
class _M3SliderThumbShape extends SliderComponentShape {
  const _M3SliderThumbShape();

  static const Size _thumbSize = Size(4, 44);

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => _thumbSize;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final color =
        ColorTween(
          begin: sliderTheme.disabledThumbColor,
          end: sliderTheme.thumbColor,
        ).evaluate(enableAnimation) ??
        sliderTheme.thumbColor ??
        Colors.blue;
    final rect = Rect.fromCenter(
      center: center,
      width: _thumbSize.width,
      height: _thumbSize.height,
    );
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(_thumbSize.width / 2)),
      Paint()..color = color,
    );
  }
}

/// Runde Wert-Bubble (ca. 40 dp hoch, bei längeren Labels als Stadium)
/// direkt über dem Balken-Thumb, mit dem Label-Text (z. B. `1,5 s`).
/// Sie wächst beim Ziehen um ihre Unterkante über dem Thumb.
class _M3SliderValueIndicatorShape extends SliderComponentShape {
  const _M3SliderValueIndicatorShape();

  static const double _bubbleHeight = 40;
  // Abstand der Bubble-Unterkante zur Thumb-Mitte: Balken-Oberkante
  // (44/2) plus kleiner Abstand, damit die Bubble über dem Balken schwebt.
  static const double _bottomOffset = 28;

  @override
  Size getPreferredSize(
    bool isEnabled,
    bool isDiscrete, {
    TextPainter? labelPainter,
    double? textScaleFactor,
  }) {
    final scale = textScaleFactor ?? 1;
    final height = _bubbleHeight * scale;
    if (labelPainter == null) return Size(height, height);
    return Size(math.max(height, labelPainter.width + 16 * scale), height);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final scale = activationAnimation.value;
    if (scale == 0) return;
    final canvas = context.canvas;
    final height = _bubbleHeight * textScaleFactor;
    final unscaledWidth = math.max(
      height,
      labelPainter.width + 16 * textScaleFactor,
    );
    // Bubble an den Bildschirmrändern nach innen schieben, damit sie bei
    // den äußersten Slider-Werten nicht abgeschnitten wird.
    var shift = 0.0;
    if (!sizeWithOverflow.isEmpty) {
      final scaledWidth = unscaledWidth * scale;
      final globalCenter = parentBox.localToGlobal(center);
      const edgePadding = 8.0;
      final overflowLeft = math.max(
        0.0,
        scaledWidth / 2 - globalCenter.dx + edgePadding,
      );
      final overflowRight = math.max(
        0.0,
        scaledWidth / 2 -
            (sizeWithOverflow.width - globalCenter.dx - edgePadding),
      );
      shift = overflowLeft - overflowRight;
    }
    final color =
        sliderTheme.valueIndicatorColor ??
        sliderTheme.thumbColor ??
        Colors.blue;
    canvas.save();
    canvas.translate(center.dx + shift, center.dy - _bottomOffset);
    canvas.scale(scale, scale);
    final rect = Rect.fromLTWH(
      -unscaledWidth / 2,
      -height,
      unscaledWidth,
      height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(height / 2)),
      Paint()..color = color,
    );
    labelPainter.paint(
      canvas,
      Offset(-labelPainter.width / 2, -height / 2 - labelPainter.height / 2),
    );
    canvas.restore();
  }
}

/// Persistente Steuerleiste unten: morpht zwischen Intervall/Start und dem
/// laufenden Status (gleicher Container, animierte Farbe und CrossFade).
class _ControlBar extends StatelessWidget {
  final bool running;
  final TvKillerState state;
  final double intervalMs;
  // Intervall-Bereich ein-/ausgeklappt (Zustand im Screen-State; im
  // laufenden Modus ist die Idle-Leiste inkl. Toggle ersetzt).
  final bool intervalExpanded;
  final VoidCallback onIntervalExpandedToggle;
  final bool repeat;
  // Zusammenfassung oberhalb des Start-Buttons (z. B. „3 Marken
  // ausgewählt · 12 Power-Codes“); rot, wenn noch keine Codes vorhanden.
  final String summaryText;
  final bool summaryIsError;
  final ValueChanged<double>? onIntervalChanged;
  final ValueChanged<double>? onIntervalEnd;
  final VoidCallback? onRepeatToggle;
  final VoidCallback? onStart;
  final VoidCallback onStop;

  const _ControlBar({
    required this.running,
    required this.state,
    required this.intervalMs,
    required this.intervalExpanded,
    required this.onIntervalExpandedToggle,
    required this.repeat,
    required this.summaryText,
    required this.summaryIsError,
    required this.onIntervalChanged,
    required this.onIntervalEnd,
    required this.onRepeatToggle,
    required this.onStart,
    required this.onStop,
  });

  // Kleines Inline-Popup direkt am Info-Symbol statt eines BottomSheets:
  // Die Karte sitzt oberhalb des Symbols, wächst per Fade+Scale aus ihm
  // heraus und schließt beim Tippen außerhalb (Barrier).
  void _showIntervalInfo(BuildContext anchorContext) {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final screenSize = MediaQuery.sizeOf(anchorContext);
    final scheme = Theme.of(anchorContext).colorScheme;
    final cardWidth = screenSize.width - 24 < 280
        ? screenSize.width - 24
        : 280.0;
    var left = anchorRect.right - cardWidth;
    if (left < 12) left = 12;
    final maxLeft = screenSize.width - 12 - cardWidth;
    if (left > maxLeft) left = maxLeft;
    final bottom = screenSize.height - anchorRect.top + 8;

    showGeneralDialog<void>(
      context: anchorContext,
      barrierDismissible: true,
      barrierLabel: 'Hinweis schließen',
      barrierColor: Colors.black.withValues(alpha: 0.08),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Stack(
          children: <Widget>[
            Positioned(
              left: left,
              bottom: bottom,
              width: cardWidth,
              child: Material(
                elevation: 6,
                color: scheme.primaryContainer,
                shadowColor: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Pause zwischen 2 Power-Signalen',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Kurze Intervalle senden schneller, längere geben '
                        'dem Fernseher Zeit zum Reagieren.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              alignment: Alignment.bottomRight,
              scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
              child: child,
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final intervalText = formatDurationMs(intervalMs.toInt());
    final idle = Column(
      key: const ValueKey<String>('tvk-control-idle'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Text(
              'Intervall',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Hinweis zum Intervall',
                icon: const Icon(Icons.info_outline, size: 19),
                visualDensity: VisualDensity.compact,
                onPressed: () => _showIntervalInfo(buttonContext),
              ),
            ),
            const Spacer(),
            Text(
              intervalText,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 2),
            // Einklapp-Pfeil am rechten Ende der Intervall-Zeile: oben =
            // aufgeklappt (Slider sichtbar, Pfeil klappt ein), unten =
            // eingeklappt (Pfeil klappt aus). Ausschließlich manuelle
            // Steuerung – kein automatisches Einklappen nach dem Auswählen.
            IconButton(
              tooltip: 'Intervall ein-/ausklappen',
              icon: Icon(
                intervalExpanded
                    ? Icons.keyboard_arrow_up
                    : Icons.keyboard_arrow_down,
                size: 20,
              ),
              visualDensity: VisualDensity.compact,
              onPressed: onIntervalExpandedToggle,
            ),
          ],
        ),
        // Material-3-Slider: 16-dp-Pill-Track mit Lücke und Endpunkten,
        // schmaler Balken-Thumb und runde Wert-Bubble beim Ziehen
        // (siehe _M3SliderTrackShape/_M3SliderThumbShape unten).
        // Maximum 2000 ms (2 s), 18 Teilungen à 100 ms.
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 16,
            trackGap: 6,
            thumbShape: const _M3SliderThumbShape(),
            trackShape: const _M3SliderTrackShape(),
            tickMarkShape: SliderTickMarkShape.noTickMark,
            activeTrackColor: scheme.primary,
            // Deutlicher Kontrast zum Leisten-Hintergrund
            // (surfaceContainerHighest): sonst wäre der rechte (inaktive)
            // Track praktisch unsichtbar.
            inactiveTrackColor: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            activeTickMarkColor: scheme.onPrimary,
            // Endpunkt auf dem inaktiven Track in der Hintergrundfarbe der
            // Leiste – als sichtbarer Kontrastpunkt auf dem Grau.
            inactiveTickMarkColor: scheme.surfaceContainerHighest,
            thumbColor: scheme.primary,
            disabledThumbColor: scheme.onSurface.withValues(alpha: 0.38),
            disabledActiveTrackColor: scheme.onSurface.withValues(alpha: 0.38),
            disabledInactiveTrackColor: scheme.onSurface.withValues(
              alpha: 0.12,
            ),
            overlayColor: scheme.primary.withValues(alpha: 0.12),
            valueIndicatorColor: scheme.primary,
            valueIndicatorShape: const _M3SliderValueIndicatorShape(),
            valueIndicatorTextStyle: TextStyle(color: scheme.onPrimary),
            showValueIndicator: ShowValueIndicator.onDrag,
          ),
          // Slider-Zeile weich ein-/ausklappen (ca. 250 ms); eingeklappt
          // bleibt nur die kompakte Intervall-Zeile darüber übrig.
          child: AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: intervalExpanded
                ? SizedBox(
                    height: 56,
                    child: Slider(
                      value: intervalMs.clamp(200.0, 2000.0),
                      min: 200,
                      max: 2000,
                      divisions: 18,
                      label: formatDurationMs(intervalMs.toInt()),
                      onChanged: onIntervalChanged,
                      onChangeEnd: onIntervalEnd,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
        // Auswahl-Zusammenfassung oberhalb des Start-Buttons (ersetzt den
        // früheren Fehlertext – nicht zusätzlich anzeigen): Im Marken-
        // Modus rot, wenn noch 0 Marken/0 Codes gewählt sind, sonst
        // dezent. Der Start-Button bleibt in dem Fall deaktiviert.
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            summaryText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: summaryIsError ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
        ),
        Row(
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
                  // Gleiche Formensprache wie der Repeat-Button daneben:
                  // volle Rundung (20 dp) und 52 dp Höhe.
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  onPressed: onStart,
                  icon: const Icon(Icons.play_arrow_rounded, size: 24),
                  label: const Text(
                    'TV-Killer starten',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Tooltip(
              message: repeat ? 'Wiederholen aktiv' : 'Wiederholen',
              // Eckig-abgerundeter FilledButton (kein Kreis-IconButton):
              // gleiche Höhe (52) und Eckenradius (20) wie der Start-Button.
              child: SizedBox(
                width: 52,
                height: 52,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    backgroundColor: repeat
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    foregroundColor: repeat
                        ? scheme.primary
                        : scheme.onSurfaceVariant,
                  ),
                  onPressed: onRepeatToggle,
                  child: const Icon(Icons.repeat, size: 22),
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final active = _RunningContent(
      key: const ValueKey<String>('tvk-control-running'),
      state: state,
      repeatActive: repeat,
      onStop: onStop,
    );

    // Weicher Höhen-Morph ohne Sprung: Genau EIN AnimatedSize interpoliert
    // die Höhe zwischen beiden Inhalten. Im Switcher-Layout bestimmt nur
    // das aktuelle Kind die Stack-Höhe – ausgehende Kinder werden als
    // Positioned darübergelegt und halten die Höhe nicht fest (früher
    // blieben sie im Stack und ließen die Leiste beim Stoppen auf der
    // Running-Höhe „hängen“, bis sie schlagartig auf das Idle-Kind fiel).
    // Die Hintergrundfarbe läuft separat per TweenAnimationBuilder weich
    // mit (kein AnimatedContainer um die Größenanimation).
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(
        end: running ? scheme.primaryContainer : scheme.surfaceContainerHighest,
      ),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
      builder: (context, color, child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: child,
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOutCubic,
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          switchInCurve: Curves.easeInOutCubic,
          switchOutCurve: Curves.easeInOutCubic,
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.topLeft,
            fit: StackFit.loose,
            children: <Widget>[
              // Ausgehende Kinder: fixiert an der oberen linken Kante,
              // volle Breite, aber ohne Einfluss auf die Stack-Höhe.
              for (final previous in previousChildren)
                Positioned(left: 0, top: 0, right: 0, child: previous),
              // Aktuelles Kind: bestimmt allein die Höhe, volle Breite.
              if (currentChild != null)
                SizedBox(width: double.infinity, child: currentChild),
            ],
          ),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: running ? active : idle,
        ),
      ),
    );
  }
}
