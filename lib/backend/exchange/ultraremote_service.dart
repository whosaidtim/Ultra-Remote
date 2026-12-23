import 'package:uuid/uuid.dart';

import '../models/ir_key.dart';
import '../models/remote_device.dart';
import '../models/ultra_remote_package.dart';
import '../repositories/macro_repository.dart';
import '../repositories/remote_repository.dart';
import '../repositories/room_repository.dart';
import 'ultraremote_codec.dart';

/// Ergebnis eines Imports über `.ultraremote`.
class UltraRemoteImportResult {
  final int roomsAdded;
  final int roomsUpdated;
  final int remotesAdded;
  final int remotesUpdated;
  final int macrosAdded;
  final int macrosUpdated;
  final List<String> remoteNames;

  const UltraRemoteImportResult({
    this.roomsAdded = 0,
    this.roomsUpdated = 0,
    this.remotesAdded = 0,
    this.remotesUpdated = 0,
    this.macrosAdded = 0,
    this.macrosUpdated = 0,
    this.remoteNames = const <String>[],
  });

  int get totalRemotes => remotesAdded + remotesUpdated;

  int get totalMacros => macrosAdded + macrosUpdated;

  /// Kurze Zusammenfassung für die Oberfläche.
  String get summary {
    final parts = <String>[];
    if (totalRemotes > 0) {
      parts.add(totalRemotes == 1 ? '1 Fernbedienung' : '$totalRemotes Fernbedienungen');
    }
    if (totalMacros > 0) {
      parts.add(totalMacros == 1 ? '1 Makro' : '$totalMacros Makros');
    }
    final newRooms = roomsAdded;
    if (newRooms > 0) {
      parts.add(newRooms == 1 ? '1 Raum' : '$newRooms Räume');
    }
    if (parts.isEmpty) return 'Keine Einträge importiert';
    return 'Importiert: ${parts.join(', ')}';
  }
}

/// Import, Export und Dateinamen für das `.ultraremote`-Format.
class UltraRemoteService {
  final RoomRepository roomsRepo;
  final RemoteRepository remotesRepo;
  final MacroRepository macrosRepo;
  final UltraRemoteCodec codec;
  final Uuid _uuid = const Uuid();

  UltraRemoteService({
    required this.roomsRepo,
    required this.remotesRepo,
    required this.macrosRepo,
    this.codec = const UltraRemoteCodec(),
  });

  // ---------------------------------------------------------------------
  // Export
  // ---------------------------------------------------------------------

  /// Exportiert alle Räume, Fernbedienungen und Makros.
  ///
  /// Mit [includeLayout] = false wird ein layoutfreier Export erzeugt
  /// (abwärtskompatibel: keine Rasterfelder, Tasten in Listenreihenfolge).
  Future<String> exportFullJson({bool includeLayout = true}) async {
    final package = UltraRemotePackage(
      scope: UltraRemoteScope.full,
      exportedAt: DateTime.now(),
      rooms: await roomsRepo.getRooms(),
      remotes: await remotesRepo.getAllRemotesWithKeys(),
      macros: await macrosRepo.getAllMacrosWithSteps(),
      includeLayout: includeLayout,
    );
    return codec.encode(package);
  }

  /// Exportiert die ausgewählten Fernbedienungen (inklusive der Räume, in
  /// denen sie liegen).
  Future<String> exportRemotesJson(
    List<String> remoteIds, {
    bool includeLayout = true,
  }) async {
    final selected = <RemoteWithKeys>[];
    final neededRoomIds = <String>{};
    for (final id in remoteIds) {
      final remote = await remotesRepo.getRemoteWithKeys(id);
      if (remote == null) continue;
      selected.add(remote);
      final roomId = remote.device.roomId;
      if (roomId != null) neededRoomIds.add(roomId);
    }
    final allRooms = await roomsRepo.getRooms();
    final rooms = allRooms.where((room) => neededRoomIds.contains(room.id)).toList();
    final package = UltraRemotePackage(
      scope: UltraRemoteScope.selection,
      exportedAt: DateTime.now(),
      rooms: rooms,
      remotes: selected,
      includeLayout: includeLayout,
    );
    return codec.encode(package);
  }

  /// Exportiert genau eine Fernbedienung (für die Teilen-Funktion).
  Future<String> exportSingleRemoteJson(
    String remoteId, {
    bool includeLayout = true,
  }) =>
      exportRemotesJson(
        <String>[remoteId],
        includeLayout: includeLayout,
      );

  // ---------------------------------------------------------------------
  // Import
  // ---------------------------------------------------------------------

  /// Importiert ein `.ultraremote`-Paket (fügt hinzu bzw. aktualisiert
  /// bestehende Einträge anhand ihrer IDs; nichts wird gelöscht).
  ///
  /// Mit [asCopy] = true erhalten importierte Fernbedienungen neue IDs und
  /// den Namenszusatz „(Kopie)“, sodass bestehende Fernbedienungen mit
  /// gleicher ID unverändert bleiben.
  Future<UltraRemoteImportResult> importJson(
    String jsonText, {
    bool asCopy = false,
  }) async {
    final package = codec.decode(jsonText);
    return importPackage(package, asCopy: asCopy);
  }

