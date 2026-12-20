import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/ir/ir_code_describer.dart';
import '../../../backend/models/ir_code.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/button_source_picker.dart';
import '../../dialogs/common_dialogs.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/remote_providers.dart';
import '../../screens/shared/icon_picker_screen.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/color_picker.dart';
import '../../widgets/remote_layout_editor.dart';

/// Farb-Presets für die Tastenfarbe (zusätzlich zum RGB-Picker).
const List<Color> _kButtonColorPresets = <Color>[
  Color(0xFFE53935),
  Color(0xFFF4511E),
  Color(0xFFF59E0B),
  Color(0xFF43A047),
  Color(0xFF00897B),
  Color(0xFF1E88E5),
  Color(0xFF7C4DFF),
  Color(0xFFD81B60),
  Color(0xFF546E7A),
];

/// Fullscreen-Tasten-Editor einer Fernbedienung: nur die Tasten.
///
/// Die Seite enthält bewusst kein Details-Formular mehr (Name,
/// Kategorie, Marke, Modell, Ort, Favorit, Geräte-Symbol). Diese
/// Felder bearbeitet weiterhin der Dialog „Details bearbeiten“
/// (`editRemoteFlow` in `remote_actions.dart` bzw. `remote_dialog.dart`)
/// – der Editor hier ist ausschließlich für das Tastenlayout da.
///
/// Ein „Speichern“-Button ist deshalb entfallen: Es gibt keine
/// ungespeicherten Formulardaten mehr. Layout (freies Ziehen und
/// Pinch-Größe in Freiform-Koordinaten, Spaltenzahl) und
/// Erscheinungsbild (Text, Symbol, Farbe, Form, Bezeichnung sichtbar)
/// werden wie bisher sofort gespeichert (Autosave über
/// `updateKeyFreeformLayout`/`updateKeyLayout`/
/// `setRemoteGridColumns`/`updateKey`); das sagt auch die
/// Unterzeile im AppBar-Titel dem Nutzer.
///
/// Aufbau: schlanke M3-Werkzeugleiste oben (Raster/Spalten per
/// aufklappbarem Slider 2–12, Farb-Button für die gewählte Taste,
/// D-Pad-Vorlage, „Taste hinzufügen“, Fertig-Häkchen – die Form wird
/// nur im Panel gewählt, nicht doppelt in der Leiste), das große
/// Raster-Canvas mit feinem zweistufigem Hilfsraster in einem
/// eigenen Scrollbereich in der Mitte (scrollbar nur, wenn das
/// Raster höher als der Bildschirm ist; Ziehen auf Tasten löst
/// über den Long-Press-Drag aus und scrollt nicht versehentlich)
/// und darunter – nur nach ausdrücklichem Tippen auf das Stift-
/// Overlay der gewählten Taste – das Bearbeitungs-Panel in einem
/// fest begrenzten Bereich, der intern scrollt. Tippen auf eine
/// Taste wählt sie nur aus und öffnet das Panel nicht.
class RemoteEditorScreen extends ConsumerStatefulWidget {
  final String remoteId;

  const RemoteEditorScreen({super.key, required this.remoteId});

  @override
  ConsumerState<RemoteEditorScreen> createState() => _RemoteEditorScreenState();
}

class _RemoteEditorScreenState extends ConsumerState<RemoteEditorScreen> {
  final TextEditingController _buttonLabelController = TextEditingController();
  bool _initialized = false;

  /// Zuletzt gespeicherte Spaltenzahl (wird beim Slider-Loslassen
  /// per `setRemoteGridColumns` persistiert).
  int _gridColumns = 4;

  /// Vorschau-Wert während des Slider-Ziehens (noch nicht gespeichert).
  int? _gridColumnsPreview;

  /// Ob der Spalten-Slider in der Werkzeugleiste ausgeklappt ist
  /// (Standard: eingeklappt, damit die Leiste schlank bleibt).
  bool _columnsExpanded = false;

  /// Anzeige- wirksame Spaltenzahl (Vorschau, solange gezogen wird).
  int get _effectiveGridColumns =>
      clampKeyGridColumns(_gridColumnsPreview ?? _gridColumns);

  String? _selectedKeyId;

  /// Ob das Bearbeitungs-Panel unten geöffnet ist. Öffnen tut es
  /// ausschließlich das Stift-Overlay der gewählten Taste
  /// ([_handleEditRequested]) – Tippen/Ziehen/Pinch wählen nur aus.
  /// Invariante: `true` nur mit nicht-null [_selectedKeyId].
  bool _panelOpen = false;

  /// Tasten-ID, für die [_buttonLabelController] gerade befüllt ist.
  String? _panelKeyId;

  /// Zuletzt per Provider gelieferte Tasten (für verzögertes Speichern).
  List<IrKey> _lastKeys = const <IrKey>[];

  /// Live-Vorschau des Bearbeitungs-Panels (Text/Symbol/Farbe/Form), bis
  /// die gespeicherten Tasten die Werte erreicht haben.
  final Map<String, KeyAppearanceOverride> _appearanceOverrides =
      <String, KeyAppearanceOverride>{};
  Timer? _labelSaveTimer;

  @override
  void dispose() {
    _labelSaveTimer?.cancel();
    _buttonLabelController.dispose();
    super.dispose();
  }

  void _initializeFrom(RemoteDevice device) {
    _initialized = true;
    _gridColumns = clampKeyGridColumns(device.gridColumns);
  }

