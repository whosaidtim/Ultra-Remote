import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../backend/ir/ir_code_describer.dart';
import '../../backend/models/ir_code.dart';
import '../../backend/models/ir_key.dart';
import '../../backend/models/popup_code.dart';
import '../dialogs/room_dialog.dart';
import '../dialogs/signal_editor_dialog.dart';
import '../screens/shared/icon_picker_screen.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'color_picker.dart';
import 'ir_button_tile.dart';
import 'remote_layout_editor.dart';

/// Öffnet das Popup-Editor-Sheet (selbe Optik wie das normale
/// Editor-Sheet der gewählten Taste): Einträge werden direkt
/// bearbeitet und bei jeder Änderung über [onEntriesChanged]
/// gespeichert (Autosave). [onMoveToGrid] wird aufgerufen, wenn
/// ein Eintrag per „Aus Popup entfernen“ zurück ins normale
/// Raster wandern soll (das Entfernen aus der Liste erledigt
/// das Sheet selbst und meldet es über [onEntriesChanged]).
Future<void> showPopupEditorSheet(
  BuildContext context, {
  required List<PopupEntry> initialEntries,
  required ValueChanged<List<PopupEntry>> onEntriesChanged,
  required ValueChanged<PopupEntry> onMoveToGrid,
}) {
  final mediaQuery = MediaQuery.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    enableDrag: true,
    showDragHandle: true,
    constraints: BoxConstraints(
      maxHeight: mediaQuery.size.height - mediaQuery.padding.top - 16,
    ),
    builder: (context) => PopupEditorSheet(
      initialEntries: initialEntries,
      onEntriesChanged: onEntriesChanged,
      onMoveToGrid: onMoveToGrid,
    ),
  );
}

/// Inhalt des Popup-Editor-Sheets: Kopf („Popup-Tasten“),
/// Aktionszeile (Ziffernblock/Taste hinzufügen) und aufklappbare
/// Eintrag-Karten mit Bezeichnung, Symbol, Farbe, Form und
/// Signal – wie das normale Bearbeitungs-Sheet, nur als Liste.
class PopupEditorSheet extends StatefulWidget {
  final List<PopupEntry> initialEntries;
  final ValueChanged<List<PopupEntry>> onEntriesChanged;
  final ValueChanged<PopupEntry> onMoveToGrid;

  const PopupEditorSheet({
    super.key,
    required this.initialEntries,
    required this.onEntriesChanged,
    required this.onMoveToGrid,
  });

  @override
  State<PopupEditorSheet> createState() => _PopupEditorSheetState();
}

class _PopupEditorSheetState extends State<PopupEditorSheet> {
  late List<_EntryDraft> _drafts;
  int? _expandedIndex;

  @override
  void initState() {
    super.initState();
    _drafts = <_EntryDraft>[
      for (final entry in widget.initialEntries) _EntryDraft.fromEntry(entry),
    ];
    if (_drafts.isNotEmpty) _expandedIndex = 0;
  }

