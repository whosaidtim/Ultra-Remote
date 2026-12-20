import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';

/// Aktion, die der Nutzer im Export-Dialog gewählt hat.
enum ExportAction {
  /// Die Exportdatei teilen.
  share,

  /// Die Exportdatei unter einem Dateinamen speichern.
  save,
}

/// Ergebnis des Export-Dialogs: die gewählte Aktion plus – nur bei
/// „Einzelne Geräte“ – die ausgewählten Fernbedienungen.
///
/// [selectedRemoteIds] ist `null` beim vollständigen Backup (dann wird
/// alles exportiert) und bei Einzelgeräten eine nicht leere Menge mit den
/// gewählten IDs (Snapshot, vom Aufrufer vor weiteren Awaits zu kopieren,
/// falls er ihn länger braucht).
class ExportDialogResult {
  final ExportAction action;
  final Set<String>? selectedRemoteIds;

  /// Ob das eigene Layout (Positionen, Größen, Farben) mit exportiert
  /// werden soll. `false` entfernt die Layout-Felder aus dem Backup
  /// (Kompatibilität, z. B. für einfache Empfänger).
  final bool includeLayout;

  const ExportDialogResult({
    required this.action,
    this.selectedRemoteIds,
    this.includeLayout = true,
  });
}

/// Ein Eintrag in der Geräteauswahl des Export-Dialogs.
///
/// Bewusst eine kleine, eigenständige Datenklasse (wie
/// `ImportDeviceChoice` im Import-Dialog), damit der Export-Dialog
/// unabhängig von der Quelle der Einträge funktioniert. [subtitle] enthält
/// z. B. Kategorie und Marke („Fernseher · Samsung“); die Tastenanzahl
/// ([keyCount]) hängt der Dialog in der Zeile selbst an.
class ExportDeviceChoice {
  final String id;
  final String name;
  final String? subtitle;
  final int keyCount;

  const ExportDeviceChoice({
    required this.id,
    required this.name,
    this.subtitle,
    required this.keyCount,
  });
}

/// Zeigt das Export-Popup: Auswahl treffen und Aktion (Teilen/Speichern)
/// wählen. Exportiert wird hier nichts – der Aufrufer führt Teilen oder
/// Speichern mit dem zurückgegebenen [ExportDialogResult] aus.
///
/// Mit [fullBackup] `true` erscheint das kompakte Backup-Popup (nur eine
/// kurze Inhaltszeile, [devices] wird ignoriert). Mit `false` erscheint
/// die Geräteauswahl wie im Import-Dialog; dort ist anfangs nichts
/// ausgewählt (siehe Kommentar in der Auswahl).
Future<ExportDialogResult?> showExportDialog(
  BuildContext context, {
  required bool fullBackup,
  List<ExportDeviceChoice> devices = const <ExportDeviceChoice>[],
  String? fullBackupSummary,
}) {
  return showDialog<ExportDialogResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => fullBackup
        ? _FullExportDialog(summary: fullBackupSummary)
        : _SelectionExportDialog(devices: devices),
  );
}

/// Popup für das vollständige Backup: ein Satz Inhalt, dann Teilen oder
/// Speichern. Bewusst schlicht gehalten, damit der Export keine weitere
/// Hürde hat.
class _FullExportDialog extends StatefulWidget {
  /// Optionaler kurzer Inhaltssatz; ohne Wert wird der Standardtext gezeigt.
  final String? summary;

  const _FullExportDialog({this.summary});

  @override
  State<_FullExportDialog> createState() => _FullExportDialogState();
}