  /// Absoluter Fallback für eine leere Bezeichnung: Aus dem Symbol wird
  /// ein deutscher Text abgeleitet (siehe `buttonFallbackLabel`):
  /// `power` → „Ein/Aus“, ohne Symbol → „Taste“. Damit hat jede Taste
  /// immer einen nicht-leeren Text – der spätere Flipper-Export nutzt
  /// genau diesen gespeicherten `label`-Wert.
  String _effectiveLabel(String rawLabel, String? iconKey) {
    final trimmed = rawLabel.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.length > 80 ? trimmed.substring(0, 80) : trimmed;
    }
    return buttonFallbackLabel(iconKey);
  }

  IrKey? _keyById(List<IrKey> keys, String? id) {
    if (id == null) return null;
    for (final key in keys) {
      if (key.id == id) return key;
    }
    return null;
  }

  String? _iconOf(IrKey key) {
    final override = _appearanceOverrides[key.id];
    return override != null ? override.iconKey : key.iconKey;
  }

  int? _colorOf(IrKey key) {
    final override = _appearanceOverrides[key.id];
    return override != null ? override.colorValue : key.colorValue;
  }

  /// Aktuelle Form-Kennung einer Taste (Vorschau schlägt gespeicherten
  /// Wert), normalisiert auf eine Kennung aus `IrButtonShape`.
  String _shapeOf(IrKey key) {
    final override = _appearanceOverrides[key.id];
    return IrButtonShape.normalize(
      override != null ? override.buttonShape : key.buttonShape,
    );
  }

  /// Aktueller Sichtbarkeits-Stand der Bezeichnung (Vorschau schlägt
  /// gespeicherten Wert aus dem Backend-Feld `showLabel`).
  bool _showLabelOf(IrKey key) {
    final override = _appearanceOverrides[key.id];
    return override != null ? override.showLabel : key.showLabel;
  }

  /// Die rohe, noch ungeklampte gespeicherte Platzierung einer Taste.
  KeyGridPlacement _rawPlacement(IrKey key) => KeyGridPlacement(
    row: key.gridRow,
    column: key.gridColumn,
    colSpan: key.colSpan,
    rowSpan: key.rowSpan,
  );

  // ---------------------------------------------------------------------
  // Layout speichern (Autosave beim Ziehen/Resizen bzw. Spaltenwechsel)
  // ---------------------------------------------------------------------

  Future<void> _saveLayoutChanges(Map<String, KeyGridPlacement> changes) async {
    if (changes.isEmpty) return;
    final repository = ref.read(remoteRepositoryProvider);
    try {
      for (final entry in changes.entries) {
        final placement = entry.value;
        await repository.updateKeyLayout(
          entry.key,
          gridRow: placement.row,
          gridColumn: placement.column,
          colSpan: placement.colSpan,
          rowSpan: placement.rowSpan,
        );
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  void _handleLayoutChanged(Map<String, KeyGridPlacement> changes) {
    Haptics.press();
    unawaited(_saveLayoutChanges(changes));
  }

  /// Speichert Freiform-Rechtecke (freies Ziehen/Pinch am Gestenende)
  /// per `updateKeyFreeformLayout` – Werte in Raster-Einheiten, vom
  /// Editor bereits auf zwei Dezimalstellen gerundet.
  Future<void> _saveFreeformLayoutChanges(
    Map<String, KeyFreeformRect> changes,
  ) async {
    if (changes.isEmpty) return;
    final repository = ref.read(remoteRepositoryProvider);
    try {
      for (final entry in changes.entries) {
        final rect = entry.value;
        await repository.updateKeyFreeformLayout(
          entry.key,
          freeX: rect.freeX,
          freeY: rect.freeY,
          freeW: rect.freeW,
          freeH: rect.freeH,
        );
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  void _handleFreeformLayoutChanged(Map<String, KeyFreeformRect> changes) {
    if (changes.isEmpty) return;
    Haptics.press();
    unawaited(_saveFreeformLayoutChanges(changes));
  }

  /// Slider-Vorschau: zeigt die neue Spaltenzahl sofort im Raster,
  /// speichert aber erst beim Loslassen ([_commitGridColumns]).
  void _previewGridColumns(int columns) {
    final clamped = clampKeyGridColumns(columns);
    if (clamped == _effectiveGridColumns) return;
    setState(() => _gridColumnsPreview = clamped);
  }

  /// Ändert die Spaltenzahl jetzt fest (2–12) und speichert sie per
  /// `setRemoteGridColumns`. Beim Reduzieren werden Zellen umgebrochen
  /// und Spans auf die neue Spaltenzahl geklemmt (siehe
  /// [normalizeKeyPlacements]); die so ermittelten Platzierungen werden
  /// anschließend per `updateKeyLayout` gesichert. Freiform-Tasten
  /// sind ausgenommen: Sie behalten ihre freien Koordinaten (ein
  /// `updateKeyLayout` würde sie sonst ins ganzzahlige Raster
  /// zurücksetzen) und werden von der Verdrängung nicht verschoben.
  Future<void> _commitGridColumns(int columns, List<IrKey> keys) async {
    final clamped = clampKeyGridColumns(columns);
    setState(() => _gridColumnsPreview = null);
    if (clamped == _gridColumns) return;
    Haptics.press();
    setState(() => _gridColumns = clamped);
    final rasterKeys = keys.where((key) => !key.hasFreeformLayout).toList();
    final resolved = normalizeKeyPlacements(rasterKeys, clamped);
    final changes = <String, KeyGridPlacement>{
      for (final key in rasterKeys)
        if (resolved[key.id] != _rawPlacement(key)) key.id: resolved[key.id]!,
    };
    try {
      await ref
          .read(remoteRepositoryProvider)
          .setRemoteGridColumns(widget.remoteId, clamped);
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
      return;
    }
    await _saveLayoutChanges(changes);
  }

  // Die Größenänderung der gewählten Taste erfolgt ausschließlich
  // per Zwei-Finger-Pinch direkt auf der Taste (siehe
  // `RemoteLayoutEditor`). Schrittbuttons/Resize-Griffe sind dafür
  // bewusst entfernt – der Pinch speichert die freie Größe exakt.

  // ---------------------------------------------------------------------
  // Erscheinungsbild (Text, Symbol, Farbe, Form) – sofort speichern
  // ---------------------------------------------------------------------

  /// Speichert einen noch nicht per Ruhezeit gespeicherten Textentwurf
  /// der aktuell angezeigten Taste (z. B. beim Wechsel der Auswahl).
  void _flushLabelDraft() {
    _labelSaveTimer?.cancel();
    final oldId = _panelKeyId;
    if (oldId == null || !_appearanceOverrides.containsKey(oldId)) return;
    final oldKey = _keyById(_lastKeys, oldId);
    if (oldKey == null) return;
    unawaited(
      _saveAppearance(
        oldKey,
        label: _buttonLabelController.text,
        iconKey: _iconOf(oldKey),
        colorValue: _colorOf(oldKey),
        buttonShape: _shapeOf(oldKey),
      ),
    );
  }

  /// Auswahl per Tippen/Ziehen/Pinch: Taste markieren, Panel aber
  /// NICHT öffnen (das macht nur [_handleEditRequested]). Auch das
  /// Abwählen über eine freie Fläche schließt das Panel.
  void _selectKey(String? keyId) {
    if (keyId == _selectedKeyId) return;
    _flushLabelDraft();
    final key = _keyById(_lastKeys, keyId);
    setState(() {
      _selectedKeyId = keyId;
      _panelKeyId = keyId;
      _panelOpen = false;
      if (key != null) {
        _buttonLabelController.text = key.label;
        _appearanceOverrides.remove(key.id);
      }
    });
  }

  /// Explizites Öffnen des Panels über das Stift-Overlay der
  /// gewählten Taste im Canvas. Wechselt bei Bedarf zuerst die
  /// Auswahl (ohne Panel) und öffnet das Panel dann gezielt.
  void _handleEditRequested(String keyId) {
    if (keyId != _selectedKeyId) _selectKey(keyId);
    setState(() => _panelOpen = true);
  }

  Future<void> _saveAppearance(
    IrKey key, {
    required String label,
    required String? iconKey,
    required int? colorValue,
    required String buttonShape,
    bool? showLabel,
  }) async {
    final effectiveLabel = _effectiveLabel(label, iconKey);
    final shape = IrButtonShape.normalize(buttonShape);
    // Ohne expliziten Wert bleibt die Sichtbarkeit unverändert
    // (Vorschau vor gespeicherter) – nur der Label-Toggle übergibt
    // hier einen neuen Wert.
    final effectiveShowLabel = showLabel ?? _showLabelOf(key);
    setState(() {
      _appearanceOverrides[key.id] = KeyAppearanceOverride(
        label: effectiveLabel,
        iconKey: iconKey,
        colorValue: colorValue,
        buttonShape: shape,
        showLabel: effectiveShowLabel,
      );
    });
    // Frischeste bekannte Fassung verwenden, damit ein parallel
    // verschobenes Layout nicht durch eine ältere Momentaufnahme
    // überschrieben wird (`updateKey` schreibt auch Layout/Farbe/Form).
    final latest = _keyById(_lastKeys, key.id) ?? key;
    try {
      await ref
          .read(remoteRepositoryProvider)
          .updateKey(
            latest.copyWith(
              label: effectiveLabel,
              iconKey: iconKey,
              clearIcon: iconKey == null,
              colorValue: colorValue,
              clearColor: colorValue == null,
              buttonShape: shape,
              showLabel: effectiveShowLabel,
            ),
          );
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  /// Der im Panel sichtbare Textentwurf einer Taste (Controller, wenn
  /// die Taste gerade im Panel gezeigt wird, sonst der gespeicherte
  /// Text).
  String _draftLabelOf(IrKey key) =>
      _panelKeyId == key.id ? _buttonLabelController.text : key.label;

  /// Tippen im Textfeld: Vorschau sofort, Speichern verzögert (Ruhezeit),
  /// damit die Datenbank nicht bei jedem Zeichen aktualisiert wird.
  void _onLabelDraftChanged(String value, IrKey key) {
    final iconKey = _iconOf(key);
    setState(() {
      _appearanceOverrides[key.id] = KeyAppearanceOverride(
        label: _effectiveLabel(value, iconKey),
        iconKey: iconKey,
        colorValue: _colorOf(key),
        buttonShape: _shapeOf(key),
        showLabel: _showLabelOf(key),
      );
    });
    _labelSaveTimer?.cancel();
    _labelSaveTimer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      final latest = _keyById(_lastKeys, key.id);
      if (latest == null) return;
      unawaited(
        _saveAppearance(
          latest,
          label: _buttonLabelController.text,
          iconKey: _iconOf(latest),
          colorValue: _colorOf(latest),
          buttonShape: _shapeOf(latest),
        ),
      );
    });
  }

  void _commitLabel(IrKey key) {
    _labelSaveTimer?.cancel();
    unawaited(
      _saveAppearance(
        key,
        label: _buttonLabelController.text,
        iconKey: _iconOf(key),
        colorValue: _colorOf(key),
        buttonShape: _shapeOf(key),
      ),
    );
  }

  /// Symbolwahl über die Fullscreen-Symbolseite
  /// (`showIconPickerPage`, `screens/shared/icon_picker_screen.dart`)
  /// statt eines Inline-Rasters im Panel – so bleibt das Panel
  /// kompakt. Bei Abbruch bleibt die bisherige Auswahl unverändert.
  Future<void> _openIconPicker(IrKey key) async {
    Haptics.tap();
    final result = await showIconPickerPage(
      context,
      selectedKey: _iconOf(key),
      allowNone: true,
    );
    if (!mounted || result.cancelled) return;
    final latest = _keyById(_lastKeys, key.id) ?? key;
    unawaited(
      _saveAppearance(
        latest,
        label: _draftLabelOf(latest),
        iconKey: result.key,
        colorValue: _colorOf(latest),
        buttonShape: _shapeOf(latest),
      ),
    );
  }

  Future<void> _openCustomColorPicker(IrKey key) async {
    final currentValue = _colorOf(key);
    final picked = await showColorPickerDialog(
      context,
      initialColor: currentValue == null ? null : Color(currentValue),
    );
    if (!mounted || picked == null) return;
    unawaited(
      _saveAppearance(
        _keyById(_lastKeys, key.id) ?? key,
        label: _draftLabelOf(key),
        iconKey: _iconOf(key),
        colorValue: picked.toARGB32(),
        buttonShape: _shapeOf(key),
      ),
    );
  }

  /// Herkunfts-Auswahl beim Hinzufügen einer neuen Taste (Plus in
  /// der Werkzeugleiste): erst Quelle wählen – „Eigenes Signal
  /// eingeben“ (bisheriger Weg über den Signal-Editor), „Aus eigener
  /// Fernbedienung“ oder „Aus Datenbank“ (beide über den
  /// Auswahl-Dialog `showButtonSourcePicker`, der selbst beide
  /// Quellen anbietet). Abbruch = nichts tun. Kein Textfeld wird
  /// hier (oder im Panel) automatisch fokussiert.
  Future<void> _openAddKeySourceChoice() async {
    Haptics.tap();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                'Neue Taste hinzufügen',
                style: Theme.of(sheetContext).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.sensors_outlined),
              title: const Text('Eigenes Signal eingeben'),
              subtitle: const Text('Protokoll, Pronto-HEX oder Raw-Timings'),
              onTap: () => Navigator.of(sheetContext).pop('signal'),
            ),
            ListTile(
              leading: const Icon(Icons.settings_remote_outlined),
              title: const Text('Aus eigener Fernbedienung'),
              subtitle: const Text('Signal einer vorhandenen Taste übernehmen'),
              onTap: () => Navigator.of(sheetContext).pop('own'),
            ),
            ListTile(
              leading: const Icon(Icons.library_books_outlined),
              title: const Text('Aus Datenbank'),
              subtitle: const Text('Signal aus dem Gerätekatalog übernehmen'),
              onTap: () => Navigator.of(sheetContext).pop('catalog'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'signal') {
      _openSignalEditor();
      return;
    }
    await _addKeyFromButtonSourcePicker();
  }

  /// Übernimmt eine per Auswahl-Dialog gewählte Taste (eigene
  /// Fernbedienung oder Datenbank) als neue Taste dieser
  /// Fernbedienung: `addKey` vergibt die freie Zelle am unteren
  /// Rand, danach ist die neue Taste selektiert (Panel bleibt
  /// geschlossen, kein Auto-Fokus) und im Canvas sichtbar.
  Future<void> _addKeyFromButtonSourcePicker() async {
    final picked = await showButtonSourcePicker(context, ref);
    if (!mounted || picked == null) return;
    final repository = ref.read(remoteRepositoryProvider);
    try {
      final added = await repository.addKey(
        remoteId: widget.remoteId,
        label: picked.label,
        iconKey: picked.iconKey,
        code: picked.code,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Taste „${picked.label}“ hinzugefügt.');
      setState(() {
        _selectedKeyId = added.id;
        _panelKeyId = null;
        _panelOpen = false;
        _buttonLabelController.text = added.label;
      });
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  Future<void> _openSignalEditor({IrKey? existing}) async {
    final repository = ref.read(remoteRepositoryProvider);
    final result = await showSignalEditorDialog(
      context,
      initialLabel: existing?.label,
      initialIconKey: existing?.iconKey,
      initialCode: existing?.code,
      title: existing == null ? 'Neue Taste' : 'Taste bearbeiten',
    );
    if (result == null || !mounted) return;
    try {
      if (existing == null) {
        final added = await repository.addKey(
          remoteId: widget.remoteId,
          label: result.label,
          iconKey: result.iconKey,
          code: result.code,
        );
        if (!mounted) return;
        showAppSnackBar(context, 'Taste „${result.label}“ hinzugefügt.');
        setState(() {
          _selectedKeyId = added.id;
          _panelKeyId = null;
          _panelOpen = false;
          _buttonLabelController.text = added.label;
        });
      } else {
        // Frischeste Fassung samt noch nicht gespeicherter Vorschau
        // (Farbe/Form) verwenden, damit das Signal-Update sie nicht
        // auf den gespeicherten Stand zurücksetzt.
        final latest = _keyById(_lastKeys, existing.id) ?? existing;
        await repository.updateKey(
          latest.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            code: result.code,
            colorValue: _colorOf(latest),
            clearColor: _colorOf(latest) == null,
            buttonShape: _shapeOf(latest),
            showLabel: _showLabelOf(latest),
          ),
        );
        if (!mounted) return;
        showAppSnackBar(context, 'Taste „${result.label}“ gespeichert.');
        setState(() {
          _appearanceOverrides.remove(existing.id);
          if (_selectedKeyId == existing.id) {
            _panelKeyId = null;
            _buttonLabelController.text = result.label;
          }
        });
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  /// Dupliziert eine Taste mit gleichem Signal, Symbol, Farbe und Form.
  /// Die Kopie bekommt von `addKey` eine freie Zelle am Ende des Rasters;
  /// Größe der Vorlage wird (auf die Spaltenzahl geklemmt) übernommen.
  Future<void> _duplicateKey(IrKey key) async {
    Haptics.press();
    _flushLabelDraft();
    final repository = ref.read(remoteRepositoryProvider);
    try {
      var label = '${key.label} (Kopie)';
      if (label.length > 80) label = label.substring(0, 80);
      // `addKey` legt die Kopie in eine freie Zelle unterhalb des Layouts
      // (Spalte 0); Farbe, Form und Größe der Vorlage werden direkt
      // mitgegeben (Breite auf die Spaltenzahl geklemmt).
      final copy = await repository.addKey(
        remoteId: widget.remoteId,
        label: label,
        iconKey: _iconOf(key),
        code: key.code,
        colSpan: math.min(key.colSpan, _effectiveGridColumns),
        rowSpan: key.rowSpan.clamp(1, 3).toInt(),
        colorValue: _colorOf(key),
        buttonShape: _shapeOf(key),
        showLabel: _showLabelOf(key),
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Taste „$label“ dupliziert.');
      setState(() {
        _selectedKeyId = copy.id;
        _panelKeyId = null;
        _panelOpen = false;
        _buttonLabelController.text = copy.label;
      });
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  /// Fügt die D-Pad-Vorlage (Diamant + OK) als fünf neue Tasten ein.
  ///
  /// Die Vorlage (`dpadPresetForColumns` in
  /// `remote_layout_editor.dart`) liefert relative Rasterpositionen
  /// für 3 oder 4 Spalten; verankert wird sie unterhalb des höchsten
  /// belegten Rasterendes, sodass sie weder bestehende Tasten
  /// berührt noch verschiebt oder löscht (sie fügt ausschließlich
  /// hinzu). Jede Vorlage-Taste bekommt einen gültigen
  /// NEC-Platzhalter-Code (Adresse 00, Kommando je Richtung) ohne
  /// eigene Farbe – das echte Signal weist der Nutzer danach über
  /// „Signal bearbeiten“ zu. Gespeichert wird per `addKey` mit
  /// Layout/Form und anschließendem `updateKeyLayout` (Autosave), die
  /// OK-Taste wird danach gewählt.
  Future<void> _addDpadPreset(List<IrKey> keys) async {
    final columns = _effectiveGridColumns;
    final preset = dpadPresetForColumns(columns);
    if (preset == null) {
      showAppSnackBar(
        context,
        'Die D-Pad-Vorlage gibt es nur bei 3 oder 4 Spalten. '
        'Bitte die Spaltenzahl über das Raster-Symbol anpassen.',
        error: true,
      );
      return;
    }
    Haptics.press();
    final placements = normalizeKeyPlacements(keys, columns);
    var anchorRow = 0;
    for (final placement in placements.values) {
      anchorRow = math.max(anchorRow, placement.endRow);
    }
    final repository = ref.read(remoteRepositoryProvider);
    try {
      IrKey? okKey;
      for (final entry in preset) {
        final added = await repository.addKey(
          remoteId: widget.remoteId,
          label: entry.label,
          iconKey: entry.iconKey,
          code: IrCode.protocol(
            protocolId: 'nec',
            params: <String, dynamic>{
              'address': '00',
              'command': entry.placeholderCommand,
            },
          ),
          gridRow: anchorRow + entry.row,
          gridColumn: entry.column,
          colSpan: entry.colSpan,
          rowSpan: entry.rowSpan,
          buttonShape: entry.buttonShape,
        );
        // Layout zusätzlich explizit festschreiben (Autosave): So ist
        // die Vorlage auch dann exakt verankert, falls `addKey` eine
        // Taste zwischenzeitlich an die nächste freie Zeile legt.
        await repository.updateKeyLayout(
          added.id,
          gridRow: anchorRow + entry.row,
          gridColumn: entry.column,
          colSpan: entry.colSpan,
          rowSpan: entry.rowSpan,
        );
        if (entry.label == 'OK') okKey = added;
      }
      if (!mounted) return;
      showAppSnackBar(
        context,
        'D-Pad-Vorlage hinzugefügt. Bitte weise jeder Taste über '
        '„Signal bearbeiten“ ein echtes Signal zu.',
      );
      final ok = okKey;
      if (ok != null) {
        setState(() {
          _selectedKeyId = ok.id;
          _panelKeyId = null;
          _panelOpen = false;
          _buttonLabelController.text = ok.label;
        });
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  Future<void> _deleteKey(IrKey key) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Taste löschen?',
      message:
          'Die Taste „${key.label}“ wird aus dieser Fernbedienung entfernt.',
    );
    if (!confirmed || !mounted) return;
    if (_selectedKeyId == key.id) {
      _labelSaveTimer?.cancel();
      setState(() {
        _selectedKeyId = null;
        _panelKeyId = null;
        _panelOpen = false;
        _appearanceOverrides.remove(key.id);
      });
    }
    await ref.read(remoteRepositoryProvider).deleteKey(key.id);
    if (mounted) showAppSnackBar(context, 'Taste „${key.label}“ gelöscht.');
  }

  @override
  Widget build(BuildContext context) {
    final remoteAsync = ref.watch(remoteWithKeysProvider(widget.remoteId));
    final data = remoteAsync.value;
    final scheme = Theme.of(context).colorScheme;

    if (remoteAsync.isLoading && data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Tasten bearbeiten')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('Fernbedienung nicht gefunden.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => context.pop(),
                child: const Text('Zurück'),
              ),
            ],
          ),
        ),
      );
    }

    if (!_initialized) _initializeFrom(data.device);
    final keys = data.keys;
    _lastKeys = keys;

    // Vorschau-Überschreibungen verwerfen, sobald die Datenbank nachgezogen hat.
    _appearanceOverrides.removeWhere((id, override) {
      final key = _keyById(keys, id);
      return key != null &&
          key.label == override.label &&
          key.iconKey == override.iconKey &&
          key.colorValue == override.colorValue &&
          key.showLabel == override.showLabel &&
          IrButtonShape.normalize(key.buttonShape) ==
              IrButtonShape.normalize(override.buttonShape);
    });

    final selectedKey = _keyById(keys, _selectedKeyId);
    if (_selectedKeyId != null && selectedKey == null) {
      _appearanceOverrides.remove(_selectedKeyId);
      _selectedKeyId = null;
      _panelKeyId = null;
      _panelOpen = false;
    }
    // Invariante: Ohne Auswahl ist das Panel immer geschlossen.
    if (selectedKey == null) _panelOpen = false;
    if (selectedKey != null && _panelKeyId != selectedKey.id) {
      _panelKeyId = selectedKey.id;
      _buttonLabelController.text = selectedKey.label;
    }

    final effectiveColumns = _effectiveGridColumns;
    // Das Panel ist nur nach expliziter Einladung (Stift-Overlay)
    // geöffnet; Auswahl allein zeigt stattdessen die Hinweisleiste.
    final showPanel = selectedKey != null && _panelOpen;
    // Das Auswahl-Panel bekommt einen fest begrenzten Anteil der
    // Bildschirmhöhe und scrollt intern – das Raster-Canvas behält
    // den Rest und wächst/scrollt nur, wenn es höher als der
    // verfügbare Platz ist.
    final panelHeight = math.min(
      470.0,
      MediaQuery.of(context).size.height * 0.48,
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(data.device.name, overflow: TextOverflow.ellipsis),
            Text(
              'Tasten bearbeiten · Änderungen werden automatisch gespeichert',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          _buildToolbar(context, scheme, effectiveColumns, keys, selectedKey),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  RemoteLayoutEditor(
                    keys: keys,
                    gridColumns: effectiveColumns,
                    selectedKeyId: _selectedKeyId,
                    appearanceOverrides: _appearanceOverrides,
                    onSelected: _selectKey,
                    onLayoutChanged: _handleLayoutChanged,
                    onEditRequested: _handleEditRequested,
                    onFreeformLayoutChanged: _handleFreeformLayoutChanged,
                  ),
                  if (keys.isEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    Text(
                      'Noch keine Tasten. Tippe oben auf „Taste hinzufügen“ '
                      'und wähle dabei Protokoll, Pronto-HEX oder '
                      'Raw-Timings – mit Validierung und „Signal testen“. '
                      'Die neue Taste erscheint im Raster und lässt sich '
                      'von dort ziehen und in der Größe anpassen.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!showPanel)
            _buildHintBar(
              context,
              scheme,
              hasKeys: keys.isNotEmpty,
              selectedKey: selectedKey,
            )
          else
            Container(
              key: ValueKey<String>('button-panel-${selectedKey.id}'),
              height: panelHeight,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                child: _buildButtonPanel(context, scheme, selectedKey),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Werkzeugleiste über dem Raster (schlank, Material 3)
  //
  // Reihenfolge: Raster/Spalten (klappt den Spalten-Slider auf),
  // Farbe (RGB-Picker für die gewählte Taste, sonst deaktiviert),
  // D-Pad-Vorlage (nur bei 3/4 Spalten aktiv), Plus („Taste
  // hinzufügen“ – öffnet zuerst die Herkunfts-Auswahl), Häkchen
  // („Fertig“ – schließt die Seite; alles ist Autosave, eine
  // Rückmeldung braucht es nicht). Die Form-Auswahl gibt es nur im
  // Panel, nicht doppelt hier. Alle Aktionen sind flache
  // M3-`IconButton.filledTonal` mit Tooltip auf
  // `surfaceContainerLow`-Leiste (Elevation 0, Farben aus dem Scheme).
  // Die vollständigen Einstellungen (Text, Symbol, Preset-Farben,
  // Form, Signal, Löschen/Duplizieren) bleiben im Auswahl-Panel,
  // das nur das Stift-Overlay der gewählten Taste öffnet.
  // ---------------------------------------------------------------------

  Widget _buildToolbar(
    BuildContext context,
    ColorScheme scheme,
    int effectiveColumns,
    List<IrKey> keys,
    IrKey? selectedKey,
  ) {
    final dpadSupported = supportsDpadPreset(effectiveColumns);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton.filledTonal(
                tooltip: _columnsExpanded
                    ? 'Spalten-Slider schließen ($effectiveColumns Spalten)'
                    : 'Raster und Spalten ($effectiveColumns Spalten)',
                onPressed: () {
                  Haptics.tap();
                  setState(() => _columnsExpanded = !_columnsExpanded);
                },
                icon: Icon(
                  _columnsExpanded ? Icons.grid_view : Icons.grid_view_outlined,
                  size: 20,
                ),
              ),
              IconButton.filledTonal(
                tooltip: selectedKey == null
                    ? 'Farbe – erst eine Taste auswählen'
                    : 'Farbe der gewählten Taste',
                onPressed: selectedKey == null
                    ? null
                    : () => _openCustomColorPicker(selectedKey),
                icon: const Icon(Icons.palette_outlined, size: 20),
              ),
              IconButton.filledTonal(
                tooltip: dpadSupported
                    ? 'D-Pad-Vorlage (Diamant) hinzufügen'
                    : 'D-Pad-Vorlage – nur bei 3 oder 4 Spalten verfügbar',
                onPressed: dpadSupported ? () => _addDpadPreset(keys) : null,
                icon: const Icon(Icons.control_camera, size: 20),
              ),
              const Spacer(),
              IconButton.filledTonal(
                tooltip: 'Taste hinzufügen',
                // Erst die Herkunft wählen (eigenes Signal, eigene
                // Fernbedienung oder Datenbank) – kein Auto-Fokus.
                onPressed: () => unawaited(_openAddKeySourceChoice()),
                icon: const Icon(Icons.add, size: 20),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                // Alles wird laufend gespeichert (Autosave) – „Fertig“
                // schließt daher ohne Rückfrage.
                tooltip: 'Fertig – Änderungen werden automatisch gespeichert',
                onPressed: () {
                  _flushLabelDraft();
                  context.pop();
                },
                icon: const Icon(Icons.check, size: 20),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _columnsExpanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.grid_view,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Spalten: $effectiveColumns',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: effectiveColumns.toDouble(),
                          min: kMinKeyGridColumns.toDouble(),
                          max: kMaxKeyGridColumns.toDouble(),
                          divisions: kMaxKeyGridColumns - kMinKeyGridColumns,
                          label: '$effectiveColumns Spalten',
                          onChanged: (value) =>
                              _previewGridColumns(value.round()),
                          onChangeEnd: (value) => unawaited(
                            _commitGridColumns(value.round(), keys),
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            child: Text(
              'Lang drücken und ziehen: Taste frei verschieben · zwei '
              'Finger auf einer gewählten Taste: Größe ändern · Stift '
              'auf der gewählten Taste: bearbeiten. Mehr Spalten = '
              'feineres Raster.',
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Die Form-Auswahl lebt ausschließlich im Bearbeitungs-Panel
  // (siehe `_buildShapeSelector`) – kein zweiter Einstieg in der
  // Werkzeugleiste.

  /// Kompakte Leiste unter dem Raster, wenn das Panel geschlossen ist.
  Widget _buildHintBar(
    BuildContext context,
    ColorScheme scheme, {
    required bool hasKeys,
    IrKey? selectedKey,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            Icons.touch_app_outlined,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              selectedKey != null
                  ? 'Taste ausgewählt: Tippe auf das Stift-Symbol auf '
                        'der Taste, um Text, Symbol, Farbe, Form und '
                        'Signal zu bearbeiten. Tippe auf eine freie '
                        'Fläche, um die Auswahl aufzuheben.'
                  : hasKeys
                  ? 'Tippe eine Taste an, um sie auszuwählen. Tippe '
                        'dann auf das Stift-Symbol darauf, um Text, '
                        'Symbol, Farbe, Form und Signal zu bearbeiten.'
                  : 'Füge oben eine Taste hinzu, um zu beginnen.',
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Bearbeitungs-Panel für die gewählte Taste (Inhalt des Bereichs
  // unter dem Raster; Scrollen übernimmt der Aufrufer)
  // ---------------------------------------------------------------------

  Widget _buildButtonPanel(
    BuildContext context,
    ColorScheme scheme,
    IrKey key,
  ) {
    final currentIconKey = _iconOf(key);
    final currentColorValue = _colorOf(key);
    final currentShapeId = _shapeOf(key);
    final currentShowLabel = _showLabelOf(key);
    final fallback = buttonFallbackLabel(currentIconKey);
    final isCustomColor =
        currentColorValue != null &&
        !_kButtonColorPresets.any(
          (color) => color.toARGB32() == currentColorValue,
        );
    final currentIcon = IconCatalog.keyIcon(currentIconKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Ausgewählte Taste',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    IrCodeDescriber.describe(key.code),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Bearbeitungsbereich schließen',
              onPressed: () {
                Haptics.tap();
                _flushLabelDraft();
                setState(() => _panelOpen = false);
              },
              icon: const Icon(Icons.close, size: 20),
            ),
            IconButton(
              tooltip: 'Taste duplizieren',
              onPressed: () => _duplicateKey(key),
              icon: const Icon(Icons.content_copy_outlined, size: 20),
            ),
            IconButton(
              tooltip: 'Löschen',
              onPressed: () => _deleteKey(key),
              icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _buttonLabelController,
                // Kein Auto-Fokus: Die Tastatur öffnet sich weder beim
                // Öffnen des Panels noch beim Hinzufügen einer Taste.
                autofocus: false,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: 'Bezeichnung',
                  hintText: 'z. B. Ein/Aus, Lauter, OK',
                  counterText: '',
                  // Fallback-Regel: Bleibt das Feld leer, wird beim Speichern
                  // automatisch dieser Text (aus dem Symbol) übernommen.
                  helperText:
                      'Leer lassen = „$fallback“ wird als Text übernommen.',
                ),
                onChanged: (value) => _onLabelDraftChanged(value, key),
                onSubmitted: (_) => _commitLabel(key),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              // Anzeige ein-/ausblenden: Der Text bleibt gespeichert
              // (Export-Fallback), die Taste zeigt dann nur das Symbol.
              child: IconButton(
                tooltip: currentShowLabel
                    ? 'Bezeichnung ausblenden'
                    : 'Bezeichnung anzeigen',
                onPressed: () {
                  Haptics.tap();
                  final latest = _keyById(_lastKeys, key.id) ?? key;
                  unawaited(
                    _saveAppearance(
                      latest,
                      label: _draftLabelOf(latest),
                      iconKey: _iconOf(latest),
                      colorValue: _colorOf(latest),
                      buttonShape: _shapeOf(latest),
                      showLabel: !_showLabelOf(latest),
                    ),
                  );
                },
                icon: Icon(
                  Icons.text_fields_outlined,
                  size: 20,
                  color: currentShowLabel
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Größe ausschließlich per Pinch (keine Schrittbuttons mehr):
        // Zwei Finger auf der Taste auseinander-/zusammenziehen
        // ändert Breite/Höhe frei in Raster-Einheiten.
        Text(
          'Größe per Zwei-Finger-Pinch direkt auf der Taste ändern '
          '(auseinander = größer, zusammen = kleiner).',
          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        Text(
          'Form',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        _buildShapeSelector(context, scheme, key, currentShapeId),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                currentIcon ?? Icons.block,
                size: 22,
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'Symbol',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    currentIconKey == null
                        ? 'Kein Symbol'
                        : buttonFallbackLabel(currentIconKey),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            FilledButton.tonal(
              onPressed: () => _openIconPicker(key),
              child: const Text('Ändern'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Farbe',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            _colorDot(
              context,
              scheme,
              colorValue: null,
              label: 'Keine Farbe',
              selected: currentColorValue == null,
              onTap: () {
                unawaited(
                  _saveAppearance(
                    _keyById(_lastKeys, key.id) ?? key,
                    label: _draftLabelOf(key),
                    iconKey: _iconOf(key),
                    colorValue: null,
                    buttonShape: _shapeOf(key),
                  ),
                );
              },
            ),
            const SizedBox(width: 10),
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: currentColorValue == null
                    ? Colors.transparent
                    : Color(currentColorValue),
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outlineVariant),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                currentColorValue == null
                    ? 'Keine Farbe'
                    : '#${(currentColorValue & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            for (final color in _kButtonColorPresets)
              _colorDot(
                context,
                scheme,
                colorValue: color.toARGB32(),
                label: 'Farbe ${_hexLabel(color.toARGB32())}',
                selected: currentColorValue == color.toARGB32(),
                onTap: () {
                  unawaited(
                    _saveAppearance(
                      _keyById(_lastKeys, key.id) ?? key,
                      label: _draftLabelOf(key),
                      iconKey: _iconOf(key),
                      colorValue: color.toARGB32(),
                      buttonShape: _shapeOf(key),
                    ),
                  );
                },
              ),
            if (isCustomColor)
              _colorDot(
                context,
                scheme,
                colorValue: currentColorValue,
                label: 'Eigene Farbe',
                selected: true,
                onTap: () => _openCustomColorPicker(key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _openCustomColorPicker(key),
          icon: const Icon(Icons.palette_outlined, size: 18),
          label: const Text('Eigene Farbe'),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: () => _openSignalEditor(existing: key),
            icon: const Icon(Icons.sensors, size: 18),
            label: const Text('Signal bearbeiten'),
          ),
        ),
      ],
    );
  }

  /// Form-Auswahl (acht Formen aus `IrButtonShape`, vier je Zeile).
  /// Die Auswahl wird sofort per `updateKey` gespeichert; die
  /// eigentliche Zeichen-Logik der Formen liegt in
  /// `IrButtonTile` (`buttonShape`) und wird hier nur ausgewählt.
  Widget _buildShapeSelector(
    BuildContext context,
    ColorScheme scheme,
    IrKey key,
    String currentShapeId,
  ) {
    final shapes = IrButtonShape.values;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var start = 0; start < shapes.length; start += 4) ...<Widget>[
          if (start > 0) const SizedBox(height: 8),
          Row(
            children: <Widget>[
              for (var i = start; i < math.min(start + 4, shapes.length); i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == start ? 0 : 8),
                    child: _buildShapeChoice(
                      context,
                      scheme,
                      shape: shapes[i],
                      selected: shapes[i].id == currentShapeId,
                      onTap: () {
                        final latest = _keyById(_lastKeys, key.id) ?? key;
                        unawaited(
                          _saveAppearance(
                            latest,
                            label: _draftLabelOf(latest),
                            iconKey: _iconOf(latest),
                            colorValue: _colorOf(latest),
                            buttonShape: shapes[i].id,
                          ),
                        );
                      },
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildShapeChoice(
    BuildContext context,
    ColorScheme scheme, {
    required IrButtonShape shape,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: 'Form: ${shape.label}',
      child: Semantics(
        label: 'Form ${shape.label}',
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            Haptics.tap();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 56,
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  _iconForShape(shape),
                  size: 22,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 3),
                Text(
                  shape.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: selected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Symbol zur Tastenform – Material-Symbole, die der Silhouette
  /// entsprechen; die Bezeichnung steht zusätzlich als Text darunter.
  IconData _iconForShape(IrButtonShape shape) => switch (shape) {
    IrButtonShape.rounded => Icons.rounded_corner,
    IrButtonShape.rect => Icons.rectangle_outlined,
    IrButtonShape.pill => Icons.stadium_outlined,
    IrButtonShape.circle => Icons.circle_outlined,
    IrButtonShape.semi => Icons.brightness_4_outlined,
    IrButtonShape.triangle => Icons.change_history_outlined,
    IrButtonShape.triUp => Icons.change_history_outlined,
    IrButtonShape.triDown => Icons.change_history_outlined,
    IrButtonShape.triLeft => Icons.change_history_outlined,
    IrButtonShape.triRight => Icons.change_history_outlined,
    IrButtonShape.diamond => Icons.diamond_outlined,
    IrButtonShape.wedge => Icons.pentagon_outlined,
  };

  String _hexLabel(int colorValue) =>
      '#${(colorValue & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  Widget _colorDot(
    BuildContext context,
    ColorScheme scheme, {
    required int? colorValue,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            Haptics.tap();
            onTap();
          },
          borderRadius: BorderRadius.circular(999),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colorValue == null
                  ? Colors.transparent
                  : Color(colorValue),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2.5 : 1.5,
              ),
            ),
            child: colorValue == null
                ? Icon(Icons.block, size: 18, color: scheme.onSurfaceVariant)
                : (selected
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: Color(colorValue).computeLuminance() > 0.55
                              ? Colors.black
                              : Colors.white,
                        )
                      : null),
          ),
        ),
      ),
    );
  }
}
