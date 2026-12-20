import 'package:material_ui/material_ui.dart';

import '../../backend/models/remote_device.dart';
import '../../backend/models/room.dart';
import '../screens/shared/icon_picker_screen.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Ergebnis des Dialogs „Fernbedienung anlegen/bearbeiten“.
class RemoteDialogResult {
  final String name;
  final DeviceCategory category;
  final String iconKey;
  final String? brand;
  final String? model;
  final String? roomId;
  final bool isFavorite;

  const RemoteDialogResult({
    required this.name,
    required this.category,
    required this.iconKey,
    required this.isFavorite,
    this.brand,
    this.model,
    this.roomId,
  });
}

/// Öffnet den Dialog zum Anlegen oder Bearbeiten einer Fernbedienung.
Future<RemoteDialogResult?> showRemoteDialog(
  BuildContext context, {
  RemoteDevice? existing,
  String? initialRoomId,
  List<Room> rooms = const <Room>[],
}) {
  return showDialog<RemoteDialogResult>(
    context: context,
    builder: (context) => _RemoteDialog(
      existing: existing,
      initialRoomId: initialRoomId,
      rooms: rooms,
    ),
  );
}

class _RemoteDialog extends StatefulWidget {
  final RemoteDevice? existing;
  final String? initialRoomId;
  final List<Room> rooms;

  const _RemoteDialog({this.existing, this.initialRoomId, required this.rooms});

  @override
  State<_RemoteDialog> createState() => _RemoteDialogState();
}

class _RemoteDialogState extends State<_RemoteDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _brandController;
  late final TextEditingController _modelController;
  late DeviceCategory _category;
  late String _iconKey;
  late bool _isFavorite;
  String? _roomId;
  bool _iconTouched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _brandController = TextEditingController(text: existing?.brand ?? '');
    _modelController = TextEditingController(text: existing?.model ?? '');
    _category = existing?.category ?? DeviceCategory.tv;
    _iconKey = existing?.iconKey ?? _category.iconKey;
    _isFavorite = existing?.isFavorite ?? false;
    _roomId = existing != null ? existing.roomId : widget.initialRoomId;
    if (widget.rooms.every((room) => room.id != _roomId)) _roomId = null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  /// Öffnet die Fullscreen-Symbolauswahl; bei Abbruch bleibt [_iconKey]
  /// unverändert. Eine gewählte Auswahl gilt als „berührt“ ([_iconTouched]),
  /// damit ein späterer Kategorie-Wechsel sie nicht überschreibt.
  Future<void> _openIconPicker() async {
    final result = await showIconPickerPage(context, selectedKey: _iconKey);
    if (!mounted || result.cancelled) return;
    setState(() {
      _iconTouched = true;
      _iconKey = result.key ?? _category.iconKey;
    });
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte gib einen Namen für die Fernbedienung ein.');
      return;
    }
    if (name.length > 120) {
      setState(() => _error = 'Der Name darf höchstens 120 Zeichen lang sein.');
      return;
    }
    Haptics.press();
    Navigator.of(context).pop(
      RemoteDialogResult(
        name: name,
        category: _category,
        iconKey: _iconKey,
        brand: _brandController.text.trim().isEmpty ? null : _brandController.text.trim(),
        model: _modelController.text.trim().isEmpty ? null : _modelController.text.trim(),
        roomId: _roomId,
        isFavorite: _isFavorite,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isEditing = widget.existing != null;
    Room? selectedRoom;
    for (final room in widget.rooms) {
      if (room.id == _roomId) selectedRoom = room;
    }
    return AlertDialog(
      title: Text(isEditing ? 'Fernbedienung bearbeiten' : 'Neue Fernbedienung'),
      content: SizedBox(
        width: 440,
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
                  hintText: 'z. B. Wohnzimmer-TV',
                  errorText: _error,
                  counterText: '',
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              // M3-DropdownMenu: Das Symbol steht als leadingIcon im Menü-Eintrag
              // und über das Feld-`leadingIcon` auch im geschlossenen Zustand.
              DropdownMenu<DeviceCategory>(
                initialSelection: _category,
                expandedInsets: EdgeInsets.zero,
                enableFilter: false,
                leadingIcon: Icon(IconCatalog.deviceIcon(_category.iconKey), size: 18),
                label: const Text('Kategorie'),
                dropdownMenuEntries: <DropdownMenuEntry<DeviceCategory>>[
                  for (final category in DeviceCategory.values)
                    DropdownMenuEntry<DeviceCategory>(
                      value: category,
                      label: category.label,
                      leadingIcon: Icon(IconCatalog.deviceIcon(category.iconKey), size: 18),
                    ),
                ],
                onSelected: (category) {
                  if (category == null) return;
                  setState(() {
                    _category = category;
                    if (!_iconTouched) _iconKey = category.iconKey;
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
                      decoration: const InputDecoration(
                        labelText: 'Marke (optional)',
                        hintText: 'z. B. Samsung',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _modelController,
                      decoration: const InputDecoration(
                        labelText: 'Modell (optional)',
                        hintText: 'z. B. UE55',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DropdownMenu<String?>(
                initialSelection: _roomId,
                expandedInsets: EdgeInsets.zero,
                enableFilter: false,
                leadingIcon: Icon(
                  selectedRoom == null
                      ? Icons.home_outlined
                      : IconCatalog.roomIcon(selectedRoom.iconKey),
                  size: 18,
                ),
                label: const Text('Ort'),
                dropdownMenuEntries: <DropdownMenuEntry<String?>>[
                  const DropdownMenuEntry<String?>(
                    value: null,
                    label: 'Startbildschirm',
                    leadingIcon: Icon(Icons.home_outlined, size: 18),
                  ),
                  for (final room in widget.rooms)
                    DropdownMenuEntry<String?>(
                      value: room.id,
                      label: room.name,
                      leadingIcon: Icon(IconCatalog.roomIcon(room.iconKey), size: 18),
                    ),
                ],
                onSelected: (value) => setState(() => _roomId = value),
              ),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Oben anheften'),
                subtitle: const Text('Als Favorit auf dem Startbildschirm anzeigen'),
                value: _isFavorite,
                onChanged: (value) {
                  Haptics.tap();
                  setState(() => _isFavorite = value);
                },
              ),
              const SizedBox(height: 6),
              Text(
                'Symbol',
                style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              IconSelectionRow(
                icon: IconCatalog.deviceIcon(_iconKey),
                iconKey: _iconKey,
                label: IconCatalog.labelForKey(_iconKey) ?? _iconKey,
                onTap: _openIconPicker,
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