class _FullExportDialogState extends State<_FullExportDialog> {
  bool _includeLayout = true;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.backup_outlined),
      title: const Text('Vollständiges Backup'),
      // Feste Breite wie im Import-Dialog: Sie stoppt die intrinsische
      // Breitenabfrage des AlertDialogs (siehe Auswahl-Dialog unten).
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.summary ?? 'Alle Räume, Fernbedienungen und Makros.',
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Eigenes Layout mit exportieren'),
              subtitle: const Text('Positionen, Größen und Farben der Tasten'),
              value: _includeLayout,
              onChanged: (value) => setState(() => _includeLayout = value),
            ),
            const SizedBox(height: 16),
            _ExportActionsRow(
              onCancel: () => Navigator.of(context).pop(),
              onSave: () {
                Haptics.press();
                Navigator.of(context).pop(
                  ExportDialogResult(
                    action: ExportAction.save,
                    includeLayout: _includeLayout,
                  ),
                );
              },
              onShare: () {
                Haptics.press();
                Navigator.of(context).pop(
                  ExportDialogResult(
                    action: ExportAction.share,
                    includeLayout: _includeLayout,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Geräteauswahl für den Export einzelner Fernbedienungen.
///
/// Layout wie im gefixten Import-Auswahl-Dialog: feste Breite (`SizedBox`
/// 440), feste, gedeckelte Listenhöhe und `scrollable: true` – keine
/// shrinkWrap-Liste in einem `Flexible`, sonst liefert der Viewport keine
/// intrinsischen Maße, der AlertDialog wirft eine Layout-Ausnahme und der
/// Dialog erscheint nie (Hänger).
class _SelectionExportDialog extends StatefulWidget {
  final List<ExportDeviceChoice> devices;

  const _SelectionExportDialog({required this.devices});

  @override
  State<_SelectionExportDialog> createState() => _SelectionExportDialogState();
}

class _SelectionExportDialogState extends State<_SelectionExportDialog> {
  // Bewusst leerer Start statt „alle ausgewählt“ wie beim Import: Export
  // ist eine Veröffentlichung (Teilen/Speichern einer Datei nach außen),
  // daher Opt-in – kein versehentlicher Export vieler Geräte auf einmal,
  // nur weil der Nutzer das Popup versehentlich bestätigt. Wer alles
  // braucht, nutzt „Alle auswählen“ oder gleich das Vollbackup-Popup.
  final Set<String> _selected = <String>{};
  bool _includeLayout = true;

  bool get _allSelected =>
      widget.devices.isNotEmpty && _selected.length == widget.devices.length;

  String _subtitleText(ExportDeviceChoice device) {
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

  void _finish(ExportAction action) {
    Haptics.press();
    Navigator.of(context).pop(
      ExportDialogResult(
        action: action,
        // Snapshot: Die Auswahl darf sich nach dem Schließen nicht mehr
        // verändern, der Aufrufer arbeitet asynchron weiter damit.
        selectedRemoteIds: Set<String>.of(_selected),
        includeLayout: _includeLayout,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Feste, von der Bildschirmhöhe abgeleitete Maximalhöhe (Reserve für
    // Icon, Titel, Aktionszeile und Dialog-Aktionen). KEIN Flexible und
    // KEINE shrinkWrap-ListView: Die feste Breite stoppt die intrinsische
    // Abfrage des AlertDialogs an der SizedBox, die feste Höhe hält die
    // Liste kompakt; scrollable unten fängt Reste (Querformat, große
    // Schrift) als Scrollen statt als Überlauf ab.
    final listMaxHeight = (MediaQuery.sizeOf(context).height - 380)
        .clamp(96.0, 360.0)
        .toDouble();
    final listHeight = (widget.devices.length * 72.0)
        .clamp(56.0, listMaxHeight)
        .toDouble();

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.settings_remote),
      title: const Text('Geräte auswählen'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.devices.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Noch keine Fernbedienungen vorhanden.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else ...<Widget>[
              // Aktionszeile flexibel wie im Import-Dialog: Buttons
              // umbrechen in der Wrap, der Zähler rechts wird ellipsiert.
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Alle auswählen'),
                        ),
                        TextButton(
                          onPressed: _selected.isEmpty ? null : _selectNone,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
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
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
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
                      // Stabile Key je Gerät: Die Zeile behält ihre
                      // Identität, wenn sich die Auswahl ändert.
                      key: ValueKey<String>(device.id),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Eigenes Layout mit exportieren'),
                subtitle: const Text('Positionen, Größen und Farben der Tasten'),
                value: _includeLayout,
                onChanged: (value) => setState(() => _includeLayout = value),
              ),
              const SizedBox(height: 16),
              _ExportActionsRow(
                onCancel: () => Navigator.of(context).pop(),
                onSave: _selected.isEmpty
                    ? null
                    : () => _finish(ExportAction.save),
                onShare: _selected.isEmpty
                    ? null
                    : () => _finish(ExportAction.share),
                saveLabel: 'Speichern (${_selected.length})',
                shareLabel: 'Teilen (${_selected.length})',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Aktionszeile der Export-Dialoge: „Abbrechen“ links, „Speichern“
/// und „Teilen“ nebeneinander rechts. (Die normale `actions`-Zeile
/// des AlertDialogs stapelt die drei Buttons bei schmaler
/// Dialogbreite untereinander.) Passt die Reihe nicht in eine
/// Zeile, bleibt das Paar Speichern/Teilen trotzdem zusammen und
/// „Abbrechen“ rückt in eine eigene Zeile darüber.
class _ExportActionsRow extends StatelessWidget {
  final VoidCallback? onCancel;
  final VoidCallback? onSave;
  final VoidCallback? onShare;
  final String saveLabel;
  final String shareLabel;

  const _ExportActionsRow({
    required this.onCancel,
    required this.onSave,
    required this.onShare,
    this.saveLabel = 'Speichern',
    this.shareLabel = 'Teilen',
  });

  @override
  Widget build(BuildContext context) {
    final cancelButton = TextButton(
      onPressed: onCancel,
      child: const Text('Abbrechen'),
    );
    final saveButton = OutlinedButton.icon(
      onPressed: onSave,
      icon: const Icon(Icons.save_alt, size: 18),
      label: Text(saveLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    final shareButton = FilledButton.icon(
      onPressed: onShare,
      icon: const Icon(Icons.share_outlined, size: 18),
      label: Text(shareLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    // KEIN LayoutBuilder: Der AlertDialog fragt die intrinsischen
    // Maße seines Inhalts ab (IntrinsicWidth) – ein LayoutBuilder
    // darin wirft bei jeder Layout-Runde eine Ausnahme und lässt
    // den Dialog einfrieren. Die Breite kommt daher aus dem
    // MediaQuery (Inhalt = min(440, Screen − 80) − 48 Padding).
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (screenWidth >= 508) {
      return Row(
        children: <Widget>[
          cancelButton,
          const Spacer(),
          saveButton,
          const SizedBox(width: 8),
          shareButton,
        ],
      );
    }
    // Schmaler Dialog: Paar als flexible Hälften (Labels ellipsiert),
    // damit Speichern/Teilen bei jeder Breite nebeneinander passen.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(alignment: Alignment.centerRight, child: cancelButton),
        const SizedBox(height: 4),
        Row(
          children: <Widget>[
            Expanded(child: saveButton),
            const SizedBox(width: 8),
            Expanded(child: shareButton),
          ],
        ),
      ],
    );
  }
}
