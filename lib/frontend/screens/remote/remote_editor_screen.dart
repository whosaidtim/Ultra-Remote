import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/ir/ir_code_describer.dart';
import '../../../backend/models/gradient_spec.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/popup_code.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/add_key_source.dart';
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
import '../../widgets/gradient_picker.dart';
import '../../widgets/ir_button_tile.dart';
import '../../widgets/popup_editor_sheet.dart';
import '../../widgets/remote_layout_editor.dart';

/// Momentaufnahme des Editor-Zustands für Rückgängig/Wiederholen:
/// Spaltenzahl und Kachel-Abstand der Fernbedienung plus alle Tasten
/// zum Zeitpunkt vor einer Änderung. Beim Anwenden werden Tasten
/// über das Backend exakt auf diesen Stand gebracht (siehe
/// `_applyHistorySnapshot`).
class _HistorySnapshot {
  final int gridColumns;

  /// Zuletzt gespeicherter Kachel-Abstand in dp (0–24).
  final double keySpacing;
  final List<IrKey> keys;

  /// Popup-Tasten der Fernbedienung zum Zeitpunkt des Snapshots
  /// (Verschieben ins Popup / zurück wird damit undo-fähig).
  final List<PopupEntry> popupEntries;

  const _HistorySnapshot({
    required this.gridColumns,
    required this.keySpacing,
    required this.keys,
    required this.popupEntries,
  });
}

