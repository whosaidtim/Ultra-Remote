import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../backend/ir/ir_code_describer.dart';
import '../../../backend/models/ir_code.dart';
import '../../../backend/models/macro.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/repositories/remote_repository.dart';
import '../../../backend/util/formatting.dart';
import '../../dialogs/delay_dialog.dart';
import '../../dialogs/macro_dialog.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/macro_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/empty_state.dart';

/// Ergebnis der Befehlsauswahl aus einer Fernbedienung.
class _PickedSignal {
  final String label;
  final IrCode code;

  const _PickedSignal(this.label, this.code);
}

/// Editor eines Makros: Schritte hinzufügen (aus Fernbedienung oder manuell),
/// Pausen einstellen, umsortieren, bearbeiten und löschen.
class MacroEditorScreen extends ConsumerWidget {
  final String macroId;

  const MacroEditorScreen({super.key, required this.macroId});

  Future<void> _saveSteps(
    WidgetRef ref,
    List<MacroStep> steps,
  ) async {
    final normalized = <MacroStep>[
      for (var i = 0; i < steps.length; i++) steps[i].copyWith(position: i),
    ];
    await ref.read(macroRepositoryProvider).saveSteps(macroId, normalized);
  }

  Future<void> _editDetails(
    BuildContext context,
    WidgetRef ref,
    Macro macro,
  ) async {
    final result = await showMacroDialog(context, existing: macro);
    if (result == null || !context.mounted) return;
    try {
      await ref.read(macroRepositoryProvider).updateMacro(
            macro.copyWith(
              name: result.name,
              iconKey: result.iconKey,
              description: result.description,
              clearDescription: result.description == null,
              updatedAt: DateTime.now(),
            ),
          );
      if (context.mounted) showAppSnackBar(context, 'Makro-Details gespeichert.');
    } on ArgumentError catch (error) {
      if (context.mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  Future<void> _addStep(
    BuildContext context,
    WidgetRef ref,
    MacroWithSteps entry,
  ) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.settings_remote),
              title: const Text('Befehl aus Fernbedienung'),
              subtitle: const Text('Taste einer vorhandenen Fernbedienung übernehmen'),
              onTap: () => Navigator.of(sheetContext).pop('remote'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Eigenes Signal eingeben'),
              subtitle: const Text('Protokoll, Pronto-HEX oder Raw-Timings'),
              onTap: () => Navigator.of(sheetContext).pop('manual'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;

    String? label;
    IrCode? code;
    if (source == 'remote') {
      final picked = await showModalBottomSheet<_PickedSignal>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.72,
          child: _RemoteKeyPickerSheet(repository: ref.read(remoteRepositoryProvider)),
        ),
      );
      if (picked == null) return;
      label = picked.label;
      code = picked.code;
    } else {
      final result = await showSignalEditorDialog(
        context,
        title: 'Eigener Befehl',
      );
      if (result == null) return;
      label = result.label;
      code = result.code;
    }
    if (!context.mounted) return;

    final newStep = MacroStep(
      id: const Uuid().v4(),
      macroId: macroId,
      position: entry.steps.length,
      label: label,
      code: code,
      delayMsAfter: 500,
    );
    await _saveSteps(ref, <MacroStep>[...entry.steps, newStep]);
    if (context.mounted) {
      showAppSnackBar(context, 'Schritt „$label“ hinzugefügt (Pause: 500 ms).');
    }
  }

  Future<void> _editStep(
    BuildContext context,
    WidgetRef ref,
    MacroWithSteps entry,
    MacroStep step,
  ) async {
    final result = await showSignalEditorDialog(
      context,
      initialLabel: step.label,
      initialCode: step.code,
      title: 'Befehl bearbeiten',
    );
    if (result == null || !context.mounted) return;
    final updated = <MacroStep>[
      for (final s in entry.steps)
        if (s.id == step.id)
          s.copyWith(label: result.label, code: result.code)
        else
          s,
    ];
    await _saveSteps(ref, updated);
    if (context.mounted) showAppSnackBar(context, 'Befehl „${result.label}“ gespeichert.');
  }

  Future<void> _editDelay(
    BuildContext context,
    WidgetRef ref,
    MacroWithSteps entry,
    MacroStep step,
  ) async {
    final delay = await showDelayDialog(context, initialMs: step.delayMsAfter);
    if (delay == null || !context.mounted) return;
    final updated = <MacroStep>[
      for (final s in entry.steps)
        if (s.id == step.id) s.copyWith(delayMsAfter: delay) else s,
    ];
    await _saveSteps(ref, updated);
  }

  Future<void> _deleteStep(
    BuildContext context,
    WidgetRef ref,
    MacroWithSteps entry,
    MacroStep step,
  ) async {
    final remaining = entry.steps.where((s) => s.id != step.id).toList();
    await _saveSteps(ref, remaining);
    if (context.mounted) showAppSnackBar(context, 'Schritt „${step.label}“ entfernt.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final macroAsync = ref.watch(macroWithStepsProvider(macroId));
    final entry = macroAsync.value;
    final scheme = Theme.of(context).colorScheme;

    if (macroAsync.isLoading && entry == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (entry == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Makro bearbeiten')),
        body: EmptyState(
          icon: Icons.search_off,
          title: 'Makro nicht gefunden',
          message: 'Dieses Makro existiert nicht mehr oder wurde gelöscht.',
          action: FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Zurück'),
          ),
        ),
      );
    }

    final macro = entry.macro;
    final steps = entry.steps;

    Future<void> reorder(int oldIndex, int newIndex) async {
      final list = List<MacroStep>.of(steps);
      final moved = list.removeAt(oldIndex);
      list.insert(newIndex, moved);
      await _saveSteps(ref, list);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Makro bearbeiten'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Makro-Details bearbeiten',
            onPressed: () {
              Haptics.tap();
              _editDetails(context, ref, macro);
            },
            icon: const Icon(Icons.edit_outlined),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton.filledTonal(
              tooltip: 'Makro ausführen',
              onPressed: () {
                Haptics.press();
                context.push('/macro-run/${macro.id}');
              },
              icon: const Icon(Icons.play_arrow),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Icon(
                      IconCatalog.macroIcon(macro.iconKey),
                      size: 28,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          macro.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (macro.description != null && macro.description!.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 3),
                          Text(
                            macro.description!,
                            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.3),
                          ),
                        ],
                        const SizedBox(height: 5),
                        Text(
                          '${steps.length == 1 ? '1 Schritt' : '${steps.length} Schritte'} · '
                          'ca. ${formatDurationMs(entry.estimatedDurationMs)} inkl. Pausen',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () {
                Haptics.press();
                _addStep(context, ref, entry);
              },
              icon: const Icon(Icons.add),
              label: const Text('Schritt hinzufügen'),
            ),
          ),
          const SizedBox(height: 12),
          if (steps.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  'Noch keine Schritte. Füge Befehle hinzu – z. B. „TV an“ (Fernbedienung) '
                  'gefolgt von „Soundbar an“ und „Eingang HDMI 1“. Die Pause nach jedem '
                  'Befehl lässt sich pro Schritt einstellen.',
                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                ),
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: steps.length,
              onReorderItem: reorder,
              itemBuilder: (context, index) {
                final step = steps[index];
                // RepaintBoundary: Schritte einzeln neu zeichnen; der
                // Schlüssel bleibt auf dem äußersten Widget (Reorderable).
                return RepaintBoundary(
                  key: ValueKey<String>('macro-step-${step.id}'),
                  child: Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Icon(Icons.drag_handle, color: scheme.onSurfaceVariant),
                          ),
                        ),
                        Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.only(top: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${index + 1}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                step.label,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                IrCodeDescriber.describe(step.code),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () {
                                  Haptics.tap();
                                  _editDelay(context, ref, entry, step);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(Icons.timer_outlined, size: 15, color: scheme.onSurfaceVariant),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'Pause danach: ${formatDurationMs(step.delayMsAfter)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.edit, size: 12, color: scheme.onSurfaceVariant),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          children: <Widget>[
                            IconButton(
                              tooltip: 'Befehl bearbeiten',
                              onPressed: () => _editStep(context, ref, entry, step),
                              icon: const Icon(Icons.edit_outlined, size: 20),
                            ),
                            IconButton(
                              tooltip: 'Schritt löschen',
                              onPressed: () => _deleteStep(context, ref, entry, step),
                              icon: Icon(Icons.delete_outline, size: 20, color: scheme.error),
                            ),
                          ],
                        ),
                      ],
                    ),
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

/// Auswahl einer Taste aus allen vorhandenen Fernbedienungen.
class _RemoteKeyPickerSheet extends StatefulWidget {
  final RemoteRepository repository;

