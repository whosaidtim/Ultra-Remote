import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/macro.dart';
import '../../../backend/util/formatting.dart';
import '../../dialogs/common_dialogs.dart';
import '../../dialogs/macro_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/macro_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';

/// Übersicht aller Makros mit Start-, Bearbeiten- und Löschfunktion.
class MacrosScreen extends ConsumerWidget {
  const MacrosScreen({super.key});

  Future<void> _createMacro(BuildContext context, WidgetRef ref) async {
    final result = await showMacroDialog(context);
    if (result == null) return;
    try {
      final macro = await ref.read(macroRepositoryProvider).createMacro(
            name: result.name,
            iconKey: result.iconKey,
            description: result.description,
          );
      if (!context.mounted) return;
      showAppSnackBar(context, 'Makro „${macro.name}“ angelegt.');
      context.push('/macro-editor/${macro.id}');
    } on ArgumentError catch (error) {
      if (context.mounted) showAppSnackBar(context, '${error.message}', error: true);
    }
  }

  Future<void> _deleteMacro(
    BuildContext context,
    WidgetRef ref,
    Macro macro,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Makro löschen?',
      message: 'Das Makro „${macro.name}“ und alle seine Schritte werden gelöscht. '
          'Die Fernbedienungen selbst bleiben unverändert.',
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(macroRepositoryProvider).deleteMacro(macro.id);
    if (context.mounted) showAppSnackBar(context, 'Makro „${macro.name}“ gelöscht.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final macrosAsync = ref.watch(macrosProvider);
    final macros = macrosAsync.value ?? const <MacroWithSteps>[];
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Makros')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_new_macro',
        onPressed: () {
          Haptics.press();
          _createMacro(context, ref);
        },
        icon: const Icon(Icons.add),
        label: const Text('Neues Makro'),
      ),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          Expanded(
            child: macrosAsync.isLoading && macros.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : macros.isEmpty
                    ? EmptyState(
                        icon: Icons.playlist_play,
                        title: 'Noch keine Makros',
                        message:
                            'Fasse mehrere IR-Befehle zu einem Makro zusammen – z. B. „Filmabend“: TV an → Soundbar an → Eingang wechseln. Pausen zwischen den Befehlen sind frei einstellbar.',
                        action: FilledButton.icon(
                          onPressed: () {
                            Haptics.press();
                            _createMacro(context, ref);
                          },
                          icon: const Icon(Icons.add),
                          label: const Text('Erstes Makro anlegen'),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
                        itemCount: macros.length,
                        itemBuilder: (context, index) {
                          final entry = macros[index];
                          final macro = entry.macro;
                          final stepCount = entry.steps.length;
                          return RepaintBoundary(
                            key: ValueKey<String>('macro-${macro.id}'),
                            child: Card(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                Haptics.tap();
                                context.push('/macro-editor/${macro.id}');
                              },
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                                child: Row(
                                  children: <Widget>[
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: BoxDecoration(
                                        color: scheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Icon(
                                        IconCatalog.macroIcon(macro.iconKey),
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
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(fontWeight: FontWeight.w700, fontSize: 15.5),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            stepCount == 0
                                                ? 'Noch keine Schritte'
                                                : '${stepCount == 1 ? '1 Schritt' : '$stepCount Schritte'} · ca. ${formatDurationMs(entry.estimatedDurationMs)}',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                          if (macro.description != null &&
                                              macro.description!.isNotEmpty) ...<Widget>[
                                            const SizedBox(height: 2),
                                            Text(
                                              macro.description!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton.filledTonal(
                                      tooltip: 'Makro ausführen',
                                      onPressed: () {
                                        Haptics.press();
                                        context.push('/macro-run/${macro.id}');
                                      },
                                      icon: const Icon(Icons.play_arrow),
                                    ),
                                    MenuAnchor(
                                      style: const MenuStyle(
                                        alignment: AlignmentDirectional.bottomEnd,
                                      ),
                                      builder: (context, controller, child) {
                                        return IconButton(
                                          tooltip: 'Aktionen',
                                          icon: const Icon(Icons.more_vert),
                                          onPressed: () {
                                            if (controller.isOpen) {
                                              controller.close();
                                            } else {
                                              controller.open();
                                            }
                                          },
                                        );
                                      },
                                      menuChildren: <Widget>[
                                        MenuItemButton(
                                          onPressed: () {
                                            Haptics.tap();
                                            context.push('/macro-editor/${macro.id}');
                                          },
                                          child: const Text('Bearbeiten'),
                                        ),
                                        MenuItemButton(
                                          onPressed: () async {
                                            Haptics.tap();
                                            await _deleteMacro(context, ref, macro);
                                          },
                                          child: Text(
                                            'Löschen',
                                            style: TextStyle(color: scheme.error),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