/// Farb-Presets für die Tastenfarbe (zusätzlich zum freien
/// Farb-Picker mit Farbfeld): Material-Farben von Rot bis
/// Schwarz/Weiß. Die ersten neun Einträge sind die ursprüngliche
/// Auswahl (bestehende Tastenfarben bleiben Presets).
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
  Color(0xFFE91E63),
  Color(0xFF9C27B0),
  Color(0xFF673AB7),
  Color(0xFF3F51B5),
  Color(0xFF03A9F4),
  Color(0xFF00BCD4),
  Color(0xFF8BC34A),
  Color(0xFFCDDC39),
  Color(0xFFFFEB3B),
  Color(0xFFFFC107),
  Color(0xFFFF9800),
  Color(0xFF795548),
  Color(0xFF9E9E9E),
  Color(0xFF607D8B),
  Color(0xFF000000),
  Color(0xFFFFFFFF),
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
/// aufklappbarem Slider 2–12, Rückgängig/Wiederholen, „Taste
/// hinzufügen“, Fertig-Häkchen – Form und Farbe werden nur im Panel
/// gewählt, nicht doppelt in der Leiste), das große
/// Raster-Canvas mit feinem zweistufigem Hilfsraster in einem
/// eigenen Scrollbereich in der Mitte (scrollbar nur, wenn das
/// Raster höher als der Bildschirm ist; Ziehen auf Tasten löst
/// über den Long-Press-Drag aus und scrollt nicht versehentlich)
/// und darüber – nur nach ausdrücklichem Tippen auf das Stift-
/// Overlay der gewählten Taste – das Bearbeitungs-Sheet als
/// Vollbild-Overlay mit Griffleiste (nach unten wegwischbar),
/// dessen Inhalt intern scrollt. Tippen auf eine Taste wählt
/// sie nur aus und öffnet das Sheet nicht.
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

  /// Zuletzt gespeicherter Kachel-Abstand in dp (0–24, wird beim
  /// Slider-Loslassen per `setRemoteKeySpacing` persistiert).
  double _keySpacing = 10;

  /// Vorschau-Abstand während des Abstand-Slider-Ziehens (noch nicht
  /// gespeichert, Anzeige in ganzen dp).
  double? _keySpacingPreview;

  /// Ob der Spalten-Slider in der Werkzeugleiste ausgeklappt ist
  /// (Standard: eingeklappt, damit die Leiste schlank bleibt).
  bool _columnsExpanded = false;

  /// Anzeige- wirksame Spaltenzahl (Vorschau, solange gezogen wird).
  int get _effectiveGridColumns =>
      clampKeyGridColumns(_gridColumnsPreview ?? _gridColumns);

  /// Anzeige-wirksamer Kachel-Abstand in dp (Vorschau schlägt den
  /// gespeicherten Wert, Bereich 0–24).
  double get _effectiveKeySpacing =>
      (_keySpacingPreview ?? _keySpacing).clamp(0.0, 24.0).toDouble();

  String? _selectedKeyId;

  /// Ob das Bearbeitungs-Sheet (Vollbild unten, siehe
  /// [_buildButtonSheetOverlay]) geöffnet ist. Öffnen tut es
  /// ausschließlich das Stift-Overlay der gewählten Taste
  /// ([_handleEditRequested]) – Tippen/Ziehen/Pinch wählen nur aus.
  /// Invariante: `true` nur mit nicht-null [_selectedKeyId].
  bool _panelOpen = false;

  /// Aktueller Versatz des Bearbeitungs-Sheets nach unten (in dp):
  /// beim Öffnen von der vollen Bildschirmhöhe auf 0 animiert
  /// (Einrutschen), beim Wischen an der Griffleiste direkt vom
  /// Finger geführt, beim Loslassen entweder zurück auf 0
  /// animiert oder (bei ausreichendem Versatz/Schwung) mitsamt
  /// [_panelOpen] geschlossen.
  double _sheetDragOffset = 0;

  /// Ob die Griffleiste gerade mit dem Finger gezogen wird
  /// (steuert die AnimatedContainer-Dauer: direkt vs. animiert).
  bool _sheetDragging = false;

  /// Tasten-ID, für die [_buttonLabelController] gerade befüllt ist.
  String? _panelKeyId;

  /// Zuletzt per Provider gelieferte Tasten (für verzögertes Speichern).
  List<IrKey> _lastKeys = const <IrKey>[];

  /// Live-Vorschau des Bearbeitungs-Panels (Text/Symbol/Farbe/Form), bis
  /// die gespeicherten Tasten die Werte erreicht haben.
  final Map<String, KeyAppearanceOverride> _appearanceOverrides =
      <String, KeyAppearanceOverride>{};
  Timer? _labelSaveTimer;

  /// Rückgängig-/Wiederholen-Stapel (Snapshot-basiert, je max. 50
  /// Einträge). Vor jeder mutierenden Editor-Aktion landet der
  /// vorherige Zustand per [_captureHistory] auf [_undoStack]
  /// (Wiederholen-Stapel wird dabei geleert).
  final List<_HistorySnapshot> _undoStack = <_HistorySnapshot>[];
  final List<_HistorySnapshot> _redoStack = <_HistorySnapshot>[];

  /// `true`, während ein Snapshot angewendet wird – sperrt Undo/Redo
  /// gegen Doppelklicks und hält die Leisten-Buttons solange
  /// deaktiviert.
  bool _historyApplying = false;

  @override
  void dispose() {
    _labelSaveTimer?.cancel();
    _buttonLabelController.dispose();
    super.dispose();
  }

  void _initializeFrom(RemoteDevice device) {
    _initialized = true;
    _gridColumns = clampKeyGridColumns(device.gridColumns);
    _keySpacing = device.keySpacing.clamp(0.0, 24.0).toDouble();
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
    if (changes.isEmpty) return;
    _captureHistory();
    Haptics.press();
    unawaited(_saveLayoutChanges(changes));
  }

  /// Speichert Freiform-Rechtecke (freies Ziehen/Pinch am Gestenende)
  /// per `updateKeyFreeformLayout` – Werte in Raster-Einheiten, vom
  /// Editor bereits auf ganze Punkte (Viertelraster) eingerastet.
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
    _captureHistory();
    Haptics.press();
    unawaited(_saveFreeformLayoutChanges(changes));
  }

  // ---------------------------------------------------------------------
  // Rückgängig/Wiederholen (Snapshot-basiert, Autosave bleibt)
  // ---------------------------------------------------------------------

  static const int _maxHistoryEntries = 50;

  /// Aktueller Zustand als Snapshot. Mit [includeAppearanceDraft]
  /// werden die noch nicht gespeicherten Panel-Entwürfe (Text,
  /// Symbol, Farbe, Form, Sichtbarkeit) in die Snapshot-Tasten
  /// eingerechnet – so bleibt ein gerade getippter, noch nicht
  /// gespeicherter Text beim „Rückgängig“ als Wiederholen-Ziel
  /// erhalten (siehe [_undoHistory]).
  _HistorySnapshot _currentSnapshot({bool includeAppearanceDraft = false}) {
    final keys = <IrKey>[
      for (final key in _lastKeys)
        if (includeAppearanceDraft && _appearanceOverrides.containsKey(key.id))
          key.copyWith(
            label: _appearanceOverrides[key.id]!.label,
            iconKey: _appearanceOverrides[key.id]!.iconKey,
            clearIcon: _appearanceOverrides[key.id]!.iconKey == null,
            colorValue: _appearanceOverrides[key.id]!.colorValue,
            clearColor: _appearanceOverrides[key.id]!.colorValue == null,
            buttonShape: _shapeOf(key),
            showLabel: _showLabelOf(key),
          )
        else
          key,
    ];
    return _HistorySnapshot(
      gridColumns: _gridColumns,
      keySpacing: _keySpacing,
      keys: keys,
      popupEntries:
          ref
              .read(remoteWithKeysProvider(widget.remoteId))
              .value
              ?.device
              .popupEntries ??
          const <PopupEntry>[],
    );
  }

  void _trimHistoryStack(List<_HistorySnapshot> stack) {
    while (stack.length > _maxHistoryEntries) {
      stack.removeAt(0);
    }
  }

  /// Legt den aktuellen Zustand vor einer mutierenden Änderung auf
  /// den Rückgängig-Stapel und leert den Wiederholen-Stapel. Wird an
  /// allen Mutations-Einstiegen vor der Repository-Änderung gerufen:
  /// Layout-Commit aus dem Canvas (Drop/Pinch-Ende), Größen-Stepper,
  /// Spaltenwechsel, Panel-Änderungen (Text/Symbol/Farbe/Form/
  /// Sichtbarkeit über [_saveAppearance]), Hinzufügen, Duplizieren
  /// und Löschen.
  void _captureHistory() {
    if (_historyApplying) return;
    _undoStack.add(_currentSnapshot());
    _trimHistoryStack(_undoStack);
    _redoStack.clear();
    if (mounted) setState(() {});
  }

  /// Rückgängig: erst einen noch ausstehenden Textentwurf speichern
  /// (das legt dessen Vorzustand auf den Stapel), dann den aktuellen
  /// Stand (Entwurf eingerechnet) auf den Wiederholen-Stapel, den
  /// obersten Snapshot abheben und anwenden.
  Future<void> _undoHistory() async {
    if (_historyApplying || _undoStack.isEmpty) return;
    Haptics.tap();
    final redoSnapshot = _currentSnapshot(includeAppearanceDraft: true);
    _flushLabelDraft();
    if (_undoStack.isEmpty) return;
    final target = _undoStack.removeLast();
    _redoStack.add(redoSnapshot);
    _trimHistoryStack(_redoStack);
    _historyApplying = true;
    try {
      await _applyHistorySnapshot(target);
    } finally {
      _historyApplying = false;
      if (mounted) setState(() {});
    }
  }

  /// Wiederholen: obersten Wiederholen-Snapshot abheben, aktuellen
  /// Stand auf den Rückgängig-Stapel legen und den Snapshot anwenden.
  /// Ein noch nicht gespeicherter Textentwurf wird verworfen (Timer
  /// gestoppt, Vorschauen werden beim Anwenden geleert).
  Future<void> _redoHistory() async {
    if (_historyApplying || _redoStack.isEmpty) return;
    Haptics.tap();
    _labelSaveTimer?.cancel();
    final target = _redoStack.removeLast();
    _undoStack.add(_currentSnapshot());
    _trimHistoryStack(_undoStack);
    _historyApplying = true;
    try {
      await _applyHistorySnapshot(target);
    } finally {
      _historyApplying = false;
      if (mounted) setState(() {});
    }
  }

  /// Bringt den Backend-Stand exakt auf [snapshot]: Tasten, die es im
  /// aktuellen Stand gibt, im Snapshot aber nicht, werden gelöscht;
  /// fehlende Snapshot-Tasten werden per `addKey` neu angelegt und
  /// danach per `updateKey` mit allen Snapshot-Feldern (Position,
  /// Freiform, Form, Farbe, Sichtbarkeit, Signal) hergestellt; übrige
  /// Tasten werden per `updateKey(snapshotKey)` vollständig
  /// überschrieben; abweichende Spaltenzahl per
  /// `setRemoteGridColumns`, abweichender Kachel-Abstand per
  /// `setRemoteKeySpacing`. Die Anzeige folgt danach über die
  /// bestehenden Provider/Streams. Die Auswahl bleibt nur erhalten,
  /// wenn ihre ID noch existiert (sonst wird sie samt Panel
  /// geschlossen); ein offener Textentwurf wird auf den
  /// wiederhergestellten Text zurückgesetzt.
  Future<void> _applyHistorySnapshot(_HistorySnapshot snapshot) async {
    final repository = ref.read(remoteRepositoryProvider);
    final currentById = <String, IrKey>{
      for (final key in _lastKeys) key.id: key,
    };
    final snapshotById = <String, IrKey>{
      for (final key in snapshot.keys) key.id: key,
    };
    _labelSaveTimer?.cancel();
    setState(() {
      _gridColumnsPreview = null;
      _keySpacingPreview = null;
      _appearanceOverrides.clear();
      final selectedId = _selectedKeyId;
      if (selectedId != null && !snapshotById.containsKey(selectedId)) {
        _selectedKeyId = null;
        _panelKeyId = null;
        _panelOpen = false;
      } else if (selectedId != null) {
        _buttonLabelController.text = snapshotById[selectedId]!.label;
      }
    });
    try {
      // (a) Überzählige Tasten löschen.
      for (final key in currentById.values) {
        if (!snapshotById.containsKey(key.id)) {
          await repository.deleteKey(key.id);
        }
      }
      // (b) Fehlende Tasten neu anlegen und exakt herstellen.
      for (final snapKey in snapshot.keys) {
        if (currentById.containsKey(snapKey.id)) continue;
        final added = await repository.addKey(
          remoteId: widget.remoteId,
          label: snapKey.label,
          iconKey: snapKey.iconKey,
          code: snapKey.code,
          gridRow: snapKey.gridRow,
          gridColumn: snapKey.gridColumn,
          colSpan: snapKey.colSpan,
          rowSpan: snapKey.rowSpan,
          colorValue: snapKey.colorValue,
          buttonShape: snapKey.buttonShape,
          showLabel: snapKey.showLabel,
        );
        await repository.updateKey(
          added.copyWith(
            label: snapKey.label,
            iconKey: snapKey.iconKey,
            clearIcon: snapKey.iconKey == null,
            position: snapKey.position,
            gridRow: snapKey.gridRow,
            gridColumn: snapKey.gridColumn,
            colSpan: snapKey.colSpan,
            rowSpan: snapKey.rowSpan,
            colorValue: snapKey.colorValue,
            clearColor: snapKey.colorValue == null,
            buttonShape: snapKey.buttonShape,
            freeX: snapKey.freeX,
            freeY: snapKey.freeY,
            freeW: snapKey.freeW,
            freeH: snapKey.freeH,
            showLabel: snapKey.showLabel,
            code: snapKey.code,
          ),
        );
      }
      // (c) Vorhandene Tasten vollständig überschreiben.
      for (final snapKey in snapshot.keys) {
        if (!currentById.containsKey(snapKey.id)) continue;
        await repository.updateKey(snapKey);
      }
      // (d) Abweichende Spaltenzahl übernehmen.
      if (snapshot.gridColumns != _gridColumns) {
        setState(() => _gridColumns = snapshot.gridColumns);
        await repository.setRemoteGridColumns(
          widget.remoteId,
          snapshot.gridColumns,
        );
      }
      // (e) Abweichenden Kachel-Abstand übernehmen.
      if (snapshot.keySpacing != _keySpacing) {
        setState(() => _keySpacing = snapshot.keySpacing);
        await repository.setRemoteKeySpacing(
          widget.remoteId,
          snapshot.keySpacing,
        );
      }
      // (f) Abweichende Popup-Tasten übernehmen.
      final currentPopup =
          ref
              .read(remoteWithKeysProvider(widget.remoteId))
              .value
              ?.device
              .popupEntries ??
          const <PopupEntry>[];
      var popupDiffers = currentPopup.length != snapshot.popupEntries.length;
      if (!popupDiffers) {
        for (var i = 0; i < currentPopup.length; i++) {
          if (currentPopup[i] != snapshot.popupEntries[i]) {
            popupDiffers = true;
            break;
          }
        }
      }
      if (popupDiffers) {
        await repository.setPopupEntries(
          widget.remoteId,
          snapshot.popupEntries,
        );
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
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
    _captureHistory();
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

  /// Abstand-Vorschau: zeigt den neuen Kachel-Abstand (ganze dp,
  /// 0–24) sofort im Raster, speichert aber erst beim Loslassen
  /// ([_commitKeySpacing]) – exakt wie bei den Spalten.
  void _previewKeySpacing(double spacing) {
    final clamped = spacing.round().clamp(0, 24).toDouble();
    if (clamped == _effectiveKeySpacing) return;
    setState(() => _keySpacingPreview = clamped);
  }

  /// Ändert den Kachel-Abstand jetzt fest (0–24 dp, ganze Schritte)
  /// und speichert ihn per `setRemoteKeySpacing`. Vorher landet der
  /// alte Stand als Rückgängig-Punkt auf dem Stapel (wie beim
  /// Spaltenwechsel).
  Future<void> _commitKeySpacing(double spacing) async {
    final clamped = spacing.round().clamp(0, 24).toDouble();
    setState(() => _keySpacingPreview = null);
    if (clamped == _keySpacing) return;
    _captureHistory();
    Haptics.press();
    setState(() => _keySpacing = clamped);
    try {
      await ref
          .read(remoteRepositoryProvider)
          .setRemoteKeySpacing(widget.remoteId, clamped);
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  /// Größen-Stepper im Auswahl-Panel: [widthDelta]/[heightDelta] sind
  /// ±0,25 Raster-Einheiten (1 Punkt = Viertelraster). Die neue Größe
  /// zählt ab der aktuellen effektiven Größe; eine Raster-Taste wird
  /// dabei in Freiform umgewandelt (freeX/freeY/freeW/freeH aus
  /// effectiveX/Y/W/H, Breite auf die Spaltenzahl geklemmt, damit die
  /// Taste im Raster bleibt). Gespeichert wird sofort per
  /// `updateKeyFreeformLayout` (auf ganze Punkte (Viertelraster) eingerastet).
  Future<void> _changeKeySize(
    IrKey key, {
    double widthDelta = 0,
    double heightDelta = 0,
  }) async {
    final latest = _keyById(_lastKeys, key.id) ?? key;
    final columns = _effectiveGridColumns;
    // Basis zuerst auf ganze Punkte einrasten (Altwerte wie 3,9
    // Punkte aus früherem Pinch werden damit exakt), dann ±1 Punkt.
    double snapToPoint(double value) => (value * 4).round() / 4;
    final baseWidth = snapToPoint(latest.effectiveW);
    final baseHeight = snapToPoint(latest.effectiveH);
    final newWidth = (baseWidth + widthDelta)
        .clamp(0.25, columns.toDouble())
        .toDouble();
    final newHeight = (baseHeight + heightDelta).clamp(0.25, 3.0).toDouble();
    if (newWidth == latest.effectiveW && newHeight == latest.effectiveH) {
      return;
    }
    final newX = latest.effectiveX
        .clamp(0.0, math.max(0.0, columns - newWidth))
        .toDouble();
    final newY = math.max(0.0, latest.effectiveY);
    final rect = roundKeyFreeformRect(
      KeyFreeformRect(
        freeX: newX,
        freeY: newY,
        freeW: newWidth,
        freeH: newHeight,
      ),
    );
    _captureHistory();
    Haptics.press();
    try {
      await ref
          .read(remoteRepositoryProvider)
          .updateKeyFreeformLayout(
            latest.id,
            freeX: rect.freeX,
            freeY: rect.freeY,
            freeW: rect.freeW,
            freeH: rect.freeH,
          );
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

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
    setState(() {
      _panelOpen = true;
      // Das Sheet rutscht von unten ein: Startversatz = volle
      // Bildschirmhöhe. Erst nach dem Einfügen des Overlays (Post-
      // Frame) auf 0 zurücksetzen, damit der AnimatedContainer im
      // Overlay die Fahrt als Animation mitmacht.
      _sheetDragOffset = MediaQuery.sizeOf(context).height;
      _sheetDragging = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_panelOpen) return;
      setState(() => _sheetDragOffset = 0);
    });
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
    // Rückgängig-Punkt nur bei echter Änderung (z. B. erneutes Antippen
    // der schon aktiven Farbe erzeugt keinen leeren Undo-Schritt) –
    // der Snapshot hält den Stand vor dieser Speicherung fest.
    final captureBase = _keyById(_lastKeys, key.id) ?? key;
    final appearanceChanged =
        effectiveLabel != captureBase.label ||
        iconKey != captureBase.iconKey ||
        colorValue != captureBase.colorValue ||
        shape != IrButtonShape.normalize(captureBase.buttonShape) ||
        effectiveShowLabel != captureBase.showLabel;
    if (appearanceChanged) _captureHistory();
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
  /// der Werkzeugleiste) über den geteilten Flow
  /// (`showAddKeySourceFlow` in `dialogs/add_key_source.dart`):
  /// „Eigenes Signal eingeben“ über [_openSignalEditor], eine
  /// übernommene Taste über [_addKeyFromPickedSource]. Kein
  /// Textfeld wird hier (oder im Panel) automatisch fokussiert.
  Future<void> _openAddKeySourceChoice() async {
    await showAddKeySourceFlow(
      context,
      ref,
      remoteId: widget.remoteId,
      openManual: _openSignalEditor,
      onPicked: _addKeyFromPickedSource,
    );
  }

  /// Übernimmt eine per Auswahl-Dialog gewählte Taste (eigene
  /// Fernbedienung oder Datenbank) als neue Taste dieser
  /// Fernbedienung: `addKey` vergibt die freie Zelle am unteren
  /// Rand, danach ist die neue Taste selektiert (Panel bleibt
  /// geschlossen, kein Auto-Fokus) und im Canvas sichtbar.
  Future<void> _addKeyFromPickedSource(PickedButtonSource picked) async {
    _captureHistory();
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

  /// Löscht eine komplett leere Raster-Zeile: Alle Tasten mit
  /// Beginn unterhalb der Zeile rutschen um eine Zeile nach
  /// oben (ganzzahlig oder Freiform); eine die Zeile
  /// überspannende Taste (sollte bei leerer Zeile nicht
  /// vorkommen) schrumpft defensiv um eine Zeile.
  Future<void> _deleteEmptyRow(int row) async {
    final affected = <IrKey>[];
    for (final key in _lastKeys) {
      final y = key.effectiveY;
      final h = key.effectiveH;
      if (y >= row + 1) {
        affected.add(
          key.hasFreeformLayout
              ? key.copyWith(freeY: key.freeY! - 1)
              : key.copyWith(gridRow: key.gridRow - 1),
        );
      } else if (y < row && y + h > row) {
        affected.add(
          key.hasFreeformLayout
              ? key.copyWith(freeH: math.max(0.25, key.freeH! - 1))
              : key.copyWith(rowSpan: math.max(1, key.rowSpan - 1)),
        );
      }
    }
    if (affected.isEmpty) return;
    Haptics.tap();
    _captureHistory();
    final repository = ref.read(remoteRepositoryProvider);
    for (final updated in affected) {
      await repository.updateKey(updated);
    }
    if (!mounted) return;
    showAppSnackBar(context, 'Leere Zeile gelöscht.');
  }

  /// Verschiebt die gewählte Taste ins Popup der Fernbedienung:
  /// Die Taste wird als Popup-Eintrag übernommen (Bezeichnung,
  /// Symbol, Farbe, Form, Signal) und aus dem Raster gelöscht.
  Future<void> _moveKeyToPopup(IrKey key) async {
    final latest = _keyById(_lastKeys, key.id) ?? key;
    if (isPopupCode(latest.code)) {
      showAppSnackBar(
        context,
        'Diese Taste ist bereits ein Popup.',
        error: true,
      );
      return;
    }
    Haptics.tap();
    _captureHistory();
    final repository = ref.read(remoteRepositoryProvider);
    final device = ref
        .read(remoteWithKeysProvider(widget.remoteId))
        .value
        ?.device;
    final entry = PopupEntry(
      label: _draftLabelOf(latest),
      iconKey: _iconOf(latest),
      colorValue: _colorOf(latest),
      buttonShape: _shapeOf(latest),
      code: latest.code,
    );
    await repository.setPopupEntries(widget.remoteId, <PopupEntry>[
      ...?device?.popupEntries,
      entry,
    ]);
    await repository.deleteKey(latest.id);
    if (!mounted) return;
    setState(() {
      _appearanceOverrides.remove(latest.id);
      if (_selectedKeyId == latest.id) {
        _selectedKeyId = null;
        _panelKeyId = null;
        _panelOpen = false;
        _sheetDragOffset = 0;
      }
    });
    showAppSnackBar(context, '„${entry.label}“ ins Popup verschoben.');
  }

  /// Öffnet das Popup-Editor-Sheet für die Popup-Tasten dieser
  /// Fernbedienung (gleiche Optik wie das normale Editor-Sheet).
  /// Änderungen werden sofort gespeichert; „Aus Popup entfernen“
  /// legt eine Taste zurück ins normale Raster.
  Future<void> _showPopupSheet() async {
    final device = ref
        .read(remoteWithKeysProvider(widget.remoteId))
        .value
        ?.device;
    if (device == null) return;
    final repository = ref.read(remoteRepositoryProvider);
    var historyCaptured = false;
    void captureOnce() {
      if (historyCaptured || _historyApplying) return;
      historyCaptured = true;
      _captureHistory();
    }

    await showPopupEditorSheet(
      context,
      initialEntries: device.popupEntries,
      onEntriesChanged: (entries) {
        captureOnce();
        unawaited(repository.setPopupEntries(widget.remoteId, entries));
      },
      onMoveToGrid: (entry) async {
        final code = entry.code;
        if (code == null) return;
        captureOnce();
        final added = await repository.addKey(
          remoteId: widget.remoteId,
          label: entry.label.trim().isEmpty ? 'Taste' : entry.label,
          iconKey: entry.iconKey,
          code: code,
          colorValue: entry.colorValue,
          buttonShape: entry.buttonShape,
        );
        if (!mounted) return;
        showAppSnackBar(context, '„${added.label}“ aus dem Popup entfernt.');
      },
    );
  }

  /// Schaltet die Bezeichnungssichtbarkeit der gewählten Taste
  /// um (Text bleibt gespeichert, die Taste zeigt dann nur das
  /// Symbol). Der Knopf im Panel zeigt den Zustand über
  /// Hintergrund bzw. durchgestrichene T's.
  Future<void> _toggleShowLabel(IrKey key) async {
    Haptics.tap();
    final latest = _keyById(_lastKeys, key.id) ?? key;
    await _saveAppearance(
      latest,
      label: _draftLabelOf(latest),
      iconKey: _iconOf(latest),
      colorValue: _colorOf(latest),
      buttonShape: _shapeOf(latest),
      showLabel: !_showLabelOf(latest),
    );
  }

  /// Öffnet den Farbverlauf-Picker für die gewählte Taste und
  /// schreibt die Auswahl in die Code-Parameter (Füllung oder
  /// Ring, 2–4 eigene Farben). Der Picker liefert null bei
  /// Abbruch und `GradientSpec.empty()` zum Entfernen.
  Future<void> _openGradientPicker(IrKey key) async {
    final latest = _keyById(_lastKeys, key.id) ?? key;
    final picked = await showGradientPickerDialog(
      context,
      initial: gradientSpecOf(latest.code),
    );
    if (picked == null || !mounted) return;
    Haptics.tap();
    _captureHistory();
    final repository = ref.read(remoteRepositoryProvider);
    await repository.updateKey(
      latest.copyWith(
        code: withGradient(latest.code, picked),
        colorValue: _colorOf(latest),
        clearColor: _colorOf(latest) == null,
        buttonShape: _shapeOf(latest),
        showLabel: _showLabelOf(latest),
      ),
    );
    if (!mounted) return;
    showAppSnackBar(
      context,
      picked.isEmpty ? 'Farbverlauf entfernt.' : 'Farbverlauf gespeichert.',
    );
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
        _captureHistory();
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
        _captureHistory();
        final latest = _keyById(_lastKeys, existing.id) ?? existing;
        await repository.updateKey(
          latest.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            // Farbverlauf des bisherigen Signals erhalten (der
            // Formular-Code kennt ihn nicht).
            code: withGradient(result.code, gradientSpecOf(latest.code)),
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
    _captureHistory();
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

  Future<void> _deleteKey(IrKey key) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Taste löschen?',
      message:
          'Die Taste „${key.label}“ wird aus dieser Fernbedienung entfernt.',
    );
    if (!confirmed || !mounted) return;
    _captureHistory();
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
    final effectiveSpacing = _effectiveKeySpacing;
    // Das Panel ist nur nach expliziter Einladung (Stift-Overlay)
    // geöffnet; Auswahl allein zeigt stattdessen die Hinweisleiste.
    final showPanel = selectedKey != null && _panelOpen;
    // Das Bearbeitungs-Sheet ist ein Vollbild-Overlay über dem
    // Body (siehe [_buildButtonSheetOverlay]): Das Raster-Canvas
    // behält immer die volle Höhe, das Sheet deckt es beim
    // Öffnen komplett ab und lässt sich an der Griffleiste nach
    // unten wegwischen. Die Hinweisleiste bleibt wie bisher
    // unter dem Raster (liegt hinter dem Sheet, wenn es offen
    // ist).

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
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Column(
            children: <Widget>[
              _buildToolbar(context, scheme, effectiveColumns, keys),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      RemoteLayoutEditor(
                        keys: keys,
                        gridColumns: effectiveColumns,
                        keySpacing: effectiveSpacing,
                        selectedKeyId: _selectedKeyId,
                        appearanceOverrides: _appearanceOverrides,
                        onSelected: _selectKey,
                        onLayoutChanged: _handleLayoutChanged,
                        onEditRequested: _handleEditRequested,
                        onFreeformLayoutChanged: _handleFreeformLayoutChanged,
                        onDeleteEmptyRow: _deleteEmptyRow,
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
              if (data.device.popupEntries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () => unawaited(_showPopupSheet()),
                      icon: const Icon(Icons.dialpad_outlined, size: 18),
                      label: Text(
                        'Popup bearbeiten (${data.device.popupEntries.length})',
                      ),
                    ),
                  ),
                ),
              _buildHintBar(
                context,
                scheme,
                hasKeys: keys.isNotEmpty,
                selectedKey: selectedKey,
              ),
            ],
          ),
          if (showPanel) _buildButtonSheetOverlay(context, scheme, selectedKey),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Werkzeugleiste über dem Raster (schlank, Material 3)
  //
  // Reihenfolge: Raster/Spalten (klappt den Spalten-Slider auf),
  // Rückgängig und Wiederholen (Snapshot-basiert, deaktiviert bei
  // leerem Stapel; die Farbe bleibt im Panel, ein D-Pad wird manuell
  // zusammengesetzt), Plus („Taste hinzufügen“ – öffnet zuerst die
  // Herkunfts-Auswahl), Häkchen („Fertig“ – schließt die Seite;
  // alles ist Autosave, eine Rückmeldung braucht es nicht). Die
  // Form-Auswahl gibt es nur im Panel, nicht doppelt hier. Alle
  // Aktionen sind flache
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
  ) {
    final canUndo = !_historyApplying && _undoStack.isNotEmpty;
    final canRedo = !_historyApplying && _redoStack.isNotEmpty;
    final effectiveSpacing = _effectiveKeySpacing;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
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
                tooltip: 'Rückgängig',
                onPressed: canUndo ? () => unawaited(_undoHistory()) : null,
                icon: const Icon(Icons.undo, size: 20),
              ),
              IconButton.filledTonal(
                tooltip: 'Wiederholen',
                onPressed: canRedo ? () => unawaited(_redoHistory()) : null,
                icon: const Icon(Icons.redo, size: 20),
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
                        const SizedBox(height: 4),
                        Row(
                          children: <Widget>[
                            Icon(
                              Icons.space_bar,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Abstand: ${effectiveSpacing.round()} dp',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: effectiveSpacing,
                          min: 0,
                          max: 24,
                          divisions: 24,
                          label: '${effectiveSpacing.round()} dp',
                          onChanged: _previewKeySpacing,
                          onChangeEnd: (value) =>
                              unawaited(_commitKeySpacing(value)),
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          // Kein Hinweistext in der Leiste: Die kurze Bedien-Hilfe
          // steht nur unten (_buildHintBar), wenn das Panel nicht
          // per Stift geöffnet ist – keine Dopplung.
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
                  ? 'Stift: bearbeiten · 2 Finger im Raster: Größe '
                        'ändern · freie Fläche: Auswahl aufheben'
                  : hasKeys
                  ? 'Taste antippen, dann Stift: bearbeiten'
                  : 'Tippe oben auf +, um eine Taste hinzuzufügen.',
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Bearbeitungs-Sheet (Vollbild) für die gewählte Taste
  // ---------------------------------------------------------------------

  /// Vollbild-Sheet der gewählten Taste: Deckt den Body-Bereich
  /// (unter der AppBar) ab, oben mit Griffleiste. Nach unten
  /// wischen (an der Griffleiste), Tippen auf den abgedunkelten
  /// Hintergrund oder der X-Knopf im Panel schließen es wieder;
  /// die Auswahl bleibt dabei bestehen (Stift-Overlay wird
  /// wieder sichtbar). Der Inhalt ist das bisherige Panel
  /// ([_buildButtonPanel]) in einem eigenen Scrollbereich.
  Widget _buildButtonSheetOverlay(
    BuildContext context,
    ColorScheme scheme,
    IrKey key,
  ) {
    // Hintergrund-Abdunklung folgt dem Wisch-Versatz: Beim
    // Einrutschen (Versatz = volle Höhe) noch unsichtbar,
    // ruhend 50 %, beim Wegwischen wieder abnehmend.
    final dimAlpha = (0.5 * (1 - _sheetDragOffset / 300))
        .clamp(0.0, 0.5)
        .toDouble();
    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            onTap: () {
              Haptics.tap();
              _flushLabelDraft();
              setState(() => _panelOpen = false);
            },
            child: Container(color: Colors.black.withValues(alpha: dimAlpha)),
          ),
          AnimatedContainer(
            duration: _sheetDragging
                ? Duration.zero
                : const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(top: _sheetDragOffset),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Column(
                children: <Widget>[
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) =>
                        setState(() => _sheetDragging = true),
                    onVerticalDragUpdate: (details) => setState(() {
                      _sheetDragOffset = math.max(
                        0.0,
                        _sheetDragOffset + (details.primaryDelta ?? 0),
                      );
                    }),
                    onVerticalDragEnd: (details) {
                      final shouldClose =
                          _sheetDragOffset > 120 ||
                          (details.primaryVelocity ?? 0) > 700;
                      if (shouldClose) _flushLabelDraft();
                      setState(() {
                        _sheetDragging = false;
                        _sheetDragOffset = 0;
                        if (shouldClose) _panelOpen = false;
                      });
                    },
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      child: Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      child: _buildButtonPanel(context, scheme, key),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Bearbeitungs-Panel für die gewählte Taste (Inhalt des
  // Vollbild-Sheets; Scrollen übernimmt das Sheet)
  // ---------------------------------------------------------------------

  /// Abschnitts-Kopf im Bearbeitungs-Sheet: kleines Icon in
  /// Primärfarbe + fette Bezeichnung – gliedert das Panel in
  /// klar unterscheidbare Bereiche (Bezeichnung, Größe, Form,
  /// Symbol, Farbe).
  Widget _panelSectionHeader(ColorScheme scheme, IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  /// Abgesetzte Karten-Fläche für einen Panel-Abschnitt
  /// (Größe, Symbol): eigene Hintergrundfarbe + feine Kontur,
  /// damit die Bereiche sich vom Sheet-Hintergrund abheben.
  Widget _panelSectionCard(ColorScheme scheme, Widget child) {
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: const EdgeInsets.all(14),
      child: child,
    );
  }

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
    // Größen-Stepper: 1 Punkt = Viertelraster (0,25 Einheiten), die
    // Anzeige sind Punkte der effektiven Größe (×4, gerundet).
    final widthPoints = (key.effectiveW * 4).round();
    final heightPoints = (key.effectiveH * 4).round();
    final maxWidthPoints = _effectiveGridColumns * 4;
    const maxHeightPoints = 12;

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
                    style: Theme.of(context).textTheme.titleLarge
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
            // Kein X mehr: Das Sheet schließt über die Griffleiste
            // (nach unten wischen) oder durch Tippen auf den
            // abgedunkelten Hintergrund.
            IconButton.filledTonal(
              tooltip: 'Taste duplizieren',
              onPressed: () => _duplicateKey(key),
              icon: const Icon(Icons.content_copy_outlined, size: 20),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Löschen',
              onPressed: () => _deleteKey(key),
              icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _panelSectionHeader(scheme, Icons.text_fields_outlined, 'Bezeichnung'),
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
              // Zustand klar sichtbar: an = gefüllter Hintergrund,
              // aus = transparent mit durchgestrichenen T's.
              child: currentShowLabel
                  ? IconButton.filledTonal(
                      tooltip: 'Bezeichnung ausblenden',
                      onPressed: () => unawaited(_toggleShowLabel(key)),
                      icon: Icon(
                        Icons.text_fields_outlined,
                        size: 20,
                        color: scheme.primary,
                      ),
                    )
                  : IconButton(
                      tooltip: 'Bezeichnung anzeigen',
                      onPressed: () => unawaited(_toggleShowLabel(key)),
                      icon: _LabelHiddenIcon(scheme: scheme),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        // Größe: Stepper in Punkten (Viertelraster) – zusätzlich zum
        // Zwei-Finger-Pinch irgendwo im Raster. Als eigene Karte
        // mit beiden Zeilen und Trennlinie.
        _panelSectionHeader(scheme, Icons.straighten_outlined, 'Größe'),
        _panelSectionCard(
          scheme,
          Column(
            children: <Widget>[
              _buildSizeStepperRow(
                scheme,
                label: 'Breite',
                points: widthPoints,
                canDecrease: widthPoints > 1,
                canIncrease: widthPoints < maxWidthPoints,
                onDecrease: () =>
                    unawaited(_changeKeySize(key, widthDelta: -0.25)),
                onIncrease: () =>
                    unawaited(_changeKeySize(key, widthDelta: 0.25)),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
              _buildSizeStepperRow(
                scheme,
                label: 'Höhe',
                points: heightPoints,
                canDecrease: heightPoints > 1,
                canIncrease: heightPoints < maxHeightPoints,
                onDecrease: () =>
                    unawaited(_changeKeySize(key, heightDelta: -0.25)),
                onIncrease: () =>
                    unawaited(_changeKeySize(key, heightDelta: 0.25)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _panelSectionHeader(scheme, Icons.pentagon_outlined, 'Form'),
        _buildShapeSelector(context, scheme, key, currentShapeId),
        const SizedBox(height: 22),
        _panelSectionHeader(scheme, Icons.emoji_symbols_outlined, 'Symbol'),
        _panelSectionCard(
          scheme,
          Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                // Eigene Glyphen (Sonne +/−, K+/K−) als Widget zeichnen,
                // alle übrigen Symbole wie bisher als `Icon`.
                child: currentIcon != null
                    ? IconCatalog.iconWidget(
                        currentIconKey!,
                        size: 22,
                        color: scheme.onSecondaryContainer,
                      )
                    : Icon(
                        Icons.block,
                        size: 22,
                        color: scheme.onSecondaryContainer,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      currentIconKey == null
                          ? 'Kein Symbol'
                          : buttonFallbackLabel(currentIconKey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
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
        ),
        const SizedBox(height: 22),
        _panelSectionHeader(scheme, Icons.palette_outlined, 'Farbe'),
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
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => unawaited(_openGradientPicker(key)),
          icon: const Icon(Icons.gradient_outlined, size: 18),
          label: Text(
            gradientSpecOf(key.code) == null
                ? 'Farbverlauf'
                : 'Farbverlauf ändern',
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => unawaited(_moveKeyToPopup(key)),
                icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
                label: const Text('In Popup verschieben'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _openSignalEditor(existing: key),
                icon: const Icon(Icons.sensors, size: 18),
                label: const Text('Signal bearbeiten'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Eine Größen-Zeile des Panels: Bezeichnung links, rechts der
  /// Stepper aus abgesetzten Minus-/Plus-Knöpfen mit fetter
  /// Punkte-Anzeige dazwischen; an den Grenzwerten ist die
  /// jeweilige Richtung deaktiviert.
  Widget _buildSizeStepperRow(
    ColorScheme scheme, {
    required String label,
    required int points,
    required bool canDecrease,
    required bool canIncrease,
    required VoidCallback onDecrease,
    required VoidCallback onIncrease,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: '$label verringern',
            onPressed: canDecrease ? onDecrease : null,
            icon: const Icon(Icons.remove, size: 18),
          ),
          SizedBox(
            width: 52,
            child: Text(
              '$points',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton.filledTonal(
            tooltip: '$label vergrößern',
            onPressed: canIncrease ? onIncrease : null,
            icon: const Icon(Icons.add, size: 18),
          ),
        ],
      ),
    );
  }

  /// Form-Auswahl in festen Familien-Zeilen übereinander (je vier
  /// in einer Reihe): Basisformen (Abgerundet, Rechteck, Kreis,
  /// Raute), alle vier Dreiecke, alle vier Sektoren – jede Form
  /// mit echter Silhouetten-Vorschau (siehe
  /// [_ShapePreviewPainter]). `Kapsel` (`pill`) und `Halbkreis`
  /// (`semi`) werden nicht mehr angeboten (Kapsel sah wie Kreis
  /// aus, Halbkreis wurde kaum genutzt); sie bleiben im
  /// Datenmodell erhalten, damit bestehende Tasten mit diesen
  /// Formen ihr Aussehen behalten. Die Auswahl wird sofort per
  /// `updateKey` gespeichert; die eigentliche Zeichen-Logik der
  /// Formen liegt in `IrButtonTile` (`buttonShape`) und wird hier
  /// nur ausgewählt.
  Widget _buildShapeSelector(
    BuildContext context,
    ColorScheme scheme,
    IrKey key,
    String currentShapeId,
  ) {
    const rows = <List<IrButtonShape>>[
      <IrButtonShape>[
        IrButtonShape.rounded,
        IrButtonShape.rect,
        IrButtonShape.circle,
        IrButtonShape.diamond,
      ],
      <IrButtonShape>[
        IrButtonShape.triUp,
        IrButtonShape.triDown,
        IrButtonShape.triLeft,
        IrButtonShape.triRight,
      ],
      <IrButtonShape>[
        IrButtonShape.wedgeUp,
        IrButtonShape.wedgeDown,
        IrButtonShape.wedgeLeft,
        IrButtonShape.wedgeRight,
      ],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var r = 0; r < rows.length; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: <Widget>[
              for (var i = 0; i < rows[r].length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                    child: _buildShapeChoice(
                      context,
                      scheme,
                      shape: rows[r][i],
                      selected: rows[r][i].id == currentShapeId,
                      onTap: () {
                        final latest = _keyById(_lastKeys, key.id) ?? key;
                        unawaited(
                          _saveAppearance(
                            latest,
                            label: _draftLabelOf(latest),
                            iconKey: _iconOf(latest),
                            colorValue: _colorOf(latest),
                            buttonShape: rows[r][i].id,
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
                SizedBox(
                  width: 30,
                  height: 24,
                  child: CustomPaint(
                    painter: _ShapePreviewPainter(
                      border: irButtonTileShapeBorder(shape.id, compact: false),
                      color: selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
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

/// Echte Silhouetten-Vorschau einer Tastenform für die
/// Form-Auswahl: Die Form wird auf einem 90×90-Rechteck berechnet
/// (damit z. B. die Sektor-Ringvariante wie in echten großen
/// Tasten gilt) und eingepasst in die Vorschaufläche gezeichnet.
class _ShapePreviewPainter extends CustomPainter {
  const _ShapePreviewPainter({required this.border, required this.color});

  final ShapeBorder border;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const base = 90.0;
    final path = border.getOuterPath(const Rect.fromLTWH(0, 0, base, base));
    final scale = math.min(size.width / base, size.height / base);
    canvas.save();
    canvas.translate(
      (size.width - base * scale) / 2,
      (size.height - base * scale) / 2,
    );
    canvas.scale(scale);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ShapePreviewPainter oldDelegate) =>
      oldDelegate.border != border || oldDelegate.color != color;
}

/// Symbol für „Bezeichnung ausgeblendet“: zwei T's (groß +
/// klein, wie das TextFields-Symbol) in `onSurfaceVariant` mit
/// rotem Querstrich darüber – ohne Knopf-Hintergrund klar
/// lesbar als Aus-Zustand.
class _LabelHiddenIcon extends StatelessWidget {
  final ColorScheme scheme;

  const _LabelHiddenIcon({required this.scheme});

  @override
  Widget build(BuildContext context) {
    final textColor = scheme.onSurfaceVariant;
    return SizedBox(
      width: 24,
      height: 24,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                TextSpan(
                  text: 'T',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                TextSpan(
                  text: 'T',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
          Container(width: 24, height: 2.4, color: scheme.error),
        ],
      ),
    );
  }
}
