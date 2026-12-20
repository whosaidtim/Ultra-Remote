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
import '../../widgets/icon_picker.dart';

/// Editor einer Fernbedienung: Details (Name, Kategorie, Ort, Symbol) und
/// Tastenverwaltung (hinzufügen, bearbeiten, löschen, umsortieren).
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
  DeviceCategory _category = DeviceCategory.tv;
  String _iconKey = 'tv';
  bool _isFavorite = false;
  String? _roomId;
  bool _initialized = false;
  bool _saving = false;
  String? _nameError;

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _modelController.dispose();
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
  }

  Future<void> _save(RemoteDevice device) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Bitte gib einen Namen für die Fernbedienung ein.');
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
        brand: _brandController.text.trim().isEmpty ? null : _brandController.text.trim(),
        clearBrand: _brandController.text.trim().isEmpty,
        model: _modelController.text.trim().isEmpty ? null : _modelController.text.trim(),
        clearModel: _modelController.text.trim().isEmpty,
        roomId: _roomId,
        clearRoom: _roomId == null,
        isFavorite: _isFavorite,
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
        await repository.addKey(
          remoteId: widget.remoteId,
          label: result.label,
          iconKey: result.iconKey,
          code: result.code,
        );
        if (mounted) showAppSnackBar(context, 'Taste „${result.label}“ hinzugefügt.');
      } else {
        await repository.updateKey(
          existing.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            code: result.code,
          ),
        );
        if (mounted) showAppSnackBar(context, 'Taste „${result.label}“ gespeichert.');
      }
    } on ArgumentError catch (error) {
      if (mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  Future<void> _deleteKey(IrKey key) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Taste löschen?',
      message: 'Die Taste „${key.label}“ wird aus dieser Fernbedienung entfernt.',
    );
    if (!confirmed || !mounted) return;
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

    Future<void> reorder(int oldIndex, int newIndex) async {
      final ids = keys.map((k) => k.id).toList();
      final moved = ids.removeAt(oldIndex);
      ids.insert(newIndex, moved);
      await ref.read(remoteRepositoryProvider).reorderKeys(widget.remoteId, ids);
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
                        if (_iconKey == previousDefault) _iconKey = value.iconKey;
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
                          decoration: const InputDecoration(labelText: 'Modell'),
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
                  IconPickerGrid(
                    options: IconCatalog.deviceIcons,
                    selectedKey: _iconKey,
                    onChanged: (key) => setState(() => _iconKey = key ?? _category.iconKey),
                  ),
                ],
              ),
            ),
          ),

          // -----------------------------------------------------------
          // Tasten
          // -----------------------------------------------------------
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 22, 6, 8),
            child: Row(
              children: <Widget>[
                Text(
                  'Tasten',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                Text(
                  '${keys.length}',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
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
                  'Pronto-HEX oder Raw-Timings – mit Validierung und „Signal testen“.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: keys.length,
              onReorderItem: reorder,
              itemBuilder: (context, index) {
                final key = keys[index];
                return Card(
                  key: ValueKey<String>('edit-key-${key.id}'),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
                    child: Row(
                      children: <Widget>[
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                            child: Icon(Icons.drag_handle, color: scheme.onSurfaceVariant),
                          ),
                        ),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            IconCatalog.keyIcon(key.iconKey) ?? Icons.touch_app,
                            size: 20,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                key.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                IrCodeDescriber.describe(key.code),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bearbeiten',
                          onPressed: () => _openSignalEditor(existing: key),
                          icon: const Icon(Icons.edit_outlined, size: 20),
                        ),
                        IconButton(
                          tooltip: 'Löschen',
                          onPressed: () => _deleteKey(key),
                          icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
