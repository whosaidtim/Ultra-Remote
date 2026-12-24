import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/catalog/catalog_repository.dart';
import '../../backend/models/catalog_models.dart';
import '../../backend/models/remote_device.dart';
import '../../backend/models/room.dart';
import '../../backend/repositories/remote_repository.dart';
import '../../backend/repositories/room_repository.dart';
import '../../backend/util/button_naming.dart';
import '../providers/app_providers.dart';
import '../screens/lan/lan_devices_screen.dart';
import '../widgets/source_badge.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'key_selection_dialog.dart';
import 'remote_actions.dart';

/// Quelle einer neuen Fernbedienung im Auswahl-Blatt.
enum _RemoteSource {
  /// Leere Fernbedienung über den bestehenden Flow anlegen.
  createNew,

  /// Komplette Fernbedienung aus den eigenen Fernbedienungen kopieren.
  ownRemote,

  /// Komplette Fernbedienung aus der Gerätedatenbank übernehmen.
  database,

  /// Smart-Fernbedienung im WLAN finden und koppeln.
  lanRemote,
}

/// Zeigt das Auswahl-Blatt „Fernbedienung hinzufügen“ und führt die
/// gewählte Quelle aus: „Neu erstellen“ über den bestehenden
/// [createRemoteFlow], „Aus eigener Fernbedienung“ als Kopie mit
/// Tasten-Auswahl und „Aus Datenbank“ über Marke → Gerät mit
/// Tasten-Auswahl. Abbruch lässt alles unverändert.
///
/// Das Erstellen spiegelt das Post-Verhalten von [createRemoteFlow]:
/// Nach dem Anlegen wird die neue Fernbedienung geöffnet. [ref] wird
/// verwendet, um das Fernbedienungs-Repository und den Gerätekatalog zu
/// laden. Mit [roomId] landet die neue Fernbedienung direkt in diesem
/// Raum (z. B. vom Raum-Bildschirm aus); ohne (`null`) direkt auf dem
/// Startbildschirm.
Future<void> showAddRemoteSourceFlow(
  BuildContext context,
  WidgetRef ref, {
  String? roomId,
}) async {
  final source = await showModalBottomSheet<_RemoteSource>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      Widget sectionHeader(IconData icon, String label) {
        return Row(
          children: <Widget>[
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  sheetContext,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        );
      }

      return SafeArea(
        // Kompakt gehalten, damit alle Einträge ohne Scrollen
        // sichtbar sind; scrollbar nur als Sicherheitsnetz.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: sectionHeader(
                  Icons.settings_remote,
                  'IR-Fernbedienung · offline',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('Neu erstellen'),
                subtitle: const Text(
                  'Leere Fernbedienung mit Namen und Kategorie anlegen',
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_RemoteSource.createNew),
              ),
              ListTile(
                leading: const Icon(Icons.settings_remote),
                title: const Text('Aus eigener Fernbedienung'),
                subtitle: const Text(
                  'Tasten einer vorhandenen Fernbedienung übernehmen',
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_RemoteSource.ownRemote),
              ),
              ListTile(
                leading: const Icon(Icons.storage_outlined),
                title: const Text('Aus Datenbank'),
                subtitle: const Text(
                  'Gerät aus der Gerätedatenbank übernehmen',
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_RemoteSource.database),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Divider(height: 1),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.wifi, size: 20, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Smart-Fernbedienung · WLAN (LAN)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(
                          sheetContext,
                        ).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                leading: SizedBox(
                  width: 24,
                  height: 24,
                  child: Stack(
                    children: <Widget>[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          Icons.settings_remote,
                          size: 24,
                          color: scheme.onSurface,
                        ),
                      ),
                      // Kleines WLAN-Abzeichen in der Ecke, damit
                      // die Fernbedienung selbst frei sichtbar bleibt.
                      Positioned(
                        right: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.wifi,
                            size: 8,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                title: const Text('Smart-Fernbedienung'),
                subtitle: const Text(
                  'Gerät im WLAN finden, koppeln und steuern',
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(_RemoteSource.lanRemote),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      );
    },
  );
  if (source == null || !context.mounted) return;
  switch (source) {
    case _RemoteSource.createNew:
      await createRemoteFlow(context, ref, roomId: roomId);
    case _RemoteSource.ownRemote:
      await _showOwnRemoteCopyFlow(context, ref, roomId: roomId);
    case _RemoteSource.database:
      await _showDatabaseRemoteFlow(context, ref, roomId: roomId);
    case _RemoteSource.lanRemote:
      await _showLanRemoteFlow(context, roomId: roomId);
  }
}

/// Ablauf „Smart-Fernbedienung“: Öffnet die Geräteübersicht
/// als Bottom-Sheet (Suche + Kopplung, maximal drei Viertel
/// der Bildschirmhöhe unter der Statusleiste). Neu gekoppelte
/// Geräte landen direkt in [roomId] (sofern gesetzt), sonst
/// auf dem Startbildschirm. Tippen auf ein Gerät schließt das
/// Blatt und öffnet die Fernbedienung.
Future<void> _showLanRemoteFlow(
  BuildContext context, {
  String? roomId,
}) async {
  final mediaQuery = MediaQuery.of(context);
  var maxSheetHeight = mediaQuery.size.height * 0.75;
  final safeMaxHeight = mediaQuery.size.height - mediaQuery.padding.top - 16;
  if (safeMaxHeight < maxSheetHeight) maxSheetHeight = safeMaxHeight;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: BoxConstraints(maxHeight: maxSheetHeight),
    builder: (sheetContext) => LanDevicesSheet(
      initialRoomId: roomId,
      onOpenDevice: (deviceId) {
        Navigator.of(sheetContext).pop();
        context.push('/lan/$deviceId');
      },
    ),
  );
}

/// Legt die neue Fernbedienung an, zeigt die Bestätigungs-Snackbar und
/// öffnet sie anschließend – wie [createRemoteFlow] nach dem Erstellen.
void _openCreatedRemote(
  BuildContext context,
  RemoteDevice created,
  int keyCount,
) {
  showAppSnackBar(
    context,
    'Fernbedienung „${created.name}“ mit $keyCount '
    '${keyCount == 1 ? 'Taste' : 'Tasten'} hinzugefügt.',
  );
  context.push('/remote/${created.id}');
}

// -------------------------------------------------------------------------
// 3a: Aus eigener Fernbedienung kopieren
// -------------------------------------------------------------------------

/// Ablauf „Aus eigener Fernbedienung“: Quelle wählen, Tasten auswählen
/// und als neue Fernbedienung mit dem Namenszusatz „(Kopie)“ anlegen.
/// Layout, Farbe und Form jeder gewählten Taste (inklusive Freiform)
/// werden von der Quelle übernommen; der Raum kommt aus [roomId]
/// (`null` = Startbildschirm), der Favoriten-Status startet frisch
/// (nicht angeheftet).
Future<void> _showOwnRemoteCopyFlow(
  BuildContext context,
  WidgetRef ref, {
  String? roomId,
}) async {
  final source = await showDialog<RemoteWithKeys>(
    context: context,
    builder: (context) => _OwnRemoteSelectionDialog(
      remoteRepository: ref.read(remoteRepositoryProvider),
      roomRepository: ref.read(roomRepositoryProvider),
    ),
  );
  if (source == null || !context.mounted) return;
  if (source.keys.isEmpty) {
    showAppSnackBar(
      context,
      'Diese Fernbedienung enthält keine Tasten, die übernommen werden '
      'können.',
      error: true,
    );
    return;
  }

  final selected = await showKeySelectionDialog(
    context,
    ref,
    title: source.device.name,
    keys: <SelectableKeySource>[
      for (final key in source.keys)
        SelectableKeySource(
          label: key.label,
          iconKey: key.iconKey,
          code: key.code,
          sourceKey: key,
        ),
    ],
  );
  if (selected == null || selected.isEmpty || !context.mounted) return;

  final repository = ref.read(remoteRepositoryProvider);
  final sourceDevice = source.device;
  try {
    final created = await repository.createRemote(
      name: _copyName(sourceDevice.name),
      category: sourceDevice.category,
      brand: sourceDevice.brand,
      model: sourceDevice.model,
      iconKey: sourceDevice.iconKey,
      roomId: roomId,
      isFavorite: false,
      gridColumns: sourceDevice.gridColumns,
      keySpacing: sourceDevice.keySpacing,
    );
    for (final selectedKey in selected) {
      final sourceKey = selectedKey.sourceKey;
      final createdKey = await repository.addKey(
        remoteId: created.id,
        label: selectedKey.label,
        iconKey: selectedKey.iconKey,
        code: selectedKey.code,
        gridRow: sourceKey?.gridRow,
        gridColumn: sourceKey?.gridColumn,
        colSpan: sourceKey?.colSpan,
        rowSpan: sourceKey?.rowSpan,
        colorValue: sourceKey?.colorValue,
        buttonShape: sourceKey?.buttonShape ?? 'rounded',
        showLabel: sourceKey?.showLabel ?? true,
      );
      if (sourceKey != null && sourceKey.hasFreeformLayout) {
        await repository.updateKeyFreeformLayout(
          createdKey.id,
          freeX: sourceKey.freeX,
          freeY: sourceKey.freeY,
          freeW: sourceKey.freeW,
          freeH: sourceKey.freeH,
        );
      }
    }
    if (!context.mounted) return;
    _openCreatedRemote(context, created, selected.length);
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Fernbedienung konnte nicht hinzugefügt werden.',
        error: true,
      );
    }
  }
}

