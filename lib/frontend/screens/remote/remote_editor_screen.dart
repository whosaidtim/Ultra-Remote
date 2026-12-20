import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/ir/ir_code_describer.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/models/room.dart';
import '../../dialogs/common_dialogs.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/remote_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/color_picker.dart';
import '../../widgets/icon_picker.dart';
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

/// Editor einer Fernbedienung: Details-Formular (Name, Kategorie, Ort,
/// Symbol) oben und darunter der WYSIWYG-Editor für das Tastenlayout.
///
/// Layout-Änderungen (Ziehen, Größe, Spaltenzahl) und Erscheinungsbild-
/// Änderungen (Text, Symbol, Farbe) werden sofort gespeichert (Autosave
/// über `updateKeyLayout`/`setRemoteGridColumns`/`updateKey`); der
/// „Speichern“-Button oben rechts sichert nur die Geräte-Details.
class RemoteEditorScreen extends ConsumerStatefulWidget {
  final String remoteId;

  const RemoteEditorScreen({super.key, required this.remoteId});

  @override
  ConsumerState<RemoteEditorScreen> createState() => _RemoteEditorScreenState();
}

class _RemoteEditorScreenState extends ConsumerState<RemoteEditorScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _brandController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _buttonLabelController = TextEditingController();
  DeviceCategory _category = DeviceCategory.tv;
  String _iconKey = 'tv';
  bool _isFavorite = false;
  String? _roomId;
  bool _initialized = false;
  bool _saving = false;
  String? _nameError;

  int _gridColumns = 4;
  String? _selectedKeyId;

  /// Tasten-ID, für die [_buttonLabelController] gerade befüllt ist.
  String? _panelKeyId;

  /// Zuletzt per Provider gelieferte Tasten (für verzögertes Speichern).
  List<IrKey> _lastKeys = const <IrKey>[];

  /// Live-Vorschau des Bearbeitungs-Panels (Text/Symbol/Farbe), bis die
  /// gespeicherten Tasten die Werte erreicht haben.
  final Map<String, KeyAppearanceOverride> _appearanceOverrides =
      <String, KeyAppearanceOverride>{};
  Timer? _labelSaveTimer;

  @override
  void dispose() {
    _labelSaveTimer?.cancel();
    _nameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    _buttonLabelController.dispose();
    super.dispose();
  }

  void _initializeFrom(RemoteDevice device) {
    _initialized = true;
    _nameController.text = device.name;
    _brandController.text = device.brand ?? '';
    _modelController.text = device.model ?? '';
    _category = device.category;
    _iconKey = device.iconKey;
    _isFavorite = device.isFavorite;
    _roomId = device.roomId;
    _gridColumns = device.gridColumns.clamp(2, 6).toInt();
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

  /// Die rohe, noch ungeklampte gespeicherte Platzierung einer Taste.
  KeyGridPlacement _rawPlacement(IrKey key) => KeyGridPlacement(
    row: key.gridRow,
    column: key.gridColumn,
    colSpan: key.colSpan,
    rowSpan: key.rowSpan,
  );

  Future<void> _save(RemoteDevice device) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(
        () => _nameError = 'Bitte gib einen Namen für die Fernbedienung ein.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _nameError = null;
    });
    Haptics.press();
    try {
      final updated = device.copyWith(
        name: name,
        category: _category,
        iconKey: _iconKey,
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        clearBrand: _brandController.text.trim().isEmpty,
        model: _modelController.text.trim().isEmpty
            ? null
            : _modelController.text.trim(),
        clearModel: _modelController.text.trim().isEmpty,
        roomId: _roomId,
        clearRoom: _roomId == null,
        isFavorite: _isFavorite,
        // Aktuelle Spaltenzahl mit übernehmen, damit ein noch nicht per
        // Stream nachgezogener Zwischenstand sie nicht zurücksetzt.
        gridColumns: _gridColumns,
        updatedAt: DateTime.now(),
      );
      await ref.read(remoteRepositoryProvider).updateRemote(updated);
      if (!mounted) return;
      showAppSnackBar(context, 'Fernbedienung „$name“ gespeichert.');
      context.pop();
    } on ArgumentError catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _nameError = '${error.message}';
      });
    }
  }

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

  /// Ändert die Spaltenzahl sofort (Vorschau) und speichert sie per
  /// `setRemoteGridColumns`. Beim Reduzieren werden Zellen umgebrochen
  /// und Spans auf die neue Spaltenzahl geklemmt (siehe
  /// [normalizeKeyPlacements]); die so ermittelten Platzierungen werden
  /// anschließend per `updateKeyLayout` gesichert.
  Future<void> _changeGridColumns(int columns, List<IrKey> keys) async {
    final clamped = columns.clamp(2, 6).toInt();
    if (clamped == _gridColumns) return;
    Haptics.press();
    setState(() => _gridColumns = clamped);
    final resolved = normalizeKeyPlacements(keys, clamped);
    final changes = <String, KeyGridPlacement>{
      for (final key in keys)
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

  /// Größen-Steuerung im Panel (zusätzlich zu den Griffen im Raster):
  /// gleiche Verdrängungs-Logik wie beim Ziehen ([resolveKeyLayout]).
  Future<void> _resizeSelected(
    IrKey key, {
    int colDelta = 0,
    int rowDelta = 0,
  }) async {
    final placements = normalizeKeyPlacements(_lastKeys, _gridColumns);
    final current = placements[key.id];
    if (current == null) return;
    final target = current.copyWith(
      colSpan: (current.colSpan + colDelta)
          .clamp(1, _gridColumns - current.column)
          .toInt(),
      rowSpan: (current.rowSpan + rowDelta).clamp(1, 3).toInt(),
    );
    if (target == current) return;
    Haptics.press();
    final resolved = resolveKeyLayout(
      keys: _lastKeys,
      placements: placements,
      movedKeyId: key.id,
      target: target,
      gridColumns: _gridColumns,
    );
    final changes = <String, KeyGridPlacement>{
      for (final other in _lastKeys)
        if (resolved[other.id] != placementForKey(other, _gridColumns))
          other.id: resolved[other.id]!,
    };
    await _saveLayoutChanges(changes);
  }

  // ---------------------------------------------------------------------
  // Erscheinungsbild (Text, Symbol, Farbe) – sofort speichern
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
      ),
    );
  }

  void _selectKey(String? keyId) {
    if (keyId == _selectedKeyId) return;
    _flushLabelDraft();
    final key = _keyById(_lastKeys, keyId);
    setState(() {
      _selectedKeyId = keyId;
      _panelKeyId = keyId;
      if (key != null) {
        _buttonLabelController.text = key.label;
        _appearanceOverrides.remove(key.id);
      }
    });
  }

  Future<void> _saveAppearance(
    IrKey key, {
    required String label,
    required String? iconKey,
    required int? colorValue,
  }) async {
    final effectiveLabel = _effectiveLabel(label, iconKey);
    setState(() {
      _appearanceOverrides[key.id] = KeyAppearanceOverride(
        label: effectiveLabel,
        iconKey: iconKey,
        colorValue: colorValue,
      );
    });
    // Frischeste bekannte Fassung verwenden, damit ein parallel
    // verschobenes Layout nicht durch eine ältere Momentaufnahme
    // überschrieben wird (`updateKey` schreibt auch Layout/Farbe).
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
            ),
          );
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  /// Tippen im Textfeld: Vorschau sofort, Speichern verzögert (Ruhezeit),
  /// damit die Datenbank nicht bei jedem Zeichen aktualisiert wird.
  void _onLabelDraftChanged(String value, IrKey key) {
    final iconKey = _iconOf(key);
    setState(() {
      _appearanceOverrides[key.id] = KeyAppearanceOverride(
        label: _effectiveLabel(value, iconKey),
        iconKey: iconKey,
        colorValue: _colorOf(key),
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
        label: _buttonLabelController.text,
        iconKey: _iconOf(key),
        colorValue: picked.toARGB32(),
      ),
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
          _buttonLabelController.text = added.label;
        });
      } else {
        await repository.updateKey(
          existing.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            code: result.code,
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

  /// Dupliziert eine Taste mit gleichem Signal, Symbol und Farbe.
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
      // (Spalte 0); Farbe und Größe der Vorlage werden direkt mitgegeben
      // (Breite auf die Spaltenzahl geklemmt).
      final copy = await repository.addKey(
        remoteId: widget.remoteId,
        label: label,
        iconKey: key.iconKey,
        code: key.code,
        colSpan: math.min(key.colSpan, _gridColumns),
        rowSpan: key.rowSpan.clamp(1, 3).toInt(),
        colorValue: key.colorValue,
      );
      if (!mounted) return;
      showAppSnackBar(context, 'Taste „$label“ dupliziert.');
      setState(() {
        _selectedKeyId = copy.id;
        _panelKeyId = null;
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
    if (_selectedKeyId == key.id) {
      _labelSaveTimer?.cancel();
      setState(() {
        _selectedKeyId = null;
        _panelKeyId = null;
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
    final rooms = ref.watch(roomsProvider).value ?? const <Room>[];
    final scheme = Theme.of(context).colorScheme;

    if (remoteAsync.isLoading && data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Fernbedienung bearbeiten')),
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
    if (_roomId != null && rooms.every((room) => room.id != _roomId)) {
      // Raum wurde gelöscht – auf Startbildschirm zurückfallen.
      _roomId = null;
    }
    final keys = data.keys;
    _lastKeys = keys;

    // Vorschau-Überschreibungen verwerfen, sobald die Datenbank nachgezogen hat.
    _appearanceOverrides.removeWhere((id, override) {
      final key = _keyById(keys, id);
      return key != null &&
          key.label == override.label &&
          key.iconKey == override.iconKey &&
          key.colorValue == override.colorValue;
    });

    final selectedKey = _keyById(keys, _selectedKeyId);
    if (_selectedKeyId != null && selectedKey == null) {
      _appearanceOverrides.remove(_selectedKeyId);
      _selectedKeyId = null;
      _panelKeyId = null;
    }
    if (selectedKey != null && _panelKeyId != selectedKey.id) {
      _panelKeyId = selectedKey.id;
      _buttonLabelController.text = selectedKey.label;
    }

    final dropdownRooms = List<Room>.of(rooms)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fernbedienung bearbeiten'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _saving ? null : () => _save(data.device),
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Speichern'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: <Widget>[
          // -----------------------------------------------------------
          // Details
          // -----------------------------------------------------------
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 120,
                    decoration: InputDecoration(
                      labelText: 'Name',
                      errorText: _nameError,
                      counterText: '',
                    ),
                    onChanged: (_) {
                      if (_nameError != null) setState(() => _nameError = null);
                    },
                  ),
                  const SizedBox(height: 14),
                  DropdownMenu<DeviceCategory>(
                    key: ValueKey<String>('category-${_category.id}'),
                    initialSelection: _category,
                    // Volle Breite wie bisheriges `isExpanded: true`.
                    expandedInsets: EdgeInsets.zero,
                    enableFilter: false,
                    label: const Text('Kategorie'),
                    dropdownMenuEntries: <DropdownMenuEntry<DeviceCategory>>[
                      for (final category in DeviceCategory.values)
                        DropdownMenuEntry<DeviceCategory>(
                          value: category,
                          label: category.label,
                        ),
                    ],
                    onSelected: (value) {
                      if (value == null) return;
                      setState(() {
                        final previousDefault = _category.iconKey;
                        _category = value;
                        if (_iconKey == previousDefault) {
                          _iconKey = value.iconKey;
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _brandController,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Marke'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _modelController,
                          decoration: const InputDecoration(
                            labelText: 'Modell',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  DropdownMenu<String?>(
                    key: ValueKey<String>('room-${_roomId ?? 'home'}'),
                    initialSelection: _roomId,
                    // Volle Breite wie bisheriges `isExpanded: true`.
                    expandedInsets: EdgeInsets.zero,
                    enableFilter: false,
                    label: const Text('Ort'),
                    dropdownMenuEntries: <DropdownMenuEntry<String?>>[
                      const DropdownMenuEntry<String?>(
                        value: null,
                        label: 'Startbildschirm',
                      ),
                      for (final room in dropdownRooms)
                        DropdownMenuEntry<String?>(
                          value: room.id,
                          label: room.name,
                        ),
                    ],
                    onSelected: (value) => setState(() => _roomId = value),
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Oben anheften'),
                    subtitle: const Text(
                      'Als Favorit auf dem Startbildschirm anzeigen',
                    ),
                    value: _isFavorite,
                    onChanged: (value) {
                      Haptics.tap();
                      setState(() => _isFavorite = value);
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Symbol',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  IconPickerGrid(
                    options: IconCatalog.allIcons,
                    selectedKey: _iconKey,
                    onChanged: (key) =>
                        setState(() => _iconKey = key ?? _category.iconKey),
                  ),
                ],
              ),
            ),
          ),

          // -----------------------------------------------------------
          // Tastenlayout (WYSIWYG-Vorschau)
          // -----------------------------------------------------------
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Tastenlayout',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lang drücken und ziehen zum Verschieben – Nachbarn weichen '
                    'automatisch aus. Tippen wählt eine Taste aus; die Griffe '
                    'rechts/unten ändern ihre Größe.',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),
                  RemoteLayoutEditor(
                    keys: keys,
                    gridColumns: _gridColumns,
                    selectedKeyId: _selectedKeyId,
                    appearanceOverrides: _appearanceOverrides,
                    onSelected: _selectKey,
                    onLayoutChanged: _handleLayoutChanged,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Spaltenzahl',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: <ButtonSegment<int>>[
                      for (var columns = 2; columns <= 6; columns++)
                        ButtonSegment<int>(
                          value: columns,
                          label: Text('$columns'),
                        ),
                    ],
                    selected: <int>{_gridColumns},
                    onSelectionChanged: (selection) {
                      if (selection.isEmpty) return;
                      unawaited(_changeGridColumns(selection.first, keys));
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Weniger Spalten brechen die Tasten auf die nächste Zeile um.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // -----------------------------------------------------------
          // Tasten-Kopfzeile
          // -----------------------------------------------------------
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 22, 6, 8),
            child: Row(
              children: <Widget>[
                Text(
                  'Tasten',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                Text(
                  '${keys.length}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    Haptics.tap();
                    _openSignalEditor();
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Taste hinzufügen'),
                ),
              ],
            ),
          ),
          if (keys.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Noch keine Tasten. Füge eine Taste hinzu und wähle dabei Protokoll, '
                  'Pronto-HEX oder Raw-Timings – mit Validierung und „Signal testen“. '
                  'Die neue Taste erscheint in der Vorschau oben und lässt sich dort '
                  'ziehen und in der Größe anpassen.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ),
            )
          else if (selectedKey == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Tippe in der Vorschau oben auf eine Taste, um Text, Symbol, '
                  'Farbe, Größe und Signal zu bearbeiten.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ),
            )
          else
            _buildButtonPanel(context, scheme, selectedKey),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Bearbeitungs-Panel für die gewählte Taste
  // ---------------------------------------------------------------------

  Widget _buildButtonPanel(
    BuildContext context,
    ColorScheme scheme,
    IrKey key,
  ) {
    final currentIconKey = _iconOf(key);
    final currentColorValue = _colorOf(key);
    final placements = normalizeKeyPlacements(_lastKeys, _gridColumns);
    final placement = placements[key.id] ?? placementForKey(key, _gridColumns);
    final fallback = buttonFallbackLabel(currentIconKey);
    final isCustomColor =
        currentColorValue != null &&
        !_kButtonColorPresets.any(
          (color) => color.toARGB32() == currentColorValue,
        );

    return Card(
      key: ValueKey<String>('button-panel-${key.id}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
                  tooltip: 'Taste duplizieren',
                  onPressed: () => _duplicateKey(key),
                  icon: const Icon(Icons.content_copy_outlined, size: 20),
                ),
                IconButton(
                  tooltip: 'Löschen',
                  onPressed: () => _deleteKey(key),
                  icon: Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: scheme.error,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _buttonLabelController,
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
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: _buildSizeStepper(
                    context,
                    scheme,
                    label: 'Breite',
                    valueLabel: placement.colSpan == 1
                        ? '1 Spalte'
                        : '${placement.colSpan} Spalten',
                    canDecrease: placement.colSpan > 1,
                    canIncrease:
                        placement.column + placement.colSpan < _gridColumns,
                    onDecrease: () =>
                        unawaited(_resizeSelected(key, colDelta: -1)),
                    onIncrease: () =>
                        unawaited(_resizeSelected(key, colDelta: 1)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildSizeStepper(
                    context,
                    scheme,
                    label: 'Höhe',
                    valueLabel: placement.rowSpan == 1
                        ? '1 Zeile'
                        : '${placement.rowSpan} Zeilen',
                    canDecrease: placement.rowSpan > 1,
                    canIncrease: placement.rowSpan < 3,
                    onDecrease: () =>
                        unawaited(_resizeSelected(key, rowDelta: -1)),
                    onIncrease: () =>
                        unawaited(_resizeSelected(key, rowDelta: 1)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Symbol',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            IconPickerGrid(
              options: IconCatalog.allIcons,
              selectedKey: currentIconKey,
              allowNone: true,
              onChanged: (newIconKey) {
                unawaited(
                  _saveAppearance(
                    _keyById(_lastKeys, key.id) ?? key,
                    label: _buttonLabelController.text,
                    iconKey: newIconKey,
                    colorValue: _colorOf(key),
                  ),
                );
              },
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
                        label: _buttonLabelController.text,
                        iconKey: _iconOf(key),
                        colorValue: null,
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
                          label: _buttonLabelController.text,
                          iconKey: _iconOf(key),
                          colorValue: color.toARGB32(),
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
        ),
      ),
    );
  }

  Widget _buildSizeStepper(
    BuildContext context,
    ColorScheme scheme, {
    required String label,
    required String valueLabel,
    required bool canDecrease,
    required bool canIncrease,
    required VoidCallback onDecrease,
    required VoidCallback onIncrease,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            IconButton.filledTonal(
              tooltip: 'Kleiner',
              onPressed: canDecrease ? onDecrease : null,
              icon: const Icon(Icons.remove, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                valueLabel,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Größer',
              onPressed: canIncrease ? onIncrease : null,
              icon: const Icon(Icons.add, size: 18),
            ),
          ],
        ),
      ],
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
