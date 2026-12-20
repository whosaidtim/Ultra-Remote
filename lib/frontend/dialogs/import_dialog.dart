import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/exchange/import_detector.dart';
import '../../backend/exchange/ultraremote_codec.dart';
import '../../backend/exchange/ultraremote_service.dart';
import '../../backend/models/remote_device.dart';
import '../../backend/models/ultra_remote_package.dart';
import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import 'common_dialogs.dart';
import 'flipper_import_dialog.dart';

/// Ein Eintrag im Geräte-Auswahl-Dialog eines Imports.
///
/// Bewusst eine kleine, eigenständige Datenklasse statt direkt
/// `RemoteDevice`, damit der Auswahl-Dialog unabhängig vom jeweiligen
/// Quellformat (`.ultraremote` oder IR-Blaster/iodn) funktioniert.
class ImportDeviceChoice {
  final String id;
  final String name;
  final String? subtitle;
  final int keyCount;

  const ImportDeviceChoice({
    required this.id,
    required this.name,
    this.subtitle,
    required this.keyCount,
  });
}

/// Ergebnis des Geräte-Auswahl-Dialogs: die gewählten Geräte-IDs plus die
/// Stellung des Schalters „Als Kopie importieren“ (wird nur im
/// IR-Blaster/iodn-Flow im Auswahl-Dialog selbst gezeigt; bei
/// `.ultraremote` steht der Schalter erst in der Importvorschau).
class ImportDeviceSelection {
  final Set<String> selectedIds;
  final bool asCopy;

  const ImportDeviceSelection({
    required this.selectedIds,
    this.asCopy = false,
  });
}

/// Zeigt eine Importvorschau für den Inhalt einer `.ultraremote`-Datei und
/// importiert sie nach Bestätigung.
///
/// [package] darf mitgegeben werden, wenn das Paket bereits dekodiert
/// vorliegt (z. B. aus der Import-Erkennung); sonst wird [content]
/// dekodiert. Mit [selectedRemoteIds] werden nur diese Fernbedienungen
/// aus dem Paket importiert (`null` bedeutet: alle).
///
/// Liefert das Import-Ergebnis oder `null` bei Abbruch bzw. Fehler.
Future<UltraRemoteImportResult?> showUltraRemoteImportDialog(
  BuildContext context,
  WidgetRef ref, {
  required String fileName,
  required String content,
  UltraRemotePackage? package,
  Set<String>? selectedRemoteIds,
}) {
  return showDialog<UltraRemoteImportResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ImportDialog(
      fileName: fileName,
      content: content,
      package: package,
      selectedRemoteIds: selectedRemoteIds,
    ),
  );
}

/// Zeigt eine scrollbare Liste erkannter Fernbedienungen, aus der der
/// Nutzer einzeln auswählen kann, welche importiert werden sollen.
///
/// Zu Beginn sind alle Einträge ausgewählt. Mit [showAsCopySwitch] wird
/// zusätzlich der Schalter „Als Kopie importieren“ gezeigt (IR-Blaster/
/// iodn-Flow). Liefert die Auswahl oder `null` bei Abbruch.
Future<ImportDeviceSelection?> showImportDeviceSelectionDialog(
  BuildContext context, {
  required String title,
  required String fileName,
  required List<ImportDeviceChoice> devices,
  bool showAsCopySwitch = false,
  bool initialAsCopy = false,
}) {
  return showDialog<ImportDeviceSelection>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _ImportDeviceSelectionDialog(
      title: title,
      fileName: fileName,
      devices: devices,
      showAsCopySwitch: showAsCopySwitch,
      initialAsCopy: initialAsCopy,
    ),
  );
}

/// Untertitel für einen Auswahl-Eintrag: Kategorie sowie – falls vorhanden
/// – Marke und Modell, z. B. „Fernseher · Samsung · UE43…“.
String _subtitleForDevice(RemoteDevice device) {
  final parts = <String>[device.category.label];
  final brand = device.brand?.trim();
  if (brand != null && brand.isNotEmpty) parts.add(brand);
  final model = device.model?.trim();
  if (model != null && model.isNotEmpty) parts.add(model);
  return parts.join(' · ');
}

ImportDeviceChoice _choiceFromRemote(RemoteWithKeys remote) {
  return ImportDeviceChoice(
    id: remote.device.id,
    name: remote.device.name,
    subtitle: _subtitleForDevice(remote.device),
    keyCount: remote.keys.length,
  );
}

