import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/remote_device.dart';
import '../../../backend/models/sort_mode.dart';
import '../../../backend/models/sort_setting.dart';
import '../../../backend/repositories/sort_repository.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/room_actions.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/remote_tile.dart';
import '../../widgets/sort_menu_button.dart';

enum _RoomMenuAction { edit, delete }

/// Detailansicht eines Raums mit den enthaltenen Fernbedienungen und
/// eigener, persistent gespeicherter Sortierung.
class RoomScreen extends ConsumerWidget {
  final String roomId;

  const RoomScreen({super.key, required this.roomId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roomAsync = ref.watch(roomByIdProvider(roomId));
    final room = roomAsync.value;
    final remotes = ref.watch(roomRemotesProvider(roomId)).value ?? const <RemoteDevice>[];
    final scope = SortRepository.roomScope(roomId);
    final setting = ref.watch(sortSettingProvider(scope)).value ??
        SortSetting(scopeKey: scope);
    final remoteRepo = ref.read(remoteRepositoryProvider);
    final sortRepo = ref.read(sortRepositoryProvider);

    if (roomAsync.isLoading && room == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (room == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Raum')),
        body: EmptyState(
          icon: Icons.search_off,
          title: 'Raum nicht gefunden',
          message: 'Dieser Raum existiert nicht mehr oder wurde gelöscht.',
          action: FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Zurück'),
          ),
        ),
      );
    }

    Future<void> reorder(int oldIndex, int newIndex) async {
      final ids = remotes.map((r) => r.id).toList();
      final moved = ids.removeAt(oldIndex);
      ids.insert(newIndex, moved);
      await sortRepo.saveCustomOrder(scope, ids);
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Flexible(
              child: Text(room.name, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: <Widget>[
          SortMenuButton(
            scopeKey: scope,
            currentOrder: () => remotes.map((r) => r.id).toList(),
          ),
          PopupMenuButton<_RoomMenuAction>(
            tooltip: 'Raum-Aktionen',
            onSelected: (action) async {
              Haptics.tap();
              switch (action) {
                case _RoomMenuAction.edit:
                  await createOrEditRoomFlow(context, ref, existing: room);
                case _RoomMenuAction.delete:
                  final deleted = await deleteRoomFlow(context, ref, room);
                  if (deleted && context.mounted) context.pop();
              }
            },
            itemBuilder: (context) {
              final scheme = Theme.of(context).colorScheme;
              return <PopupMenuEntry<_RoomMenuAction>>[
                const PopupMenuItem<_RoomMenuAction>(
                  value: _RoomMenuAction.edit,
                  child: ListTile(
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Raum bearbeiten'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem<_RoomMenuAction>(
                  value: _RoomMenuAction.delete,
                  child: ListTile(
                    leading: Icon(Icons.delete_outline, color: scheme.error),
                    title: Text('Raum löschen', style: TextStyle(color: scheme.error)),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ];
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_room_remote',
        onPressed: () {
          Haptics.press();
          createRemoteFlow(context, ref, roomId: room.id);
        },
        icon: const Icon(Icons.add),
        label: const Text('Fernbedienung'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: <Widget>[
          const IrHardwareBanner(),
          if (remotes.isEmpty)
            EmptyState(
              icon: Icons.settings_remote_outlined,
              title: 'Noch keine Fernbedienungen',
              message: 'Lege eine Fernbedienung an, um sie in „${room.name}“ zu nutzen.',
              action: OutlinedButton.icon(
                onPressed: () {
                  Haptics.press();
                  createRemoteFlow(context, ref, roomId: room.id);
                },
                icon: const Icon(Icons.add),
                label: const Text('Fernbedienung anlegen'),
              ),
            )
          else if (setting.mode == SortMode.custom)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 6),
                    child: Text(
                      'Reihenfolge per Ziehen am Griff ändern',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ReorderableListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    buildDefaultDragHandles: false,
                    itemCount: remotes.length,
                    onReorderItem: reorder,
                    itemBuilder: (context, index) {
                      final remote = remotes[index];
                      return RemoteTile(
                        key: ValueKey<String>('room-remote-${remote.id}'),
                        remote: remote,
                        onTap: () => context.push('/remote/${remote.id}'),
                        onToggleFavorite: () =>
                            remoteRepo.setFavorite(remote.id, !remote.isFavorite),
                        onMenu: () => showRemoteActionsSheet(context, ref, remote),
                        trailing: ReorderableDragStartListener(
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Icon(
                              Icons.drag_handle,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: <Widget>[
                  for (final remote in remotes)
                    RemoteTile(
                      remote: remote,
                      onTap: () => context.push('/remote/${remote.id}'),
                      onToggleFavorite: () =>
                          remoteRepo.setFavorite(remote.id, !remote.isFavorite),
                      onMenu: () => showRemoteActionsSheet(context, ref, remote),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
