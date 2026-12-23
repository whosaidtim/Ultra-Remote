import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/database/app_database.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_key.dart';
import 'package:ultra_remote/backend/models/macro.dart';
import 'package:ultra_remote/backend/models/remote_device.dart';
import 'package:ultra_remote/backend/models/sort_mode.dart';
import 'package:ultra_remote/backend/models/sort_setting.dart';
import 'package:ultra_remote/backend/repositories/macro_repository.dart';
import 'package:ultra_remote/backend/repositories/remote_repository.dart';
import 'package:ultra_remote/backend/repositories/room_repository.dart';
import 'package:ultra_remote/backend/repositories/sort_repository.dart';

import '../helpers/test_database.dart';

const IrCode _necCode = IrCode.protocol(
  protocolId: 'nec',
  params: <String, dynamic>{'address': '04', 'command': '08'},
);

const IrCode _rawCode = IrCode.raw(
  frequencyHz: 38000,
  pattern: <int>[9000, 4500, 560, 560],
);

void main() {
  late AppDatabase db;
  late RoomRepository rooms;
  late RemoteRepository remotes;
  late SortRepository sorts;
  late MacroRepository macros;

  setUp(() {
    db = createTestDatabase();
    rooms = RoomRepository(db);
    remotes = RemoteRepository(db);
    sorts = SortRepository(db);
    macros = MacroRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Räume', () {
    test('anlegen, beobachten, bearbeiten und löschen', () async {
      final room = await rooms.createRoom(name: '  Wohnzimmer  ', iconKey: 'sofa');
      expect(room.name, 'Wohnzimmer');
      expect(room.iconKey, 'sofa');
      expect(room.colorValue, isNull);

      final list = await rooms.watchRooms().first;
      expect(list.map((r) => r.id), contains(room.id));

      await rooms.updateRoom(room.copyWith(name: 'Wohnzimmer groß', colorValue: 0xFF336699));
      final updated = await rooms.getRoom(room.id);
      expect(updated!.name, 'Wohnzimmer groß');
      expect(updated.colorValue, 0xFF336699);

      await rooms.deleteRoom(room.id);
      expect(await rooms.getRoom(room.id), isNull);
    });

    test('löscht einen Raum, bleiben Fernbedienungen erhalten', () async {
      final room = await rooms.createRoom(name: 'Küche');
      final remote = await remotes.createRemote(name: 'Radio', roomId: room.id);
      await sorts.setMode(SortRepository.roomScope(room.id), SortMode.za);

      await rooms.deleteRoom(room.id);

      final after = await remotes.getRemote(remote.id);
      expect(after, isNotNull);
      expect(after!.roomId, isNull);
      final setting = await sorts.getSetting(SortRepository.roomScope(room.id));
      expect(setting.mode, SortMode.az);
    });

    test('lehnt leere Namen mit deutscher Meldung ab', () async {
      expect(
        () => rooms.createRoom(name: '   '),
        throwsA(isA<ArgumentError>().having(
          (e) => e.message,
          'message',
          contains('darf nicht leer sein'),
        )),
      );
    });
  });

  group('Fernbedienungen und Tasten', () {
    test('Fernbedienung anlegen, anheften und verschieben', () async {
      final room = await rooms.createRoom(name: 'Schlafzimmer');
      final device = await remotes.createRemote(
        name: 'Samsung TV',
        category: DeviceCategory.tv,
        brand: 'Samsung',
        model: 'UE55',
      );
      expect(device.iconKey, 'tv');
      expect(device.isFavorite, isFalse);
      expect(device.roomId, isNull);

      await remotes.setFavorite(device.id, true);
      await remotes.moveToRoom(device.id, room.id);
      final moved = await remotes.getRemote(device.id);
      expect(moved!.isFavorite, isTrue);
      expect(moved.roomId, room.id);
      expect((await remotes.watchFavorites().first).single.id, device.id);
      expect((await remotes.watchRemotesInRoom(room.id).first).single.id, device.id);

      await remotes.moveToRoom(device.id, null);
      expect((await remotes.getRemote(device.id))!.roomId, isNull);
    });

    test('Tasten hinzufügen, aktualisieren, löschen und sortieren', () async {
      final device = await remotes.createRemote(name: 'TV');
      final power = await remotes.addKey(
        remoteId: device.id,
        label: 'Ein/Aus',
        iconKey: 'power',
        code: _necCode,
      );
      final volUp = await remotes.addKey(
        remoteId: device.id,
        label: 'Lauter',
        iconKey: 'vol_up',
        code: _necCode,
      );
      final mute = await remotes.addKey(
        remoteId: device.id,
        label: 'Stumm',
        code: _rawCode,
      );
      expect(power.position, 0);
      expect(volUp.position, 1);
      expect(mute.position, 2);

      // Tasten werden in Positionsreihenfolge geliefert.
      var all = await remotes.getKeys(device.id);
      expect(all.map((k) => k.label), <String>['Ein/Aus', 'Lauter', 'Stumm']);
      expect(all.first.code.toJson(), _necCode.toJson());
      expect(all.last.code.toJson(), _rawCode.toJson());

      // Aktualisieren.
      await remotes.updateKey(volUp.copyWith(label: 'Lauter +', clearIcon: true));
      all = await remotes.getKeys(device.id);
      expect(all[1].label, 'Lauter +');
      expect(all[1].iconKey, isNull);

      // Umsortieren: Stumm nach vorne.
      await remotes.reorderKeys(device.id, <String>[mute.id, power.id, volUp.id]);
      all = await remotes.getKeys(device.id);
      expect(all.map((k) => k.label), <String>['Stumm', 'Ein/Aus', 'Lauter +']);
      expect(all.map((k) => k.position), <int>[0, 1, 2]);

      // Löschen schließt die Lücke.
      await remotes.deleteKey(power.id);
      all = await remotes.getKeys(device.id);
      expect(all.map((k) => k.label), <String>['Stumm', 'Lauter +']);
      expect(all.map((k) => k.position), <int>[0, 1]);

      // Reaktiv: watchRemoteWithKeys liefert Gerät und Tasten.
      final withKeys = await remotes.watchRemoteWithKeys(device.id).first;
      expect(withKeys!.keys.length, 2);
    });

    test('Neue Tasten landen in der ersten freien Zelle', () async {
      final device = await remotes.createRemote(
        name: 'TV',
        gridColumns: 4,
      );
      Future<(int, int)> add(String label, {int? colSpan}) async {
        final key = await remotes.addKey(
          remoteId: device.id,
          label: label,
          code: _necCode,
          colSpan: colSpan,
        );
        return (key.gridRow, key.gridColumn);
      }

      // In Leserichtung füllen: Zeile 0 von links nach rechts,
      // dann die nächste Zeile – NICHT immer eine neue Zeile unten.
      expect(await add('A'), (0, 0));
      expect(await add('B'), (0, 1));
      expect(await add('C', colSpan: 2), (0, 2));
      expect(await add('D'), (1, 0));
      // Breite-Taste findet die nächste passende Lücke rechts von D.
      expect(await add('E', colSpan: 2), (1, 1));

      // Explizite Platzierung bleibt unverändert erhalten.
      final placed = await remotes.addKey(
        remoteId: device.id,
        label: 'F',
        code: _necCode,
        gridRow: 3,
        gridColumn: 2,
      );
      expect((placed.gridRow, placed.gridColumn), (3, 2));
    });

    test('Löschen einer Fernbedienung entfernt auch ihre Tasten', () async {
      final device = await remotes.createRemote(name: 'TV');
      await remotes.addKey(
        remoteId: device.id,
        label: 'Power',
        code: _necCode,
      );
      await remotes.deleteRemote(device.id);
      expect(await remotes.getRemote(device.id), isNull);
      expect(await remotes.getKeys(device.id), isEmpty);
      final keyRows = await db.select(db.irKeys).get();
      expect(keyRows, isEmpty);
    });

    test('Papierkorb: Soft-Delete, Wiederherstellen, Upsert und Leeren', () async {
      final device = await remotes.createRemote(name: 'TV');
      await remotes.addKey(
        remoteId: device.id,
        label: 'Power',
        code: _necCode,
      );
      expect(device.deletedAt, isNull);

      // copyWith: setzen, explizit null (beide Schreibweisen) und behalten.
      final gestempelt = device.copyWith(deletedAt: DateTime(2026, 1, 1));
      expect(gestempelt.deletedAt, DateTime(2026, 1, 1));
      expect(gestempelt.copyWith(deletedAt: null).deletedAt, isNull);
      expect(gestempelt.copyWith(clearDeletedAt: true).deletedAt, isNull);
      expect(
        gestempelt.copyWith(name: 'Umbenannt').deletedAt,
        gestempelt.deletedAt,
      );

      await remotes.softDeleteRemote(device.id);
      expect(await remotes.getRemote(device.id), isNull);
      expect(await remotes.getRemoteWithKeys(device.id), isNull);
      expect(
        (await remotes.watchRemotes().first).map((r) => r.id),
        isNot(contains(device.id)),
      );
      expect(await remotes.getAllRemotesWithKeys(), isEmpty);

      final trashed = await remotes.getTrashedRemotesWithKeys();
      expect(trashed.single.device.id, device.id);
      expect(trashed.single.device.deletedAt, isNotNull);
      expect(trashed.single.keys.single.label, 'Power');

      await remotes.restoreRemote(device.id);
      final restored = await remotes.getRemote(device.id);
      expect(restored, isNotNull);
      expect(restored!.deletedAt, isNull);
      expect(await remotes.getTrashedRemotesWithKeys(), isEmpty);

      // Neueste zuerst; Upsert holt eine gelöschte Remote zurück ins Leben.
      final zweite = await remotes.createRemote(name: 'Zweite');
      await remotes.softDeleteRemote(device.id);
      await Future<void>.delayed(const Duration(milliseconds: 15));
      await remotes.softDeleteRemote(zweite.id);
      expect(
        (await remotes.getTrashedRemotesWithKeys()).map((r) => r.device.id),
        <String>[zweite.id, device.id],
      );
      await remotes.upsertRemoteWithKeys(
        RemoteWithKeys(
          device: device.copyWith(name: 'Zurück importiert'),
          keys: <IrKey>[],
        ),
      );
      expect((await remotes.getRemote(device.id))!.name, 'Zurück importiert');
      expect(
        (await remotes.getTrashedRemotesWithKeys()).map((r) => r.device.id),
        <String>[zweite.id],
      );

      // Papierkorb leeren löscht hart (inklusive Tasten via Kaskade).
      await remotes.softDeleteRemote(device.id);
      await remotes.emptyTrash();
      expect(await remotes.getTrashedRemotesWithKeys(), isEmpty);
      expect(await remotes.getKeys(device.id), isEmpty);
      expect(await db.select(db.remotes).get(), isEmpty);
      expect(await db.select(db.irKeys).get(), isEmpty);
    });

    test('Fernbedienung samt Tasten einfügen oder ersetzen', () async {
      final now = DateTime(2026, 1, 2, 3, 4, 5);
      final device = RemoteDevice(
        id: 'remote-1',
        name: 'Import-TV',
        roomId: 'gibt-es-nicht',
        category: DeviceCategory.tv,
        brand: 'LG',
        model: null,
        iconKey: 'tv',
        isFavorite: true,
        createdAt: now,
        updatedAt: now,
      );
      final keys = <IrKey>[
        IrKey(
          id: 'key-1',
          remoteId: 'remote-1',
          label: 'Power',
          position: 5,
          code: _necCode,
          createdAt: now,
        ),
        IrKey(
          id: 'key-2',
          remoteId: 'remote-1',
          label: 'Lauter',
          position: 9,
          code: _rawCode,
          createdAt: now,
        ),
      ];
      await remotes.upsertRemoteWithKeys(RemoteWithKeys(device: device, keys: keys));

      final stored = await remotes.getRemoteWithKeys('remote-1');
      expect(stored!.device.name, 'Import-TV');
      // Unbekannter Raum wird entfernt.
      expect(stored.device.roomId, isNull);
      expect(stored.keys.map((k) => k.label), <String>['Power', 'Lauter']);
      expect(stored.keys.map((k) => k.position), <int>[0, 1]);

      // Erneutes Einfügen mit geänderter Tastenliste ersetzt die alten Tasten.
      await remotes.upsertRemoteWithKeys(
        RemoteWithKeys(
          device: device.copyWith(name: 'Import-TV neu', roomId: null),
          keys: <IrKey>[keys.first.copyWith(label: 'Ein/Aus')],
        ),
      );
      final replaced = await remotes.getRemoteWithKeys('remote-1');
      expect(replaced!.device.name, 'Import-TV neu');
      expect(replaced.keys.map((k) => k.label), <String>['Ein/Aus']);

      final all = await remotes.getAllRemotesWithKeys();
      expect(all.length, 1);
    });
  });

  group('Sortierung', () {
    test('sortBySetting sortiert A–Z, Z–A und benutzerdefiniert', () {
      final names = <Map<String, String>>[
        <String, String>{'id': '1', 'name': 'Zebra'},
        <String, String>{'id': '2', 'name': 'alpha'},
        <String, String>{'id': '3', 'name': 'Mitte'},
        <String, String>{'id': '4', 'name': 'Beta'},
      ];
      List<String> apply(SortSetting setting) => sortBySetting(
            names,
            setting,
            idOf: (item) => item['id']!,
            nameOf: (item) => item['name']!,
          ).map((item) => item['name']!).toList();

      expect(
        apply(const SortSetting(scopeKey: 'x', mode: SortMode.az)),
        <String>['alpha', 'Beta', 'Mitte', 'Zebra'],
      );
      expect(
        apply(const SortSetting(scopeKey: 'x', mode: SortMode.za)),
        <String>['Zebra', 'Mitte', 'Beta', 'alpha'],
      );
      // Unbekannte IDs landen am Ende, in ursprünglicher Reihenfolge.
      expect(
        apply(const SortSetting(
          scopeKey: 'x',
          mode: SortMode.custom,
          customOrder: <String>['4', '2', 'unbekannt', '1'],
        )),
        <String>['Beta', 'alpha', 'Zebra', 'Mitte'],
      );
    });

    test('Sortierart und Reihenfolge werden persistent gespeichert', () async {
      await sorts.setMode('home_remotes', SortMode.za);
      var setting = await sorts.getSetting('home_remotes');
      expect(setting.mode, SortMode.za);

      await sorts.saveCustomOrder('home_remotes', <String>['b', 'a']);
      setting = await sorts.getSetting('home_remotes');
      expect(setting.mode, SortMode.za);
      expect(setting.customOrder, <String>['b', 'a']);

      await sorts.saveCustomOrderAndActivate('home_remotes', <String>['b', 'a', 'c']);
      setting = await sorts.watchSetting('home_remotes').first;
      expect(setting.mode, SortMode.custom);
      expect(setting.customOrder, <String>['b', 'a', 'c']);

      // Unbekannte Kategorie liefert Standardwerte.
      final fallback = await sorts.getSetting('room:neu');
      expect(fallback.mode, SortMode.az);
      expect(fallback.customOrder, isEmpty);
    });
  });

  group('Makros', () {
    test('Makro mit Schritten anlegen, ersetzen und löschen', () async {
      final macro = await macros.createMacro(
        name: 'Filmabend',
        iconKey: 'movie',
        description: 'TV, Soundbar, Eingang',
      );
      final steps = <MacroStep>[
        MacroStep(
          id: 's1',
          macroId: macro.id,
          position: 10,
          label: 'TV an',
          code: _necCode,
          delayMsAfter: 1500,
        ),
        MacroStep(
          id: 's2',
          macroId: macro.id,
          position: 20,
          label: 'Soundbar an',
          code: _rawCode,
          delayMsAfter: 800,
        ),
      ];
      await macros.saveSteps(macro.id, steps);

      final loaded = await macros.watchMacroWithSteps(macro.id).first;
      expect(loaded!.macro.name, 'Filmabend');
      expect(loaded.steps.map((s) => s.label), <String>['TV an', 'Soundbar an']);
      expect(loaded.steps.map((s) => s.position), <int>[0, 1]);
      expect(loaded.steps.first.delayMsAfter, 1500);
      expect(loaded.estimatedDurationMs, 2300);

      // Schritte ersetzen.
      await macros.saveSteps(macro.id, <MacroStep>[steps.last.copyWith(label: 'Nur Soundbar')]);
      final replaced = await macros.getMacroWithSteps(macro.id);
      expect(replaced!.steps.map((s) => s.label), <String>['Nur Soundbar']);

      // Löschen entfernt auch die Schritte.
      await macros.deleteMacro(macro.id);
      expect(await macros.getMacroWithSteps(macro.id), isNull);
      expect(await db.select(db.macroSteps).get(), isEmpty);
    });

    test('Pausen werden validiert', () async {
      final macro = await macros.createMacro(name: 'Test');
      expect(
        () => macros.saveSteps(macro.id, <MacroStep>[
          MacroStep(
            id: 'x',
            macroId: macro.id,
            position: 0,
            label: 'Befehl',
            code: _necCode,
            delayMsAfter: -5,
          ),
        ]),
        throwsA(isA<ArgumentError>()),
      );
    });
  });
}