/// Erkennt das Format einer Importdatei und führt den passenden
/// Import-Flow aus:
///
/// - `.ultraremote`: Geräte-Auswahl, danach die bestehende
///   Importvorschau (mit „Als Kopie“-Schalter) für die gewählten Geräte.
/// - IR-Blaster/iodn: Geräte-Auswahl mit „Als Kopie“-Schalter, danach
///   direkter Import der gewählten Geräte.
/// - Flipper-`.ir`: bestehender Flipper-Import-Dialog mit Vorschau
///   (Name, Kategorie, Ort) – es wird nichts ohne Bestätigung importiert.
/// - Unbekannt / Fehler: Hinweisdialog mit deutscher Meldung.
Future<void> showDetectedImportDialog(
  BuildContext context,
  WidgetRef ref, {
  required String fileName,
  required String content,
}) async {
  try {
    await _showDetectedImportDialog(
      context,
      ref,
      fileName: fileName,
      content: content,
    );
  } catch (_) {
    // Kein Fehler darf aus dem Smart-Flow herausfliegen und den Aufrufer
    // (Exchange-Screen/App-Shell) ohne Rückmeldung hängen lassen: Er wird
    // hier als Hinweisdialog sichtbar gemacht.
    if (!context.mounted) return;
    try {
      await showInfoDialog(
        context,
        title: 'Import nicht möglich',
        message:
            'Die Datei „$fileName“ konnte nicht geöffnet oder importiert '
            'werden. Bitte versuche es erneut.',
      );
    } catch (_) {
      // Auch der Hinweisdialog ist fehlgeschlagen (z. B. Kontext ohne
      // Navigator) – dann schlucken statt die App erneut zu werfen;
      // die Aufrufer setzen ihre Sperren (busy/checking) im finally zurück.
    }
  }
}

