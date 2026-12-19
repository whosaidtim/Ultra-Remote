import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/ir_key.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/remote_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/demo_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_button_tile.dart';

enum _RemoteMenuAction { edit, keys, move, share, delete }

/// Ansicht einer Fernbedienung: Tastenraster mit haptischem Feedback,
/// Senden per Fingertipp und Bearbeiten per Langdruck.
class RemoteScreen extends ConsumerWidget {
  final String remoteId;

  const RemoteScreen({super.key, required this.remoteId});

  Future<void> _pressKey(
    BuildContext context,
    WidgetRef ref,
    IrKey key,
  ) async {
    Haptics.tap();
    final outcome = await ref.read(irSendServiceProvider).sendCode(key.code);
    if (!context.mounted) return;
    showSendOutcome(context, outcome);
  }

  Future<void> _openSignalEditor(
    BuildContext context,
    WidgetRef ref, {
    IrKey? existing,
  }) async {
    final repository = ref.read(remoteRepositoryProvider);
    final result = await showSignalEditorDialog(
      context,
      initialLabel: existing?.label,
      initialIconKey: existing?.iconKey,
      initialCode: existing?.code,
      title: existing == null ? 'Neue Taste' : 'Taste bearbeiten',
    );
    if (result == null || !context.mounted) return;
    try {
      if (existing == null) {
        await repository.addKey(
          remoteId: remoteId,
          label: result.label,
          iconKey: result.iconKey,
          code: result.code,
        );
        if (context.mounted) {
          showAppSnackBar(context, 'Taste „${result.label}“ hinzugefügt.');
        }
      } else {
        await repository.updateKey(
          existing.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            code: result.code,
          ),
        );
        if (context.mounted) {
          showAppSnackBar(context, 'Taste „${result.label}“ gespeichert.');
        }
      }
    } on ArgumentError catch (error) {
      if (context.mounted) {
        showAppSnackBar(context, '${error.message}', error: true);
      }
    }
  }

  Future<void> _showKeyActions(
    BuildContext context,
    WidgetRef ref,
    IrKey key,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              title: Text(key.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('Tippen zum Senden · Langdruck für Optionen'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Taste bearbeiten'),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text('Taste löschen', style: TextStyle(color: scheme.error)),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _openSignalEditor(context, ref, existing: key);
    } else if (action == 'delete') {
      await ref.read(remoteRepositoryProvider).deleteKey(key.id);
      if (context.mounted) {
        showAppSnackBar(context, 'Taste „${key.label}“ gelöscht.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remoteAsync = ref.watch(remoteWithKeysProvider(remoteId));
    final data = remoteAsync.value;
    final scheme = Theme.of(context).colorScheme;

    if (remoteAsync.isLoading && data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Fernbedienung')),
        body: EmptyState(
          icon: Icons.search_off,
          title: 'Fernbedienung nicht gefunden',
          message: 'Diese Fernbedienung existiert nicht mehr oder wurde gelöscht.',
          action: FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Zurück'),
          ),
        ),
      );
    }

    final device = data.device;
    final keys = data.keys;
    final isDemo = ref.watch(irGatewayProvider).isDemoMode;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(device.name, overflow: TextOverflow.ellipsis),
            Text(
              _subtitle(device),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: device.isFavorite ? 'Anheftung lösen' : 'Oben anheften',
            onPressed: () {
              Haptics.tap();
              ref
                  .read(remoteRepositoryProvider)
                  .setFavorite(device.id, !device.isFavorite);
            },
            icon: Icon(
              device.isFavorite ? Icons.push_pin : Icons.push_pin_outlined,
              color: device.isFavorite ? scheme.primary : null,
            ),
          ),
          PopupMenuButton<_RemoteMenuAction>(
            tooltip: 'Aktionen',
            onSelected: (action) async {
              Haptics.tap();
              switch (action) {
                case _RemoteMenuAction.edit:
                  await editRemoteFlow(context, ref, device);
                case _RemoteMenuAction.keys:
                  if (context.mounted) context.push('/remote-editor/$remoteId');
                case _RemoteMenuAction.move:
                  await moveRemoteToRoomFlow(context, ref, device);
                case _RemoteMenuAction.share:
                  await shareRemoteFlow(context, ref, device);
                case _RemoteMenuAction.delete:
                  final deleted = await deleteRemoteFlow(context, ref, device);
                  if (deleted && context.mounted) context.pop();
              }
            },
            itemBuilder: (context) => <PopupMenuEntry<_RemoteMenuAction>>[
              const PopupMenuItem<_RemoteMenuAction>(
                value: _RemoteMenuAction.edit,
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Details bearbeiten'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem<_RemoteMenuAction>(
                value: _RemoteMenuAction.keys,
                child: ListTile(
                  leading: Icon(Icons.tune),
                  title: Text('Tasten verwalten'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem<_RemoteMenuAction>(
                value: _RemoteMenuAction.move,
                child: ListTile(
                  leading: Icon(Icons.drive_file_move_outlined),
                  title: Text('In Raum verschieben'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem<_RemoteMenuAction>(
                value: _RemoteMenuAction.share,
                child: ListTile(
                  leading: Icon(Icons.share_outlined),
                  title: Text('Teilen (.ultraremote)'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem<_RemoteMenuAction>(
                value: _RemoteMenuAction.delete,
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: scheme.error),
                  title: Text('Löschen', style: TextStyle(color: scheme.error)),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_key',
        onPressed: () {
          Haptics.press();
          _openSignalEditor(context, ref);
        },
        icon: const Icon(Icons.add),
        label: const Text('Taste'),
      ),
      body: Column(
        children: <Widget>[
          const DemoModeBanner(),
          if (keys.isEmpty)
            Expanded(
              child: EmptyState(
                icon: Icons.touch_app_outlined,
                title: 'Noch keine Tasten',
                message:
                    'Lege die erste Taste an – per Protokoll (z. B. NEC), Pronto-HEX oder Raw-Timings. Du kannst jedes Signal vor dem Speichern testen.',
                action: FilledButton.icon(
                  onPressed: () {
                    Haptics.press();
                    _openSignalEditor(context, ref);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Erste Taste anlegen'),
                ),
              ),
            )
          else
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final columns = width >= 840
                      ? 6
                      : width >= 640
                          ? 5
                          : width >= 480
                              ? 4
                              : 3;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                    itemCount: keys.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.02,
                    ),
                    itemBuilder: (context, index) {
                      final key = keys[index];
                      return IrButtonTile(
                        key: ValueKey<String>('ir-key-${key.id}'),
                        label: key.label,
                        iconKey: key.iconKey,
                        accent: key.iconKey == 'power',
                        onTap: () => _pressKey(context, ref, key),
                        onLongPress: () {
                          Haptics.press();
                          _showKeyActions(context, ref, key);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          if (isDemo && keys.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                'Tipp: Langdruck auf eine Taste öffnet Bearbeiten/Löschen.',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  static String _subtitle(RemoteDevice device) {
    final parts = <String>[device.category.label];
    if (device.brand != null && device.brand!.isNotEmpty) parts.add(device.brand!);
    if (device.model != null && device.model!.isNotEmpty) parts.add(device.model!);
    return parts.join(' · ');
  }
}
