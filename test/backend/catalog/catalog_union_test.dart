import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_addon_store.dart';
import 'package:ultra_remote/backend/catalog/catalog_database.dart';
import 'package:ultra_remote/backend/catalog/catalog_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/models/catalog_models.dart';

/// Erzeugt eine minimale In-Memory-Katalogdatenbank im gebündelten Schema.
CatalogDatabase createCatalogDatabase({
  required String sourceCommit,
  required List<(int, String)> brands,
  required List<(int, int, String)> devices,
  required List<(int, int, String)> signals,
}) {
  final database = CatalogDatabase.inMemory();
  final db = database.db;
  for (final statement in CatalogSchema.createStatements) {
    db.execute(statement);
  }
  db.execute(
    "INSERT INTO meta (key, value) VALUES "
    "('catalog_version', '1'), "
    "('brand_count', '${brands.length}'), "
    "('device_count', '${devices.length}'), "
    "('signal_count', '${signals.length}'), "
    "('source_commit', '$sourceCommit'), ('built_at', 'test')",
  );
  for (final (id, name) in brands) {
    db.execute(
      'INSERT INTO brands (id, name, sort_name) VALUES (?, ?, ?)',
      <Object?>[id, name, name.toLowerCase()],
    );
  }
  for (final (id, brandId, name) in devices) {
    db.execute(
      'INSERT INTO devices (id, brand_id, name, category, source_path) '
      "VALUES (?, ?, ?, 'TVs', '')",
      <Object?>[id, brandId, name],
    );
  }
  const codeJson =
      '{"format":"raw","frequencyHz":38000,"pattern":[9000,4500,560,560]}';
  for (final (id, deviceId, name) in signals) {
    db.execute(
      'INSERT INTO signals (id, device_id, name, canonical, format, '
      "code_json, position) VALUES (?, ?, ?, 'power', 'raw', ?, 0)",
      <Object?>[id, deviceId, name, codeJson],
    );
  }
  return database;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Hauptquelle (Flipper-IRDB): Samsung mit 2 Geräten, Sony mit 1 Gerät.
  // Lokale Geräte-ID 100 wird absichtlich auch in der Zusatzquelle
  // verwendet, um das Routing über die globale ID zu prüfen.
  CatalogDatabase mainDatabase() => createCatalogDatabase(
    sourceCommit: 'main-commit',
    brands: <(int, String)>[(10, 'Samsung'), (20, 'Sony')],
    devices: <(int, int, String)>[
      (100, 10, 'Samsung TV A'),
      (101, 10, 'Samsung TV B'),
      (102, 20, 'Sony TV C'),
    ],
    signals: <(int, int, String)>[
      (1, 100, 'PowerMain'),
      (2, 101, 'PowerMainB'),
      (3, 102, 'PowerSony'),
    ],
  );

  // Zusatzquelle: Samsung mit 1 Gerät (lokale ID 100 wie oben), LG mit 1.
  CatalogDatabase addonDatabase() => createCatalogDatabase(
    sourceCommit: 'addon-commit',
    brands: <(int, String)>[(5, 'Samsung'), (7, 'LG')],
    devices: <(int, int, String)>[
      (100, 5, 'Samsung TV D'),
      (101, 7, 'LG TV E'),
    ],
    signals: <(int, int, String)>[(1, 100, 'PowerAddon'), (2, 101, 'PowerLg')],
  );

  late CatalogRepository catalog;

  setUp(() {
    catalog = CatalogRepository(mainDatabase());
    catalog.setAddonDatabases(<AddonOpenedDatabase>[
      AddonOpenedDatabase(
        id: 'custom1',
        label: 'Meine DB',
        database: addonDatabase(),
      ),
    ]);
  });

  tearDown(() {
    catalog.dispose();
  });

  test('Marken werden quellenübergreifend zusammengeführt', () {
    final brands = catalog.getBrands();
    final byName = <String, CatalogBrand>{
      for (final brand in brands) brand.name: brand,
    };
    expect(byName.keys, containsAll(<String>['Samsung', 'Sony', 'LG']));
    // Samsung kommt in beiden Quellen vor: Counts summiert, erste
    // Quelle (Flipper-IRDB) bestimmt sourceId/sourceLabel.
    expect(byName['Samsung']!.deviceCount, 3);
    expect(byName['Samsung']!.sourceId, 'flipper');
    expect(byName['Samsung']!.sourceLabel, 'Flipper-IRDB');
    expect(byName['LG']!.sourceId, 'custom1');
    expect(byName['LG']!.sourceLabel, 'Meine DB');
    // Globale Marken-IDs sind eindeutig und 0-basiert fortlaufend.
    expect(brands.map((b) => b.id).toSet(), <int>{0, 1, 2});
    // Gefilterte Anfrage behält dieselbe globale Marken-ID.
    final filtered = catalog.getBrands(category: 'TVs', search: 'sams');
    expect(filtered.single.id, byName['Samsung']!.id);
    expect(filtered.single.deviceCount, 3);
  });

  test(
    'Geräte-IDs sind disjunkt und Signale routen in die richtige Quelle',
    () {
      final samsung = catalog
          .getBrands(search: 'Samsung')
          .firstWhere((b) => b.name == 'Samsung');
      final devices = catalog.getDevices(brandId: samsung.id, category: 'TVs');
      expect(devices.map((d) => d.name), <String>[
        'Samsung TV A',
        'Samsung TV B',
        'Samsung TV D',
      ]);
      // Disjunkte, eindeutige globale IDs trotz gleicher lokaler ID 100.
      expect(devices.map((d) => d.id).toSet(), hasLength(3));
      final addonDevice = devices.firstWhere((d) => d.name == 'Samsung TV D');
      expect(addonDevice.sourceId, 'custom1');
      expect(addonDevice.sourceLabel, 'Meine DB');
      final mainDevice = devices.firstWhere((d) => d.name == 'Samsung TV A');
      expect(mainDevice.sourceId, 'flipper');
      expect(mainDevice.sourceLabel, 'Flipper-IRDB');
      // Routing: lokaler ID-Kollision zum Trotz liefert jede globale ID
      // die Signale ihrer eigenen Quelle.
      expect(catalog.getSignals(addonDevice.id).map((s) => s.name), <String>[
        'PowerAddon',
      ]);
      expect(catalog.getSignals(mainDevice.id).map((s) => s.name), <String>[
        'PowerMain',
      ]);
      expect(
        catalog.getFinderButtons(addonDevice.id)['power']!.name,
        'PowerAddon',
      );
      expect(catalog.getDevice(addonDevice.id)!.sourceId, 'custom1');
    },
  );

  test('Kategorie-Liste führt beide Quellen zusammen', () {
    final samsung = catalog
        .getBrands(search: 'Samsung')
        .firstWhere((b) => b.name == 'Samsung');
    final samsungDevices = catalog.getDevices(brandId: samsung.id);
    final categoryDevices = catalog.getDevicesInCategory('TVs');
    expect(categoryDevices, hasLength(5));
    expect(categoryDevices.map((d) => d.id).toSet(), hasLength(5));
    // Bereits vergebene globale IDs bleiben in der Kategorie stabil.
    expect(
      categoryDevices.map((d) => d.id).toSet(),
      containsAll(samsungDevices.map((d) => d.id)),
    );
    expect(
      catalog.getSignals(99999),
      isEmpty,
      reason: 'Unbekannte globale ID liefert keine Signale',
    );
    expect(catalog.getDevice(99999), isNull);
    expect(catalog.getDevices(brandId: 99999), isEmpty);
  });

  test('Kennzahlen und Kategorien summieren über beide Quellen', () {
    final stats = catalog.getStats();
    expect(stats.brandCount, 4);
    expect(stats.deviceCount, 5);
    expect(stats.signalCount, 5);
    expect(stats.sourceCommit, 'main-commit');
    final categories = catalog.getCategories();
    expect(categories.single.slug, 'TVs');
    expect(categories.single.deviceCount, 5);
    expect(catalog.getTvPowerCodes(), hasLength(5));
  });

  test(
    'CatalogAddonStore importiert, listet und öffnet Zusatzdatenbanken',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ultra_remote_addon_test',
      );
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      // Ungültige Datei wird mit deutscher Meldung abgelehnt.
      final store = CatalogAddonStore(tempDir);
      await expectLater(
        store.importBytes('kaputt.ultradb', utf8.encode('keine Datenbank')),
        throwsA(
          isA<CatalogAddonException>().having(
            (e) => e.message,
            'message',
            'Die Datei ist keine gültige Ultra-Datenbank (.ultradb).',
          ),
        ),
      );

      // Gültige Mini-Datenbank mit Meta-Label erzeugen.
      final sourceFile = File(p.join(tempDir.path, 'source.db'));
      final rawDb = sqlite3.open(sourceFile.path);
      try {
        for (final statement in CatalogSchema.createStatements) {
          rawDb.execute(statement);
        }
        rawDb.execute(
          "INSERT INTO meta (key, value) VALUES "
          "('catalog_version', '1'), ('source_name', 'Test-DB'), "
          "('brand_count', '1'), ('device_count', '1'), "
          "('signal_count', '1')",
        );
        rawDb.execute(
          "INSERT INTO brands (id, name, sort_name) VALUES (1, 'Samsung', 'samsung')",
        );
        rawDb.execute(
          "INSERT INTO devices (id, brand_id, name, category, source_path) "
          "VALUES (1, 1, 'TV', 'TVs', '')",
        );
        rawDb.execute(
          "INSERT INTO signals (id, device_id, name, canonical, format, "
          "code_json, position) VALUES (1, 1, 'Power', 'power', 'raw', "
          '\'{"format":"raw","frequencyHz":38000,"pattern":[9000,4500]}\', 0)',
        );
      } finally {
        rawDb.close();
      }

      final info = await store.importBytes(
        'meine-db.ultradb',
        await sourceFile.readAsBytes(),
      );
      expect(info.label, 'Test-DB');
      expect(info.enabled, isTrue);
      expect(info.brandCount, 1);
      expect(
        File(p.join(tempDir.path, 'catalog', 'addons', '${info.id}.db'))
            .existsSync(),
        isTrue,
      );

      final listed = await store.list();
      expect(listed.single.id, info.id);

      final opened = await store.openEnabled();
      expect(opened, hasLength(1));
      expect(opened.single.label, 'Test-DB');
      opened.single.database.dispose();

      await store.setEnabled(info.id, false);
      expect((await store.list()).single.enabled, isFalse);
      expect(await store.openEnabled(), isEmpty);

      await store.remove(info.id);
      expect(await store.list(), isEmpty);
      expect(
        File(p.join(tempDir.path, 'catalog', 'addons', '${info.id}.db'))
            .existsSync(),
        isFalse,
      );
    },
  );
}
