import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/flipper/flipper_importer.dart';
import '../../backend/flipper/flipper_ir_parser.dart';
import '../../backend/flipper/flipper_signal_converter.dart';
import '../../backend/ir/ir_validation_exception.dart';
import '../../backend/models/remote_device.dart';
import '../../backend/models/room.dart';
import '../providers/app_providers.dart';
import '../utils/haptics.dart';

/// Zeigt eine Vorschau für eine Flipper-`.ir`-Datei und importiert sie als
/// neue Fernbedienung. Liefert `null` bei Abbruch.
Future<FlipperImportResult?> showFlipperImportDialog(
  BuildContext context,
  WidgetRef ref, {
  required FlipperIrFile file,
  required String fileName,
  required List<Room> rooms,
}) {
  return showDialog<FlipperImportResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _FlipperImportDialog(
      file: file,
      fileName: fileName,
      rooms: rooms,
    ),
  );
}

class _FlipperImportDialog extends ConsumerStatefulWidget {
  final FlipperIrFile file;
  final String fileName;
  final List<Room> rooms;

  const _FlipperImportDialog({
    required this.file,
    required this.fileName,
    required this.rooms,
  });

  @override
  ConsumerState<_FlipperImportDialog> createState() => _FlipperImportDialogState();
}

class _FlipperImportDialogState extends ConsumerState<_FlipperImportDialog> {
  late final TextEditingController _nameController;
  late final List<String> _skippedPreview;
  DeviceCategory _category = DeviceCategory.tv;
  String? _roomId;
  String? _error;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: FlipperImporter.remoteNameFromFileName(widget.fileName),
    );
    final skipped = <String>[];
    for (final signal in widget.file.signals) {
      try {
        FlipperSignalConverter.toIrCode(signal);
      } on IrValidationException catch (error) {
        skipped.add('${signal.name}: ${error.message}');
      }
    }
    _skippedPreview = skipped;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  int get _supportedCount => widget.file.signals.length - _skippedPreview.length;

  Future<void> _import() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte gib einen Namen für die Fernbedienung ein.');
      return;
    }
    if (name.length > 120) {
      setState(() => _error = 'Der Name darf höchstens 120 Zeichen lang sein.');
      return;
    }
    setState(() {
      _importing = true;
      _error = null;
    });
    Haptics.press();
    try {
      final result = FlipperImporter.buildRemote(
        file: widget.file,
        remoteName: name,
        category: _category,
        roomId: _roomId,
      );
      if (result.importedCount == 0) {
        setState(() {
          _importing = false;
          _error = 'Keines der Signale in dieser Datei wird unterstützt. '
              'Es wurde keine Fernbedienung angelegt.';
        });
        return;
      }
      await ref.read(remoteRepositoryProvider).upsertRemoteWithKeys(result.remote);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _error = error is ArgumentError
            ? '${error.message}'
            : 'Die Fernbedienung konnte nicht gespeichert werden.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = widget.file.signals.length;

    return AlertDialog(
      icon: const Icon(Icons.memory),
      title: const Text('Flipper-.ir importieren'),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${widget.fileName} · Version ${widget.file.version}',
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _supportedCount == total
                      ? 'Alle $total Signale können übernommen werden.'
                      : '$_supportedCount von $total Signalen werden übernommen, '
                          '${_skippedPreview.length} übersprungen.',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
              if (_skippedPreview.isNotEmpty) ...<Widget>[
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    title: Text(
                      'Übersprungene Signale (${_skippedPreview.length})',
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    children: <Widget>[
                      for (final entry in _skippedPreview)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '• $entry',
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: 'Name der Fernbedienung',
                  errorText: _error,
                  counterText: '',
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
              const SizedBox(height: 12),
              DropdownMenu<DeviceCategory>(
                initialSelection: _category,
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
                  if (value != null) setState(() => _category = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownMenu<String?>(
                key: ValueKey<String>('flipper-room-${_roomId ?? 'home'}'),
                initialSelection: _roomId,
                expandedInsets: EdgeInsets.zero,
                enableFilter: false,
                label: const Text('Ort'),
                dropdownMenuEntries: <DropdownMenuEntry<String?>>[
                  const DropdownMenuEntry<String?>(
                    value: null,
                    label: 'Startbildschirm',
                  ),
                  for (final room in widget.rooms)
                    DropdownMenuEntry<String?>(
                      value: room.id,
                      label: room.name,
                    ),
                ],
                onSelected: (value) => setState(() => _roomId = value),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _importing ? null : () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton.icon(
          onPressed: _importing ? null : _import,
          icon: _importing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.file_download_outlined, size: 18),
          label: const Text('Importieren'),
        ),
      ],
    );
  }
}
