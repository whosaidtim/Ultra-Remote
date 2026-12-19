import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/exchange/ultraremote_codec.dart';
import '../../backend/exchange/ultraremote_service.dart';
import '../../backend/models/ultra_remote_package.dart';
import '../providers/app_providers.dart';
import '../utils/haptics.dart';

/// Zeigt eine Importvorschau für den Inhalt einer `.ultraremote`-Datei und
/// importiert sie nach Bestätigung.
///
/// Liefert das Import-Ergebnis oder `null` bei Abbruch bzw. Fehler.
Future<UltraRemoteImportResult?> showUltraRemoteImportDialog(
  BuildContext context,
  WidgetRef ref, {
  required String fileName,
  required String content,
}) {
  return showDialog<UltraRemoteImportResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ImportDialog(fileName: fileName, content: content),
  );
}

/// Zeigt das Ergebnis eines Imports als Dialog.
Future<void> showImportResultDialog(
  BuildContext context,
  UltraRemoteImportResult result,
) {
  final names = result.remoteNames;
  final buffer = StringBuffer(result.summary)..write('.');
  if (names.isNotEmpty) {
    buffer.write('\n\n');
    for (final name in names.take(12)) {
      buffer.write('• $name\n');
    }
    if (names.length > 12) {
      buffer.write('… und ${names.length - 12} weitere');
    }
  }
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.check_circle_outline),
      title: const Text('Import abgeschlossen'),
      content: SingleChildScrollView(child: Text(buffer.toString().trim())),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

class _ImportDialog extends ConsumerStatefulWidget {
  final String fileName;
  final String content;

  const _ImportDialog({required this.fileName, required this.content});

  @override
  ConsumerState<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<_ImportDialog> {
  UltraRemotePackage? _package;
  String? _decodeError;
  String? _importError;
  bool _asCopy = false;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    try {
      _package = ref.read(exchangeServiceProvider).codec.decode(widget.content);
    } on UltraRemoteFormatException catch (error) {
      _decodeError = error.message;
    } catch (_) {
      _decodeError = 'Die Datei konnte nicht gelesen werden.';
    }
  }

  Future<void> _import() async {
    Haptics.press();
    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final result = await ref.read(exchangeServiceProvider).importJson(
            widget.content,
            asCopy: _asCopy,
          );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on UltraRemoteFormatException catch (error) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = 'Beim Importieren ist ein Fehler aufgetreten.';
      });
    }
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)}.${local.year} ${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_decodeError != null) {
      return AlertDialog(
        icon: Icon(Icons.error_outline, color: scheme.error),
        title: const Text('Import nicht möglich'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  widget.fileName,
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Text(_decodeError!),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      );
    }

    final package = _package!;
    final remotes = package.remotes;
    final macros = package.macros;
    final rooms = package.rooms;

    return AlertDialog(
      icon: const Icon(Icons.file_download_outlined),
      title: const Text('Importvorschau'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${widget.fileName} · ${package.scope == UltraRemoteScope.full ? 'Vollständige Sicherung' : 'Auswahl'} · ${_formatDate(package.exportedAt)}',
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              _CountRow(
                icon: Icons.settings_remote,
                text: remotes.length == 1 ? '1 Fernbedienung' : '${remotes.length} Fernbedienungen',
              ),
              _CountRow(
                icon: Icons.playlist_play,
                text: macros.length == 1 ? '1 Makro' : '${macros.length} Makros',
              ),
              _CountRow(
                icon: Icons.meeting_room_outlined,
                text: rooms.length == 1 ? '1 Raum' : '${rooms.length} Räume',
              ),
              if (remotes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final remote in remotes.take(6))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(
                            '• ${remote.device.name} (${remote.keys.length} ${remote.keys.length == 1 ? 'Taste' : 'Tasten'})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      if (remotes.length > 6)
                        Text(
                          '… und ${remotes.length - 6} weitere',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                'Vorhandene Einträge mit derselben ID werden aktualisiert, neue kommen hinzu. Es wird nichts gelöscht.',
                style: TextStyle(fontSize: 12.5, height: 1.35, color: scheme.onSurfaceVariant),
              ),
              if (remotes.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Als Kopie importieren'),
                  subtitle: const Text('Neue IDs und Namenszusatz „(Kopie)“ – Originale bleiben unverändert.'),
                  value: _asCopy,
                  onChanged: _importing
                      ? null
                      : (value) {
                          Haptics.tap();
                          setState(() => _asCopy = value);
                        },
                ),
              ],
              if (_importError != null) ...<Widget>[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _importError!,
                    style: TextStyle(color: scheme.onErrorContainer, fontSize: 13.5),
                  ),
                ),
              ],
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

class _CountRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _CountRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 10),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
