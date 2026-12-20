import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/catalog/catalog_database.dart';
import 'package:ultra_remote/backend/catalog/catalog_loader.dart';
import 'package:ultra_remote/backend/catalog/catalog_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late CatalogDatabase database;
  late CatalogRepository catalog;

  setUpAll(() {
    database = CatalogDatabase.openFile(CatalogSchema.assetPath);
    catalog = CatalogRepository(database);
  });

  tearDownAll(() {
    catalog.dispose();
  });

  test('Katalog enthält Marken, Geräte und Signale', () {
    final stats = catalog.getStats();
    expect(stats.brandCount, greaterThan(500));
    expect(stats.deviceCount, greaterThan(1900));
    expect(stats.signalCount, greaterThan(35000));
    expect(stats.sourceCommit, isNotEmpty);
  });

  test('Kategorien sind deutsch beschriftet, Fernseher zuerst', () {
    final categories = catalog.getCategories();
    expect(categories.first.slug, 'TVs');
    expect(categories.first.label, 'Fernseher');
    expect(categories.first.deviceCount, greaterThan(300));
    expect(CatalogRepository.labelForCategory('ACs'), 'Klimaanlagen');
    expect(CatalogRepository.labelForCategory('Unbekannt_Zeug'), 'Unbekannt Zeug');
  });

  test('Marken lassen sich filtern, durchsuchen und sortieren', () {
    final tvBrands = catalog.getBrands(category: 'TVs');
    final names = tvBrands.map((b) => b.name).toList();
    expect(names, containsAll(<String>['Samsung', 'Sony', 'LG', 'Panasonic', 'Philips']));
    final lower = names.map((n) => n.toLowerCase()).toList();
    final sorted = List<String>.of(lower)..sort();
    expect(lower, sorted, reason: 'Marken müssen alphabetisch sortiert sein');

    final samsung = catalog.getBrands(category: 'TVs', search: 'sams');
    expect(samsung.map((b) => b.name), contains('Samsung'));

    final allBrands = catalog.getBrands();
    expect(allBrands.length, greaterThan(tvBrands.length));
  });

  test('Geräte einer Marke und Pflicht-Testtasten des Finders', () {
    final samsung = catalog
        .getBrands(category: 'TVs', search: 'Samsung')
        .firstWhere((b) => b.name == 'Samsung');
    final devices = catalog.getDevices(brandId: samsung.id, category: 'TVs');
    expect(devices, isNotEmpty);
    expect(devices.every((d) => d.category == 'TVs'), isTrue);

    var withFinderButtons = 0;
    for (final device in devices) {
      final buttons = catalog.getFinderButtons(device.id);
      if (buttons.containsKey('power')) withFinderButtons++;
      for (final entry in buttons.entries) {
        expect(entry.value.canonical, entry.key);
        final signal = IrEncoderRegistry.instance.compile(entry.value.code, preview: true);
        expect(signal.pattern.length, greaterThanOrEqualTo(2));
        expect(signal.pattern.length.isEven, isTrue);
      }
    }
    expect(withFinderButtons, greaterThan(0));

    final all = catalog.getSignals(devices.first.id);
    expect(all, isNotEmpty);
    expect(catalog.getDevice(devices.first.id)!.name, devices.first.name);
  });

  test('jedes Katalog-Signal lässt sich in ein sendbares Signal kodieren', () {
    final registry = IrEncoderRegistry.instance;
    final rows = database.db.select('SELECT id, name, code_json FROM signals');
    expect(rows.length, greaterThan(35000));
    var checked = 0;
    for (final row in rows) {
      final map = Map<String, dynamic>.from(jsonDecode(row['code_json'] as String) as Map);
      final code = IrCode.fromJson(map);
      final signal = registry.compile(code, preview: true);
      expect(signal.pattern.length.isEven, isTrue,
          reason: 'Signal ${row['id']} (${row['name']})');
      expect(signal.pattern.every((value) => value > 0), isTrue,
          reason: 'Signal ${row['id']} (${row['name']})');
      checked++;
    }
    expect(checked, rows.length);
  });

  test('Alle TV-Power-Codes je Marke sind vorhanden und kodierbar', () {
    final codes = catalog.getTvPowerCodes();
    expect(codes.length, greaterThan(500));
    final brands = codes.map((c) => c.brand.toLowerCase()).toSet();
    expect(brands.length, greaterThan(80));
    expect(codes.map((c) => c.brand), containsAll(<String>['Samsung', 'Sony', 'LG']));
    final countsByBrand = <String, int>{};
    for (final code in codes) {
      countsByBrand[code.brand] = (countsByBrand[code.brand] ?? 0) + 1;
    }
    expect(countsByBrand['Samsung'], greaterThan(50));
    expect(countsByBrand['Xiaomi'], greaterThan(0));
    for (final entry in codes) {
      final signal = IrEncoderRegistry.instance.compile(entry.code, preview: true);
      expect(signal.pattern.length.isEven, isTrue, reason: entry.brand);
    }
  });

  test('CatalogLoader öffnet die eingerichtete Datenbank erneut ohne Kopie',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('ultra_remote_catalog_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    // Ohne eingerichtete Datenbank wirft der Loader.
    await expectLater(
      CatalogLoader.open(supportDirectory: tempDir),
      throwsA(isA<CatalogNotInstalledException>()),
    );

    final dbFile = CatalogLoader.databaseFileIn(tempDir);
    await dbFile.parent.create(recursive: true);
    await File(CatalogSchema.assetPath).copy(dbFile.path);
    final firstModified = dbFile.lastModifiedSync();

    final first = await CatalogLoader.open(supportDirectory: tempDir);
    final repo = CatalogRepository(first);
    expect(repo.getStats().signalCount, greaterThan(35000));
    repo.dispose();

    await Future<void>.delayed(const Duration(milliseconds: 50));
    final second = await CatalogLoader.open(supportDirectory: tempDir);
    second.dispose();
    expect(dbFile.lastModifiedSync(), firstModified, reason: 'Keine erneute Kopie');
  });
}