  const _RemoteKeyPickerSheet({required this.repository});

  @override
  State<_RemoteKeyPickerSheet> createState() => _RemoteKeyPickerSheetState();
}

class _RemoteKeyPickerSheetState extends State<_RemoteKeyPickerSheet> {
  late final Future<List<RemoteWithKeys>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.getAllRemotesWithKeys();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: <Widget>[
              Icon(Icons.settings_remote, color: scheme.primary),
              const SizedBox(width: 10),
              Text(
                'Taste auswählen',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<RemoteWithKeys>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              final remotes = snapshot.data ?? const <RemoteWithKeys>[];
              final withKeys = remotes.where((r) => r.keys.isNotEmpty).toList();
              if (withKeys.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Es gibt noch keine Fernbedienung mit Tasten. Lege zuerst eine Taste an '
                      'oder wähle „Eigenes Signal eingeben“.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                    ),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                itemCount: withKeys.length,
                itemBuilder: (context, index) {
                  final remote = withKeys[index];
                  return ExpansionTile(
                    shape: const Border(),
                    collapsedShape: const Border(),
                    leading: Icon(
                      IconCatalog.deviceIcon(remote.device.iconKey),
                      color: scheme.primary,
                    ),
                    title: Text(
                      remote.device.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      remote.device.category.label,
                      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                    children: <Widget>[
                      for (final key in remote.keys)
                        ListTile(
                          key: ValueKey<String>('picker-key-${key.id}'),
                          leading: key.iconKey == null
                              ? const SizedBox(width: 24, height: 24)
                              : IconCatalog.iconWidget(
                                  key.iconKey!,
                                  size: 24,
                                  color: scheme.onSurfaceVariant,
                                ),
                          title: Text(key.label),
                          subtitle: Text(
                            IrCodeDescriber.describe(key.code),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () {
                            Haptics.tap();
                            Navigator.of(context).pop(_PickedSignal(key.label, key.code));
                          },
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
