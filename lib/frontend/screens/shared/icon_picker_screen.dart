import 'package:material_ui/material_ui.dart';

import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/icon_picker.dart' show filterIconOptions;

/// Ergebnis der Fullscreen-Symbolauswahl ([showIconPickerPage]).
///
/// Unterscheidet drei Fälle eindeutig über [cancelled] und [key]:
///
/// - Abbrechen (X-Button, Zurück-Geste/-Button): [cancelled] ist `true`,
///   [key] ist `null` – die bisherige Auswahl des Aufrufers bleibt bestehen.
/// - „Kein Symbol“ gewählt (nur möglich mit `allowNone: true`):
///   [cancelled] ist `false` und [key] ist `null`.
/// - Symbol gewählt: [cancelled] ist `false` und [key] der gewählte Schlüssel.
class IconPickerResult {
  /// `true`, wenn die Auswahl abgebrochen wurde (keine Änderung wünschen).
  final bool cancelled;

  /// Gewählter Symbolschlüssel; `null` bei Abbruch oder bei „Kein Symbol“.
  final String? key;

  /// Ein Symbol (oder „Kein Symbol“ mit `key == null`) wurde gewählt.
  const IconPickerResult.selected(this.key) : cancelled = false;

  /// Die Auswahl wurde abgebrochen; der Aufrufer behält seine Auswahl.
  const IconPickerResult.cancelled() : cancelled = true, key = null;

  /// Ob der Nutzer abgebrochen hat (siehe Klassen-Doku).
  bool get isCancelled => cancelled;
}

/// Öffnet die Fullscreen-Symbolauswahl und liefert das Ergebnis.
///
/// [selectedKey] ist die aktuelle Auswahl (wird im Raster hervorgehoben;
/// `null` = aktuell „Kein Symbol“). Mit [allowNone] wird „Kein Symbol“ als
/// erster Raster-Eintrag angeboten. [options] ersetzt die Standardliste
/// ([IconCatalog.allIcons], kuratierte Symbole zuerst, danach die
/// Gesamtliste) – z. B. mit einer kuratierten Teilliste des Aufrufers.
///
/// Die Seite wird mit `Navigator.push` über der aufrufenden Ansicht geöffnet
/// (kein Routen-Eintrag nötig) und schließt per `Navigator.pop` mit einem
/// [IconPickerResult]; ein Zurück ohne Ergebnis zählt als Abbruch.
Future<IconPickerResult> showIconPickerPage(
  BuildContext context, {
  String? selectedKey,
  bool allowNone = false,
  List<IconOption>? options,
}) async {
  final result = await Navigator.of(context).push<IconPickerResult>(
    MaterialPageRoute<IconPickerResult>(
      builder: (context) => IconPickerScreen(
        selectedKey: selectedKey,
        allowNone: allowNone,
        options: options ?? IconCatalog.allIcons,
      ),
    ),
  );
  return result ?? const IconPickerResult.cancelled();
}

/// Fullscreen-Seite zur Symbolauswahl: AppBar, Suchfeld darunter,
/// Kategorie-Reiter ([TabBar], horizontal scrollbar) und ein Raster,
/// das den Rest der Seite füllt. Die Reiter werden nur für Kategorien
/// mit Treffern in den aktuellen Optionen gezeigt („Alle Symbole“
/// immer, siehe [IconCatalog.categoriesForOptions]); die Textsuche
/// wirkt zusätzlich innerhalb der gewählten Kategorie (UND-verknüpft).
///
/// Das Suchfeld wird beim Öffnen nicht automatisch fokussiert (die Tastatur
/// öffnet sich erst beim Tippen), sodass die Seite sofort vollständig
/// sichtbar ist. Bei geöffneter Tastatur schrumpft das Raster oberhalb der
/// Tastatur (`resizeToAvoidBottomInset: true`, Raster im `Expanded`), statt
/// dahinter verdeckt zu werden. Das Raster wird lazy gebaut
/// (`GridView.builder`), was bei der Gesamtliste (8959 Einträge) nötig ist.
class IconPickerScreen extends StatefulWidget {
  /// Aktuell gewählter Schlüssel (`null` = „Kein Symbol“).
  final String? selectedKey;