/// Name für eine Kopie: Quellname mit dem Zusatz „(Kopie)“, auf
/// höchstens 120 Zeichen gekürzt (der Zusatz bleibt erhalten).
String _copyName(String sourceName) {
  const suffix = ' (Kopie)';
  final trimmed = sourceName.trim();
  final maxSourceLength = 120 - suffix.length;
  final shortened = trimmed.length > maxSourceLength
      ? trimmed.substring(0, maxSourceLength).trimRight()
      : trimmed;
  return '$shortened$suffix';
}

/// Eigene Fernbedienungen samt Räumen – die Räume werden für die
/// Gruppierung nach Räumen und für die Suche nach dem Raumnamen
/// gebraucht.
class _OwnRemotesData {
  final List<RemoteWithKeys> remotes;
  final List<Room> rooms;

  const _OwnRemotesData({required this.remotes, required this.rooms});
}

/// Eine nach Raum gebildete Gruppe der eigenen Fernbedienungen.
/// `room == null` bedeutet „ohne Raum" (Startbildschirm, wie dort
/// mit „Fernbedienungen" überschrieben).
class _RemoteGroup {
  final Room? room;
  final String title;
  final List<RemoteWithKeys> remotes;

  const _RemoteGroup({
    required this.room,
    required this.title,
    required this.remotes,
  });
}

