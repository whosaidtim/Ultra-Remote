import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/database/app_database.dart';
import 'package:ultra_remote/backend/exchange/ultraremote_codec.dart';
import 'package:ultra_remote/backend/exchange/ultraremote_service.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_key.dart';
import 'package:ultra_remote/backend/models/macro.dart';
import 'package:ultra_remote/backend/models/remote_device.dart';
import 'package:ultra_remote/backend/models/room.dart';
import 'package:ultra_remote/backend/models/ultra_remote_package.dart';
import 'package:ultra_remote/backend/repositories/macro_repository.dart';
import 'package:ultra_remote/backend/repositories/remote_repository.dart';
import 'package:ultra_remote/backend/repositories/room_repository.dart';

import '../../helpers/test_database.dart';

const IrCode _nec = IrCode.protocol(
  protocolId: 'nec',
  params: <String, dynamic>{'address': '04', 'command': '08'},
);
const IrCode _raw = IrCode.raw(
  frequencyHz: 38000,
  pattern: <int>[9000, 4500, 560, 560],
);

void main() {
  const codec = UltraRemoteCodec();

  group('UltraRemoteCodec', () {
    final exportedAt = DateTime.utc(2026, 12, 19, 10, 30);
    final created = DateTime.utc(2026, 1, 1);

    test('Roundtrip eines vollständigen Pakets', () {
      final package = UltraRemotePackage(
        scope: UltraRemoteScope.full,
        exportedAt: exportedAt,
        rooms: <Room>[
          Room(
            id: 'room-1',
            name: 'Wohnzimmer',
            iconKey: 'sofa',
            colorValue: 0xFF336699,
            createdAt: created,
            updatedAt: created,
          ),
        ],
        remotes: <RemoteWithKeys>[
          RemoteWithKeys(
            device: RemoteDevice(
              id: 'remote-1',
              name: 'Samsung TV',
              roomId: 'room-1',
              category: DeviceCategory.tv,
              brand: 'Samsung',
              model: 'UE55',
              iconKey: 'tv',
              isFavorite: true,
              createdAt: created,
              updatedAt: created,
            ),
            keys: <IrKey>[
              IrKey(
                id: 'key-1',
                remoteId: 'remote-1',
                label: 'Ein/Aus',
                iconKey: 'power',
                position: 0,
                code: _nec,
                createdAt: created,
              ),
              IrKey(
                id: 'key-2',
                remoteId: 'remote-1',
                label: 'Lauter',
                position: 1,
                code: _raw,
                createdAt: created,
              ),
            ],
          ),
        ],
        macros: <MacroWithSteps>[
          MacroWithSteps(
            macro: Macro(
              id: 'macro-1',
              name: 'Filmabend',
              iconKey: 'movie',
              description: 'TV an, dann Radio an',
              createdAt: created,
              updatedAt: created,
            ),
            steps: <MacroStep>[
              MacroStep(
                id: 'step-1',
                macroId: 'macro-1',
                position: 0,
                label: 'TV an',
                code: _nec,
                delayMsAfter: 700,
              ),
            ],
          ),
        ],
      );

      final encoded = codec.encode(package);
      final json = jsonDecode(encoded) as Map<String, dynamic>;
      expect(json['format'], 'ultraremote');
      expect(json['version'], 2);
      expect(json['app'], 'Ultra Remote');
      expect(json['scope'], 'full');
      expect(json['exportedAt'], '2026-12-19T10:30:00.000Z');
      expect(json['rooms'], hasLength(1));
      expect(json['remotes'], hasLength(1));
      expect(json['macros'], hasLength(1));

      final decoded = codec.decode(encoded);
      expect(decoded.scope, UltraRemoteScope.full);
      expect(decoded.exportedAt, exportedAt);
      final room = decoded.rooms.single;
      expect(room.name, 'Wohnzimmer');
      expect(room.colorValue, 0xFF336699);
      expect(room.iconKey, 'sofa');
      final remote = decoded.remotes.single;
      expect(remote.device.category, DeviceCategory.tv);
      expect(remote.device.brand, 'Samsung');
      expect(remote.device.model, 'UE55');
      expect(remote.device.isFavorite, isTrue);
      expect(remote.keys.map((k) => k.label), <String>['Ein/Aus', 'Lauter']);
      expect(remote.keys.map((k) => k.position), <int>[0, 1]);
      expect(remote.keys.last.iconKey, isNull);
      expect(remote.keys.first.code.toJson(), _nec.toJson());
      expect(remote.keys.last.code.toJson(), _raw.toJson());
      final macro = decoded.macros.single;
      expect(macro.macro.description, 'TV an, dann Radio an');
      expect(macro.steps.single.delayMsAfter, 700);
    });

    test('lehnt ungültige Dateien mit klaren Meldungen ab', () {
      expect(
        () => codec.decode('kein json'),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('kein gültiges JSON'),
        )),
      );
      expect(
        () => codec.decode('[]'),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('kein Ultra-Remote-Paket'),
        )),
      );
      expect(
        () => codec.decode('{"format":"anderes","version":1}'),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('kein Ultra-Remote-Paket'),
        )),
      );
      expect(
        () => codec.decode('{"format":"ultraremote","version":99}'),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('Version 99'),
        )),
      );
      expect(
        () => codec.decode(
          '{"format":"ultraremote","version":1,"remotes":[{"id":"r1","name":"TV",'
          '"keys":[{"id":"k1","label":"Power","code":{"format":"quatsch"}}]}]}',
        ),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('Fernbedienung „TV“, Taste „Power“'),
        )),
      );
      expect(
        () => codec.decode(
          '{"format":"ultraremote","version":1,"remotes":[{"id":"r1","keys":[]}]}',
        ),
        throwsA(isA<UltraRemoteFormatException>().having(
          (e) => e.message,
          'message',
          contains('Feld „name“'),
        )),
      );
    });
  });

  group('UltraRemoteService', () {
    late AppDatabase db;
    late RoomRepository rooms;
    late RemoteRepository remotes;
    late MacroRepository macros;
    late UltraRemoteService service;

    setUp(() {
      db = createTestDatabase();
      rooms = RoomRepository(db);
      remotes = RemoteRepository(db);
      macros = MacroRepository(db);
      service = UltraRemoteService(roomsRepo: rooms, remotesRepo: remotes, macrosRepo: macros);
    });

    tearDown(() => db.close());

    Future<void> seedData() async {
      final living = await rooms.createRoom(name: 'Wohnzimmer', iconKey: 'sofa');
      final bedroom = await rooms.createRoom(name: 'Schlafzimmer');
      final tv = await remotes.createRemote(
        name: 'Samsung TV',
        category: DeviceCategory.tv,
        brand: 'Samsung',
        roomId: living.id,
        isFavorite: true,
      );
      await remotes.addKey(remoteId: tv.id, label: 'Ein/Aus', iconKey: 'power', code: _nec);
      await remotes.addKey(remoteId: tv.id, label: 'Lauter', iconKey: 'vol_up', code: _raw);
      final radio = await remotes.createRemote(
        name: 'Radio',
        category: DeviceCategory.soundbar,
        roomId: bedroom.id,
      );
      await remotes.addKey(remoteId: radio.id, label: 'Ein/Aus', iconKey: 'power', code: _nec);
      final macro = await macros.createMacro(name: 'Filmabend', description: 'TV + Radio');
      await macros.saveSteps(macro.id, <MacroStep>[
        MacroStep(
          id: 'step-1',
          macroId: macro.id,
          position: 0,
          label: 'TV an',
          code: _nec,
          delayMsAfter: 1200,
        ),
        MacroStep(
          id: 'step-2',
          macroId: macro.id,
          position: 1,
          label: 'Radio an',
          code: _raw,
          delayMsAfter: 500,
        ),
      ]);
    }

    test('Voll-Export und -Import stellt alle Daten wieder her', () async {
      await seedData();
      final json = await service.exportFullJson();
      final decoded = codec.decode(json);
      expect(decoded.scope, UltraRemoteScope.full);
      expect(decoded.rooms, hasLength(2));
      expect(decoded.remotes, hasLength(2));
      expect(decoded.macros, hasLength(1));
      expect(decoded.remotes.first.keys.map((k) => k.label), <String>['Ein/Aus', 'Lauter']);
      expect(decoded.macros.first.steps.map((s) => s.delayMsAfter), <int>[1200, 500]);

      // In eine frische Datenbank importieren.
      final db2 = createTestDatabase();
      addTearDown(db2.close);
      final rooms2 = RoomRepository(db2);
      final remotes2 = RemoteRepository(db2);
      final macros2 = MacroRepository(db2);
      final service2 = UltraRemoteService(roomsRepo: rooms2, remotesRepo: remotes2, macrosRepo: macros2);

      final result = await service2.importJson(json);
      expect(result.roomsAdded, 2);
      expect(result.remotesAdded, 2);
      expect(result.remotesUpdated, 0);
      expect(result.macrosAdded, 1);
      expect(result.summary, contains('2 Fernbedienungen'));
      expect(result.summary, contains('1 Makro'));

      final importedRooms = await rooms2.getRooms();
      expect(importedRooms.map((r) => r.name), containsAll(<String>['Wohnzimmer', 'Schlafzimmer']));
      final importedRemotes = await remotes2.getAllRemotesWithKeys();
      expect(importedRemotes, hasLength(2));
      final importedTv = importedRemotes.firstWhere((r) => r.device.name == 'Samsung TV');
      expect(importedTv.device.isFavorite, isTrue);
      expect(importedTv.device.roomId, isNotNull);
      expect(importedTv.keys.map((k) => k.label), <String>['Ein/Aus', 'Lauter']);
      expect(importedTv.keys.first.code.toJson(), _nec.toJson());
      final importedMacro = (await macros2.getAllMacrosWithSteps()).single;
      expect(importedMacro.macro.name, 'Filmabend');
      expect(importedMacro.steps, hasLength(2));

      // Zweiter Import aktualisiert nur, dupliziert nicht.
      final again = await service2.importJson(json);
      expect(again.remotesAdded, 0);
      expect(again.remotesUpdated, 2);
      expect(again.roomsAdded, 0);
      expect(again.macrosAdded, 0);
      expect(again.macrosUpdated, 1);
      expect(await remotes2.getRemotes(), hasLength(2));
    });

    test('Auswahl-Export enthält nur gewählte Fernbedienung und ihren Raum', () async {
      await seedData();
      final tv = (await remotes.getRemotes()).firstWhere((r) => r.name == 'Samsung TV');
      final json = await service.exportSingleRemoteJson(tv.id);
      final decoded = codec.decode(json);
      expect(decoded.scope, UltraRemoteScope.selection);
      expect(decoded.remotes, hasLength(1));
      expect(decoded.remotes.single.device.name, 'Samsung TV');
      expect(decoded.rooms.map((r) => r.name), <String>['Wohnzimmer']);
      expect(decoded.macros, isEmpty);
      expect(decoded.remotes.single.keys, hasLength(2));
    });

    test('Import als Kopie vergibt neue IDs und lässt Originale unberührt', () async {
      await seedData();
      final tv = (await remotes.getRemotes()).firstWhere((r) => r.name == 'Samsung TV');
      final json = await service.exportSingleRemoteJson(tv.id);

      final before = await remotes.getRemoteWithKeys(tv.id);
      final result = await service.importJson(json, asCopy: true);
      expect(result.remotesAdded, 1);
      expect(result.remoteNames.single, 'Samsung TV (Kopie)');

      final all = await remotes.getAllRemotesWithKeys();
      expect(all, hasLength(3));
      final copy = all.firstWhere((r) => r.device.name == 'Samsung TV (Kopie)');
      expect(copy.device.id, isNot(tv.id));
      expect(
        copy.keys.map((k) => k.id).toSet().intersection(before!.keys.map((k) => k.id).toSet()),
        isEmpty,
      );
      expect(copy.keys.map((k) => k.label), <String>['Ein/Aus', 'Lauter']);
      expect(copy.device.roomId, tv.roomId);
      // Original unverändert.
      final after = await remotes.getRemoteWithKeys(tv.id);
      expect(after!.device.name, 'Samsung TV');
      expect(after.keys, hasLength(2));
    });

    test('Dateinamen werden bereinigt', () {
      expect(
        UltraRemoteService.sanitizeFileName('Samsung TV / Wohnzimmer: 55"'),
        'Samsung_TV_Wohnzimmer_55',
      );
      expect(UltraRemoteService.sanitizeFileName('   '), 'fernbedienung');
      expect(
        UltraRemoteService.fileNameForRemote(
          RemoteDevice(
            id: 'x',
            name: 'Mein TV',
            category: DeviceCategory.tv,
            iconKey: 'tv',
            isFavorite: false,
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
        'Mein_TV.ultraremote',
      );
      expect(
        UltraRemoteService.fileNameForFullExport(date: DateTime(2026, 3, 5)),
        'UltraRemote_Sicherung_2026-03-05.ultraremote',
      );
    });
  });
}