  @override
  void dispose() {
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  List<PopupEntry> _currentEntries() => <PopupEntry>[
    for (final draft in _drafts) draft.toEntry(),
  ];

  void _emit() => widget.onEntriesChanged(_currentEntries());

  void _applyDigitPreset() {
    Haptics.tap();
    setState(() {
      for (final draft in _drafts) {
        draft.dispose();
      }
      final preset = popupDigitPresetEntries(_currentEntries());
      _drafts = <_EntryDraft>[
        for (final entry in preset) _EntryDraft.fromEntry(entry),
      ];
      _expandedIndex = _drafts.isEmpty ? null : 0;
    });
    _emit();
  }

  void _addEntry() {
    Haptics.tap();
    setState(() {
      _drafts.add(_EntryDraft.empty());
      _expandedIndex = _drafts.length - 1;
    });
    _emit();
  }

  void _removeAt(int index) {
    Haptics.tap();
    setState(() {
      _drafts.removeAt(index).dispose();
      if (_expandedIndex == index) {
        _expandedIndex = null;
      } else if (_expandedIndex != null && _expandedIndex! > index) {
        _expandedIndex = _expandedIndex! - 1;
      }
    });
    _emit();
  }

  void _moveToGrid(int index) {
    final entry = _drafts[index].toEntry();
    if (entry.code == null) return;
    Haptics.tap();
    widget.onMoveToGrid(entry);
    _removeAt(index);
  }

  Future<void> _openIconPicker(int index) async {
    final draft = _drafts[index];
    final result = await showIconPickerPage(
      context,
      selectedKey: draft.iconKey,
      allowNone: true,
    );
    if (!mounted || result.cancelled) return;
    setState(() => draft.iconKey = result.key);
    _emit();
  }

  Future<void> _openSignalEditor(int index) async {
    final draft = _drafts[index];
    final label = draft.labelController.text.trim();
    final result = await showSignalEditorDialog(
      context,
      initialLabel: label.isEmpty ? null : label,
      initialIconKey: draft.iconKey,
      initialCode: draft.code,
      title: draft.code == null ? 'Signal zuweisen' : 'Signal bearbeiten',
    );
    if (!mounted || result == null) return;
    setState(() {
      draft.labelController.text = result.label;
      draft.iconKey = result.iconKey;
      draft.code = result.code;
    });
    _emit();
  }

  Future<void> _openCustomColor(int index) async {
    final draft = _drafts[index];
    final picked = await showColorPickerDialog(
      context,
      initialColor: draft.colorValue == null ? null : Color(draft.colorValue!),
    );
    if (!mounted || picked == null) return;
    setState(() => draft.colorValue = picked.toARGB32());
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Popup-Tasten',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Frei belegbare Tasten fürs Popup der '
                  'Fernbedienung.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _applyDigitPreset,
                        icon: const Icon(Icons.dialpad_outlined, size: 18),
                        label: const Text('Ziffernblock 0–9'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addEntry,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Taste hinzufügen'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Flexible(
            fit: FlexFit.loose,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_drafts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'Noch keine Popup-Tasten. Verschiebe eine '
                        'Taste aus dem normalen Raster mit '
                        '„In Popup verschieben“ hierher oder füge '
                        'eine neue hinzu.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  else
                    for (var i = 0; i < _drafts.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: 10),
                      _PopupEntryCard(
                        draft: _drafts[i],
                        expanded: _expandedIndex == i,
                        onToggleExpand: () => setState(
                          () => _expandedIndex = _expandedIndex == i ? null : i,
                        ),
                        onLabelChanged: (_) => _emit(),
                        onIconTap: () => _openIconPicker(i),
                        onColorTap: (int? value) {
                          setState(() => _drafts[i].colorValue = value);
                          _emit();
                        },
                        onCustomColorTap: () => _openCustomColor(i),
                        onShapeTap: (String shape) {
                          setState(() => _drafts[i].buttonShape = shape);
                          _emit();
                        },
                        onSignalTap: () => _openSignalEditor(i),
                        onMoveToGrid: () => _moveToGrid(i),
                        onDelete: () => _removeAt(i),
                      ),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Veränderbarer Arbeitsstand eines Popup-Eintrags im Sheet
/// (Label läuft über einen eigenen Controller, damit das
/// Tippen nicht durch Neubauten gestört wird).
class _EntryDraft {
  final TextEditingController labelController;
  String? iconKey;
  int? colorValue;
  String buttonShape;
  IrCode? code;

  _EntryDraft.fromEntry(PopupEntry entry)
    : labelController = TextEditingController(text: entry.label),
      iconKey = entry.iconKey,
      colorValue = entry.colorValue,
      buttonShape = entry.buttonShape,
      code = entry.code;

  _EntryDraft.empty()
    : labelController = TextEditingController(),
      iconKey = null,
      colorValue = null,
      buttonShape = 'rounded',
      code = null;

  PopupEntry toEntry() => PopupEntry(
    label: labelController.text,
    iconKey: iconKey,
    colorValue: colorValue,
    buttonShape: buttonShape,
    code: code,
  );

  void dispose() => labelController.dispose();
}

/// Eine Eintrag-Karte im Popup-Editor-Sheet: Kopfzeile mit
/// Vorschau immer sichtbar, Bearbeitungsfelder (Bezeichnung,
/// Symbol, Farbe, Form, Signal) beim Aufklappen.
class _PopupEntryCard extends StatelessWidget {
  final _EntryDraft draft;
  final bool expanded;
  final VoidCallback onToggleExpand;
  final ValueChanged<String> onLabelChanged;
  final VoidCallback onIconTap;
  final ValueChanged<int?> onColorTap;
  final VoidCallback onCustomColorTap;
  final ValueChanged<String> onShapeTap;
  final VoidCallback onSignalTap;
  final VoidCallback onMoveToGrid;
  final VoidCallback onDelete;

  const _PopupEntryCard({
    required this.draft,
    required this.expanded,
    required this.onToggleExpand,
    required this.onLabelChanged,
    required this.onIconTap,
    required this.onColorTap,
    required this.onCustomColorTap,
    required this.onShapeTap,
    required this.onSignalTap,
    required this.onMoveToGrid,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = draft.labelController.text.trim();
    final hasCode = draft.code != null;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          InkWell(
            onTap: onToggleExpand,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: draft.colorValue == null
                          ? scheme.secondaryContainer
                          : Color(draft.colorValue!),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: draft.iconKey != null
                        ? IconCatalog.iconWidget(
                            draft.iconKey!,
                            size: 22,
                            color: draft.colorValue == null
                                ? scheme.onSecondaryContainer
                                : (Color(draft.colorValue!).computeLuminance() >
                                          0.55
                                      ? Colors.black
                                      : Colors.white),
                          )
                        : Text(
                            label.isEmpty
                                ? '?'
                                : label.characters.take(2).toString(),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: draft.colorValue == null
                                  ? scheme.onSecondaryContainer
                                  : (Color(draft.colorValue!)
                                                .computeLuminance() >
                                            0.55
                                        ? Colors.black
                                        : Colors.white),
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          label.isEmpty ? 'Ohne Bezeichnung' : label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hasCode
                              ? IrCodeDescriber.describe(draft.code!)
                              : 'Kein Signal zugewiesen',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: hasCode
                                ? scheme.onSurfaceVariant
                                : scheme.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded) ...<Widget>[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    controller: draft.labelController,
                    textCapitalization: TextCapitalization.sentences,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Bezeichnung',
                      hintText: 'z. B. 5, Ein/Aus, Lauter',
                      counterText: '',
                    ),
                    onChanged: onLabelChanged,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: draft.iconKey != null
                            ? IconCatalog.iconWidget(
                                draft.iconKey!,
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
                        child: Text(
                          draft.iconKey == null
                              ? 'Kein Symbol'
                              : buttonFallbackLabel(draft.iconKey),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: onIconTap,
                        child: const Text('Ändern'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Farbe',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      _colorDot(
                        context,
                        scheme,
                        colorValue: null,
                        selected: draft.colorValue == null,
                        onTap: () => onColorTap(null),
                      ),
                      for (final color in kRoomColorChoices)
                        _colorDot(
                          context,
                          scheme,
                          colorValue: color.toARGB32(),
                          selected: draft.colorValue == color.toARGB32(),
                          onTap: () => onColorTap(color.toARGB32()),
                        ),
                      if (draft.colorValue != null &&
                          !kRoomColorChoices.any(
                            (c) => c.toARGB32() == draft.colorValue,
                          ))
                        _colorDot(
                          context,
                          scheme,
                          colorValue: draft.colorValue,
                          selected: true,
                          onTap: onCustomColorTap,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: onCustomColorTap,
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const Text('Eigene Farbe'),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Form',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _shapeGrid(context, scheme),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: onSignalTap,
                    icon: const Icon(Icons.sensors, size: 18),
                    label: Text(
                      hasCode ? 'Signal bearbeiten' : 'Signal zuweisen',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: hasCode ? onMoveToGrid : null,
                          icon: const Icon(
                            Icons.arrow_upward_outlined,
                            size: 18,
                          ),
                          label: const Text('Aus Popup entfernen'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Eintrag löschen',
                        onPressed: onDelete,
                        icon: Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: scheme.error,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _colorDot(
    BuildContext context,
    ColorScheme scheme, {
    required int? colorValue,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: colorValue == null ? 'Keine Farbe' : 'Farbe wählen',
      child: Semantics(
        label: colorValue == null ? 'Keine Farbe' : 'Farbe wählen',
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            Haptics.tap();
            onTap();
          },
          customBorder: const CircleBorder(),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: colorValue == null
                  ? scheme.surfaceContainerHighest
                  : Color(colorValue),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2.5 : 1,
              ),
            ),
            child: colorValue == null
                ? Icon(
                    Icons.format_color_reset,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  )
                : selected
                ? Icon(
                    Icons.check,
                    size: 16,
                    color: Color(colorValue).computeLuminance() > 0.55
                        ? Colors.black
                        : Colors.white,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Widget _shapeGrid(BuildContext context, ColorScheme scheme) {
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
                    child: _shapeTile(context, scheme, rows[r][i]),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _shapeTile(
    BuildContext context,
    ColorScheme scheme,
    IrButtonShape shape,
  ) {
    final selected = draft.buttonShape == shape.id;
    return Tooltip(
      message: 'Form: ${shape.label}',
      child: Semantics(
        label: 'Form ${shape.label}',
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () {
            Haptics.tap();
            onShapeTap(shape.id);
          },
          borderRadius: BorderRadius.circular(12),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 52,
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
}

/// Echte Silhouetten-Vorschau einer Tastenform (Form auf
/// 90×90 berechnet und eingepasst, wie im Editor-Panel).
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