/// Prüft, ob eine eigene Fernbedienung zur Suche passt: Name,
/// Hersteller, Kategorie-Label oder Raumname (alle kleingeschrieben,
/// wie bisher beim Namen).
bool _ownRemoteMatchesQuery(
  RemoteWithKeys remote,
  Map<String, Room> roomsById,
  String query,
) {
  if (query.isEmpty) return true;
  final device = remote.device;
  if (device.name.toLowerCase().contains(query)) return true;
  final brand = device.brand;
  if (brand != null && brand.toLowerCase().contains(query)) return true;
  if (device.category.label.toLowerCase().contains(query)) return true;
  final roomId = device.roomId;
  final room = roomId == null ? null : roomsById[roomId];
  return room != null && room.name.toLowerCase().contains(query);
}

/// Gruppiert die Fernbedienungen nach Räumen (wie am Startbildschirm):
/// zuerst die Gruppe ohne Raum, danach je ein Abschnitt pro Raum in
/// alphabetischer Reihenfolge. Fernbedienungen, deren Raum nicht
/// (mehr) existiert, fallen in die Ohne-Raum-Gruppe. Innerhalb einer
/// Gruppe wird alphabetisch nach Namen sortiert; leere Gruppen
/// entfallen.
List<_RemoteGroup> _groupOwnRemotes(
  List<RemoteWithKeys> remotes,
  List<Room> rooms,
) {
  final roomsById = <String, Room>{for (final room in rooms) room.id: room};
  final sortedRooms = <Room>[...rooms]
    ..sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
  final withoutRoom = <RemoteWithKeys>[];
  final byRoom = <String, List<RemoteWithKeys>>{};
  for (final remote in remotes) {
    final roomId = remote.device.roomId;
    final room = roomId == null ? null : roomsById[roomId];
    if (room == null) {
      withoutRoom.add(remote);
    } else {
      (byRoom[room.id] ??= <RemoteWithKeys>[]).add(remote);
    }
  }
  int byName(RemoteWithKeys a, RemoteWithKeys b) =>
      a.device.name.toLowerCase().compareTo(b.device.name.toLowerCase());
  withoutRoom.sort(byName);
  final groups = <_RemoteGroup>[];
  if (withoutRoom.isNotEmpty) {
    groups.add(
      _RemoteGroup(
        room: null,
        title: 'Fernbedienungen',
        remotes: withoutRoom,
      ),
    );
  }
  for (final room in sortedRooms) {
    final roomRemotes = byRoom[room.id];
    if (roomRemotes == null || roomRemotes.isEmpty) continue;
    roomRemotes.sort(byName);
    groups.add(
      _RemoteGroup(room: room, title: room.name, remotes: roomRemotes),
    );
  }
  return groups;
}

/// Auswahl-Dialog für die eigenen Fernbedienungen (Suchfeld ohne
/// Auto-Fokus, Filter nach Name, Hersteller, Kategorie und Raum,
/// nach Räumen gruppiert, Zeilen mit Icon, Name und Tastenzahl).
/// Liefert die gewählte Fernbedienung samt Tasten oder `null`.
class _OwnRemoteSelectionDialog extends StatefulWidget {
  final RemoteRepository remoteRepository;

  /// Raum-Repository für die Gruppierung der eigenen Fernbedienungen
  /// nach Räumen und die Suche nach dem Raumnamen.
  final RoomRepository roomRepository;

  const _OwnRemoteSelectionDialog({
    required this.remoteRepository,
    required this.roomRepository,
  });

  @override
  State<_OwnRemoteSelectionDialog> createState() =>
      _OwnRemoteSelectionDialogState();
}

