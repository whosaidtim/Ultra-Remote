import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/exchange/ultraremote_codec.dart';
import '../../../backend/exchange/ultraremote_service.dart';
import '../../../backend/flipper/flipper_ir_parser.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/models/room.dart';
import '../../dialogs/common_dialogs.dart';
import '../../dialogs/flipper_import_dialog.dart';
import '../../dialogs/import_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../utils/export_files.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';

/// Import, Export und Teilen von `.ultraremote`-Dateien sowie Flipper-`.ir`-Import.
class ExchangeScreen extends ConsumerStatefulWidget {
  const ExchangeScreen({super.key});

  @override
  ConsumerState<ExchangeScreen> createState() => _ExchangeScreenState();
}

class _ExchangeScreenState extends ConsumerState<ExchangeScreen> {
  final Set<String> _selected = <String>{};
  bool _busy = false;

  Future<({String name, String content})?> _pickTextFile() async {
    try {
      final files = await FilePicker.pickFiles(dialogTitle: 'Datei auswählen');
      if (files.isEmpty) return null;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final content = utf8.decode(bytes);
      return (name: file.name, content: content);
    } on FormatException {
      if (mounted) {
        showAppSnackBar(
          context,
          'Die Datei ist keine gültige Textdatei (UTF-8).',
          error: true,
        );
      }
      return null;
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Die Datei konnte nicht gelesen werden.',
          error: true,
        );
      }
      return null;
    }
  }

  Future<void> _shareJson({
    required String json,
    required String fileName,
    required String title,
  }) async {
    try {
      final ok = await shareUltraRemoteJson(
        ref,
        json: json,
        fileName: fileName,
        title: title,
      );
      if (!ok && mounted) {
        showAppSnackBar(
          context,
          'Teilen ist auf diesem Gerät nicht verfügbar. Nutze „Speichern“.',
          error: true,
        );
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'Teilen ist fehlgeschlagen.', error: true);
      }
    }
  }

  Future<void> _saveJson({required String json, required String fileName}) async {
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Speichern unter',
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(json)),
        mimeType: UltraRemoteCodec.mimeType,
      );
      if (uri != null && mounted) {
        showAppSnackBar(context, 'Datei „$fileName“ gespeichert.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Die Datei konnte nicht gespeichert werden.',
          error: true,
        );
      }
    }
  }

  Future<void> _exportFull({required bool share}) async {
    if (_busy) return;
    setState(() => _busy = true);
    Haptics.tap();
    try {
      final json = await ref.read(exchangeServiceProvider).exportFullJson();
      final fileName = UltraRemoteService.fileNameForFullExport();
      if (!mounted) return;
      if (share) {
        await _shareJson(json: json, fileName: fileName, title: 'Ultra Remote Sicherung');
      } else {
        await _saveJson(json: json, fileName: fileName);
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'Die Sicherung konnte nicht erstellt werden.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportSelected(
    List<RemoteDevice> remotes, {
    required bool share,
  }) async {
    if (_busy) return;
    if (_selected.isEmpty) {
      showAppSnackBar(context, 'Bitte wähle mindestens eine Fernbedienung aus.');
      return;
    }
    setState(() => _busy = true);
    Haptics.tap();
    try {
      final service = ref.read(exchangeServiceProvider);
      final json = await service.exportRemotesJson(_selected.toList());
      final String fileName;
      if (_selected.length == 1) {
        final remote = remotes.firstWhere((r) => r.id == _selected.first);
        fileName = UltraRemoteService.fileNameForRemote(remote);
      } else {
        fileName = 'UltraRemote_Auswahl_${_selected.length}.ultraremote';
      }
      if (!mounted) return;
      if (share) {
        await _shareJson(json: json, fileName: fileName, title: 'Fernbedienung teilen');
      } else {
        await _saveJson(json: json, fileName: fileName);
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'Der Export ist fehlgeschlagen.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importUltraRemote() async {
    final picked = await _pickTextFile();
    if (picked == null || !mounted) return;
    final result = await showUltraRemoteImportDialog(
      context,
      ref,
      fileName: picked.name,
      content: picked.content,
    );
    if (result == null || !mounted) return;
    await showImportResultDialog(context, result);
  }

  Future<void> _importFlipper() async {
    final picked = await _pickTextFile();
    if (picked == null || !mounted) return;
    final FlipperIrFile parsed;
    try {
      parsed = FlipperIrParser.parse(picked.content);
    } on FlipperParseException catch (error) {
      await showInfoDialog(
        context,
        title: 'Flipper-Datei nicht lesbar',
        message: error.message,
      );
      return;
    }
    if (!mounted) return;
    final rooms = await ref.read(roomRepositoryProvider).getRooms();
    if (!mounted) return;
    final result = await showFlipperImportDialog(
      context,
      ref,
      file: parsed,
      fileName: picked.name,
      rooms: rooms,
    );
    if (result == null || !mounted) return;
    final router = GoRouter.of(context);
    final skippedText = result.skippedCount > 0
        ? ' ${result.skippedCount} ${result.skippedCount == 1 ? 'Signal wurde' : 'Signale wurden'} übersprungen.'
        : '';
    showAppSnackBar(
      context,
      '„${result.remote.device.name}“ mit ${result.importedCount} ${result.importedCount == 1 ? 'Taste' : 'Tasten'} importiert.$skippedText',
      action: SnackBarAction(
        label: 'Öffnen',
        onPressed: () => router.push('/remote/${result.remote.device.id}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final remotesAsync = ref.watch(allRemotesProvider);
    final remotes = remotesAsync.value ?? const <RemoteDevice>[];
    final rooms = ref.watch(roomsProvider).value ?? const <Room>[];
    final roomNames = <String, String>{for (final room in rooms) room.id: room.name};
    final sortedRemotes = List<RemoteDevice>.of(remotes)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    // Auswahl bereinigen, falls Fernbedienungen gelöscht wurden.
    _selected.removeWhere((id) => remotes.every((remote) => remote.id != id));

    return Scaffold(
      appBar: AppBar(title: const Text('Import & Export')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: <Widget>[
          // -----------------------------------------------------------
          // Vollständige Sicherung
          // -----------------------------------------------------------
          _Section(
            title: 'Sicherung (alle Daten)',
            icon: Icons.backup_outlined,
            children: <Widget>[
              Text(
                'Exportiert alle Räume, Fernbedienungen mit Tasten und Makros in eine '
                'einzige .ultraremote-Datei (JSON).',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _exportFull(share: true),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text('Teilen'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _exportFull(share: false),
                    icon: const Icon(Icons.save_alt, size: 18),
                    label: const Text('Speichern'),
                  ),
                ],
              ),
            ],
          ),

          // -----------------------------------------------------------
          // Einzelne Fernbedienungen
          // -----------------------------------------------------------
          _Section(
            title: 'Fernbedienungen exportieren',
            icon: Icons.settings_remote,
            children: <Widget>[
              Text(
                'Wähle einzelne Fernbedienungen aus, um sie zu teilen oder zu speichern.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 8),
              if (sortedRemotes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Noch keine Fernbedienungen vorhanden.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              else ...<Widget>[
                Row(
                  children: <Widget>[
                    TextButton(
                      onPressed: () {
                        Haptics.tap();
                        setState(() {
                          if (_selected.length == sortedRemotes.length) {
                            _selected.clear();
                          } else {
                            _selected
                              ..clear()
                              ..addAll(sortedRemotes.map((r) => r.id));
                          }
                        });
                      },
                      child: Text(
                        _selected.length == sortedRemotes.length
                            ? 'Auswahl aufheben'
                            : 'Alle auswählen',
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${_selected.length} ausgewählt',
                      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
                for (final remote in sortedRemotes)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _selected.contains(remote.id),
                    onChanged: (checked) {
                      Haptics.tap();
                      setState(() {
                        if (checked == true) {
                          _selected.add(remote.id);
                        } else {
                          _selected.remove(remote.id);
                        }
                      });
                    },
                    secondary: Icon(
                      IconCatalog.deviceIcon(remote.iconKey),
                      color: scheme.onSurfaceVariant,
                    ),
                    title: Text(
                      remote.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      remote.roomId == null
                          ? 'Startbildschirm'
                          : 'Raum: ${roomNames[remote.roomId] ?? 'Unbekannt'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: _busy || _selected.isEmpty
                          ? null
                          : () => _exportSelected(sortedRemotes, share: true),
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Auswahl teilen'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || _selected.isEmpty
                          ? null
                          : () => _exportSelected(sortedRemotes, share: false),
                      icon: const Icon(Icons.save_alt, size: 18),
                      label: const Text('Auswahl speichern'),
                    ),
                  ],
                ),
              ],
            ],
          ),

          // -----------------------------------------------------------
          // Import
          // -----------------------------------------------------------
          _Section(
            title: 'Importieren (.ultraremote)',
            icon: Icons.file_download_outlined,
            children: <Widget>[
              Text(
                'Öffnet eine .ultraremote-Datei, zeigt eine Vorschau und fügt die '
                'enthaltenen Fernbedienungen, Makros und Räume hinzu.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _importUltraRemote,
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Datei auswählen'),
              ),
            ],
          ),

          // -----------------------------------------------------------
          // Flipper
          // -----------------------------------------------------------
          _Section(
            title: 'Flipper Zero (.ir) importieren',
            icon: Icons.memory,
            children: <Widget>[
              Text(
                'Liest eine Flipper-.ir-Datei nach dem offiziellen Standard und legt '
                'daraus eine neue Fernbedienung mit deutschen Tastennamen an. '
                'Unterstützt werden NEC, NECext, NEC42, Samsung32, RC5/RC5X, RC6, '
                'SIRC, Kaseikyo, Pioneer, RCA und Raw-Signale.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _importFlipper,
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Flipper-.ir-Datei auswählen'),
              ),
            ],
          ),

          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.info_outline, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tipp: Tippst du eine .ultraremote-Datei im Dateimanager an, schlägt '
                    'Android Ultra Remote direkt zum Öffnen vor.',
                    style: TextStyle(fontSize: 12.5, height: 1.35, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _Section({required this.title, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 16, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