Future<void> _showDetectedImportDialog(
  BuildContext context,
  WidgetRef ref, {
  required String fileName,
  required String content,
}) async {
  final detected = ImportDetector.detect(fileName: fileName, content: content);

  if (detected.errorMessage != null ||
      detected.format == ImportFileFormat.unknown) {
    if (!context.mounted) return;
    await showInfoDialog(
      context,
      title: 'Import nicht möglich',
      message: detected.errorMessage ??
          'Unbekanntes Format: Die Datei „$fileName“ konnte nicht erkannt '
              'werden. Unterstützt werden Ultra-Remote-, IR-Blaster- und '
              'Flipper-Dateien.',
    );
    return;
  }

  switch (detected.format) {
    case ImportFileFormat.ultraRemote:
      final package = detected.ultraRemotePackage;
      if (package == null) {
        if (!context.mounted) return;
        await showInfoDialog(
          context,
          title: 'Import nicht möglich',
          message: 'Die Datei „$fileName“ enthält keine lesbaren Daten.',
        );
        return;
      }
      Set<String>? selectedRemoteIds;
      if (package.remotes.isNotEmpty) {
        final selection = await showImportDeviceSelectionDialog(
          context,
          title: 'Geräte auswählen',
          fileName: fileName,
          devices: <ImportDeviceChoice>[
            for (final remote in package.remotes) _choiceFromRemote(remote),
          ],
        );
        if (selection == null || !context.mounted) return;
        selectedRemoteIds = selection.selectedIds;
        if (selectedRemoteIds.isEmpty) return;
      }
      final result = await showUltraRemoteImportDialog(
        context,
        ref,
        fileName: fileName,
        content: content,
        package: package,
        selectedRemoteIds: selectedRemoteIds,
      );
      if (result != null && context.mounted) {
        await showImportResultDialog(context, result);
      }
    case ImportFileFormat.iodnBackup:
      if (detected.iodnRemotes.isEmpty) {
        if (!context.mounted) return;
        await showInfoDialog(
          context,
          title: 'Import nicht möglich',
          message: 'In der Datei „$fileName“ wurden keine Fernbedienungen gefunden.',
        );
        return;
      }
      final selection = await showImportDeviceSelectionDialog(
        context,
        title: 'Geräte auswählen',
        fileName: fileName,
        devices: <ImportDeviceChoice>[
          for (final remote in detected.iodnRemotes) _choiceFromRemote(remote),
        ],
        showAsCopySwitch: true,
      );
      if (selection == null || !context.mounted) return;
      final selected = <RemoteWithKeys>[
        for (final remote in detected.iodnRemotes)
          if (selection.selectedIds.contains(remote.device.id)) remote,
      ];
      if (selected.isEmpty) return;
      try {
        final result = await ref.read(exchangeServiceProvider).importRemotes(
              selected,
              asCopy: selection.asCopy,
            );
        if (!context.mounted) return;
        await showImportResultDialog(context, result);
      } catch (_) {
        if (!context.mounted) return;
        await showInfoDialog(
          context,
          title: 'Import nicht möglich',
          message: 'Die Geräte aus „$fileName“ konnten nicht importiert werden.',
        );
      }
    case ImportFileFormat.flipperIr:
      final flipperFile = detected.flipperFile;
      if (flipperFile == null) {
        if (!context.mounted) return;
        await showInfoDialog(
          context,
          title: 'Import nicht möglich',
          message: 'Die Flipper-Datei „$fileName“ konnte nicht gelesen werden.',
        );
        return;
      }
      final router = GoRouter.of(context);
      final rooms = await ref.read(roomRepositoryProvider).getRooms();
      if (!context.mounted) return;
      final result = await showFlipperImportDialog(
        context,
        ref,
        file: flipperFile,
        fileName: fileName,
        rooms: rooms,
      );
      if (result == null || !context.mounted) return;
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
    case ImportFileFormat.unknown:
      return;
  }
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

  /// Bereits dekodiertes Paket (z. B. aus der Import-Erkennung); wenn
  /// gesetzt, wird [content] nicht erneut dekodiert.
  final UltraRemotePackage? package;

  /// Nur diese Fernbedienungen aus dem Paket importieren
  /// (`null` bedeutet: alle).
  final Set<String>? selectedRemoteIds;

  const _ImportDialog({
    required this.fileName,
    required this.content,
    this.package,
    this.selectedRemoteIds,
  });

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
    if (widget.package != null) {
      _package = widget.package;
      return;
    }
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
      final result = await ref.read(exchangeServiceProvider).importPackage(
            _package!,
            selectedRemoteIds: widget.selectedRemoteIds,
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
    // Nur die im Auswahl-Dialog gewählten Fernbedienungen anzeigen und
    // importieren; Makros und Räume kommen wie bisher aus dem Paket.
    final remotes = widget.selectedRemoteIds == null
        ? package.remotes
        : <RemoteWithKeys>[
            for (final remote in package.remotes)
              if (widget.selectedRemoteIds!.contains(remote.device.id)) remote,
          ];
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
                // Eigene Zeile statt SwitchListTile: Der Schalter
                // sitzt oben auf Titelhöhe (nicht mittig zum
                // dreizeiligen Block), die ganze Zeile ist tappbar.
                InkWell(
                  onTap: _importing
                      ? null
                      : () {
                          Haptics.tap();
                          setState(() => _asCopy = !_asCopy);
                        },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Als Kopie importieren',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Neue IDs und Namenszusatz „(Kopie)“ – Originale bleiben unverändert.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Switch(
                          value: _asCopy,
                          onChanged: _importing
                              ? null
                              : (value) {
                                  Haptics.tap();
                                  setState(() => _asCopy = value);
                                },
                        ),
                      ),
                    ],
                  ),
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

/// Auswahl-Dialog für erkannte Fernbedienungen eines Imports.
///
/// Zu Beginn sind alle Einträge ausgewählt; „Alle auswählen“ und „Alle
/// abwählen“ werden deaktiviert, sobald bereits alles bzw. nichts gewählt
/// ist. Optional zeigt der Dialog den Schalter „Als Kopie importieren“
/// (IR-Blaster/iodn-Flow).
class _ImportDeviceSelectionDialog extends StatefulWidget {
  final String title;
  final String fileName;
  final List<ImportDeviceChoice> devices;
  final bool showAsCopySwitch;
  final bool initialAsCopy;

  const _ImportDeviceSelectionDialog({
    required this.title,
    required this.fileName,
    required this.devices,
    required this.showAsCopySwitch,
    required this.initialAsCopy,
  });

  @override
  State<_ImportDeviceSelectionDialog> createState() =>
      _ImportDeviceSelectionDialogState();
}

