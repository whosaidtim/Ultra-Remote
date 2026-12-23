import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/models/remote_device.dart';
import '../../backend/models/room.dart';
import '../../backend/models/sort_setting.dart';
import '../../backend/repositories/sort_repository.dart';
import 'app_providers.dart';

/// Schalter für den Sortier-Bearbeitungsmodus einer Startseiten-
/// Sektion (Räume / Fernbedienungen): Nur im Bearbeiten-Modus
/// erscheinen Drag-Griffe bzw. ist das Grid ziehbar; der
/// Stift-Knopf in der Sektionskopfzeile wird dann zur
/// Checkmark („Fertig“). Gilt nur bei benutzerdefinierter
/// Sortierung.
class SectionEditModeController extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

/// Bearbeiten-Modus der Räume-Sektion.
final roomsEditModeProvider = NotifierProvider<SectionEditModeController, bool>(
  SectionEditModeController.new,
);

/// Bearbeiten-Modus der Fernbedienungen-Sektion.
final remotesEditModeProvider =
    NotifierProvider<SectionEditModeController, bool>(
      SectionEditModeController.new,
    );

/// Alle Räume (reaktiv).
final roomsProvider = StreamProvider<List<Room>>(
  (ref) => ref.watch(roomRepositoryProvider).watchRooms(),
);

/// Alle Fernbedienungen (reaktiv, ungeordnet).
final allRemotesProvider = StreamProvider<List<RemoteDevice>>(
  (ref) => ref.watch(remoteRepositoryProvider).watchRemotes(),
);

/// Sortier-Einstellung einer Kategorie (z. B. `home_rooms`, `room:<id>`).
final sortSettingProvider = StreamProvider.family<SortSetting, String>(
  (ref, scopeKey) => ref.watch(sortRepositoryProvider).watchSetting(scopeKey),
);

/// Angeheftete Favoriten (alphabetisch), unabhängig vom Raum.
final favoriteRemotesProvider = Provider<AsyncValue<List<RemoteDevice>>>((ref) {
  final remotes = ref.watch(allRemotesProvider);
  return remotes.whenData((list) {
    final favorites = list.where((remote) => remote.isFavorite).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return favorites;
  });
});

/// Fernbedienungen direkt auf dem Startbildschirm (ohne Raum), sortiert.
final homeRemotesProvider = Provider<AsyncValue<List<RemoteDevice>>>((ref) {
  const scope = SortRepository.homeRemotesScope;
  final remotes = ref.watch(allRemotesProvider);
  final setting =
      ref.watch(sortSettingProvider(scope)).value ??
      const SortSetting(scopeKey: scope);
  return remotes.whenData((list) {
    final home = list.where((remote) => remote.roomId == null).toList();
    return sortBySetting(
      home,
      setting,
      idOf: (remote) => remote.id,
      nameOf: (remote) => remote.name,
    );
  });
});

/// Räume auf dem Startbildschirm, sortiert.
final homeRoomsProvider = Provider<AsyncValue<List<Room>>>((ref) {
  const scope = SortRepository.homeRoomsScope;
  final rooms = ref.watch(roomsProvider);
  final setting =
      ref.watch(sortSettingProvider(scope)).value ??
      const SortSetting(scopeKey: scope);
  return rooms.whenData(
    (list) => sortBySetting(
      list,
      setting,
      idOf: (room) => room.id,
      nameOf: (room) => room.name,
    ),
  );
});

/// Einzelner Raum nach ID.
final roomByIdProvider = Provider.family<AsyncValue<Room?>, String>((
  ref,
  roomId,
) {
  final rooms = ref.watch(roomsProvider);
  return rooms.whenData((list) {
    for (final room in list) {
      if (room.id == roomId) return room;
    }
    return null;
  });
});

/// Fernbedienungen in einem Raum, gemäß der Raum-Sortierung.
final roomRemotesProvider =
    Provider.family<AsyncValue<List<RemoteDevice>>, String>((ref, roomId) {
      final scope = SortRepository.roomScope(roomId);
      final remotes = ref.watch(allRemotesProvider);
      final setting =
          ref.watch(sortSettingProvider(scope)).value ??
          SortSetting(scopeKey: scope);
      return remotes.whenData((list) {
        final inRoom = list.where((remote) => remote.roomId == roomId).toList();
        return sortBySetting(
          inRoom,
          setting,
          idOf: (remote) => remote.id,
          nameOf: (remote) => remote.name,
        );
      });
    });

/// Anzahl der Fernbedienungen je Raum (für Raumkarten).
final roomRemoteCountsProvider = Provider<Map<String, int>>((ref) {
  final remotes = ref.watch(allRemotesProvider).value ?? const <RemoteDevice>[];
  final counts = <String, int>{};
  for (final remote in remotes) {
    final roomId = remote.roomId;
    if (roomId != null) counts[roomId] = (counts[roomId] ?? 0) + 1;
  }
  return counts;
});

/// Sucht eine Fernbedienung nach ID in der bereits geladenen Liste.
final remoteDeviceByIdProvider =
    Provider.family<AsyncValue<RemoteDevice?>, String>((ref, remoteId) {
      final remotes = ref.watch(allRemotesProvider);
      return remotes.whenData((list) {
        for (final remote in list) {
          if (remote.id == remoteId) return remote;
        }
        return null;
      });
    });