  /// Wenn `true`, wird „Kein Symbol“ als erster Eintrag angeboten.
  final bool allowNone;

  /// Liste der auswählbaren Symbole (Standard: [IconCatalog.allIcons]).
  final List<IconOption> options;

  const IconPickerScreen({
    super.key,
    required this.selectedKey,
    this.allowNone = false,
    required this.options,
  });

  @override
  State<IconPickerScreen> createState() => _IconPickerScreenState();
}

class _IconPickerScreenState extends State<IconPickerScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  /// Kategorie-Reiter mit Treffern in den aktuellen Optionen
  /// ([IconCatalog.categoriesForOptions], „Alle Symbole“ immer dabei).
  ///
  /// Steht einmalig in [initState] fest, weil sich die Optionen der
  /// Seite während ihrer Lebensdauer nicht ändern. Die Textsuche
  /// verändert die Reiter nicht, sie filtert nur innerhalb der
  /// gewählten Kategorie.
  late final List<IconCategory> _visibleCategories;

  late final TabController _tabController;

  int _selectedCategoryIndex = 0;

  IconCategory get _selectedCategory =>
      _visibleCategories[_selectedCategoryIndex];

  @override
  void initState() {
    super.initState();
    _visibleCategories = IconCatalog.categoriesForOptions(widget.options);
    _tabController = TabController(
      length: _visibleCategories.length,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  /// Wählt einen Kategorie-Reiter; das Raster filtert sofort mit (die
  /// Textsuche wirkt zusätzlich innerhalb der Kategorie).
  void _onTabTap(int index) {
    setState(() => _selectedCategoryIndex = index);
  }

  /// Beendet die Seite mit einer Auswahl (Symbol oder „Kein Symbol“).
  void _pick(String? key) {
    Haptics.tap();
    Navigator.of(context).pop(IconPickerResult.selected(key));
  }

  /// Bricht die Auswahl ab – der Aufrufer behält seine bisherige Auswahl.
  void _cancel() {
    Navigator.of(context).pop(const IconPickerResult.cancelled());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final queryActive = _query.trim().isNotEmpty;
    // Kategorie und Suche sind UND-verknüpft: erst die gewählte
    // Kategorie, dann die Textsuche innerhalb dieser Kategorie (für
    // „Alle Symbole“ ist die Kategorie kein Filter).
    final inCategory = IconCatalog.optionsInCategory(
      widget.options,
      _selectedCategory.id,
    );
    final filtered = filterIconOptions(inCategory, _query);
    // „Kein Symbol“ nur ohne aktive Suche und in der Kategorie „Alle
    // Symbole“ als erster Eintrag, damit ein leeres Suchergebnis (auch
    // in einer Kategorie) nicht fälschlich als einziger Eintrag
    // erscheint, sondern der Leerzustand des Rasters greift.
    final showNone =
        widget.allowNone &&
        !queryActive &&
        _selectedCategory.id == IconCatalog.allCategoryId;
    final itemCount = filtered.length + (showNone ? 1 : 0);

    return Scaffold(
      // Tastatur verkleinert den Body: Suchfeld und Raster bleiben
      // oberhalb der Tastatur sichtbar und nutzbar.
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('Symbol auswählen'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Schließen',
          onPressed: _cancel,
        ),
        automaticallyImplyLeading: false,
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              // Bewusst kein Autofokus: Die Seite ist beim Öffnen sofort
              // voll sichtbar; die Tastatur öffnet sich erst beim Tippen.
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
          ),
          // Kategorie-Reiter: nur Kategorien mit Treffern in den
          // aktuellen Optionen („Alle Symbole“ immer), horizontal
          // scrollbar. Die Auswahl filtert das Raster zusätzlich zur
          // Textsuche.
          TabBar(
            controller: _tabController,
            isScrollable: true,
            onTap: _onTabTap,
            tabs: <Widget>[
              for (final category in _visibleCategories)
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(category.icon, size: 18),
                      const SizedBox(width: 6),
                      Text(category.label),
                    ],
                  ),
                ),
            ],
          ),
          Expanded(
            child: itemCount == 0
                ? Center(
                    child: Text(
                      'Keine Symbole gefunden',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 56,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                    itemCount: itemCount,
                    itemBuilder: (context, index) {
                      final IconOption? option = showNone && index == 0
                          ? null
                          : filtered[index - (showNone ? 1 : 0)];
                      return RepaintBoundary(
                        key: ValueKey<String>(option?.key ?? '__none__'),
                        child: _IconCell(
                          option: option,
                          selected: option == null
                              ? widget.selectedKey == null
                              : widget.selectedKey == option.key,
                          onTap: () => _pick(option?.key),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Eine Zelle des Fullscreen-Rasters (~52–56 dp, Symbol 24 dp).
///
/// Die Bezeichnung steht als Tooltip an der Zelle (und als Semantik-Label),
/// damit die kompakten Zellen ohne Text auskommen.
class _IconCell extends StatelessWidget {
  final IconOption? option;
  final bool selected;
  final VoidCallback onTap;

  const _IconCell({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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

/// Kompakte Symbolzeile für Dialoge: Symbol-Vorschau, Bezeichnung und
/// Button „Ändern“ (Tooltip „Symbol ändern“), der die Fullscreen-Auswahl
/// öffnet.
///
/// Die Zeile ist bewusst schmal gebaut, damit sie auch in schmalen
/// Dialogen (~284 dp, z. B. mit der Ahem-Testschrift) nicht überläuft:
/// Vorschau 40 dp, Abstände je 8 dp, Button mit kurzem Text und
/// kompaktem Padding; nur das Label im `Expanded` darf ellipsieren.
///
/// Ersetzt das frühere Inline-Raster in den Dialogen, damit diese kompakt
/// bleiben; der Aufrufer übergibt das aktuelle Symbol als [icon]
/// (`null` = „Kein Symbol“), optional zusätzlich den Schlüssel als
/// [iconKey] für die Widget-Vorschau eigener Glyphen, und startet in
/// [onTap] z. B. `showIconPickerPage(...)`.
class IconSelectionRow extends StatelessWidget {
  /// Aktuell gewähltes Symbol; `null` zeigt das „Kein Symbol“-Zeichen.
  ///
  /// Wird nur benutzt, wenn kein [iconKey] übergeben ist (bestehende
  /// Aufrufer übergeben weiterhin das `IconData` aus dem Katalog).
  final IconData? icon;

  /// Symbolschlüssel zur Vorschau. Ist er gesetzt, wird die Vorschau
  /// über `IconCatalog.iconWidget` gezeichnet – damit auch eigene
  /// Glyphen ohne Material-Entsprechung (Sonne +/−, K+/K−) korrekt
  /// erscheinen statt nur ihres Platzhalter-`IconData`.
  final String? iconKey;

  /// Bezeichnung neben der Vorschau (z. B. Label des Symbols oder
  /// „Kein Symbol“).
  final String label;

  /// Öffnet die Symbolauswahl.
  final VoidCallback onTap;

  const IconSelectionRow({
    super.key,
    this.icon,
    this.iconKey,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          // Mit Schlüssel über den Widget-Helfer zeichnen (eigene
          // Glyphen Sonne +/− und K+/K−), sonst wie bisher als `Icon`.
          child: iconKey != null
              ? IconCatalog.iconWidget(
                  iconKey!,
                  size: 24,
                  color: scheme.onSurfaceVariant,
                )
              : Icon(
                  icon ?? Icons.block,
                  size: 24,
                  color: scheme.onSurfaceVariant,
                ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Tooltip(
          message: 'Symbol ändern',
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 40),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Ändern'),
          ),
        ),
      ],
    );
  }
}
