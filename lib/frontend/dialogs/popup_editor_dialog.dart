import 'package:material_ui/material_ui.dart';

import '../../backend/models/ir_code.dart';
import '../../backend/models/popup_code.dart';
import '../screens/shared/icon_picker_screen.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'signal_editor_dialog.dart';

/// Öffnet den Editor für die Einträge einer Popup-Taste.
///
/// Jeder Eintrag bekommt eine Karte mit Bezeichnungsfeld, Symbol-
/// Auswahl, Signal-Editor und Löschen-Button. „Übernehmen“ liefert
/// die Einträge mit nicht-leerer Bezeichnung zurück (Einträge ohne
/// Bezeichnung fallen weg); Abbrechen liefert `null`.
///
/// Per Knopf lässt sich ein Ziffernblock 0–9 erzeugen: Bereits mit
/// Signalen belegte Ziffern behalten ihre Zuweisungen, die übrigen
/// Einträge starten ohne Signal und zeigen im Editor den Hinweis
/// „Noch kein Signal zugewiesen“ (im Popup ausgegraut, bis ein
/// Signal zugewiesen wird).
Future<List<PopupEntry>?> showPopupEditorDialog(
  BuildContext context, {
  List<PopupEntry> initialEntries = const <PopupEntry>[],
}) {
  return showDialog<List<PopupEntry>>(
    context: context,
    builder: (context) => PopupEditorDialog(initialEntries: initialEntries),
  );
}

/// Der Popup-Einträge-Editor als Dialog (siehe
/// [showPopupEditorDialog]).
class PopupEditorDialog extends StatefulWidget {
  /// Einträge, mit denen der Editor startet (z. B. die aktuellen
  /// Einträge einer bestehenden Popup-Taste).
  final List<PopupEntry> initialEntries;

  const PopupEditorDialog({
    super.key,
    this.initialEntries = const <PopupEntry>[],
  });

  @override
  State<PopupEditorDialog> createState() => _PopupEditorDialogState();
}

/// Arbeitsstand eines Eintrags im Editor: sichtbarer Text im
/// eigenen Controller, alles Übrige als Feld. Farbe und Form werden
/// nur mitgeführt (der Dialog hat dafür keine eigenen Regler), damit
/// sie bei Übernehmen und Ziffernblock-Erzeugung erhalten bleiben.
class _PopupEntryDraft {
  final TextEditingController labelController;
  String? iconKey;
  int? colorValue;
  String buttonShape;
  IrCode? code;

  _PopupEntryDraft.fromEntry(PopupEntry entry)
    : labelController = TextEditingController(text: entry.label),
      iconKey = entry.iconKey,
      colorValue = entry.colorValue,
      buttonShape = entry.buttonShape,
      code = entry.code;

  _PopupEntryDraft.empty()
    : labelController = TextEditingController(),
      iconKey = null,
      colorValue = null,
      buttonShape = 'rounded',
      code = null;

  void dispose() {
    labelController.dispose();
  }

  /// Aktueller Eintrag; das Label kommt (getrimmt) aus dem Textfeld.
  PopupEntry toEntry() {
    return PopupEntry(
      label: labelController.text.trim(),
      iconKey: iconKey,
      colorValue: colorValue,
      buttonShape: buttonShape,
      code: code,
    );
  }
}

class _PopupEditorDialogState extends State<PopupEditorDialog> {
  late List<_PopupEntryDraft> _drafts;

  @override
  void initState() {
    super.initState();
    _drafts = <_PopupEntryDraft>[
      for (final entry in widget.initialEntries)
        _PopupEntryDraft.fromEntry(entry),
    ];
  }

