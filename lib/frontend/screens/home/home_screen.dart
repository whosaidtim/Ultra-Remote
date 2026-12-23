import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/app_settings.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/models/room.dart';
import '../../../backend/models/sort_mode.dart';
import '../../../backend/models/sort_setting.dart';
import '../../../backend/repositories/sort_repository.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/remote_source_picker.dart';
import '../../dialogs/room_actions.dart';
import '../../providers/app_providers.dart';
import '../../providers/home_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/remote_tile.dart';
import '../../widgets/room_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/sort_menu_button.dart';

/// Startbildschirm: eine gemeinsame Liste aller Fernbedienungen
/// ohne Raum plus Favoriten (mit Stern markiert, bei Favoriten aus
/// Räumen mit Raumnamen in der Unterzeile) und darunter die Räume
/// – jeweils sortierbar (A–Z, Z–A, benutzerdefiniert).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites =
        ref.watch(favoriteRemotesProvider).value ?? const <RemoteDevice>[];
    final homeRemotes =
        ref.watch(homeRemotesProvider).value ?? const <RemoteDevice>[];
    final homeRemotesLoading = ref.watch(allRemotesProvider).isLoading;
    final rooms = ref.watch(homeRoomsProvider).value ?? const <Room>[];
    final roomsLoading = ref.watch(roomsProvider).isLoading;
    final counts = ref.watch(roomRemoteCountsProvider);
    // Vorlauf über der Startliste (Statusleiste + AppBar + ggf.
    // Hardware-Banner + Sektionskopf) für den Scroll-Deckel der
    // gemeinsamen Liste: Die Räume sollen spätestens auf halber
    // Bildschirmhöhe beginnen.
    final bannerShown =
        ref.watch(hardwareInfoProvider).value?.hasIrEmitter == false;
    final topOverhead =
        MediaQuery.paddingOf(context).top + 56 + (bannerShown ? 76 : 0) + 46;

    const remotesScope = SortRepository.homeRemotesScope;
    const roomsScope = SortRepository.homeRoomsScope;
    final remotesSetting =
        ref.watch(sortSettingProvider(remotesScope)).value ??
        const SortSetting(scopeKey: remotesScope);
    final roomsSetting =
        ref.watch(sortSettingProvider(roomsScope)).value ??
        const SortSetting(scopeKey: roomsScope);
    // Darstellungsart der Räume (Grid/Liste) – gespeicherte Wahl,
    // unabhängig von der Sortierung (wechselt nie von allein).
    final roomsLayout = ref.watch(effectiveSettingsProvider).roomsLayout;
    final roomColumns = (MediaQuery.sizeOf(context).width / 180).floor().clamp(
      2,
      5,
    );
    // Sortier-Bearbeitungsmodus je Sektion (nur bei
    // benutzerdefinierter Sortierung wirksam): Drag-Griffe bzw.
    // Ziehen erscheinen erst nach Antippen des Stifts in der
    // Kopfzeile; die Checkmark schaltet ihn wieder aus.
    final remotesEditing =
        remotesSetting.mode == SortMode.custom &&
        ref.watch(remotesEditModeProvider);
    final roomsEditing =
        roomsSetting.mode == SortMode.custom &&
        ref.watch(roomsEditModeProvider);

    // Gemeinsame Startliste: Fernbedienungen ohne Raum plus
    // Favoriten aus Räumen (dedupliziert per ID), sortiert nach
    // der Fernbedienungen-Einstellung des Startbildschirms.
    final homeById = <String, RemoteDevice>{
      for (final remote in homeRemotes) remote.id: remote,
    };
    for (final favorite in favorites) {
      homeById.putIfAbsent(favorite.id, () => favorite);
    }
    final homeList = sortBySetting(
      homeById.values.toList(),
      remotesSetting,
      idOf: (remote) => remote.id,
      nameOf: (remote) => remote.name,
    );
    final roomNameById = <String, String>{
      for (final room in rooms) room.id: room.name,
    };

    /// Unterzeile einer Startlisten-Kachel: Bei Favoriten aus
    /// einem Raum steht dort der Raumname (unterscheidet
    /// gleichnamige Geräte); sonst `null` = Standard-Unterzeile.
    String? subtitleFor(RemoteDevice remote) =>
        remote.isFavorite && remote.roomId != null
        ? roomNameById[remote.roomId]
        : null;

    final sortRepo = ref.read(sortRepositoryProvider);

    void openRemote(RemoteDevice remote) =>
        context.push('/remote/${remote.id}');
    void openRoom(Room room) => context.push('/room/${room.id}');

    Future<void> reorderRemotes(int oldIndex, int newIndex) async {
      final ids = homeList.map((r) => r.id).toList();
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
            tooltip: 'Papierkorb',
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              Haptics.tap();
              context.push('/trash');
            },
          ),
          IconButton(
            tooltip: 'Makros',
            icon: const Icon(Icons.playlist_play),
            onPressed: () {
              Haptics.tap();
              context.push('/macros');
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          FloatingActionButton.extended(
            heroTag: 'fab_new_room',
            tooltip: 'Neuer Raum',
            onPressed: () {
              Haptics.press();
              createOrEditRoomFlow(context, ref);
            },
            icon: const Icon(Icons.meeting_room_outlined),
            label: const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[Text('+'), SizedBox(width: 4), Text('Raum')],
            ),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'fab_new_remote',
            onPressed: () {
              Haptics.press();
              showAddRemoteSourceFlow(context, ref);
            },
            // Fernbedienungs-Gerät mit Signalbögen oben.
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
        ],
      ),
      // CustomScrollView mit Slivers: lange Listen werden lazy gebaut
      // statt als Column-/ListView-Kinder vollständig layoutet.
      body: CustomScrollView(
        slivers: <Widget>[
          const SliverToBoxAdapter(child: IrHardwareBanner()),

          // -------------------------------------------------------------
          // Gemeinsame Startliste: alle Fernbedienungen ohne Raum
          // plus Favoriten aus Räumen (dedupliziert; Favoriten mit
          // Stern markiert). Leer = Sektion komplett ausgeblendet.
          // Ab der 5. Fernbedienung scrollt die Liste eigenständig
          // (Höhe gedeckelt), sodass die Räume spätestens auf halber
          // Bildschirmhöhe beginnen.
          // -------------------------------------------------------------
          if (homeRemotesLoading && homeList.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (homeList.isNotEmpty) ...<Widget>[
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Fernbedienungen',
                count: homeList.length,
                topPadding: 6,
                trailing: remotesSetting.mode == SortMode.custom
                    ? IconButton(
                        tooltip: remotesEditing ? 'Fertig' : 'Bearbeiten',
                        onPressed: () {
                          Haptics.tap();
                          ref.read(remotesEditModeProvider.notifier).toggle();
                        },
                        icon: Icon(
                          remotesEditing ? Icons.check : Icons.edit_outlined,
                        ),
                      )
                    : null,
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    // Obergrenze: volle 4 Zeilen sichtbar (die Liste
                    // scrollt erst ab dem 5. Eintrag, 76 dp je Zeile
                    // inkl. Abstand); nur auf sehr kurzen
                    // Bildschirmen bleibt unten Platz für die
                    // Räume-Kopfzeile.
                    maxHeight: math.min(
                      4 * 76.0,
                      math.max(
                        160.0,
                        MediaQuery.sizeOf(context).height - topOverhead - 120,
                      ),
                    ),
                  ),
                  // shrinkWrap: Die Liste nimmt nur bei wenigen
                  // Einträgen deren Höhe ein (keine Leerfläche
                  // darunter); über dem Deckel scrollt sie intern.
                  child: remotesEditing
                      ? ReorderableListView.builder(
                          shrinkWrap: true,
                          buildDefaultDragHandles: false,
                          itemCount: homeList.length,
                          onReorderItem: reorderRemotes,
                          itemBuilder: (context, index) {
                            final remote = homeList[index];
                            return Padding(
                              key: ValueKey<String>('remote-${remote.id}'),
                              padding: EdgeInsets.zero,
                              child: RemoteTile(
                                remote: remote,
                                showFavoriteStar: true,
                                subtitleOverride: subtitleFor(remote),
                                onToggleFavorite: () {
                                  ref
                                      .read(remoteRepositoryProvider)
                                      .setFavorite(remote.id, false);
                                  showAppSnackBar(
                                    context,
                                    '„${remote.name}“ aus Favoriten entfernt.',
                                  );
                                },
                                onTap: () => openRemote(remote),
                                onMenu: () => showRemoteActionsSheet(
                                  context,
                                  ref,
                                  remote,
                                ),
                                trailing: ReorderableDragStartListener(
                                  index: index,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Icon(
                                      Icons.drag_handle,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        )
                      : ListView.builder(
                          shrinkWrap: true,
                          itemCount: homeList.length,
                          itemBuilder: (context, index) {
                            final remote = homeList[index];
                            return RepaintBoundary(
                              key: ValueKey<String>('remote-${remote.id}'),
                              child: RemoteTile(
                                remote: remote,
                                showFavoriteStar: true,
                                subtitleOverride: subtitleFor(remote),
                                onToggleFavorite: () {
                                  ref
                                      .read(remoteRepositoryProvider)
                                      .setFavorite(remote.id, false);
                                  showAppSnackBar(
                                    context,
                                    '„${remote.name}“ aus Favoriten entfernt.',
                                  );
                                },
                                onTap: () => openRemote(remote),
                                onMenu: () => showRemoteActionsSheet(
                                  context,
                                  ref,
                                  remote,
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ),
          ],

          // -------------------------------------------------------------
          // Räume
          // -------------------------------------------------------------
          SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Räume',
              count: rooms.length,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: roomsLayout == RoomsLayout.grid
                        ? 'Als Liste anzeigen'
                        : 'Als Grid anzeigen',
                    onPressed: () {
                      Haptics.tap();
                      unawaited(
                        ref
                            .read(settingsProvider.notifier)
                            .apply(
                              (s) => s.copyWith(
                                roomsLayout: roomsLayout == RoomsLayout.grid
                                    ? RoomsLayout.list
                                    : RoomsLayout.grid,
                              ),
                            ),
                      );
                    },
                    icon: Icon(
                      roomsLayout == RoomsLayout.grid
                          ? Icons.view_list_outlined
                          : Icons.grid_view_outlined,
                    ),
                  ),
                  if (roomsSetting.mode == SortMode.custom)
                    IconButton(
                      tooltip: roomsEditing ? 'Fertig' : 'Bearbeiten',
                      onPressed: () {
                        Haptics.tap();
                        ref.read(roomsEditModeProvider.notifier).toggle();
                      },
                      icon: Icon(
                        roomsEditing ? Icons.check : Icons.edit_outlined,
                      ),
                    ),
                  SortMenuButton(
                    scopeKey: roomsScope,
                    currentOrder: () => rooms.map((r) => r.id).toList(),
                  ),
                ],
              ),
            ),
          ),
          if (roomsLoading && rooms.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (rooms.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: EmptyState(
                    icon: Icons.meeting_room_outlined,
                    title: 'Noch keine Räume',
                    message: 'Lege Räume wie Wohnzimmer, Schlafzimmer oder Küche an, um deine Fernbedienungen zu ordnen.',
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
              ),
            )
          else if (roomsLayout == RoomsLayout.list && roomsEditing)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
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
                      onEdit: () =>
                          createOrEditRoomFlow(context, ref, existing: room),
                      onDelete: () => deleteRoomFlow(context, ref, room),
                      trailing: ReorderableDragStartListener(
                        index: index,
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            Icons.drag_handle,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            )
          else if (roomsLayout == RoomsLayout.list)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: rooms.length,
                itemBuilder: (context, index) {
                  final room = rooms[index];
                  return RoomTile(
                    key: ValueKey<String>('room-${room.id}'),
                    room: room,
                    remoteCount: counts[room.id] ?? 0,
                    onTap: () => openRoom(room),
                    onEdit: () =>
                        createOrEditRoomFlow(context, ref, existing: room),
                    onDelete: () => deleteRoomFlow(context, ref, room),
                  );
                },
              ),
            )
          else if (roomsEditing)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _ReorderableRoomGrid(
                  rooms: rooms,
                  counts: counts,
                  columns: roomColumns,
                  onTapRoom: openRoom,
                  onEditRoom: (room) =>
                      createOrEditRoomFlow(context, ref, existing: room),
                  onDeleteRoom: (room) => deleteRoomFlow(context, ref, room),
                  onReorder: (ids) =>
                      unawaited(sortRepo.saveCustomOrder(roomsScope, ids)),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid.builder(
                itemCount: rooms.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: roomColumns,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 132,
                ),
                itemBuilder: (context, index) {
                  final room = rooms[index];
                  return RoomCard(
                    key: ValueKey<String>('room-card-${room.id}'),
                    room: room,
                    remoteCount: counts[room.id] ?? 0,
                    onTap: () => openRoom(room),
                    onEdit: () =>
                        createOrEditRoomFlow(context, ref, existing: room),
                    onDelete: () => deleteRoomFlow(context, ref, room),
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

/// Umsortierbares Räume-Grid (nur im Bearbeiten-Modus bei
/// benutzerdefinierter Sortierung): Die Reihenfolge wird während
/// des Ziehens nur lokal umsortiert (kein DB-Schreiben pro
/// Überfahrt – sonst schaukelt sich das Grid per Stream-Update
/// selbst auf und hängt). Gespeichert wird einmal beim Loslassen.
/// Eine Hysterese (250 ms pro Paar) verhindert Hin-und-Her-
/// Tauschen an Zellgrenzen.
class _ReorderableRoomGrid extends StatefulWidget {
  final List<Room> rooms;
  final Map<String, int> counts;
  final int columns;
  final ValueChanged<Room> onTapRoom;
  final ValueChanged<Room> onEditRoom;
  final ValueChanged<Room> onDeleteRoom;
  final ValueChanged<List<String>> onReorder;

  const _ReorderableRoomGrid({
    required this.rooms,
    required this.counts,
    required this.columns,
    required this.onTapRoom,
    required this.onEditRoom,
    required this.onDeleteRoom,
    required this.onReorder,
  });

  @override
  State<_ReorderableRoomGrid> createState() => _ReorderableRoomGridState();
}

class _ReorderableRoomGridState extends State<_ReorderableRoomGrid> {
  late List<Room> _order;
  String? _lastSwapKey;
  DateTime? _lastSwapAt;

  @override
  void initState() {
    super.initState();
    _order = List<Room>.of(widget.rooms);
  }

  @override
  void didUpdateWidget(_ReorderableRoomGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Nur bei echter Mengenänderung (Raum hinzu/entfernt) aus dem
    // Provider übernehmen; reine Umordnungen (eigene Saves) nicht,
    // sonst kämpft der Stream gegen das laufende Ziehen.
    final oldIds = oldWidget.rooms.map((r) => r.id).toSet();
    final newIds = widget.rooms.map((r) => r.id).toSet();
    if (oldIds.length != newIds.length || !oldIds.containsAll(newIds)) {
      _order = List<Room>.of(widget.rooms);
    }
  }

  void _swapTo(String draggedId, String targetId) {
    if (draggedId == targetId) return;
    final now = DateTime.now();
    final pairKey = '$draggedId|$targetId';
    final reverseKey = '$targetId|$draggedId';
    if (_lastSwapAt != null &&
        now.difference(_lastSwapAt!) < const Duration(milliseconds: 250) &&
        (_lastSwapKey == pairKey || _lastSwapKey == reverseKey)) {
      return;
    }
    setState(() {
      final from = _order.indexWhere((r) => r.id == draggedId);
      final to = _order.indexWhere((r) => r.id == targetId);
      if (from < 0 || to < 0 || from == to) return;
      final item = _order.removeAt(from);
      _order.insert(to, item);
      _lastSwapKey = pairKey;
      _lastSwapAt = now;
    });
  }

  void _persistOrder() {
    widget.onReorder(<String>[for (final room in _order) room.id]);
  }

  @override
  Widget build(BuildContext context) {
    final cellWidth =
        (MediaQuery.sizeOf(context).width - 32 - (widget.columns - 1) * 12) /
        widget.columns;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: widget.columns,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        mainAxisExtent: 132,
      ),
      itemCount: _order.length,
      itemBuilder: (context, index) {
        final room = _order[index];
        final card = RoomCard(
          key: ValueKey<String>('room-card-${room.id}'),
          room: room,
          remoteCount: widget.counts[room.id] ?? 0,
          onTap: () => widget.onTapRoom(room),
          onEdit: () => widget.onEditRoom(room),
          onDelete: () => widget.onDeleteRoom(room),
        );
        return DragTarget<String>(
          onMove: (details) => _swapTo(details.data, room.id),
          builder: (context, candidateData, rejectedData) {
            return _DraggableRoomCard(
              roomId: room.id,
              cellWidth: cellWidth,
              isCandidate:
                  candidateData.isNotEmpty && candidateData.first != room.id,
              card: card,
              onDragEnd: _persistOrder,
            );
          },
        );
      },
    );
  }
}

/// Raum-Karte mit sichtbarem Drag-Griff (nur im Bearbeiten-Modus
/// des Räume-Grids): Ziehen am Griff startet sofort (kein
/// Langdruck nötig, keine Kollision mit dem Seiten-Scrollen),
/// die Karte wird währenddessen blass und die Ziel-Kachel beim
/// Überfahren markiert.
class _DraggableRoomCard extends StatefulWidget {
  final String roomId;
  final double cellWidth;
  final bool isCandidate;
  final Widget card;

  /// Wird am Ende eines Ziehens gerufen (Reihenfolge speichern).
  final VoidCallback? onDragEnd;

  const _DraggableRoomCard({
    required this.roomId,
    required this.cellWidth,
    required this.isCandidate,
    required this.card,
    this.onDragEnd,
  });

  @override
  State<_DraggableRoomCard> createState() => _DraggableRoomCardState();
}

class _DraggableRoomCardState extends State<_DraggableRoomCard> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: widget.isCandidate
            ? Border.all(color: scheme.primary, width: 2)
            : null,
      ),
      child: Stack(
        children: <Widget>[
          Opacity(opacity: _dragging ? 0.35 : 1, child: widget.card),
          Positioned(
            right: 8,
            bottom: 8,
            child: Draggable<String>(
              data: widget.roomId,
              onDragStarted: () {
                Haptics.press();
                setState(() => _dragging = true);
              },
              onDraggableCanceled: (_, _) => setState(() => _dragging = false),
              onDragEnd: (_) {
                setState(() => _dragging = false);
                widget.onDragEnd?.call();
              },
              feedback: Material(
                color: Colors.transparent,
                child: Opacity(
                  opacity: 0.9,
                  child: SizedBox(width: widget.cellWidth, child: widget.card),
                ),
              ),
              childWhenDragging: const SizedBox.shrink(),
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Icon(
                  Icons.drag_handle,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
