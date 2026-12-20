import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/exchange/ultraremote_codec.dart';
import '../../../backend/exchange/ultraremote_service.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/common_dialogs.dart';
import '../../dialogs/export_dialog.dart';
import '../../dialogs/import_dialog.dart';
import '../../providers/app_providers.dart';
import '../../utils/export_files.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';

/// Import und Export von `.ultraremote`-Dateien mit je einem Einstieg:
/// Der Export-Button fragt zuerst die Art ab (vollständiges Backup oder
/// einzelne Geräte) und öffnet danach das Export-Popup
/// (`showExportDialog`), in dem Auswahl, Teilen und Speichern stattfinden;
/// der Import-Button startet den Smart-Flow, bei dem das Format
/// automatisch erkannt wird (Ultra Remote, IR-Blaster/iodn oder
/// Flipper-`.ir`).
class ExchangeScreen extends ConsumerStatefulWidget {
  const ExchangeScreen({super.key});

  @override
  ConsumerState<ExchangeScreen> createState() => _ExchangeScreenState();
}

/// Art eines Exports, gewählt über den einzigen Export-Button.
enum _ExportKind {
  /// Alle Daten (Räume, Fernbedienungen, Makros).
  full,

  /// Nur die im Export-Popup ausgewählten Fernbedienungen.
  selected,
}

/// Kleines Anker-Popup am Info-Button der Import-Sektion (gleiches
/// Muster wie beim TV-Killer): zeigt die unterstützten
/// Import-Formate direkt unter dem Button.
void _showImportFormatsInfo(
  BuildContext context,
  BuildContext anchorContext,
) {
  final scheme = Theme.of(context).colorScheme;
  Haptics.tap();
  final renderObject = anchorContext.findRenderObject() as RenderBox?;
  if (renderObject == null || !renderObject.attached) return;
  final anchorRect =
      renderObject.localToGlobal(Offset.zero) & renderObject.size;
  final screenSize = MediaQuery.sizeOf(context);
  const cardWidth = 280.0;
  var left = anchorRect.right - cardWidth;
  if (left < 12) left = 12;
  final maxLeft = screenSize.width - 12 - cardWidth;
  if (left > maxLeft) left = maxLeft;
  final top = anchorRect.bottom + 8;
  showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Hinweis schließen',
    barrierColor: Colors.black.withValues(alpha: 0.08),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            width: cardWidth,
            child: Material(
              elevation: 6,
              color: scheme.primaryContainer,
              shadowColor: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Unterstützte Formate',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '• Ultra Remote (.ultraremote)\n'
                      '• Flipper (.ir)\n'
                      '• IR-Blaster [by iodn] (.json)\n\n'
                      'Das Format wird automatisch erkannt.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            alignment: Alignment.topRight,
            scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
            child: child,
          ),
        ),
  );
}

/// Untertitel für eine Export-Zeile: Kategorie sowie – falls vorhanden –
/// Marke (die Tastenanzahl hängt der Export-Dialog selbst an).
String _exportSubtitleFor(RemoteDevice device) {
  final parts = <String>[device.category.label];
  final brand = device.brand?.trim();
  if (brand != null && brand.isNotEmpty) parts.add(brand);
  return parts.join(' · ');
}

class _ExchangeScreenState extends ConsumerState<ExchangeScreen> {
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

  /// Erstellt das Vollbackup und teilt oder speichert es. Die Busy-Sperre
  /// hält der Aufrufer (`_startExport`) für die Dauer des Popup- und
  /// Export-Flows; hier wird nur noch ausgeführt.
  Future<void> _exportFull({
    required bool share,
    bool includeLayout = true,
  }) async {
    try {
      final json = await ref
          .read(exchangeServiceProvider)
          .exportFullJson(includeLayout: includeLayout);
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
    }
  }