  @override
  void dispose() {
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  /// Schnappschuss der aktuellen Eingaben als Eintragsliste – z. B.
  /// als Grundlage für die Ziffernblock-Voreinstellung, damit
  /// bereits zugewiesene Signale nicht verloren gehen.
  List<PopupEntry> _snapshotEntries() {
    return <PopupEntry>[for (final draft in _drafts) draft.toEntry()];
  }

  /// Ersetzt den Arbeitsstand durch [entries] (alte Controller
  /// werden entsorgt). Aufrufer umschließen das mit `setState`.
  void _replaceWithEntries(List<PopupEntry> entries) {
    for (final draft in _drafts) {
      draft.dispose();
    }
    _drafts = <_PopupEntryDraft>[
      for (final entry in entries) _PopupEntryDraft.fromEntry(entry),
    ];
  }

  /// Öffnet die Fullscreen-Symbolauswahl für den Eintrag an [index];
  /// bei Abbruch bleibt dessen Symbol unverändert.
  Future<void> _openIconPicker(int index) async {
    final draft = _drafts[index];
    final result = await showIconPickerPage(
      context,
      selectedKey: draft.iconKey,
      allowNone: true,
    );
    if (!mounted || result.cancelled) return;
    setState(() {
      draft.iconKey = result.key;
    });
  }

  /// Öffnet den Signal-Editor für den Eintrag an [index] und
  /// übernimmt bei Erfolg Bezeichnung, Symbol und Signal.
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
  }

  void _addEntry() {
    Haptics.tap();
    setState(() {
      _drafts.add(_PopupEntryDraft.empty());
    });
  }

  void _removeEntry(int index) {
    Haptics.tap();
    setState(() {
      _drafts.removeAt(index).dispose();
    });
  }

  /// Erzeugt den Ziffernblock 0–9 aus den aktuellen Werten:
  /// Ziffern mit bereits zugewiesenem Signal behalten es, alle
  /// übrigen Einträge werden durch die Ziffern ersetzt.
  void _applyDigitPreset() {
    Haptics.tap();
    final preset = popupDigitPresetEntries(_snapshotEntries());
    setState(() => _replaceWithEntries(preset));
  }

  /// Schließt mit den Einträgen (ohne leere Bezeichnungen).
  void _accept() {
    Haptics.press();
    final entries = <PopupEntry>[
      for (final draft in _drafts)
        if (draft.labelController.text.trim().isNotEmpty) draft.toEntry(),
    ];
    Navigator.of(context).pop(entries);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Popup-Tasten bearbeiten'),
      // Feste Breite + scrollbares Inneres statt einer
      // `shrinkWrap`-Liste in der Dialog-Spalte (siehe Projekt-
      // Stolperfalle zur intrinsischen Breite des AlertDialog).
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: _applyDigitPreset,
                    icon: const Icon(Icons.numbers, size: 18),
                    label: const Text('Ziffernblock 0–9'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _addEntry,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Taste hinzufügen'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_drafts.isEmpty)
                Text(
                  'Noch keine Einträge vorhanden. Füge eine Taste '
                  'hinzu oder erzeuge einen Ziffernblock 0–9.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                )
              else
                for (var i = 0; i < _drafts.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 8),
                  _buildEntryCard(i, scheme),
                ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _accept, child: const Text('Übernehmen')),
      ],
    );
  }

  /// Karte eines Eintrags: Bezeichnungsfeld, Symbol- und
  /// Signal-Buttons, Löschen – darunter der Hinweis, falls noch
  /// kein Signal zugewiesen ist.
  Widget _buildEntryCard(int index, ColorScheme scheme) {
    final draft = _drafts[index];
    final iconKey = draft.iconKey;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: draft.labelController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Bezeichnung',
                    hintText: 'z. B. 1, Ein/Aus, Lauter',
                    counterText: '',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Symbol ändern',
                onPressed: () => _openIconPicker(index),
                // Gewähltes Symbol direkt am Button zeigen (eigene
                // Glyphen über den Widget-Helfer), sonst das
                // Auswahl-Symbol. Bei Abbruch der Auswahl bleibt
                // die Anzeige unverändert.
                icon: iconKey != null && iconKey.isNotEmpty
                    ? IconCatalog.iconWidget(
                        iconKey,
                        size: 24,
                        color: scheme.onSurfaceVariant,
                      )
                    : Icon(
                        Icons.emoji_symbols_outlined,
                        color: scheme.onSurfaceVariant,
                      ),
              ),
              IconButton(
                tooltip: 'Signal bearbeiten',
                onPressed: () => _openSignalEditor(index),
                icon: Icon(
                  Icons.sensors,
                  color: draft.code != null
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
              IconButton(
                tooltip: 'Eintrag löschen',
                onPressed: () => _removeEntry(index),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          if (draft.code == null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Noch kein Signal zugewiesen',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
