import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../../backend/lan/lan_device.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/models/sort_mode.dart';
import '../../../backend/models/sort_setting.dart';
import '../../../backend/repositories/sort_repository.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/remote_source_picker.dart';
import '../../dialogs/room_actions.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../providers/lan_providers.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/remote_tile.dart';
import '../../widgets/sort_menu_button.dart';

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
    final lanDevices =
        (ref.watch(lanDevicesProvider).value ?? const <LanDevice>[])
            .where((device) => device.roomId == roomId)
            .toList();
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
          MenuAnchor(
            style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
            builder: (context, controller, child) {
              return IconButton(
                tooltip: 'Raum-Aktionen',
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
                leadingIcon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  Haptics.tap();
                  await createOrEditRoomFlow(context, ref, existing: room);
                },
                child: const Text('Raum bearbeiten'),
              ),
              MenuItemButton(
                leadingIcon: Icon(
                  Icons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                onPressed: () async {
                  Haptics.tap();
                  final deleted = await deleteRoomFlow(context, ref, room);
                  if (deleted && context.mounted) context.pop();
                },
                child: Text(
                  'Raum löschen',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
      // Wie auf der Startseite: gleiches Icon, gleiche Beschriftung
      // und gleicher Flow (neu / eigene kopieren / Datenbank) –
      // die neue Fernbedienung landet direkt in diesem Raum.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_room_remote',
        onPressed: () {
          Haptics.press();
          showAddRemoteSourceFlow(context, ref, roomId: room.id);
        },
        icon: const Icon(Icons.settings_remote),
        label: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('+'),
            SizedBox(width: 4),
            Text('Fernbedienung'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 110),
        children: <Widget>[
          const IrHardwareBanner(),
          if (remotes.isEmpty && lanDevices.isEmpty)
            EmptyState(
              icon: Icons.settings_remote_outlined,
              title: 'Noch keine Fernbedienungen',
              message: 'Lege eine Fernbedienung an, um sie in „${room.name}“ zu nutzen.',
              action: OutlinedButton.icon(
                onPressed: () {
                  Haptics.press();
                  showAddRemoteSourceFlow(context, ref, roomId: room.id);
                },
                icon: const Icon(Icons.settings_remote),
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
          // LAN-Geräte desselben Raums (Hybrid-Raum mit IR).
          if (lanDevices.isNotEmpty) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 6),
              child: Text(
                'LAN-Geräte',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              child: Column(
                children: <Widget>[
                  for (final device in lanDevices)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          device.viaCast
                              ? SimpleIcons.google
                              : SimpleIcons.android,
                        ),
                        title: Text(device.name),
                        subtitle: Text(
                          '${device.host}:${device.port}'
                          '${device.paired ? ' · Gekoppelt' : ' · Nicht gekoppelt'}',
                        ),
                        trailing: device.type == LanDeviceType.androidTv
                            ? const Icon(Icons.chevron_right)
                            : null,
                        onTap: device.type == LanDeviceType.androidTv
                            ? () => context.push('/lan/${device.id}')
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
