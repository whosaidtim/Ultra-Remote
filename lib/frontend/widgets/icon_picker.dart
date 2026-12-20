import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Deutsche Suchbegriffe (bereits normalisiert: klein geschrieben, Umlaute
/// und ae/oe/ue-Schreibweisen zu a/o/u gefaltet, ß zu ss) mit ihren
/// englischen Wortstämmen. Damit die Gesamtliste der generierten
/// Material-Symbole (englische Schlüssel/Bezeichnungen) auch auf Deutsch
/// findbar ist, z. B. „Sonne“ → „sun“. Greift in [filterIconOptions]:
/// Enthält die normalisierte Suche einen Schlüssel dieser Tabelle als
/// Wortteil, matchen zusätzlich alle Optionen, deren Bezeichnung,
/// Schlüssel oder Suchbegriffe einen der englischen Stämme enthalten.
const Map<String, List<String>> _germanEnglishStems =
    <String, List<String>>{
  'sonne': <String>['sun'],
  'mond': <String>['moon', 'night'],
  'wolke': <String>['cloud'],
  'regen': <String>['rain', 'umbrella', 'water'],
  'schnee': <String>['snow'],
  'feuer': <String>['fire', 'flame'],
  'herz': <String>['favorite', 'heart'],
  'stern': <String>['star'],
  'haus': <String>['home', 'house'],
  'wohnung': <String>['apartment'],
  'auto': <String>['car'],
  'fahrrad': <String>['bike', 'bicycle'],
  'flugzeug': <String>['flight', 'plane'],
  'schiff': <String>['ship', 'boat'],
  'zug': <String>['train'],
  'telefon': <String>['phone', 'call'],
  'handy': <String>['phone', 'mobile'],
  'kamera': <String>['camera', 'photo'],
  'uhr': <String>['clock', 'schedule', 'timer', 'watch', 'time'],
  'lampe': <String>['lamp', 'lightbulb', 'light'],
  'gluhbirne': <String>['lightbulb', 'bulb'],
  'gluh': <String>['lightbulb'],
  'lauter': <String>['vol'],
  'leiser': <String>['vol'],
  'heller': <String>['brightness'],
  'dunkler': <String>['brightness'],
  'warmer': <String>['warm', 'thermostat', 'sunny'],
  'kalter': <String>['cold', 'ac_unit', 'snowing'],
  'einschalten': <String>['power'],
  'ausschalten': <String>['power'],
  'zuruck': <String>['back', 'arrow'],
  'weiter': <String>['next', 'forward'],
  'suchen': <String>['search'],
  'einstellungen': <String>['settings', 'tune'],
  'musik': <String>['music', 'audio'],
  'film': <String>['movie', 'video'],
  'foto': <String>['photo', 'image'],
  'wetter': <String>['cloud', 'sunny', 'weather'],
  'nacht': <String>['night', 'dark', 'bedtime'],
  'tag': <String>['day', 'light_mode', 'sunny'],
  'morgen': <String>['morning', 'sunrise'],
  'abend': <String>['evening', 'nightlight'],
  'essen': <String>['restaurant', 'food'],
  'kaffee': <String>['coffee'],
  'wasser': <String>['water', 'pool'],
  'blume': <String>['flower'],
  'baum': <String>['tree'],
  'garten': <String>['garden', 'yard'],
  'spiel': <String>['game', 'sports'],
  'sport': <String>['sports'],
  'arbeit': <String>['work'],
  'lernen': <String>['school', 'learn'],
  'gesundheit': <String>['health', 'healing'],
  'liebe': <String>['favorite', 'heart'],
  'geld': <String>['money'],
  'zeit': <String>['schedule', 'timer', 'clock'],
  'bild': <String>['image', 'photo'],
  'video': <String>['video', 'movie'],
  'ton': <String>['volume', 'audio', 'sound'],
  'licht': <String>['light', 'brightness', 'sunny'],
  'dunkel': <String>['dark', 'brightness'],
  'hell': <String>['brightness', 'light'],
  'warm': <String>['warm', 'sunny', 'thermostat'],
  'kalt': <String>['cold', 'ac_unit', 'snowing'],
};

/// Normalisiert einen Text für die Symbol-Suche: Kleinbuchstaben, Umlaute
/// falten (ä→a, ö→o, ü→u, ß→ss) und die ae/oe/ue-Schreibweisen auf
/// dieselbe Basis falten, sodass z. B. „wärmer“, „waermer“ und „warmer“
/// alle zu „warmer“ werden. Die Normalisierung wird auf Suche und
/// durchsuchte Felder gleichermaßen angewendet und bleibt dadurch auch
/// für englische Begriffe konsistent.
String _normalizeIconSearch(String value) {
  return value
      .toLowerCase()
      .replaceAll('ä', 'a')
      .replaceAll('ö', 'o')
      .replaceAll('ü', 'u')
      .replaceAll('ß', 'ss')
      .replaceAll('ae', 'a')
      .replaceAll('oe', 'o')
      .replaceAll('ue', 'u');
}

/// Filtert [options] nach [query]: ohne Eingabe alle, sonst nur Treffer,
/// deren Bezeichnung, Schlüssel oder [IconOption.searchTerms] die Suche
/// enthält (Groß-/Kleinschreibung und Umlaute egal, siehe
/// [_normalizeIconSearch]). Eine Suche mit Leerzeichen wird zusätzlich als
/// Schlüsselform mit '_' geprüft (z. B. „power settings“ findet
/// 'power_settings_new'). Zusätzlich greift die deutsch→englische
/// Stamm-Tabelle ([_germanEnglishStems]), damit z. B. „Sonne“ auch die
/// englisch benannten Symbole der Gesamtliste findet.
///
/// Wird vom Inline-Raster ([IconPickerGrid]) und von der Fullscreen-Seite
/// (`IconPickerScreen`) gemeinsam genutzt, damit die Filterlogik nur einmal
/// existiert.
List<IconOption> filterIconOptions(List<IconOption> options, String query) {
  final normalized = _normalizeIconSearch(query.trim());
  if (normalized.isEmpty) return options;
  final keyQuery = normalized.replaceAll(RegExp(r'\s+'), '_');
  final stems = <String>{
    for (final entry in _germanEnglishStems.entries)
      if (normalized.contains(entry.key))
        for (final stem in entry.value) _normalizeIconSearch(stem),
  };
  return options.where((option) {
    final haystacks = <String>[
      _normalizeIconSearch(option.label),
      _normalizeIconSearch(option.key),
      for (final term in option.searchTerms) _normalizeIconSearch(term),
    ];
    // Bezeichnungen mit Leerzeichen („Power Settings“) und Schlüsselform
    // („power_settings“) sollen über beide Schreibweisen findbar sein.
    final variants = <String>[
      ...haystacks,
      for (final haystack in haystacks) haystack.replaceAll(' ', '_'),
    ];
    bool containsAny(String needle) =>
        variants.any((haystack) => haystack.contains(needle));
    if (containsAny(normalized) || containsAny(keyQuery)) return true;
    return stems.any(containsAny);
  }).toList();
}

/// Auswahlraster für Symbole (Räume, Geräte, Tasten, Makros).
///
/// Das Raster ist höhenbegrenzt und scrollt intern, damit es auch bei vielen
/// Symbolen die umgebenden Dialoge nicht sprengt. Es eignet sich daher auch
/// für die Einbettung in bereits scrollbaren Ansichten (z. B.
/// `SingleChildScrollView` oder `ListView`), weil es seine Höhe selbst
/// begrenzt.
///
/// Mit [showSearch] (Standard `true`) steht über dem Raster ein Suchfeld,
/// das nach Bezeichnung und Schlüssel filtert. Das macht die Gesamtliste
/// aller Material-Symbole (`IconCatalog.allIcons`, mehrere tausend Einträge)
/// erst nutzbar, ohne an der API der Aufrufer etwas zu ändern. Das
/// Suchfeld wird nie automatisch fokussiert, sodass sich beim Öffnen eines
/// Dialogs die Tastatur nicht von selbst öffnet.
class IconPickerGrid extends StatefulWidget {
  final List<IconOption> options;
  final String? selectedKey;
  final ValueChanged<String?> onChanged;

  /// Wenn `true`, kann „Kein Symbol“ (`null`) gewählt werden.
  final bool allowNone;

  /// Maximale Höhe des Rasters in dp; darüber hinaus wird intern gescrollt.
  /// Bei weniger Symbolen schrumpft das Raster auf die benötigte Höhe.
  final double maxHeight;

  /// Feste Spaltenanzahl. Wenn `null` (Standard), wird die Anzahl aus der
  /// verfügbaren Breite so berechnet, dass die Zellen etwa 48 dp breit sind.
  final int? crossAxisCount;

  /// Wenn `true` (Standard), wird über dem Raster ein Suchfeld
  /// („Symbol suchen“) gezeigt, das nach Bezeichnung und Schlüssel filtert.
  final bool showSearch;

  const IconPickerGrid({
    super.key,
    required this.options,
    required this.selectedKey,
    required this.onChanged,
    this.allowNone = false,
    this.maxHeight = 240,
    this.crossAxisCount,
    this.showSearch = true,
  });

  @override
  State<IconPickerGrid> createState() => _IconPickerGridState();
}

class _IconPickerGridState extends State<IconPickerGrid> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Optionen nach aktueller Suche (siehe [filterIconOptions]).
  List<IconOption> get _filteredOptions =>
      filterIconOptions(widget.options, _query);

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final queryActive = _query.trim().isNotEmpty;
    // „Kein Symbol“ nur ohne aktive Suche anbieten, damit ein leeres
    // Suchergebnis nicht fälschlich als einziger Eintrag erscheint.
    final entries = <IconOption?>[
      if (widget.allowNone && !queryActive) null,
      ..._filteredOptions,
    ];
    const cellSize = 48.0;
    const spacing = 8.0;
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Keine Symbole gefunden',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          );
        }
        final width = constraints.maxWidth;
        final hasBoundedWidth = width.isFinite && width > 0;
        final columns = widget.crossAxisCount != null
            ? math.max(1, widget.crossAxisCount!)
            : hasBoundedWidth
            ? math.max(1, ((width + spacing) / (cellSize + spacing)).floor())
            : 6;
        // Tatsächliche (quadratische) Zellgröße aus Breite und Spalten,
        // damit die benötigte Höhe bei wenigen Symbolen exakt passt.
        final cellExtent = hasBoundedWidth
            ? (width - spacing * (columns - 1)) / columns
            : cellSize;
        final effectiveCellExtent = cellExtent > 0 ? cellExtent : cellSize;
        final rows = (entries.length + columns - 1) ~/ columns;
        final contentHeight = rows * effectiveCellExtent + (rows - 1) * spacing;
        final height = math.min(contentHeight, widget.maxHeight);
        return SizedBox(
          height: height,
          child: GridView.builder(
            itemCount: entries.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final option = entries[index];
              return RepaintBoundary(
                key: ValueKey<String>(option?.key ?? '__none__'),
                child: _IconChoice(
                  option: option,
                  selected: option == null
                      ? widget.selectedKey == null
                      : widget.selectedKey == option.key,
                  scheme: scheme,
                  onTap: () {
                    Haptics.tap();
                    widget.onChanged(option?.key);
                  },
                ),
              );
            },
          ),
        );
      },
    );
    if (!widget.showSearch) return grid;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            labelText: 'Symbol suchen',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: queryActive
                ? IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Suche löschen',
                    onPressed: _clearSearch,
                  )
                : null,
            isDense: true,
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 8),
        grid,
      ],
    );
  }
}

class _IconChoice extends StatelessWidget {
  final IconOption? option;
  final bool selected;
  final ColorScheme scheme;
  final VoidCallback onTap;

  const _IconChoice({
    required this.option,
    required this.selected,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final label = option?.label ?? 'Kein Symbol';
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          // Füllt die quadratische Grid-Zelle (~48 dp) vollständig aus.
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Center(
              // Eigene Glyphen (Sonne +/−, K+/K−) als Widget zeichnen,
              // „Kein Symbol“ und alle übrigen Symbole wie bisher.
              child: option == null
                  ? Icon(
                      Icons.block,
                      size: 24,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    )
                  : IconCatalog.iconWidget(
                      option!.key,
                      size: 24,
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