  /// Exportiert die im Popup gewählten Fernbedienungen ([selectedIds] ist
  /// bereits ein Snapshot des Aufrufers, vor allen Awaits kopiert) und
  /// teilt oder speichert die Datei. Die Busy-Sperre hält `_startExport`.
  Future<void> _exportSelected(
    Set<String> selectedIds,
    List<RemoteDevice> remotes, {
    required bool share,
    bool includeLayout = true,
  }) async {
    if (selectedIds.isEmpty) {
      showAppSnackBar(context, 'Bitte wähle mindestens eine Fernbedienung aus.');
      return;
    }
    try {
      final service = ref.read(exchangeServiceProvider);
      final json = await service.exportRemotesJson(
        selectedIds.toList(),
        includeLayout: includeLayout,
      );
      final String fileName;
      if (selectedIds.length == 1) {
        final remote = remotes.firstWhere((r) => r.id == selectedIds.first);
        fileName = UltraRemoteService.fileNameForRemote(remote);
      } else {
        fileName = 'UltraRemote_Auswahl_${selectedIds.length}.ultraremote';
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
    }
  }

  /// Startet den Export-Flow komplett in Popups: Der einzige
  /// Export-Button öffnet zuerst die Auswahl der Exportart (Bottom-Sheet:
  /// vollständiges Backup oder einzelne Geräte), danach das
  /// Export-Popup (`showExportDialog`) mit Geräteauswahl bzw. kurzer
  /// Bestätigung und den Aktionen Teilen/Speichern. Erst mit dem Ergebnis
  /// des Popups wird hier exportiert – auf der Seite selbst gibt es keine
  /// Auswahl mehr.
  Future<void> _startExport() async {
    if (_busy) return;
    Haptics.tap();
    final kind = await showModalBottomSheet<_ExportKind>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const ListTile(
              title: Text(
                'Was möchtest du exportieren?',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Vollständiges Backup'),
              subtitle: const Text('Alle Räume, Fernbedienungen und Makros'),
              onTap: () => Navigator.of(sheetContext).pop(_ExportKind.full),
            ),
            ListTile(
              leading: const Icon(Icons.settings_remote),
              title: const Text('Einzelne Geräte'),
              subtitle: const Text('Fernbedienungen auswählen'),
              onTap: () => Navigator.of(sheetContext).pop(_ExportKind.selected),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    // Ab hier läuft der ganze Flow unter der Busy-Sperre (Popup, Laden der
    // Geräte, Teilen/Speichern); sie wird im finally immer zurückgesetzt.
    setState(() => _busy = true);
    try {
      if (kind == _ExportKind.full) {
        final result = await showExportDialog(context, fullBackup: true);
        if (result == null || !mounted) return;
        await _exportFull(
          share: result.action == ExportAction.share,
          includeLayout: result.includeLayout,
        );
        return;
      }

      // Für die Auswahl braucht der Dialog die Tastenanzahl je Gerät,
      // daher die Fernbedienungen samt Tasten laden (Snapshot für die
      // Dateinamensbildung und den Service-Aufruf).
      final List<RemoteWithKeys> remotesWithKeys;
      try {
        remotesWithKeys =
            await ref.read(remoteRepositoryProvider).getAllRemotesWithKeys();
      } catch (_) {
        if (mounted) {
          showAppSnackBar(
            context,
            'Die Fernbedienungen konnten nicht geladen werden.',
            error: true,
          );
        }
        return;
      }
      if (!mounted) return;
      final sortedRemotes = List<RemoteWithKeys>.of(remotesWithKeys)
        ..sort(
          (a, b) =>
              a.device.name.toLowerCase().compareTo(b.device.name.toLowerCase()),
        );
      final result = await showExportDialog(
        context,
        fullBackup: false,
        devices: <ExportDeviceChoice>[
          for (final remote in sortedRemotes)
            ExportDeviceChoice(
              id: remote.device.id,
              name: remote.device.name,
              subtitle: _exportSubtitleFor(remote.device),
              keyCount: remote.keys.length,
            ),
        ],
      );
      if (result == null || !mounted) return;
      // Auswahl der Popup-Rückgabe erneut als eigenen Snapshot kopieren,
      // bevor die Awaits (Export, Teilen/Speichern) starten.
      final selectedIds = result.selectedRemoteIds;
      if (selectedIds == null || selectedIds.isEmpty) return;
      final selectedSnapshot = Set<String>.of(selectedIds);
      await _exportSelected(
        selectedSnapshot,
        <RemoteDevice>[for (final remote in sortedRemotes) remote.device],
        share: result.action == ExportAction.share,
        includeLayout: result.includeLayout,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Wählt eine Datei aus und startet den Smart-Import: Das Format
  /// (Ultra Remote, IR-Blaster/iodn oder Flipper-`.ir`) wird automatisch
  /// erkannt, danach zeigt der passende Flow Geräte-Auswahl bzw. Vorschau.
  /// Es gibt nur diesen einen Import-Button (kein gesonderter
  /// Flipper- oder .ultraremote-Button mehr).
  Future<void> _importDetectedFile() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? pickedName;
    try {
      final picked = await _pickTextFile();
      if (picked == null || !mounted) return;
      pickedName = picked.name;
      await showDetectedImportDialog(
        context,
        ref,
        fileName: picked.name,
        content: picked.content,
      );
    } catch (_) {
      // Letzte Absicherung: Der Smart-Flow fängt seine Fehler selbst ab,
      // aber auch hier darf nichts ungemeldet durchschlagen.
      if (!mounted) return;
      await showInfoDialog(
        context,
        title: 'Import nicht möglich',
        message: pickedName == null
            ? 'Die gewählte Datei konnte nicht importiert werden.'
            : 'Die Datei „$pickedName“ konnte nicht importiert werden.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Import & Export')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: <Widget>[
          // -----------------------------------------------------------
          // Exportieren (ein Button; Art und Auswahl im Popup)
          // -----------------------------------------------------------
          _Section(
            title: 'Exportieren',
            icon: Icons.backup_outlined,
            children: <Widget>[
              Text(
                'Backup erstellen oder einzelne Geräte exportieren.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _busy ? null : _startExport,
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: const Text('Exportieren'),
                ),
              ),
            ],
          ),

          // -----------------------------------------------------------
          // Importieren (ein Button, Smart-Flow mit Format-Erkennung)
          // -----------------------------------------------------------
          _Section(
            title: 'Importieren',
            icon: Icons.file_download_outlined,
            trailing: Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Unterstützte Formate',
                icon: const Icon(Icons.info_outline, size: 20),
                color: scheme.primary,
                onPressed: () => _showImportFormatsInfo(context, buttonContext),
              ),
            ),
            children: <Widget>[
              Text(
                'Das Format wird automatisch erkannt.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : _importDetectedFile,
                  icon: const Icon(Icons.folder_open, size: 18),
                  label: const Text('Datei auswählen'),
                ),
              ),
            ],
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

  /// Optionale Aktion rechts in der Kopfzeile (z. B. Info-Button).
  final Widget? trailing;

  const _Section({
    required this.title,
    required this.icon,
    required this.children,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      // Stretch: Die Karte läuft über die volle Breite bis an den
      // rechten Rand (statt auf ihren Inhalt zu schrumpfen).
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                if (trailing != null) ...<Widget>[
                  const Spacer(),
                  trailing!,
                ],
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
