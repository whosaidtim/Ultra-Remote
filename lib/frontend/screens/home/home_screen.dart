import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/remote_device.dart';
import '../../../backend/models/room.dart';
import '../../../backend/models/sort_mode.dart';
import '../../../backend/models/sort_setting.dart';
import '../../../backend/repositories/sort_repository.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/room_actions.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/remote_tile.dart';
import '../../widgets/room_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sort_menu_button.dart';

/// Startbildschirm: angeheftete Favoriten, Fernbedienungen ohne Raum und
/// Räume – jeweils sortierbar (A–Z, Z–A, benutzerdefiniert).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(favoriteRemotesProvider).value ?? const <RemoteDevice>[];
    final homeRemotes = ref.watch(homeRemotesProvider).value ?? const <RemoteDevice>[];
    final homeRemotesLoading = ref.watch(allRemotesProvider).isLoading;
    final rooms = ref.watch(homeRoomsProvider).value ?? const <Room>[];
    final roomsLoading = ref.watch(roomsProvider).isLoading;
    final counts = ref.watch(roomRemoteCountsProvider);

    const remotesScope = SortRepository.homeRemotesScope;
    const roomsScope = SortRepository.homeRoomsScope;
    final remotesSetting = ref.watch(sortSettingProvider(remotesScope)).value ??
        const SortSetting(scopeKey: remotesScope);
    final roomsSetting = ref.watch(sortSettingProvider(roomsScope)).value ??
        const SortSetting(scopeKey: roomsScope);

    final remoteRepo = ref.read(remoteRepositoryProvider);
    final sortRepo = ref.read(sortRepositoryProvider);

    void openRemote(RemoteDevice remote) => context.push('/remote/${remote.id}');
    void openRoom(Room room) => context.push('/room/${room.id}');

    Future<void> reorderRemotes(int oldIndex, int newIndex) async {
      final ids = homeRemotes.map((r) => r.id).toList();
      final moved = ids.removeAt(oldIndex);
      ids.insert(newIndex, moved);
      await sortRepo.saveCustomOrder(remotesScope, ids);
    }

    Future<void> reorderRooms(int oldIndex, int newIndex) async {
      final ids = rooms.map((r) => r.id).toList();
      final moved = ids.removeAt(oldIndex);
      ids.insert(newIndex, moved);
      await sortRepo.saveCustomOrder(roomsScope, ids);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ultra Remote'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Import & Export',
            icon: const Icon(Icons.import_export),
            onPressed: () {
              Haptics.tap();
              context.push('/exchange');
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          FloatingActionButton.small(
            heroTag: 'fab_new_room',
            tooltip: 'Neuer Raum',
            onPressed: () {
              Haptics.press();
              createOrEditRoomFlow(context, ref);
            },
            child: const Icon(Icons.create_new_folder_outlined),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'fab_new_remote',
            onPressed: () {
              Haptics.press();
              createRemoteFlow(context, ref);
            },
            icon: const Icon(Icons.add),
            label: const Text('Fernbedienung'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: <Widget>[
          const IrHardwareBanner(),

          // -------------------------------------------------------------
          // Favoriten (angeheftete Fernbedienungen)
          // -------------------------------------------------------------
          if (favorites.isNotEmpty) ...<Widget>[
            SectionHeader(title: 'Favoriten', count: favorites.length),
            SizedBox(
              height: 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: favorites.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) => _FavoriteCard(
                  remote: favorites[index],
                  onTap: () => openRemote(favorites[index]),
                  onUnpin: () {
                    Haptics.tap();
                    remoteRepo.setFavorite(favorites[index].id, false);
                    showAppSnackBar(
                      context,
                      'Anheftung von „${favorites[index].name}“ gelöst.',
                    );
                  },
                ),
              ),
            ),
          ],

          // -------------------------------------------------------------
          // Fernbedienungen direkt auf dem Startbildschirm
          // -------------------------------------------------------------
          SectionHeader(
            title: 'Fernbedienungen',
            count: homeRemotes.length,
            trailing: SortMenuButton(
              scopeKey: remotesScope,
              currentOrder: () => homeRemotes.map((r) => r.id).toList(),
            ),
          ),
          if (homeRemotesLoading && homeRemotes.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (homeRemotes.isEmpty)
            _InlineHint(
              icon: Icons.settings_remote,
              title: 'Noch keine Fernbedienungen hier',
              message:
                  'Lege unten mit „Fernbedienung“ eine neue an – oder verschiebe eine aus einem Raum auf den Startbildschirm.',
            )
          else if (remotesSetting.mode == SortMode.custom)
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: homeRemotes.length,
              onReorderItem: reorderRemotes,
              itemBuilder: (context, index) {
                final remote = homeRemotes[index];
                return Padding(
                  key: ValueKey<String>('remote-${remote.id}'),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: RemoteTile(
                    remote: remote,
                    onTap: () => openRemote(remote),
                    onToggleFavorite: () => remoteRepo
                        .setFavorite(remote.id, !remote.isFavorite),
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
                  ),
                );
              },
            )
          else
            for (final remote in homeRemotes)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: RemoteTile(
                  remote: remote,
                  onTap: () => openRemote(remote),
                  onToggleFavorite: () =>
                      remoteRepo.setFavorite(remote.id, !remote.isFavorite),
                  onMenu: () => showRemoteActionsSheet(context, ref, remote),
                ),
              ),

          // -------------------------------------------------------------
          // Räume
          // -------------------------------------------------------------
          SectionHeader(
            title: 'Räume',
            count: rooms.length,
            trailing: SortMenuButton(
              scopeKey: roomsScope,
              currentOrder: () => rooms.map((r) => r.id).toList(),
            ),
          ),
          if (roomsLoading && rooms.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (rooms.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                child: EmptyState(
                  icon: Icons.meeting_room_outlined,
                  title: 'Noch keine Räume',
                  message:
                      'Lege Räume wie Wohnzimmer, Schlafzimmer oder Küche an, um deine Fernbedienungen zu ordnen.',
                  action: OutlinedButton.icon(
                    onPressed: () {
                      Haptics.press();
                      createOrEditRoomFlow(context, ref);
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Raum anlegen'),
                  ),
                ),
              ),
            )
          else if (roomsSetting.mode == SortMode.custom)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: rooms.length,
                onReorderItem: reorderRooms,
                itemBuilder: (context, index) {
                  final room = rooms[index];
                  return RoomTile(
                    key: ValueKey<String>('room-${room.id}'),
                    room: room,
                    remoteCount: counts[room.id] ?? 0,
                    onTap: () => openRoom(room),
                    onEdit: () => createOrEditRoomFlow(context, ref, existing: room),
                    onDelete: () => deleteRoomFlow(context, ref, room),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Icon(
                          Icons.drag_handle,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final columns = (constraints.maxWidth / 180).floor().clamp(2, 5);
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: rooms.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 132,
                    ),
                    itemBuilder: (context, index) {
                      final room = rooms[index];
                      return RoomCard(
                        room: room,
                        remoteCount: counts[room.id] ?? 0,
                        onTap: () => openRoom(room),
                        onEdit: () => createOrEditRoomFlow(context, ref, existing: room),
                        onDelete: () => deleteRoomFlow(context, ref, room),
                      );
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _FavoriteCard extends StatelessWidget {
  final RemoteDevice remote;
  final VoidCallback onTap;
  final VoidCallback onUnpin;

  const _FavoriteCard({
    required this.remote,
    required this.onTap,
    required this.onUnpin,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 156,
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Haptics.tap();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        IconCatalog.deviceIcon(remote.iconKey),
                        size: 19,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Anheftung lösen',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                      onPressed: onUnpin,
                      icon: Icon(Icons.push_pin, size: 18, color: scheme.primary),
                    ),
                  ],
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    remote.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  remote.category.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineHint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _InlineHint({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: TextStyle(color: scheme.onSurfaceVariant, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