class _OwnRemoteSelectionDialogState extends State<_OwnRemoteSelectionDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<_OwnRemotesData> _remotesFuture;

  @override
  void initState() {
    super.initState();
    _remotesFuture = _loadOwnRemotes();
  }

  /// Lädt die eigenen Fernbedienungen und die Räume (für Gruppierung
  /// und Suche). Schlagen nur die Räume fehl, wird mit einer leeren
  /// Raumliste weitergearbeitet – dann landen alle Fernbedienungen in
  /// der Ohne-Raum-Gruppe.
  Future<_OwnRemotesData> _loadOwnRemotes() async {
    final remotes = await widget.remoteRepository.getAllRemotesWithKeys();
    List<Room> rooms;
    try {
      rooms = await widget.roomRepository.getRooms();
    } catch (_) {
      rooms = const <Room>[];
    }
    return _OwnRemotesData(remotes: remotes, rooms: rooms);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    Haptics.tap();
    _searchController.clear();
    setState(() {});
  }

  String get _query => _searchController.text.trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    // Feste Listenhöhe als Klemmung der Bildschirmhöhe (Muster aus dem
    // Tasten-Quellenauswahl-Dialog): KEIN Flexible/shrinkWrap in der
    // Dialogspalte – `scrollable: true` fängt Reste als Scrollen ab.
    final listHeight = (MediaQuery.sizeOf(context).height - 460)
        .clamp(160.0, 360.0)
        .toDouble();

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.settings_remote),
      title: const Text('Aus eigener Fernbedienung'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _searchController,
              // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst
              // öffnen, wenn der Nutzer das Suchfeld selbst antippt.
              autofocus: false,
              decoration: InputDecoration(
                labelText: 'Fernbedienung suchen',
                hintText: 'Name der Fernbedienung',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Suche löschen',
                        icon: const Icon(Icons.clear),
                        onPressed: _clearSearch,
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SizedBox(height: listHeight, child: _buildRemoteList()),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }

  Widget _buildRemoteList() {
    return FutureBuilder<_OwnRemotesData>(
      future: _remotesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const _LoadingHint();
        }
        if (snapshot.hasError) {
          return const _Placeholder(
            icon: Icons.error_outline,
            text: 'Die Fernbedienungen konnten nicht geladen werden.',
          );
        }
        final data = snapshot.data;
        final remotes = data?.remotes ?? const <RemoteWithKeys>[];
        final rooms = data?.rooms ?? const <Room>[];
        if (remotes.isEmpty) {
          return const _Placeholder(
            icon: Icons.settings_remote,
            text:
                'Noch keine Fernbedienungen vorhanden. Lege zuerst eine '
                'Fernbedienung an, um sie zu kopieren.',
          );
        }
        final roomsById = <String, Room>{
          for (final room in rooms) room.id: room,
        };
        final query = _query;
        final filtered = <RemoteWithKeys>[
          for (final remote in remotes)
            if (_ownRemoteMatchesQuery(remote, roomsById, query)) remote,
        ];
        if (filtered.isEmpty) {
          return const _Placeholder(
            icon: Icons.search_off,
            text: 'Keine Fernbedienung mit diesem Namen gefunden.',
          );
        }
        final groups = _groupOwnRemotes(filtered, rooms);
        // Flache Einträge für den Builder: Kopfzeile ([_RemoteGroup])
        // gefolgt von den Fernbedienungen der Gruppe.
        final entries = <Object>[
          for (final group in groups) ...<Object>[group, ...group.remotes],
        ];
        return ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            if (entry is _RemoteGroup) {
              return _buildGroupHeader(context, entry);
            }
            return _buildRemoteTile(context, entry as RemoteWithKeys);
          },
        );
      },
    );
  }

  /// Kopfzeile einer Raumgruppe: „Fernbedienungen" ohne Raum (wie am
  /// Startbildschirm), sonst Raum-Symbol und Raumname, plus Anzahl.
  Widget _buildGroupHeader(BuildContext context, _RemoteGroup group) {
    final scheme = Theme.of(context).colorScheme;
    final room = group.room;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: <Widget>[
          if (room != null) ...<Widget>[
            Icon(
              IconCatalog.roomIcon(room.iconKey),
              size: 20,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              group.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${group.remotes.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Eine eigene Fernbedienung als auswählbare Zeile: Hersteller
  /// (falls gesetzt), sonst Kategorie, jeweils mit der Tastenanzahl.
  Widget _buildRemoteTile(BuildContext context, RemoteWithKeys remote) {
    final device = remote.device;
    final count = remote.keys.length;
    final brand = device.brand?.trim() ?? '';
    final label = brand.isNotEmpty ? brand : device.category.label;
    return ListTile(
      leading: _IconPreviewBox(
        icon: IconCatalog.deviceIcon(device.iconKey),
      ),
      title: Text(
        device.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '$label · ${count == 1 ? '1 Taste' : '$count Tasten'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Icon(
        Icons.chevron_right,
        size: 20,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onTap: () {
        Haptics.tap();
        Navigator.of(context).pop(remote);
      },
    );
  }
}

// -------------------------------------------------------------------------
// 3b: Aus der Gerätedatenbank übernehmen
// -------------------------------------------------------------------------

/// Gewähltes Datenbank-Gerät samt Markenname (die Marke steht nicht am
/// Katalog-Gerät selbst, wird aber für die Metadaten der neuen
/// Fernbedienung gebraucht). Im Marken-Modus kommt der Name von der
/// gewählten Marke, im Kategorie-Modus von
/// `CatalogRepository.brandNameForId` (leer, wenn unbekannt).
class _DatabaseDeviceChoice {
  final String brandName;
  final CatalogDevice device;

  const _DatabaseDeviceChoice({required this.brandName, required this.device});
}

/// Stöber-Modus im Datenbank-Flow: über die Marke oder über die
/// Kategorie zum Gerät gelangen.
enum _DbBrowseMode {
  /// Markenliste → Geräte der Marke → Signale.
  brand,

  /// Kategorienliste → Geräte der Kategorie → Signale.
  category,
}

/// Ablauf „Aus Datenbank“: Marke oder Kategorie wählen, Gerät wählen,
/// danach alle Signale des Geräts im Tasten-Auswahl-Dialog bestätigen
/// (inklusive Test-Senden je Signal) und die Fernbedienung mit den
/// Metadaten des Katalog-Geräts anlegen. Der Raum kommt aus [roomId]
/// (`null` = Startbildschirm).
Future<void> _showDatabaseRemoteFlow(
  BuildContext context,
  WidgetRef ref, {
  String? roomId,
}) async {
  final catalog = ref.read(catalogRepositoryProvider);
  if (catalog == null) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Gerätedatenbank ist nicht verfügbar.',
        error: true,
      );
    }
    return;
  }

  final choice = await showDialog<_DatabaseDeviceChoice>(
    context: context,
    builder: (context) =>
        _DatabaseDeviceSelectionDialog(catalogRepository: catalog),
  );
  if (choice == null || !context.mounted) return;

  final List<CatalogSignal> signals;
  try {
    signals = await Future<List<CatalogSignal>>.microtask(
      () => catalog.getSignals(choice.device.id),
    );
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Signale konnten nicht geladen werden.',
        error: true,
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (signals.isEmpty) {
    showAppSnackBar(
      context,
      'Für dieses Gerät gibt es keine Signale in der Datenbank.',
      error: true,
    );
    return;
  }

  final selected = await showKeySelectionDialog(
    context,
    ref,
    title: _catalogRemoteName(choice.brandName, choice.device),
    keys: <SelectableKeySource>[
      for (final signal in signals) _keySourceFromSignal(signal),
    ],
  );
  if (selected == null || selected.isEmpty || !context.mounted) return;

  final repository = ref.read(remoteRepositoryProvider);
  final device = choice.device;
  final category = _categoryForCatalogDevice(device);
  final brandName = choice.brandName.trim();
  try {
    final created = await repository.createRemote(
      name: _catalogRemoteName(choice.brandName, device),
      category: category,
      brand: brandName.isEmpty ? null : brandName,
      model: device.name,
      iconKey: category.iconKey,
      roomId: roomId,
    );
    for (final selectedKey in selected) {
      await repository.addKey(
        remoteId: created.id,
        label: selectedKey.label,
        iconKey: selectedKey.iconKey,
        code: selectedKey.code,
      );
    }
    if (!context.mounted) return;
    _openCreatedRemote(context, created, selected.length);
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Fernbedienung konnte nicht hinzugefügt werden.',
        error: true,
      );
    }
  }
}

/// Tasten-Quelle für ein Katalog-Signal: Bezeichnung und Symbol aus der
/// deutschen Tastennamen-Zuordnung, das Signal selbst unverändert.
SelectableKeySource _keySourceFromSignal(CatalogSignal signal) {
  final naming = ButtonNaming.describe(signal.name);
  return SelectableKeySource(
    label: naming.label,
    iconKey: naming.iconKey,
    code: signal.code,
  );
}

/// Name der neuen Fernbedienung aus Marke und Katalog-Gerät: Das Gerät
/// heißt im Katalog meist schon „Marke Modell“ – dann wird die Marke
/// nicht doppelt vorangestellt (wie im Signal-Finder). Auf 120 Zeichen
/// gekürzt.
String _catalogRemoteName(String brandName, CatalogDevice device) {
  final brand = brandName.trim();
  final name = device.name.trim();
  final full =
      brand.isEmpty || name.toLowerCase().startsWith(brand.toLowerCase())
      ? name
      : '$brand $name';
  return full.length > 120 ? full.substring(0, 120).trimRight() : full;
}

/// Kategorie der neuen Fernbedienung zur Katalog-Kategorie (Slug der
/// Datenbank, z. B. `TVs`): Die bekannten Slugs werden direkt zugeordnet
/// (wie im Signal-Finder), alles Übrige läuft über
/// [DeviceCategory.fromId] – unbekannte Kennungen fallen dort auf
/// `other` („Sonstiges“) zurück.
DeviceCategory _categoryForCatalogDevice(CatalogDevice device) {
  switch (device.category) {
    case 'TVs':
      return DeviceCategory.tv;
    case 'SoundBars':
      return DeviceCategory.soundbar;
    case 'Audio_and_Video_Receivers':
      return DeviceCategory.receiver;
    case 'Projectors':
      return DeviceCategory.projector;
    case 'ACs':
      return DeviceCategory.airConditioner;
    case 'Streaming_Devices':
      return DeviceCategory.streaming;
    case 'Fans':
      return DeviceCategory.fan;
    case 'LED_Lighting':
      return DeviceCategory.light;
    default:
      return DeviceCategory.fromId(device.category);
  }
}

/// Auswahl-Dialog für ein Gerät aus der Gerätedatenbank: Ablauf wie der
/// Datenbank-Bereich im Tasten-Quellenauswahl-Dialog (Marken einmalig
/// laden, lokale Suche mit ~300-ms-Debounce, Marke → Geräte), endet aber
/// auf der Geräte-Ebene – die Signale werden erst danach im
/// Tasten-Auswahl-Dialog bestätigt. Über den Umschalter oben ist
/// alternativ der Weg Kategorie → Geräte möglich (Kategorien einmalig
/// laden, Geräte der Kategorie mit Markennamen darunter); danach gilt
/// derselbe Geräte-Ausgang.
class _DatabaseDeviceSelectionDialog extends StatefulWidget {
  final CatalogRepository catalogRepository;

  const _DatabaseDeviceSelectionDialog({required this.catalogRepository});

  @override
  State<_DatabaseDeviceSelectionDialog> createState() =>
      _DatabaseDeviceSelectionDialogState();
}

class _DatabaseDeviceSelectionDialogState
    extends State<_DatabaseDeviceSelectionDialog> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  // Angewandter Suchbegriff (erst nach dem Debounce gesetzt). Gilt je
  // Ebene für Marken, Kategorien bzw. (nur im Kategorie-Modus) Geräte.
  String _query = '';

  // Aktueller Stöber-Modus; der Umschalter oben setzt beim Wechsel
  // immer auf die oberste Ebene des neuen Modus zurück.
  _DbBrowseMode _mode = _DbBrowseMode.brand;

  List<CatalogBrand>? _brands;
  bool _brandsLoading = false;
  String? _brandsError;

  List<CatalogCategory>? _categories;
  bool _categoriesLoading = false;
  String? _categoriesError;

  CatalogBrand? _selectedBrand;
  CatalogCategory? _selectedCategory;
  List<CatalogDevice>? _devices;
  bool _devicesLoading = false;
  String? _devicesError;

  // Aufgelöste Markennamen je Geräte-Marken-ID (nur Kategorie-Modus,
  // beim Laden der Geräte über `brandNameForId` einmalig je ID ermittelt;
  // `null` bei unbekannter Marke).
  final Map<int, String?> _brandNameById = <int, String?>{};

  @override
  void initState() {
    super.initState();
    _brandsLoading = true;
    unawaited(_loadBrands());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// Lädt alle Marken einmalig (ohne Kategorie); die Suche filtert
  /// danach lokal auf dieser Liste.
  Future<void> _loadBrands() async {
    final catalog = widget.catalogRepository;
    try {
      final brands = await Future<List<CatalogBrand>>.microtask(
        () => catalog.getBrands(),
      );
      if (!mounted) return;
      setState(() {
        _brands = brands;
        _brandsLoading = false;
        _brandsError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _brandsLoading = false;
        _brandsError = 'Die Marken konnten nicht geladen werden.';
      });
    }
  }

  /// Lädt alle Kategorien einmalig (beim ersten Wechsel in den
  /// Kategorie-Modus); die Suche filtert danach lokal auf dieser Liste.
  void _ensureCategoriesLoaded() {
    if (_categories != null || _categoriesLoading) return;
    unawaited(_loadCategories());
  }

  Future<void> _loadCategories() async {
    final catalog = widget.catalogRepository;
    if (!mounted) return;
    setState(() {
      _categoriesLoading = true;
      _categoriesError = null;
    });
    try {
      final categories = await Future<List<CatalogCategory>>.microtask(
        catalog.getCategories,
      );
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoriesLoading = false;
        _categoriesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categoriesLoading = false;
        _categoriesError = 'Die Kategorien konnten nicht geladen werden.';
      });
    }
  }

  /// Wechselt den Stöber-Modus und setzt auf die oberste Ebene des
  /// neuen Modus zurück (Auswahl und Suche werden verworfen).
  void _switchMode(_DbBrowseMode mode) {
    if (mode == _mode) return;
    Haptics.tap();
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _mode = mode;
      _query = '';
      _selectedBrand = null;
      _selectedCategory = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
    });
    if (mode == _DbBrowseMode.category) _ensureCategoriesLoaded();
  }

  /// Lädt die Geräte der gewählten Marke.
  Future<void> _loadDevices(CatalogBrand brand) async {
    final catalog = widget.catalogRepository;
    setState(() {
      _selectedBrand = brand;
      _devices = null;
      _devicesLoading = true;
      _devicesError = null;
    });
    try {
      final devices = await Future<List<CatalogDevice>>.microtask(
        () => catalog.getDevices(brandId: brand.id),
      );
      if (!mounted) return;
      // Der Nutzer ist inzwischen zurück zu den Marken gegangen – dann
      // das Ergebnis verwerfen.
      if (_selectedBrand?.id != brand.id) return;
      setState(() {
        _devices = devices;
        _devicesLoading = false;
        _devicesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_selectedBrand?.id != brand.id) return;
      setState(() {
        _devicesLoading = false;
        _devicesError = 'Die Geräte konnten nicht geladen werden.';
      });
    }
  }

  /// Lädt die Geräte der gewählten Kategorie und löst je Marken-ID den
  /// Markennamen auf (für Untertitel, Suche und Metadaten). Die Suche
  /// startet dabei leer, damit die Geräte ungefiltert beginnen.
  Future<void> _loadCategoryDevices(CatalogCategory category) async {
    final catalog = widget.catalogRepository;
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _selectedCategory = category;
      _query = '';
      _devices = null;
      _devicesLoading = true;
      _devicesError = null;
    });
    try {
      final devices = await Future<List<CatalogDevice>>.microtask(
        () => catalog.getDevicesInCategory(category.slug),
      );
      if (!mounted) return;
      // Der Nutzer ist inzwischen zurück zu den Kategorien gegangen
      // oder hat den Modus gewechselt – dann das Ergebnis verwerfen.
      if (_mode != _DbBrowseMode.category ||
          _selectedCategory?.slug != category.slug) {
        return;
      }
      final brandNames = <int, String?>{};
      for (final device in devices) {
        if (!_brandNameById.containsKey(device.brandId) &&
            !brandNames.containsKey(device.brandId)) {
          brandNames[device.brandId] = catalog.brandNameForId(device.brandId);
        }
      }
      setState(() {
        _brandNameById.addAll(brandNames);
        _devices = devices;
        _devicesLoading = false;
        _devicesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_mode != _DbBrowseMode.category ||
          _selectedCategory?.slug != category.slug) {
        return;
      }
      setState(() {
        _devicesLoading = false;
        _devicesError = 'Die Geräte konnten nicht geladen werden.';
      });
    }
  }

  /// Zurück zur Markenliste (wirft die Geräteauswahl weg).
  void _backToBrands() {
    Haptics.tap();
    setState(() {
      _selectedBrand = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
    });
  }

  /// Zurück zur Kategorienliste (wirft die Geräteauswahl und die
  /// Geräte-Suche weg).
  void _backToCategories() {
    Haptics.tap();
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _selectedCategory = null;
      _query = '';
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
    });
  }

  void _onSearchChanged(String value) {
    // Sofortiger Rebuild, damit das Löschen-Symbol (X) erscheint;
    // gefiltert wird erst nach dem Debounce.
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _query = value);
    });
  }

  void _clearSearch() {
    Haptics.tap();
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
  }

  List<CatalogBrand> get _filteredBrands {
    final brands = _brands ?? const <CatalogBrand>[];
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return brands;
    return <CatalogBrand>[
      for (final brand in brands)
        if (brand.name.toLowerCase().contains(query)) brand,
    ];
  }

  List<CatalogCategory> get _filteredCategories {
    final categories = _categories ?? const <CatalogCategory>[];
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return categories;
    return <CatalogCategory>[
      for (final category in categories)
        if (category.label.toLowerCase().contains(query)) category,
    ];
  }

  /// Geräte der gewählten Kategorie, gefiltert nach Name und Marke.
  List<CatalogDevice> get _filteredCategoryDevices {
    final devices = _devices ?? const <CatalogDevice>[];
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return devices;
    return <CatalogDevice>[
      for (final device in devices)
        if (device.name.toLowerCase().contains(query) ||
            (_brandNameById[device.brandId] ?? '')
                .toLowerCase()
                .contains(query))
          device,
    ];
  }

  /// Untertitel einer Datenbank-Geräte-Zeile: links der bisherige
  /// Text (Kategorie im Marken-Modus, Marke bzw. Kategorie im
  /// Kategorie-Modus, mit Ellipsis), rechts daneben das
  /// Quellen-Badge des Geräts. Das Badge steht bewusst in der
  /// Untertitel- statt in der Titelzeile, damit der Gerätename
  /// unverändert kürzen kann und nichts überläuft (auch mit der
  /// Ahem-Schrift in Tests). Ohne Herkunft (`sourceLabel` leer)
  /// bleibt der Untertitel ein reines Textfeld – kein Abstand, kein
  /// Badge. Der Text trägt bewusst keinen eigenen Stil, damit der
  /// Untertitel-Stil der `ListTile` wie bisher gilt.
  Widget _deviceSubtitle(String text, CatalogDevice device) {
    final textWidget = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (device.sourceLabel.trim().isEmpty) return textWidget;
    return Row(
      children: <Widget>[
        Expanded(child: textWidget),
        const SizedBox(width: 8),
        SourceBadge(label: device.sourceLabel),
      ],
    );
  }

  void _pickDevice(String brandName, CatalogDevice device) {
    Haptics.tap();
    Navigator.of(
      context,
    ).pop(_DatabaseDeviceChoice(brandName: brandName, device: device));
  }

  @override
  Widget build(BuildContext context) {
    // Feste Listenhöhe als Klemmung der Bildschirmhöhe (wie im
    // Tasten-Quellenauswahl-Dialog): KEIN Flexible/shrinkWrap in der
    // Dialogspalte – `scrollable: true` fängt Reste als Scrollen ab.
    // Der Abzug berücksichtigt zusätzlich den Modus-Umschalter oben.
    final listHeight = (MediaQuery.sizeOf(context).height - 520)
        .clamp(160.0, 360.0)
        .toDouble();
    final brand = _selectedBrand;
    final category = _selectedCategory;

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.storage_outlined),
      title: const Text('Aus Datenbank'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildModeSwitch(),
            const SizedBox(height: 12),
            if (_mode == _DbBrowseMode.brand)
              brand == null
                  ? _buildBrandsStep(listHeight)
                  : _buildDevicesStep(listHeight, brand)
            else if (category == null)
              _buildCategoriesStep(listHeight)
            else
              _buildCategoryDevicesStep(listHeight, category),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }

  /// Umschalter zwischen Marken- und Kategorie-Modus (nur in diesem
  /// Datenbank-Dialog oben über der jeweiligen Ebene sichtbar).
  Widget _buildModeSwitch() {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<_DbBrowseMode>(
        showSelectedIcon: false,
        segments: const <ButtonSegment<_DbBrowseMode>>[
          ButtonSegment<_DbBrowseMode>(
            value: _DbBrowseMode.brand,
            icon: Icon(Icons.business_outlined),
            label: Text('Marke'),
          ),
          ButtonSegment<_DbBrowseMode>(
            value: _DbBrowseMode.category,
            icon: Icon(Icons.category_outlined),
            label: Text('Kategorie'),
          ),
        ],
        selected: <_DbBrowseMode>{_mode},
        onSelectionChanged: (selection) => _switchMode(selection.first),
      ),
    );
  }

  /// Gemeinsames Suchfeld (ohne Auto-Fokus) für Marken-, Kategorie-
  /// und – im Kategorie-Modus – Geräte-Ebene.
  Widget _buildSearchField({
    required String labelText,
    required String hintText,
  }) {
    return TextField(
      controller: _searchController,
      // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst öffnen,
      // wenn der Nutzer das Suchfeld selbst antippt.
      autofocus: false,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Suche löschen',
                icon: const Icon(Icons.clear),
                onPressed: _clearSearch,
              ),
      ),
      onChanged: _onSearchChanged,
    );
  }

  /// Schritt 1 (Modus Marke): Markensuche und Markenliste.
  Widget _buildBrandsStep(double listHeight) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildSearchField(
          labelText: 'Marke suchen',
          hintText: 'z. B. Samsung, LG, Sony',
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildBrandList()),
      ],
    );
  }

  Widget _buildBrandList() {
    if (_brandsLoading && _brands == null) {
      return const _LoadingHint();
    }
    if (_brandsError != null && _brands == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _brandsError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            setState(() {
              _brandsLoading = true;
              _brandsError = null;
            });
            unawaited(_loadBrands());
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final brands = _filteredBrands;
    if (brands.isEmpty) {
      return _Placeholder(
        icon: Icons.search_off,
        text: _query.trim().isEmpty
            ? 'Keine Marken in der Datenbank gefunden.'
            : 'Keine Marke mit diesem Namen gefunden.',
      );
    }
    return ListView.builder(
      itemCount: brands.length,
      itemBuilder: (context, index) {
        final brand = brands[index];
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.sell_outlined),
          title: Text(
            brand.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            brand.deviceCount == 1 ? '1 Gerät' : '${brand.deviceCount} Geräte',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadDevices(brand));
          },
        );
      },
    );
  }

  /// Schritt 2: Geräte der gewählten Marke.
  Widget _buildDevicesStep(double listHeight, CatalogBrand brand) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Zurück',
              onPressed: _backToBrands,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    brand.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Gerät auswählen',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildDeviceList(brand)),
      ],
    );
  }

  Widget _buildDeviceList(CatalogBrand brand) {
    if (_devicesLoading && _devices == null) {
      return const _LoadingHint();
    }
    if (_devicesError != null && _devices == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _devicesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadDevices(brand));
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final devices = _devices ?? const <CatalogDevice>[];
    if (devices.isEmpty) {
      return const _Placeholder(
        icon: Icons.search_off,
        text: 'Für diese Marke gibt es keine Geräte in der Datenbank.',
      );
    }
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.settings_remote),
          title: Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: _deviceSubtitle(
            CatalogRepository.labelForCategory(device.category),
            device,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () => _pickDevice(brand.name, device),
        );
      },
    );
  }

  /// Schritt 1 (Modus Kategorie): Kategoriesuche und Kategorienliste.
  Widget _buildCategoriesStep(double listHeight) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildSearchField(
          labelText: 'Kategorie suchen',
          hintText: 'z. B. Fernseher, Soundbars',
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildCategoryList()),
      ],
    );
  }

  Widget _buildCategoryList() {
    if (_categoriesLoading && _categories == null) {
      return const _LoadingHint();
    }
    if (_categoriesError != null && _categories == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _categoriesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadCategories());
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final categories = _filteredCategories;
    if (categories.isEmpty) {
      return _Placeholder(
        icon: Icons.search_off,
        text: _query.trim().isEmpty
            ? 'Keine Kategorien in der Datenbank gefunden.'
            : 'Keine Kategorie mit diesem Namen gefunden.',
      );
    }
    return ListView.builder(
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.category_outlined),
          title: Text(
            category.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            category.deviceCount == 1
                ? '1 Gerät'
                : '${category.deviceCount} Geräte',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadCategoryDevices(category));
          },
        );
      },
    );
  }

  /// Schritt 2 (Modus Kategorie): Gerätesuche und Geräte der Kategorie.
  Widget _buildCategoryDevicesStep(
    double listHeight,
    CatalogCategory category,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Zurück',
              onPressed: _backToCategories,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    category.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Gerät auswählen',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildSearchField(
          labelText: 'Gerät suchen',
          hintText: 'Name oder Marke',
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: listHeight,
          child: _buildCategoryDeviceList(category),
        ),
      ],
    );
  }

  Widget _buildCategoryDeviceList(CatalogCategory category) {
    if (_devicesLoading && _devices == null) {
      return const _LoadingHint();
    }
    if (_devicesError != null && _devices == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _devicesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadCategoryDevices(category));
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final allDevices = _devices ?? const <CatalogDevice>[];
    if (allDevices.isEmpty) {
      return const _Placeholder(
        icon: Icons.search_off,
        text: 'Für diese Kategorie gibt es keine Geräte in der Datenbank.',
      );
    }
    final devices = _filteredCategoryDevices;
    if (devices.isEmpty) {
      return const _Placeholder(
        icon: Icons.search_off,
        text: 'Kein Gerät mit diesem Namen oder dieser Marke gefunden.',
      );
    }
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        final brandName = _brandNameById[device.brandId];
        final subtitle =
            (brandName != null && brandName.trim().isNotEmpty)
            ? brandName
            : category.label;
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.settings_remote),
          title: Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: _deviceSubtitle(subtitle, device),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          // Metadaten: Markenname aus `brandNameForId` (leer = unbekannt,
          // die Kategorie selbst wird nicht als Marke übernommen).
          onTap: () => _pickDevice(brandName ?? '', device),
        );
      },
    );
  }
}

// -------------------------------------------------------------------------
// Gemeinsame Bausteine der Auswahl-Dialoge oben
// -------------------------------------------------------------------------

/// Kleine Icon-Vorschau in einer 36-dp-Box.
class _IconPreviewBox extends StatelessWidget {
  final IconData icon;

  const _IconPreviewBox({required this.icon});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: scheme.onSecondaryContainer),
    );
  }
}

/// Ladezustand mit kleinem Spinner.
class _LoadingHint extends StatelessWidget {
  const _LoadingHint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

/// Zentrierter Leer-/Fehlerzustand mit Icon, Text und optionaler Aktion.
class _Placeholder extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Placeholder({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 36, color: scheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...<Widget>[const SizedBox(height: 8), action!],
          ],
        ),
      ),
    );
  }
}
