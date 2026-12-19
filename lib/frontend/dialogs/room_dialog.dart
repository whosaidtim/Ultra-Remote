import 'package:material_ui/material_ui.dart';

import '../../backend/models/room.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import '../widgets/icon_picker.dart';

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

/// Optionale Farbmarkierungen für Raumkarten.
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
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _iconKey = existing?.iconKey ?? 'sofa';
    if (!IconCatalog.roomIcons.any((option) => option.key == _iconKey)) {
      _iconKey = 'other';
    }
    _colorValue = existing?.colorValue;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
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
                autofocus: true,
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
              Text('Symbol', style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 10),
              IconPickerGrid(
                options: IconCatalog.roomIcons,
                selectedKey: _iconKey,
                onChanged: (key) => setState(() => _iconKey = key ?? 'other'),
              ),
              const SizedBox(height: 18),
              Text('Farbe (optional)', style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant)),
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
                      onTap: () => setState(() => _colorValue = color.toARGB32()),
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

  const _ColorDot({required this.color, required this.selected, required this.onTap});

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
              ? Icon(Icons.format_color_reset, size: 18, color: scheme.onSurfaceVariant)
              : selected
                  ? const Icon(Icons.check, size: 18, color: Colors.white)
                  : null,
        ),
      ),
    );
  }
}
