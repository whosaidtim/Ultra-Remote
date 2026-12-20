import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import 'button_source_picker.dart';

/// Geteilter „Neue Taste hinzufügen“-Flow für Editor und
/// Fernbedienungs-Ansicht: erst die Herkunft wählen – „Eigenes Signal
/// eingeben“ ([openManual], der bisherige Weg über den
/// Signal-Editor), „Aus eigener Fernbedienung“ oder „Aus Datenbank“
/// (beide über den Auswahl-Dialog [showButtonSourcePicker], der
/// selbst beide Quellen anbietet). Abbruch = nichts tun. Kein
/// Textfeld wird hier automatisch fokussiert.
Future<void> showAddKeySourceFlow(
  BuildContext context,
  WidgetRef ref, {
  required String remoteId,
  required Future<void> Function() openManual,
  Future<void> Function(PickedButtonSource picked)? onPicked,
}) async {
  Haptics.tap();
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      // Scrollbar, damit das Sheet bei kleiner Höhe/großer Schrift
      // nicht überläuft (Inhalt wird sonst vom Sheet abgeschnitten).
      child: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Neue Taste hinzufügen',
              style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.sensors_outlined),
            title: const Text('Eigenes Signal eingeben'),
            subtitle: const Text('Protokoll, Pronto-HEX oder Raw-Timings'),
            onTap: () => Navigator.of(sheetContext).pop('signal'),
          ),
          ListTile(
            leading: const Icon(Icons.settings_remote_outlined),
            title: const Text('Aus eigener Fernbedienung'),
            subtitle: const Text('Signal einer vorhandenen Taste übernehmen'),
            onTap: () => Navigator.of(sheetContext).pop('own'),
          ),
          ListTile(
            leading: const Icon(Icons.library_books_outlined),
            title: const Text('Aus Datenbank'),
            subtitle: const Text('Signal aus dem Gerätekatalog übernehmen'),
            onTap: () => Navigator.of(sheetContext).pop('catalog'),
          ),
          const SizedBox(height: 8),
        ],
        ),
      ),
    ),
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'signal') {
    await openManual();
    return;
  }
  // Die Quelle wurde oben bereits gewählt – der Picker öffnet
  // direkt in diesem Bereich, ohne erneuten Umschalter oben.
  final picked = await showButtonSourcePicker(
    context,
    ref,
    initialSource: choice,
    showSourceSwitch: false,
  );
  if (picked == null || !context.mounted) return;
  if (onPicked != null) {
    await onPicked(picked);
    return;
  }
  // Standard: die gewählte Taste als neue Taste anlegen.
  try {
    await ref
        .read(remoteRepositoryProvider)
        .addKey(
          remoteId: remoteId,
          label: picked.label,
          iconKey: picked.iconKey,
          code: picked.code,
        );
    if (!context.mounted) return;
    showAppSnackBar(context, 'Taste „${picked.label}“ hinzugefügt.');
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
  }
}
