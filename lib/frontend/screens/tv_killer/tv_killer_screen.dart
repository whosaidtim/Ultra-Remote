import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/tv_killer/tv_killer_catalog.dart';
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
  Timer? _searchDebounce;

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
    final popularBrands = _cachedPopularBrands;
    final otherBrands = _cachedOtherBrands;

    final intervalMs =
        (_intervalDraft ?? settings.tvKillerIntervalMs.toDouble()).clamp(
          200.0,
          5000.0,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('TV-Killer')),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          // Ein einziger Scrollbereich für den gesamten Kopf (Modus,
          // Umfang/Markensuche) und die Markenliste: Die Steuerleiste
          // darunter behält ihre natürliche Höhe, der Scrollbereich
          // schrumpft bei Bedarf statt zu überlaufen oder abgeschnitten zu sein.
          Expanded(
            child: CustomScrollView(
              slivers: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      children: <Widget>[
                        if (state.finished && state.lastMessage != null)
                          _ResultCard(
                            message: state.lastMessage!,
                            error: state.lastWasError,
                            onRestart: codes.isEmpty
                                ? null
                                : () => _start(codes),
                          ),

                        // -------------------------------------------------------
                        // Modus
                        // -------------------------------------------------------
                        _KillerCard(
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
                            const SizedBox(height: 10),
                            Text(
                              state.mode == TvKillerMode.universal
                                  ? 'Universal sendet bei jedem Start automatisch alle Power-Codes aller Marken: zuerst die kuratierten TV-Kill-Muster, danach sämtliche Codes aus der Datenbank. So ist die Chance am größten, dass der Fernseher reagiert.'
                                  : 'Wähle eine oder mehrere Marken aus. Es werden alle bekannten '
                                        'Power-Codes dieser Marken gesendet.',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),

                        // -------------------------------------------------------
                        // Universal-Zusammenfassung oder Markenauswahl
                        // -------------------------------------------------------
                        if (state.mode == TvKillerMode.universal)
                          _KillerCard(
                            title: 'Umfang',
                            icon: Icons.tv,
                            children: <Widget>[
                              Text(
                                '${catalog.brands.length} Marken · ${codes.length} Power-Codes pro Runde',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$tvkillOnlyCount kuratierte TV-Kill-Muster aus $curatedBrandsCount Marken · '
                                '$catalogCodeCount Datenbank-Codes',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),

                            ],
                          )
                        else
                          _KillerCard(
                            title: 'Marken auswählen',
                            icon: Icons.sell_outlined,
                            children: <Widget>[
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
                              Row(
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
                                      query.isEmpty
                                          ? 'Alle auswählen'
                                          : 'Treffer auswählen',
                                    ),
                                  ),
                                  TextButton(
                                    onPressed:
                                        state.running ||
                                            state.selectedBrandIds.isEmpty
                                        ? null
                                        : () {
                                            Haptics.tap();
                                            controller.clearSelection();
                                          },
                                    child: const Text('Auswahl aufheben'),
                                  ),
                                ],
                              ),
                              if (brandList.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    'Keine Marke gefunden.',
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 12),
                              Text(
                                '${state.selectedBrandIds.length} Marken ausgewählt · '
                                '${codes.length} Power-Codes',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: codes.isEmpty
                                      ? scheme.error
                                      : scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                if (state.mode == TvKillerMode.brands && brandList.isNotEmpty)
                  _BrandList(
                    popularBrands: popularBrands,
                    otherBrands: otherBrands,
                    selectedBrandIds: state.selectedBrandIds,
                    running: state.running,
                    onToggle: (id) {
                      Haptics.tap();
                      controller.toggleBrand(id);
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],
            ),
          ),
          _ControlBar(
            running: state.running,
            finished: state.finished,
            state: state,
            intervalMs: intervalMs,
            repeat: settings.tvKillerRepeat,
            codesEmpty: codes.isEmpty,
            onIntervalChanged: state.running
                ? null
                : (value) => setState(() => _intervalDraft = value),
            onIntervalEnd: state.running
                ? null
                : (value) {
                    final rounded = ((value / 100).round() * 100).clamp(
                      200,
                      5000,
                    );
                    setState(() => _intervalDraft = null);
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
          progress == null
              ? ''
              : '${progress.code.label} · Quelle: ${progress.code.source.label}',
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

class _ResultCard extends StatelessWidget {
  final String message;
  final bool error;
  final VoidCallback? onRestart;

  const _ResultCard({
    required this.message,
    required this.error,
    this.onRestart,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = error
        ? scheme.errorContainer
        : scheme.secondaryContainer;
    final foreground = error
        ? scheme.onErrorContainer
        : scheme.onSecondaryContainer;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                error ? Icons.error_outline : Icons.check_circle_outline,
                color: foreground,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (onRestart != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: foreground),
                onPressed: onRestart,
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Erneut starten'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Eine gemeinsame, lazy scrollbare Markenliste: zuerst beliebte Marken,
/// danach alle übrigen – Überschriften sind Listen-Items in derselben Liste.
/// Je Zeile zwei Marken (kompakt, ca. 52 px hoch).
class _BrandList extends StatelessWidget {
  final List<PopularTvBrand> popularBrands;
  final List<TvKillerBrand> otherBrands;
  final Set<String> selectedBrandIds;
  final bool running;
  final ValueChanged<String> onToggle;

  const _BrandList({
    required this.popularBrands,
    required this.otherBrands,
    required this.selectedBrandIds,
    required this.running,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Kombinierte Item-Liste: Header (String) oder Marken-Paar (List<Widget>).
    final items = <Object?>[];
    Widget brandTile(
      String id,
      String name,
      int count, {
      required bool enabled,
    }) {
      return Expanded(
        child: _BrandTile(
          brandId: id,
          name: name,
          powerCodeCount: count,
          selected: selectedBrandIds.contains(id),
          onTap: enabled && !running ? () => onToggle(id) : null,
        ),
      );
    }

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );

    Widget pairRow(List<Widget> tiles) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          tiles[0],
          const SizedBox(width: 8),
          if (tiles.length > 1)
            tiles[1]
          else
            const Expanded(child: SizedBox.shrink()),
        ],
      ),
    );

    void addBrands(List<Widget> tiles) {
      for (var i = 0; i < tiles.length; i += 2) {
        items.add(pairRow(tiles.sublist(i, (i + 2).clamp(0, tiles.length))));
      }
    }

    if (popularBrands.isNotEmpty) {
      items.add(header('Beliebte Marken'));
      addBrands(<Widget>[
        for (final b in popularBrands)
          brandTile(
            b.brandId,
            b.name,
            b.powerCodeCount,
            enabled: b.existsInCatalog,
          ),
      ]);
    }
    if (otherBrands.isNotEmpty) {
      items.add(header(popularBrands.isEmpty ? 'Alle Marken' : 'Alle Marken'));
      addBrands(<Widget>[
        for (final b in otherBrands)
          brandTile(b.id, b.name, b.codes.length, enabled: true),
      ]);
    } else if (popularBrands.isNotEmpty) {
      items.add(header('Keine weiteren Marken.'));
    }

    // Als Sliver in der gemeinsamen CustomScrollView (Kopf + Liste in
    // einem Scrollbereich, lazy per Builder).
    return SliverList.builder(
      itemCount: items.length,
      itemBuilder: (context, index) => RepaintBoundary(
        key: ValueKey<String>('tvk-list-item-$index'),
        child: items[index]! as Widget,
      ),
    );
  }
}

/// Material-3-Trackform: vollständig abgerundete 4-dp-Pill, kleiner Abstand
/// zwischen aktivem Track-Ende und Thumb, Stop-Indikatoren als Punkte.
/// Aktiv = primary (aus dem Theme), inaktiv = surfaceContainerHighest.
class _M3SliderTrackShape extends SliderTrackShape {
  const _M3SliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4;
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
    final canvas = context.canvas;
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final radius = Radius.circular(trackRect.height / 2);
    // Abstand zwischen aktivem Track-Ende und Thumb (Material 3).
    const gap = 2.0;
    final thumbRadius =
        (sliderTheme.thumbShape as RoundSliderThumbShape).enabledThumbRadius;
    final activeEnd = textDirection == TextDirection.ltr
        ? thumbCenter.dx - thumbRadius - gap
        : thumbCenter.dx + thumbRadius + gap;
    final inactiveStart = activeEnd;

    final activeRect = textDirection == TextDirection.ltr
        ? Rect.fromLTWH(
            trackRect.left,
            trackRect.top,
            (activeEnd - trackRect.left).clamp(0, trackRect.width),
            trackRect.height,
          )
        : Rect.fromLTWH(
            activeEnd,
            trackRect.top,
            (trackRect.right - activeEnd).clamp(0, trackRect.width),
            trackRect.height,
          );
    final inactiveRect = textDirection == TextDirection.ltr
        ? Rect.fromLTWH(
            inactiveStart + (thumbRadius + gap) * 2 - 0,
            trackRect.top,
            trackRect.width,
            trackRect.height,
          )
        : Rect.fromLTWH(0, trackRect.top, 0, trackRect.height);
    // Inaktiver Teil: vom rechten Thumb-Rand bis zum Track-Ende.
    final inactive = textDirection == TextDirection.ltr
        ? Rect.fromLTWH(
            thumbCenter.dx + thumbRadius + gap,
            trackRect.top,
            trackRect.right - (thumbCenter.dx + thumbRadius + gap),
            trackRect.height,
          )
        : Rect.fromLTWH(
            trackRect.left,
            trackRect.top,
            (thumbCenter.dx - thumbRadius - gap) - trackRect.left,
            trackRect.height,
          );
    // Grundfläche (inaktiv) zuerst, dann aktiver Teil darüber.
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, radius),
      Paint()..color = sliderTheme.inactiveTrackColor ?? Colors.grey,
    );
    if (activeRect.width > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(activeRect, radius),
        Paint()..color = sliderTheme.activeTrackColor ?? Colors.blue,
      );
    }
    // Stop-Indikatoren: kleine Punkte an den Teilungspositionen.
    final divisions = _divisionsOf(sliderTheme);
    if (divisions > 0) {
      final activePaint = Paint()
        ..color = sliderTheme.activeTickMarkColor ?? Colors.white;
      final inactivePaint = Paint()
        ..color = sliderTheme.inactiveTickMarkColor ?? Colors.grey;
      for (var i = 0; i <= divisions; i++) {
        final fraction = i / divisions;
        final x = textDirection == TextDirection.ltr
            ? trackRect.left + trackRect.width * fraction
            : trackRect.right - trackRect.width * fraction;
        final isActive = textDirection == TextDirection.ltr
            ? x < thumbCenter.dx
            : x > thumbCenter.dx;
        canvas.drawCircle(
          Offset(x, trackRect.center.dy),
          1.5,
          isActive ? activePaint : inactivePaint,
        );
      }
    }
    // Verweis auf Hilfsgröße, damit der Compiler die Pill-Geometrie prüft.
    assert(inactiveRect.width >= 0 && inactive.width >= 0);
  }

  // Teilungen werden vom Slider gesetzt; ohne Zugriffspunkt über das Theme
  // hier fest auf den Intervall-Schritten (48expect). Der Slider übergibt die
  // Anzahl über die Tick-Marks des Themes nicht direkt – daher Konstantwert
  // passend zum Slider in der Steuerleiste.
  int _divisionsOf(SliderThemeData sliderTheme) => 48;
}

/// Persistente Steuerleiste unten: morpht zwischen Intervall/Start und dem
/// laufenden Status (gleicher Container, animierte Farbe und CrossFade).
class _ControlBar extends StatelessWidget {
  final bool running;
  final bool finished;
  final TvKillerState state;
  final double intervalMs;
  final bool repeat;
  final bool codesEmpty;
  final ValueChanged<double>? onIntervalChanged;
  final ValueChanged<double>? onIntervalEnd;
  final VoidCallback? onRepeatToggle;
  final VoidCallback? onStart;
  final VoidCallback onStop;

  const _ControlBar({
    required this.running,
    required this.finished,
    required this.state,
    required this.intervalMs,
    required this.repeat,
    required this.codesEmpty,
    required this.onIntervalChanged,
    required this.onIntervalEnd,
    required this.onRepeatToggle,
    required this.onStart,
    required this.onStop,
  });

  void _showIntervalInfo(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Text(
          'Pause zwischen zwei Power-Signalen. Kurze Intervalle senden '
          'schneller, längere geben dem Fernseher Zeit zum Reagieren.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final intervalText =
        '${(intervalMs / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';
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
            IconButton(
              tooltip: 'Hinweis zum Intervall',
              icon: const Icon(Icons.info_outline, size: 19),
              visualDensity: VisualDensity.compact,
              onPressed: () => _showIntervalInfo(context),
            ),
            const Spacer(),
            Text(
              intervalText,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ],
        ),
        // Material-3-Slider: 4dp-Pill-Track, 20-dp-Thumb, Stop-Punkte und
        // Wert-Anzeige beim Ziehen (siehe _M3SliderTrackShape unten).
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 10,
              elevation: 0,
            ),
            trackShape: const _M3SliderTrackShape(),
            activeTrackColor: scheme.primary,
            inactiveTrackColor: scheme.surfaceContainerHighest,
            activeTickMarkColor: scheme.onPrimary,
            inactiveTickMarkColor: scheme.onSurfaceVariant,
            thumbColor: scheme.primary,
            overlayColor: scheme.primary.withValues(alpha: 0.12),
            valueIndicatorColor: scheme.primary,
            valueIndicatorTextStyle: TextStyle(color: scheme.onPrimary),
            showValueIndicator: ShowValueIndicator.onDrag,
          ),
          child: Slider(
            value: intervalMs,
            min: 200,
            max: 5000,
            divisions: 48,
            label: intervalText,
            onChanged: onIntervalChanged,
            onChangeEnd: onIntervalEnd,
          ),
        ),
        if (codesEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'Wähle mindestens eine Marke aus, um zu starten.',
              style: TextStyle(fontSize: 12.5, color: scheme.error),
            ),
          ),
        Row(
          children: <Widget>[
            Expanded(
              child: SizedBox(
                height: 52,
                child: FilledButton.icon(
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
              child: IconButton.filledTonal(
                style: IconButton.styleFrom(
                  minimumSize: const Size(52, 52),
                  backgroundColor: repeat
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  foregroundColor: repeat
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                onPressed: onRepeatToggle,
                icon: const Icon(Icons.repeat),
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

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: running
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.08),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: running ? active : idle,
      ),
    );
  }
}
