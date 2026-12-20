import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultra_remote/backend/catalog/catalog_database.dart';
import 'package:ultra_remote/backend/catalog/catalog_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/macros/macro_engine.dart';
import 'package:ultra_remote/backend/models/app_settings.dart';
import 'package:ultra_remote/backend/models/catalog_models.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_signal.dart';
import 'package:ultra_remote/backend/models/macro.dart';
import 'package:ultra_remote/backend/platform/ir_transmitter.dart';
import 'package:ultra_remote/backend/repositories/settings_repository.dart';
import 'package:ultra_remote/backend/tv_killer/tv_kill_data.dart';
import 'package:ultra_remote/backend/tv_killer/tv_killer_catalog.dart';
import 'package:ultra_remote/backend/tv_killer/tv_killer_runner.dart';

const IrCode _nec = IrCode.protocol(
  protocolId: 'nec',
  params: <String, dynamic>{'address': '04', 'command': '08'},
);
const IrCode _raw = IrCode.raw(
  frequencyHz: 38000,
  pattern: <int>[9000, 4500, 560, 560],
);

MacroWithSteps _macro(List<MacroStep> steps) => MacroWithSteps(
      macro: Macro(
        id: 'm1',
        name: 'Filmabend',
        iconKey: 'movie',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
      steps: steps,
    );

MacroStep _step(String id, int position, IrCode code, int delayMs) => MacroStep(
      id: id,
      macroId: 'm1',
      position: position,
      label: 'Schritt $id',
      code: code,
      delayMsAfter: delayMs,
    );

void main() {
  group('MacroEngine', () {
    test('sendet alle Schritte der Reihe nach und hält Pausen ein', () async {
      final sent = <IrSignal>[];
      final delays = <int>[];
      final progress = <int>[];
      final engine = MacroEngine(
        send: (signal) async => sent.add(signal),
        delay: (duration) async => delays.add(duration.inMilliseconds),
      );
      final macro = _macro(<MacroStep>[
        _step('a', 0, _nec, 1000),
        _step('b', 1, _raw, 0),
        _step('c', 2, _nec, 50),
      ]);

      final result = await engine.run(
        macro,
        onProgress: (p) => progress.add(p.stepIndex),
      );

      expect(result.completed, isTrue);
      expect(result.cancelled, isFalse);
      expect(result.executedSteps, 3);
      expect(sent, hasLength(3));
      expect(sent[0].frequencyHz, 38000);
      expect(sent[1].pattern, <int>[9000, 4500, 560, 560]);
      expect(progress, <int>[0, 1, 2]);
      // 1000 ms und 50 ms wurden in 25-ms-Schritten gewartet.
      expect(delays.fold<int>(0, (a, b) => a + b), 1050);
    });

    test('meldet ungültige Schritte mit deutscher Fehlermeldung', () async {
      final sent = <IrSignal>[];
      final engine = MacroEngine(send: (signal) async => sent.add(signal));
      final macro = _macro(<MacroStep>[
        _step('a', 0, _nec, 0),
        _step(
          'b',
          1,
          const IrCode.protocol(protocolId: 'nec', params: <String, dynamic>{}),
          0,
        ),
        _step('c', 2, _raw, 0),
      ]);

      final result = await engine.run(macro);
      expect(result.completed, isFalse);
      expect(result.executedSteps, 1);
      expect(result.errorMessage, contains('Schritt 2 („Schritt b“)'));
      expect(result.errorMessage, contains('fehlt ein Wert'));
      expect(sent, hasLength(1));
    });

    test('meldet Fehler beim Senden', () async {
      final engine = MacroEngine(
        send: (signal) async => throw Exception('unbekannt'),
      );
      final result = await engine.run(_macro(<MacroStep>[_step('a', 0, _nec, 0)]));
      expect(result.completed, isFalse);
      expect(result.errorMessage, contains('Senden fehlgeschlagen'));
    });

    test('meldet fehlenden IR-Blaster mit deutscher Meldung', () async {
      final engine = MacroEngine(
        send: (signal) async => throw const IrTransmissionException(
          'Auf diesem Gerät ist kein IR-Blaster verfügbar.',
        ),
      );
      final result = await engine.run(_macro(<MacroStep>[_step('a', 0, _nec, 0)]));
      expect(result.completed, isFalse);
      expect(result.errorMessage, contains('Schritt 1 („Schritt a“)'));
      expect(
        result.errorMessage,
        contains('kein IR-Blaster verfügbar'),
      );
    });

    test('lässt sich während einer Pause abbrechen', () async {
      final sent = <IrSignal>[];
      late MacroEngine engine;
      engine = MacroEngine(
        send: (signal) async => sent.add(signal),
        delay: (duration) async {
          if (sent.length == 1) engine.cancel();
        },
      );
      final result = await engine.run(
        _macro(<MacroStep>[
          _step('a', 0, _nec, 5000),
          _step('b', 1, _raw, 0),
        ]),
      );
      expect(result.cancelled, isTrue);
      expect(result.completed, isFalse);
      expect(result.executedSteps, 1);
      expect(sent, hasLength(1));
    });
  });

  group('TV-Kill-Daten', () {
    test('enthalten 16 Marken mit gültigen Power-Mustern', () {
      expect(tvKillBrands.length, 16);
      final ids = tvKillBrands.map((b) => b.id).toSet();
      expect(ids.length, 16);
      expect(ids, containsAll(<String>['samsung', 'sony', 'lg', 'panasonic', 'philips']));
      var patterns = 0;
      for (final brand in tvKillBrands) {
        expect(brand.name, isNotEmpty);
        expect(brand.powerPatterns, isNotEmpty);
        for (final pattern in brand.powerPatterns) {
          patterns++;
          expect(pattern.frequencyHz, inInclusiveRange(30000, 60000));
          expect(pattern.pattern.length.isEven, isTrue);
          expect(pattern.pattern.every((v) => v > 0), isTrue);
          final signal = IrEncoderRegistry.instance.compile(
            IrCode.raw(frequencyHz: pattern.frequencyHz, pattern: pattern.pattern),
            preview: true,
          );
          expect(signal.pattern.length, pattern.pattern.length);
        }
        expect(brand.mutePattern, isNotNull);
      }
      expect(patterns, 17);
    });
  });

  group('TvKillerCatalog', () {
    CatalogPowerCode catalogEntry(String brand, String device, IrCode code) =>
        CatalogPowerCode(brand: brand, deviceName: device, code: code);

    test('kombiniert kuratierte Marken mit Katalog-Marken', () {
      final catalog = TvKillerCatalog.build(
        catalogPowerCodes: <CatalogPowerCode>[
          catalogEntry('Samsung', 'Samsung BN59', _nec),
          catalogEntry('Hisense', 'Hisense TV', _raw),
          catalogEntry('Medion', 'Medion TV', _nec),
          catalogEntry('Blaupunkt', 'Blaupunkt TV', _raw),
        ],
      );
      // 16 kuratierte Marken zuerst (Hisense ist dabei), danach die übrigen alphabetisch.
      expect(catalog.brands.length, 18);
      expect(catalog.brands.first.id, 'samsung');
      expect(catalog.brands[16].name, 'Blaupunkt');
      expect(catalog.brands[17].name, 'Medion');
      expect(catalog.brands[16].curated, isFalse);

      final samsung = catalog.brands.first;
      expect(samsung.curated, isTrue);
      // tvkill-Muster zuerst, danach der Katalog-Code.
      expect(samsung.codes.map((c) => c.source),
          <TvKillerCodeSource>[TvKillerCodeSource.tvkill, TvKillerCodeSource.catalog]);
      final hisense = catalog.brands.firstWhere((b) => b.id == 'hisense');
      expect(hisense.codes.any((c) => c.source == TvKillerCodeSource.catalog), isTrue);
      expect(catalog.universalCodes.length, catalog.codeCount);
      expect(catalog.universalCodes.length, greaterThan(18));
    });

    test('jeder Code im Gesamtkatalog (echte Datenbank) ist kodierbar', () {
      final db = CatalogDatabase.openFile(CatalogSchema.assetPath);
      final repo = CatalogRepository(db);
      final catalog = TvKillerCatalog.build(catalogPowerCodes: repo.getTvPowerCodes());
      repo.dispose();

      expect(catalog.brands.length, greaterThan(80));
      expect(catalog.brands.length, lessThanOrEqualTo(150));
      expect(catalog.codeCount, greaterThan(100));
      for (final code in catalog.universalCodes) {
        final signal = IrEncoderRegistry.instance.compile(code.code, preview: true);
        expect(signal.pattern.length.isEven, isTrue, reason: '${code.brandName}: ${code.label}');
      }
    });
  });

  group('TvKillerRunner', () {
    final sampleCodes = <TvKillerCode>[
      for (final brand in <String>['Samsung', 'Sony', 'LG'])
        TvKillerCode(
          brandId: brand.toLowerCase(),
          brandName: brand,
          label: 'Power',
          source: TvKillerCodeSource.catalog,
          code: _nec,
        ),
    ];

    test('sendet alle Codes mit Intervall und meldet Fortschritt', () async {
      final sent = <IrSignal>[];
      final progress = <String>[];
      final runner = TvKillerRunner(
        send: (signal) async => sent.add(signal),
        delay: (duration) async {},
      );
      final result = await runner.run(
        codes: sampleCodes,
        interval: const Duration(milliseconds: 100),
        repeat: false,
        onProgress: (p) => progress.add('${p.round}:${p.index}/${p.total}:${p.code.brandName}'),
      );
      expect(result.cancelled, isFalse);
      expect(result.sentCodes, 3);
      expect(result.rounds, 1);
      expect(result.failedCodes, 0);
      expect(sent, hasLength(3));
      expect(progress, <String>['1:0/3:Samsung', '1:1/3:Sony', '1:2/3:LG']);
    });

    test('wiederholt die Codes bis zum Abbruch', () async {
      var sent = 0;
      late TvKillerRunner runner;
      runner = TvKillerRunner(
        send: (signal) async {
          sent++;
        },
        delay: (duration) async {},
      );
      final result = await runner.run(
        codes: sampleCodes,
        interval: const Duration(milliseconds: 10),
        repeat: true,
        onProgress: (p) {
          if (sent >= 7) runner.stop();
        },
      );
      expect(result.cancelled, isTrue);
      expect(result.sentCodes, 7);
      expect(result.rounds, 3);
    });

    test('überspringt fehlerhafte Codes und zählt sie', () async {
      final codes = <TvKillerCode>[
        ...sampleCodes,
        const TvKillerCode(
          brandId: 'kaputt',
          brandName: 'Kaputt',
          label: 'Power',
          source: TvKillerCodeSource.catalog,
          code: IrCode.protocol(protocolId: 'nec', params: <String, dynamic>{}),
        ),
      ];
      final runner = TvKillerRunner(
        send: (signal) async {},
        delay: (duration) async {},
      );
      final result = await runner.run(
        codes: codes,
        interval: Duration.zero,
        repeat: false,
      );
      expect(result.sentCodes, 3);
      expect(result.failedCodes, 1);
    });

    test('leere Codeliste liefert sofortiges Ergebnis', () async {
      final runner = TvKillerRunner(send: (signal) async {});
      final result = await runner.run(
        codes: const <TvKillerCode>[],
        interval: Duration.zero,
        repeat: true,
      );
      expect(result.sentCodes, 0);
      expect(result.rounds, 0);
      expect(result.cancelled, isFalse);
    });
  });

  group('SettingsRepository', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('liefert Standardwerte und speichert Änderungen', () async {
      final repo = SettingsRepository(await SharedPreferences.getInstance());
      final defaults = repo.load();
      expect(defaults.themePreference, AppThemePreference.system);
      expect(defaults.dynamicColorEnabled, isTrue);
      expect(defaults.tvKillerIntervalMs, 1000);
      expect(defaults.tvKillerRepeat, isFalse);
      expect(defaults.tvKillerIncludeCatalog, isTrue);

      final changed = defaults.copyWith(
        themePreference: AppThemePreference.dark,
        dynamicColorEnabled: false,
        seedColorIndex: 3,
        hapticsEnabled: false,
        tvKillerIntervalMs: 1500,
        tvKillerRepeat: true,
        tvKillerIncludeCatalog: false,
      );
      await repo.save(changed);

      final fresh = SettingsRepository(await SharedPreferences.getInstance());
      final loaded = fresh.load();
      expect(loaded.themePreference, AppThemePreference.dark);
      expect(loaded.dynamicColorEnabled, isFalse);
      expect(loaded.seedColorIndex, 3);
      expect(loaded.hapticsEnabled, isFalse);
      expect(loaded.tvKillerIntervalMs, 1500);
      expect(loaded.tvKillerRepeat, isTrue);
      expect(loaded.tvKillerIncludeCatalog, isFalse);
    });

    test('begrenzt das TV-Killer-Intervall auf sinnvolle Werte', () {
      const defaults = AppSettings();
      expect(defaults.copyWith(tvKillerIntervalMs: 10).tvKillerIntervalMs, 200);
      expect(defaults.copyWith(tvKillerIntervalMs: 99999).tvKillerIntervalMs, 10000);
    });
  });
}
