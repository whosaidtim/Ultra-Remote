import 'package:material_ui/material_ui.dart';

import '../../backend/models/macro.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import '../widgets/icon_picker.dart';

/// Ergebnis des Makro-Dialogs.
class MacroDialogResult {
  final String name;
  final String iconKey;
  final String? description;

  const MacroDialogResult({
    required this.name,
    required this.iconKey,
    this.description,
  });
}

/// Dialog zum Anlegen oder Bearbeiten eines Makros (Name, Symbol, Beschreibung).
Future<MacroDialogResult?> showMacroDialog(
  BuildContext context, {
  Macro? existing,
}) {
  return showDialog<MacroDialogResult>(
    context: context,
    builder: (context) => _MacroDialog(existing: existing),
  );
}

class _MacroDialog extends StatefulWidget {
  final Macro? existing;

  const _MacroDialog({this.existing});

  @override
  State<_MacroDialog> createState() => _MacroDialogState();
}

class _MacroDialogState extends State<_MacroDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late String _iconKey;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descriptionController = TextEditingController(text: existing?.description ?? '');
    _iconKey = existing?.iconKey ?? 'movie';
    if (!IconCatalog.macroIcons.any((option) => option.key == _iconKey)) {
      _iconKey = 'movie';
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte gib einen Namen für das Makro ein.');
      return;
    }
    if (name.length > 120) {
      setState(() => _error = 'Der Name darf höchstens 120 Zeichen lang sein.');
      return;
    }
    Haptics.press();
    final description = _descriptionController.text.trim();
    Navigator.of(context).pop(
      MacroDialogResult(
        name: name,
        iconKey: _iconKey,
        description: description.isEmpty ? null : description,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isEditing = widget.existing != null;
    return AlertDialog(
      title: Text(isEditing ? 'Makro bearbeiten' : 'Neues Makro'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _nameController,
                autofocus: !isEditing,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Name',
                  hintText: 'z. B. Filmabend',
                  errorText: _error,
                  counterText: '',
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _descriptionController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Beschreibung (optional)',
                  hintText: 'z. B. TV an, Soundbar an, Eingang HDMI 1',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Symbol',
                style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              IconPickerGrid(
                options: IconCatalog.macroIcons,
                selectedKey: _iconKey,
                onChanged: (key) => setState(() => _iconKey = key ?? 'movie'),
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
