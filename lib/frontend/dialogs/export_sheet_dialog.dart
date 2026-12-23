import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/exchange/ultraremote_service.dart';
import '../../backend/flipper/flipper_signal_converter.dart';
import '../../backend/models/remote_device.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';

/// Exportiert die Fernbedienung als Flipper-`.ir`-Datei: Icons werden
/// darin zu Textnamen (jede Taste nutzt ihr Label als Namen), das Raster
/// bestimmt die Reihenfolge. Nicht umwandelbare Tasten (z. B. Pronto)
/// werden übersprungen und in der Rückmeldung gezählt.
Future<void> exportRemoteAsFlipper(
  BuildContext context,
  RemoteWithKeys remote,
) async {
  Haptics.tap();
  final result = FlipperSignalConverter.remoteToIrFileContent(remote);
  if (result.exportedCount == 0) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Keine Taste dieser Fernbedienung lässt sich in eine Flipper-Datei umwandeln.',
        error: true,
      );
    }
    return;
  }
  final fileName =
      '${UltraRemoteService.sanitizeFileName(remote.device.name)}.ir';
  try {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Flipper-Datei speichern',
      fileName: fileName,
      bytes: Uint8List.fromList(utf8.encode(result.content)),
      mimeType: 'text/plain',
    );
    if (uri == null || !context.mounted) return;
    final skipped = result.skippedCount == 0
        ? ''
        : ' ${result.skippedCount} ${result.skippedCount == 1 ? 'Taste wurde' : 'Tasten wurden'} nicht unterstützt und übersprungen.';
    showAppSnackBar(
      context,
      'Flipper-Datei mit ${result.exportedCount} ${result.exportedCount == 1 ? 'Taste' : 'Tasten'} gespeichert.$skipped',
    );
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Flipper-Datei konnte nicht gespeichert werden.',
        error: true,
      );
    }
  }
}

/// Bottom-Sheet zur Export-Formatwahl (nur Inhaltshöhe): großer
/// Titel „Exportieren“, Untertitel „Wähle ein Format aus“ und
/// zwei Format-Kacheln – Ultra Remote (App-Icon ohne
/// Hintergrund) für `.ultraremote`, Flipper Zero (Delfin-Logo)
/// für `.ir`. Die Auswahl schließt das Sheet und ruft den
/// jeweiligen Rückruf auf.
Future<void> showExportSheet(
  BuildContext context, {
  required VoidCallback onUltraRemote,
  required VoidCallback onFlipper,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;

      Widget optionTile({
        required Widget icon,
        required String title,
        required String subtitle,
        required VoidCallback onTap,
      }) {
        return InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: icon,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        );
      }

      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Exportieren',
                style: Theme.of(sheetContext).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                'Wähle ein Format aus',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              optionTile(
                icon: Image.asset(
                  'assets/app_icon_foreground.png',
                  width: 38,
                  height: 38,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) => Icon(
                    Icons.settings_remote,
                    color: scheme.onSecondaryContainer,
                  ),
                ),
                title: 'Ultra Remote',
                subtitle: '.ultraremote · Teilen und Speichern',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onUltraRemote();
                },
              ),
              const SizedBox(height: 10),
              optionTile(
                icon: Image.asset(
                  'assets/flipper_icon.png',
                  width: 36,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      Icon(Icons.memory, color: scheme.onSecondaryContainer),
                ),
                title: 'Flipper Zero',
                subtitle: '.ir · Für Flipper Zero exportieren',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onFlipper();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
