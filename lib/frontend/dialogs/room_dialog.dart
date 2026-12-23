import 'package:material_ui/material_ui.dart';

import '../../backend/models/room.dart';
import '../screens/shared/icon_picker_screen.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import '../widgets/color_picker.dart';

/// Ergebnis des Raum-Dialogs.
class RoomDialogResult {
  final String name;
  final String iconKey;
  final int? colorValue;

  const RoomDialogResult({
    required this.name,
    required this.iconKey,
    this.colorValue,
  });
}

/// Optionale Farbmarkierungen für Raumkarten (Material-Farben;
/// dieselbe erweiterte Auswahl wie bei den Tasten-Presets).
const List<Color> kRoomColorChoices = <Color>[
  Color(0xFF3F51B5),
  Color(0xFF00897B),
  Color(0xFF43A047),
  Color(0xFFF59E0B),
  Color(0xFFF4511E),
  Color(0xFFE53935),
  Color(0xFFD81B60),
  Color(0xFF7C4DFF),
  Color(0xFF546E7A),
  Color(0xFFE91E63),
  Color(0xFF9C27B0),
  Color(0xFF673AB7),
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

/// Öffnet den Dialog zum Anlegen oder Bearbeiten eines Raums.
Future<RoomDialogResult?> showRoomDialog(
  BuildContext context, {
  Room? existing,
}) {
  return showDialog<RoomDialogResult>(
    context: context,
    builder: (context) => _RoomDialog(existing: existing),
  );
}

class _RoomDialog extends StatefulWidget {
  final Room? existing;

  const _RoomDialog({this.existing});

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  late final TextEditingController _nameController;
  late String _iconKey;
  int? _colorValue;

  /// Zuletzt gewählte eigene Farbe (nicht Teil des Ergebnisses, solange
  /// sie nicht über [_colorValue] ausgewählt ist); wird im Picker als
  /// Startwert und als eigener Farbpunkt wieder angezeigt.
  int? _customColorValue;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _iconKey = existing?.iconKey ?? 'sofa';
    if (!IconCatalog.allIcons.any((option) => option.key == _iconKey)) {
      _iconKey = 'other';
    }
    _colorValue = existing?.colorValue;
    if (_hasCustomColor) {
      _customColorValue = _colorValue;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  /// Öffnet die Fullscreen-Symbolauswahl; bei Abbruch bleibt [_iconKey]
  /// unverändert.
  Future<void> _openIconPicker() async {
    final result = await showIconPickerPage(context, selectedKey: _iconKey);
    if (!mounted || result.cancelled) return;
    setState(() => _iconKey = result.key ?? 'other');
  }

  /// Öffnet den Farb-Picker für eine eigene Farbe.
  ///
  /// Die gewählte Farbe wird als ARGB-Wert (`colorValue`) übernommen;
  /// bei Abbruch bleibt die bisherige Auswahl unverändert.
  Future<void> _openCustomColorPicker() async {
    final startValue = _customColorValue ?? _colorValue;
    final picked = await showColorPickerDialog(
      context,
      initialColor: startValue == null ? null : Color(startValue),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _customColorValue = picked.toARGB32();
      _colorValue = _customColorValue;
    });
  }

  /// Ob die aktuelle Farbe eine eigene (kein Preset) Farbe ist.
  bool get _hasCustomColor {
    final value = _colorValue;
    if (value == null) return false;
    return !kRoomColorChoices.any((color) => color.toARGB32() == value);
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte gib einen Namen für den Raum ein.');
      return;
    }
    if (name.length > 80) {
      setState(() => _error = 'Der Name darf höchstens 80 Zeichen lang sein.');
      return;
    }
    Haptics.press();
    Navigator.of(context).pop(
      RoomDialogResult(name: name, iconKey: _iconKey, colorValue: _colorValue),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Raum bearbeiten' : 'Neuer Raum'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: 'z. B. Wohnzimmer',
                  errorText: _error,
                  counterText: '',
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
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
              IconSelectionRow(
                icon: IconCatalog.roomIcon(_iconKey),
                iconKey: _iconKey,
                label: IconCatalog.labelForKey(_iconKey) ?? _iconKey,
                onTap: _openIconPicker,
              ),
              const SizedBox(height: 18),
              Text(
                'Farbe (optional)',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  _ColorDot(
                    color: null,
                    selected: _colorValue == null,
                    onTap: () => setState(() => _colorValue = null),
                  ),
                  for (final color in kRoomColorChoices)
                    _ColorDot(
                      color: color,
                      selected: _colorValue == color.toARGB32(),
                      onTap: () =>
                          setState(() => _colorValue = color.toARGB32()),
                    ),
                  _CustomColorDot(
                    customColor: _customColorValue == null
                        ? null
                        : Color(_customColorValue!),
                    selected:
                        _customColorValue != null &&
                        _colorValue == _customColorValue,
                    onTap: _openCustomColorPicker,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(isEditing ? 'Speichern' : 'Anlegen'),
        ),
      ],
    );
  }
}

class _ColorDot extends StatelessWidget {
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: color == null ? 'Keine Farbe' : 'Farbe wählen',
      child: InkWell(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        customBorder: const CircleBorder(),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? scheme.surfaceContainerHighest,
            border: Border.all(
              color: selected ? scheme.onSurface : scheme.outlineVariant,
              width: selected ? 3 : 1,
            ),
          ),
          child: color == null
              ? Icon(
                  Icons.format_color_reset,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                )
              : selected
              ? Icon(
                  Icons.check,
                  size: 18,
                  color: (color?.computeLuminance() ?? 0) > 0.55
                      ? Colors.black
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

/// Auswahlpunkt für eine eigene Farbe (öffnet den Farb-Picker).
///
/// Ohne eigene Farbe zeigt der Punkt einen Mischfarben-Verlauf mit
/// Paletten-Symbol; mit eigener Farbe zeigt er diese (mit Auswahl-Rahmen
/// und Häkchen, wenn sie gewählt ist) und öffnet den Picker erneut.
class _CustomColorDot extends StatelessWidget {
  final Color? customColor;
  final bool selected;
  final VoidCallback onTap;

  const _CustomColorDot({
    required this.customColor,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = customColor != null
        ? 'Eigene Farbe ändern'
        : 'Eigene Farbe wählen';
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
          customBorder: const CircleBorder(),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: customColor,
              gradient: customColor == null
                  ? const SweepGradient(
                      colors: <Color>[
                        Color(0xFFE53935),
                        Color(0xFFFDD835),
                        Color(0xFF43A047),
                        Color(0xFF00ACC1),
                        Color(0xFF3949AB),
                        Color(0xFFD81B60),
                        Color(0xFFE53935),
                      ],
                    )
                  : null,
              border: Border.all(
                color: selected ? scheme.onSurface : scheme.outlineVariant,
                width: selected ? 3 : 1,
              ),
            ),
            child: selected
                ? Icon(
                    Icons.check,
                    size: 18,
                    color: (customColor?.computeLuminance() ?? 0) > 0.55
                        ? Colors.black
                        : Colors.white,
                  )
                : customColor == null
                ? const Icon(Icons.palette, size: 18, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}