  /// Importiert ein bereits dekodiertes `.ultraremote`-Paket.
  ///
  /// Räume und Makros werden immer vollständig übernommen (damit die
  /// Zuordnungen der Fernbedienungen stimmen). Mit [selectedRemoteIds]
  /// lässt sich die Auswahl auf die angegebenen Fernbedienungen
  /// beschränken (`null` = alle). [asCopy] vergibt – wie bei [importJson] –
  /// neue IDs und den Namenszusatz „(Kopie)“.
  Future<UltraRemoteImportResult> importPackage(
    UltraRemotePackage package, {
    Set<String>? selectedRemoteIds,
    bool asCopy = false,
  }) async {
    var roomsAdded = 0;
    var roomsUpdated = 0;
    for (final room in package.rooms) {
      final existing = await roomsRepo.getRoom(room.id);
      await roomsRepo.upsertRoom(room);
      if (existing == null) {
        roomsAdded++;
      } else {
        roomsUpdated++;
      }
    }

    final remotesToImport = selectedRemoteIds == null
        ? package.remotes
        : package.remotes
            .where((remote) => selectedRemoteIds.contains(remote.device.id))
            .toList(growable: false);

    var remotesAdded = 0;
    var remotesUpdated = 0;
    final remoteNames = <String>[];
    for (final remote in remotesToImport) {
      final toImport = asCopy ? _duplicateRemote(remote) : remote;
      final existing = await remotesRepo.getRemote(toImport.device.id);
      await remotesRepo.upsertRemoteWithKeys(toImport);
      remoteNames.add(toImport.device.name);
      if (existing == null) {
        remotesAdded++;
      } else {
        remotesUpdated++;
      }
    }

    var macrosAdded = 0;
    var macrosUpdated = 0;
    for (final macro in package.macros) {
      final existing = await macrosRepo.getMacroWithSteps(macro.macro.id);
      await macrosRepo.upsertMacroWithSteps(macro);
      if (existing == null) {
        macrosAdded++;
      } else {
        macrosUpdated++;
      }
    }

    return UltraRemoteImportResult(
      roomsAdded: roomsAdded,
      roomsUpdated: roomsUpdated,
      remotesAdded: remotesAdded,
      remotesUpdated: remotesUpdated,
      macrosAdded: macrosAdded,
      macrosUpdated: macrosUpdated,
      remoteNames: remoteNames,
    );
  }

  /// Importiert bereits umgewandelte Fernbedienungen (z. B. aus einer
  /// „IR Blaster“-Sicherung) ohne Räume und Makros.
  ///
  /// Bestehende Einträge werden anhand ihrer IDs aktualisiert; da die
  /// Umwandlung neue IDs vergibt, entstehen in der Regel neue
  /// Fernbedienungen. Mit [asCopy] = true erhalten die Fernbedienungen
  /// zusätzlich neue IDs und den Namenszusatz „(Kopie)“.
  Future<UltraRemoteImportResult> importRemotes(
    List<RemoteWithKeys> remotes, {
    bool asCopy = false,
  }) async {
    var remotesAdded = 0;
    var remotesUpdated = 0;
    final remoteNames = <String>[];
    for (final remote in remotes) {
      final toImport = asCopy ? _duplicateRemote(remote) : remote;
      final existing = await remotesRepo.getRemote(toImport.device.id);
      await remotesRepo.upsertRemoteWithKeys(toImport);
      remoteNames.add(toImport.device.name);
      if (existing == null) {
        remotesAdded++;
      } else {
        remotesUpdated++;
      }
    }

    return UltraRemoteImportResult(
      remotesAdded: remotesAdded,
      remotesUpdated: remotesUpdated,
      remoteNames: remoteNames,
    );
  }

  RemoteWithKeys _duplicateRemote(RemoteWithKeys remote) {
    final newId = _uuid.v4();
    final device = remote.device;
    return RemoteWithKeys(
      device: RemoteDevice(
        id: newId,
        name: '${device.name} (Kopie)',
        roomId: device.roomId,
        category: device.category,
        brand: device.brand,
        model: device.model,
        iconKey: device.iconKey,
        isFavorite: false,
        gridColumns: device.gridColumns,
        keySpacing: device.keySpacing,
        popupEntries: device.popupEntries,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
      keys: <IrKey>[
        for (var i = 0; i < remote.keys.length; i++)
          IrKey(
            id: _uuid.v4(),
            remoteId: newId,
            label: remote.keys[i].label,
            iconKey: remote.keys[i].iconKey,
            position: i,
            gridRow: remote.keys[i].gridRow,
            gridColumn: remote.keys[i].gridColumn,
            colSpan: remote.keys[i].colSpan,
            rowSpan: remote.keys[i].rowSpan,
            colorValue: remote.keys[i].colorValue,
            buttonShape: remote.keys[i].buttonShape,
            freeX: remote.keys[i].freeX,
            freeY: remote.keys[i].freeY,
            freeW: remote.keys[i].freeW,
            freeH: remote.keys[i].freeH,
            showLabel: remote.keys[i].showLabel,
            code: remote.keys[i].code,
            createdAt: DateTime.now(),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Dateinamen
  // ---------------------------------------------------------------------

  /// Entfernt Zeichen, die in Dateinamen nicht erlaubt sind.
  static String sanitizeFileName(String name) {
    var cleaned = name
        .trim()
        .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (cleaned.isEmpty) cleaned = 'fernbedienung';
    if (cleaned.length > 60) cleaned = cleaned.substring(0, 60);
    return cleaned;
  }

  /// Dateiname für den Export einer einzelnen Fernbedienung.
  static String fileNameForRemote(RemoteDevice device) =>
      '${sanitizeFileName(device.name)}${UltraRemoteCodec.fileExtension}';

  /// Dateiname für eine vollständige Sicherung.
  static String fileNameForFullExport({DateTime? date}) {
    final d = date ?? DateTime.now();
    final stamp = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    return 'UltraRemote_Sicherung_$stamp${UltraRemoteCodec.fileExtension}';
  }
}