class _ImportDeviceSelectionDialogState
    extends State<_ImportDeviceSelectionDialog> {
  late final Set<String> _selected;
  late bool _asCopy;

  @override
  void initState() {
    super.initState();
    _selected = <String>{for (final device in widget.devices) device.id};
    _asCopy = widget.initialAsCopy;
  }

  bool get _allSelected => _selected.length == widget.devices.length;

  String _subtitleText(ImportDeviceChoice device) {
    final parts = <String>[];
    final subtitle = device.subtitle?.trim();
    if (subtitle != null && subtitle.isNotEmpty) parts.add(subtitle);
    parts.add(
      device.keyCount == 1 ? '1 Taste' : '${device.keyCount} Tasten',
    );
    return parts.join(' · ');
  }

  void _selectAll() {
    Haptics.tap();
    setState(() {
      _selected
        ..clear()
        ..addAll(widget.devices.map((device) => device.id));
    });
  }

  void _selectNone() {
    Haptics.tap();
    setState(() => _selected.clear());
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Die Liste bekommt eine feste, von der Bildschirmhöhe abgeleitete
    // Maximalhöhe (bewusst großzügige Reserve für Icon, Titel, Aktionen
    // und die festen Zeilen hier). KEIN Flexible in dieser Column und
    // KEINE lose Breitenbegrenzung: Der AlertDialog fragt intern über
    // ein IntrinsicWidth die intrinsische Breite ab, und eine
    // shrinkWrap-ListView (RenderShrinkWrappingViewport) kann keine
    // intrinsischen Maße liefern – das wirft eine Layout-Ausnahme und
    // der Dialog erscheint nie. Die feste Breite (SizedBox) stoppt diese
    // Abfrage, die Höhenkappe hält die Liste kompakt; scrollable unten
    // fängt Reste (Querformat, große Schrift) als Scrollen statt als
    // Überlauf ab.
    final listMaxHeight = (MediaQuery.sizeOf(context).height -
            380 -
            (widget.showAsCopySwitch ? 80 : 0))
        .clamp(96.0, 360.0)
        .toDouble();
    // Feste Listenhöhe statt nur Maximalhöhe: Einträge mit ca. 72 dp
    // geschätzt, bei Platzmangel scrollt die Liste intern. Die feste
    // Höhe ist wichtig, damit die intrinsische Abfrage des AlertDialogs
    // an der SizedBox stoppt und nie den Viewport der Liste erreicht
    // (der kann keine intrinsischen Maße liefern und wirft sonst).
    final listHeight =
        (widget.devices.length * 72.0).clamp(56.0, listMaxHeight).toDouble();
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.settings_remote),
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            // Aktionszeile flexibel: Die Buttons umbrechen in einer Wrap
            // im Expanded-Bereich, der Zähler rechts wird bei Platzmangel
            // ellipsiert – so überläuft die Zeile auch bei schmalen
            // Dialogen (z. B. 300 dp) nicht mehr.
            Row(
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      TextButton(
                        onPressed: _allSelected ? null : _selectAll,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Alle auswählen'),
                      ),
                      TextButton(
                        onPressed: _selected.isEmpty ? null : _selectNone,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Alle abwählen'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_selected.length} ausgewählt',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            SizedBox(
              height: listHeight,
              child: ListView.builder(
                itemCount: widget.devices.length,
                itemBuilder: (context, index) {
                  final device = widget.devices[index];
                  final checked = _selected.contains(device.id);
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: checked,
                    onChanged: (value) {
                      Haptics.tap();
                      setState(() {
                        if (value == true) {
                          _selected.add(device.id);
                        } else {
                          _selected.remove(device.id);
                        }
                      });
                    },
                    title: Text(
                      device.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      _subtitleText(device),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                },
              ),
            ),
            if (widget.showAsCopySwitch) ...<Widget>[
              const SizedBox(height: 4),
              // Eigene Zeile statt SwitchListTile: Schalter oben
              // auf Titelhöhe statt mittig zum Textblock.
              InkWell(
                onTap: () {
                  Haptics.tap();
                  setState(() => _asCopy = !_asCopy);
                },
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Als Kopie importieren',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Neue IDs und Namenszusatz „(Kopie)“ – Originale bleiben unverändert.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Switch(
                        value: _asCopy,
                        onChanged: (value) {
                          Haptics.tap();
                          setState(() => _asCopy = value);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton.icon(
          onPressed: _selected.isEmpty
              ? null
              : () {
                  Haptics.press();
                  Navigator.of(context).pop(
                    ImportDeviceSelection(
                      selectedIds: Set<String>.of(_selected),
                      asCopy: _asCopy,
                    ),
                  );
                },
          icon: const Icon(Icons.file_download_outlined, size: 18),
          label: Text('Importieren (${_selected.length})'),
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
