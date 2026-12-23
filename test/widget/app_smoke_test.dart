import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultra_remote/app.dart';
import 'package:ultra_remote/backend/catalog/catalog_database.dart';
import 'package:ultra_remote/backend/catalog/catalog_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/database/app_database.dart';
import 'package:ultra_remote/backend/platform/file_intent_channel.dart';
import 'package:ultra_remote/backend/platform/ir_transmitter.dart';
import 'package:ultra_remote/backend/repositories/settings_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_addon_store.dart';
import 'package:ultra_remote/frontend/providers/app_providers.dart';
import 'package:ultra_remote/frontend/providers/catalog_addon_providers.dart';

import '../helpers/test_database.dart';

class AppTestHarness {
  late AppDatabase database;
  late CatalogDatabase catalogDatabase;
  late CatalogRepository catalog;
  late SharedPreferences prefs;
  Directory? addonsDir;
  final List<MethodCall> irCalls = <MethodCall>[];

  Future<void> dispose() async {
    await database.close();
    catalog.dispose();
    await addonsDir?.delete(recursive: true);
  }
}

const MethodChannel _irChannel = MethodChannel(IrTransmitter.channelName);
const MethodChannel _fileChannel = MethodChannel(FileIntentChannel.channelName);

/// Startet die komplette App in einem Widget-Test, führt [body] aus und räumt
/// anschließend zuverlässig auf (Widget-Baum abbauen, Drift-Timer abarbeiten,
/// Datenbanken schließen).
Future<void> runAppTest(
  WidgetTester tester,
  Future<void> Function(AppTestHarness harness) body, {
  bool hasIrEmitter = false,
  Map<String, Object> preferences = const <String, Object>{},
}) async {
  tester.view.physicalSize = const Size(1236, 2745);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);

  final harness = AppTestHarness();
  harness.database = createTestDatabase();
  harness.catalogDatabase = CatalogDatabase.openFile(CatalogSchema.assetPath);
  harness.catalog = CatalogRepository(harness.catalogDatabase);

  SharedPreferences.setMockInitialValues(<String, Object>{
    'theme_mode': 'dark',
    'dynamic_color_enabled': false,
    'tv_killer_interval_ms': 200,
    ...preferences,
  });
  harness.prefs = await SharedPreferences.getInstance();
  final settingsRepository = SettingsRepository(harness.prefs);

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_irChannel, (call) async {
    harness.irCalls.add(call);
    switch (call.method) {
      case 'hasIrEmitter':
        return hasIrEmitter;
      case 'hasIrReceiver':
        return false;
      case 'getCarrierFrequencies':
        return hasIrEmitter
            ? <Map<String, int>>[
                <String, int>{'min': 30000, 'max': 30000},
                <String, int>{'min': 33000, 'max': 33000},
                <String, int>{'min': 36000, 'max': 36000},
                <String, int>{'min': 38000, 'max': 38000},
                <String, int>{'min': 40000, 'max': 40000},
                <String, int>{'min': 56000, 'max': 56000},
              ]
            : <Map<String, int>>[];
      case 'transmit':
        return null;
    }
    return null;
  });
  messenger.setMockMethodCallHandler(_fileChannel, (call) async => null);

  try {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(harness.database),
          settingsRepositoryProvider.overrideWithValue(settingsRepository),
          catalogRepositoryProvider.overrideWith((ref) => harness.catalog),
          // Addon-Liste synchron leer liefern: Der echte Store
          // würde im Fake-Async-Test auf Datei-IO warten und den
          // Settings-Tab nie settle lassen.
          catalogAddonsProvider.overrideWith(
            (ref) async => <AddonDatabaseInfo>[],
          ),
        ],
        child: const UltraRemoteApp(),
      ),
    );
    await tester.pumpAndSettle();
    await body(harness);
  } finally {
    // Aufräumen im FakeAsync-Bereich des Tests, damit keine Drift-Timer
    // offen bleiben.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final closing = harness.dispose();
    await tester.pump(const Duration(milliseconds: 50));
    await closing;
    await tester.pump();
    messenger.setMockMethodCallHandler(_irChannel, null);
    messenger.setMockMethodCallHandler(_fileChannel, null);
  }
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

// Sichtbare Textfelder der App in Baum-Reihenfolge (Dialoge und
// Sheets sind jeweils das einzige sichtbare Textfeld-Kontingent;
// darunterliegende Routen sind offstage). Ersetzt den früheren
// Dialog-only-Finder, seit der Fernbedienungs-Dialog ein
// Bottom-Sheet ist.
Finder dialogTextField(int index) => find
    .descendant(of: find.byType(MaterialApp), matching: find.byType(TextField))
    .at(index);

void main() {
  testWidgets('Startbildschirm zeigt Leerzustände und Hardware-Hinweis', (
    tester,
  ) async {
    await runAppTest(tester, (harness) async {
      expect(find.text('Ultra Remote'), findsOneWidget);
      // Leere Fernbedienungen-Sektion ist komplett ausgeblendet.
      expect(find.text('Noch keine Fernbedienungen hier'), findsNothing);
      expect(find.text('Fernbedienungen'), findsNothing);
      expect(find.text('Noch keine Räume'), findsOneWidget);
      expect(find.textContaining('Kein IR-Blaster gefunden'), findsOneWidget);
      expect(find.textContaining('Demo'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Start'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Makros'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Finder'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('TV-Killer'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Einstellungen'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Makros'), findsOneWidget);
      expect(find.byTooltip('Import & Export'), findsNothing);
    });
  });

  testWidgets('Raum anlegen über den Dialog', (tester) async {
    await runAppTest(tester, (harness) async {
      await tapVisible(
        tester,
        find.widgetWithText(OutlinedButton, 'Raum anlegen'),
      );
      expect(find.text('Neuer Raum'), findsOneWidget);

      await tester.enterText(dialogTextField(0), 'Wohnzimmer');
      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
      await tester.pumpAndSettle();

      expect(find.text('Wohnzimmer'), findsWidgets);
      final rooms = await harness.database.select(harness.database.rooms).get();
      expect(rooms.single.name, 'Wohnzimmer');
      expect(find.textContaining('Raum „Wohnzimmer“ angelegt'), findsOneWidget);
    });
  });

  testWidgets('Fernbedienung mit NEC-Taste anlegen, testen und senden', (
    tester,
  ) async {
    await runAppTest(tester, (harness) async {
      await tapVisible(
        tester,
        find.widgetWithText(FloatingActionButton, 'Fernbedienung'),
      );
      // Herkunfts-Sheet: erst „Neu erstellen“ wählen.
      await tapVisible(tester, find.text('Neu erstellen'));
      expect(find.text('Neue Fernbedienung'), findsOneWidget);

      await tester.enterText(dialogTextField(0), 'Wohnzimmer-TV');
      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
      await tester.pumpAndSettle();

      expect(find.text('Wohnzimmer-TV'), findsWidgets);
      expect(find.text('Noch keine Tasten'), findsOneWidget);

      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Erste Taste anlegen'),
      );
      // Herkunfts-Sheet: „Eigenes Signal eingeben“ öffnet den Editor.
      await tapVisible(tester, find.text('Eigenes Signal eingeben'));
      expect(find.text('Neue Taste'), findsOneWidget);

      // 0 = Bezeichnung, 1 = Adresse (NEC), 2 = Kommando (NEC).
      await tester.enterText(
        dialogTextField(0),
        'Ein/Aus',
      ); // 1 = Protokoll-Dropdown
      await tester.enterText(dialogTextField(2), '04');
      await tester.enterText(dialogTextField(3), '08');
      await tester.pump();

      await tester.tap(find.widgetWithText(OutlinedButton, 'Signal testen'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Signal gesendet'), findsOneWidget);

      final transmits = harness.irCalls
          .where((c) => c.method == 'transmit')
          .toList();
      expect(transmits, hasLength(1));
      final args = Map<String, dynamic>.from(transmits.single.arguments as Map);
      expect(args['frequencyHz'], 38000);
      expect((args['pattern'] as List).first, 9000);

      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await tester.pumpAndSettle();
      expect(find.text('Ein/Aus'), findsOneWidget);

      // Tippen auf die Taste sendet erneut.
      await tester.tap(find.text('Ein/Aus'));
      await tester.pumpAndSettle();
      expect(harness.irCalls.where((c) => c.method == 'transmit').length, 2);

      final keys = await harness.database.select(harness.database.irKeys).get();
      expect(keys.single.label, 'Ein/Aus');
      expect(keys.single.iconKey, 'power');
    }, hasIrEmitter: true);
  });

  testWidgets('Ungültige Protokolleingabe zeigt eine deutsche Fehlermeldung', (
    tester,
  ) async {
    await runAppTest(tester, (_) async {
      await tapVisible(
        tester,
        find.widgetWithText(FloatingActionButton, 'Fernbedienung'),
      );
      await tapVisible(tester, find.text('Neu erstellen'));
      await tester.enterText(dialogTextField(0), 'TV');
      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
      await tester.pumpAndSettle();

      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Erste Taste anlegen'),
      );
      await tapVisible(tester, find.text('Eigenes Signal eingeben'));
      await tester.enterText(
        dialogTextField(0),
        'Power',
      ); // 1 = Protokoll-Dropdown
      await tester.enterText(dialogTextField(2), 'ZZ');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await tester.pumpAndSettle();

      expect(find.textContaining('kein gültiger HEX-Wert'), findsOneWidget);
      expect(find.text('Neue Taste'), findsOneWidget);
    });
  });

  testWidgets('Makro anlegen und manuellen Schritt hinzufügen', (tester) async {
    await runAppTest(tester, (harness) async {
      await tester.tap(find.byTooltip('Makros'));
      await tester.pumpAndSettle();
      expect(find.text('Noch keine Makros'), findsOneWidget);

      await tapVisible(
        tester,
        find.widgetWithText(FloatingActionButton, 'Neues Makro'),
      );
      await tester.enterText(dialogTextField(0), 'Filmabend');
      await tester.tap(find.widgetWithText(FilledButton, 'Anlegen'));
      await tester.pumpAndSettle();

      expect(find.text('Filmabend'), findsWidgets);
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Schritt hinzufügen'),
      );
      await tester.tap(find.text('Eigenes Signal eingeben'));
      await tester.pumpAndSettle();
      expect(find.text('Eigener Befehl'), findsOneWidget);

      await tester.enterText(
        dialogTextField(0),
        'TV an',
      ); // 1 = Protokoll-Dropdown
      await tester.enterText(dialogTextField(2), '04');
      await tester.enterText(dialogTextField(3), '08');
      await tester.tap(find.widgetWithText(FilledButton, 'Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('TV an'), findsOneWidget);
      expect(find.textContaining('Pause danach: 0,5 s'), findsOneWidget);

      final steps = await harness.database
          .select(harness.database.macroSteps)
          .get();
      expect(steps.single.label, 'TV an');
      expect(steps.single.delayMsAfter, 500);
    });
  });

  testWidgets('Signal-Finder zeigt Marken und Test-Fernbedienung', (
    tester,
  ) async {
    await runAppTest(tester, (_) async {
      await tapTab(tester, 'Finder');
      expect(find.text('Marke suchen'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Marke suchen'),
        'Samsung',
      );
      await tester.pumpAndSettle();
      final brandTile = find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Samsung'),
      );
      expect(brandTile, findsWidgets);
      await tester.tap(brandTile.first);
      await tester.pumpAndSettle();

      expect(find.text('Test-Fernbedienung'), findsOneWidget);
      expect(find.text('Ein/Aus'), findsOneWidget);
      expect(find.text('Stumm'), findsOneWidget);
      expect(find.text('Lauter'), findsOneWidget);
      expect(find.text('Leiser'), findsOneWidget);
      expect(find.text('Sender +'), findsOneWidget);
      expect(find.text('Sender −'), findsOneWidget);
    });
  });

  testWidgets('TV-Killer startet und lässt sich stoppen', (tester) async {
    await runAppTest(tester, (_) async {
      await tapTab(tester, 'TV-Killer');
      expect(find.text('Universal'), findsOneWidget);

      final startButton = find.widgetWithText(
        FilledButton,
        'TV-Killer starten',
      );
      // Persistente Steuerleiste: kein Scrollen zum Start-Button mehr nötig.
      expect(find.byTooltip('Wiederholen'), findsOneWidget);
      expect(find.byTooltip('Hinweis zum Intervall'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.tap(startButton);
      await tester.pump();
      // Morph-Animation der Steuerleiste (Start → laufend) abwarten.
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('TV-Killer läuft'), findsOneWidget);

      final stopButton = find.widgetWithText(FilledButton, 'Stopp');
      expect(stopButton, findsOneWidget);
      await tester.tap(stopButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 80));
      // Nach dem Stopp morpht die Leiste zurück (keine Ergebnis-Karte mehr).
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('TV-Killer starten'), findsOneWidget);
      expect(find.text('TV-Killer läuft'), findsNothing);
      expect(find.textContaining('gestoppt'), findsNothing);
      expect(find.text('Erneut starten'), findsNothing);
      expect(find.text('Universal'), findsOneWidget);
    }, hasIrEmitter: true);
  });

  testWidgets('Über zeigt Datenquellen und IR-Hardware ohne Lizenzhinweise', (
    tester,
  ) async {
    await runAppTest(tester, (_) async {
      // Mit IR-Blaster erscheint kein Hardware-Hinweis.
      expect(find.textContaining('Kein IR-Blaster'), findsNothing);

      await tapTab(tester, 'Einstellungen');

      expect(find.text('Darstellung'), findsOneWidget);
      expect(find.text('Dynamic Colors (Material You)'), findsOneWidget);
      expect(find.textContaining('Demo'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Daten & Backup'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Import & Export'), findsOneWidget);
      expect(find.text('Gerätedatenbank'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Datenquellen'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Über'), findsOneWidget);
      expect(find.text('Version 1.1'), findsOneWidget);
      // Taucht zweimal auf: als Titel der Datenbank-Kachel und als
      // Datenquellen-Zeile im „Über“-Bereich.
      expect(find.textContaining('Flipper-IRDB'), findsWidgets);
      // Update-Kachel (Version · Gerätezahl) und Datenquellen-Zeile
      // zeigen beide die Gerätezahl.
      expect(find.textContaining('2.043 Geräte'), findsWidgets);
      // Datenquellen listet dynamisch nur geladene Datenbanken
      // (hier nur die Flipper-IRDB, keine Zusatzdatenbanken im Test).
      expect(find.textContaining('android-ir-blaster'), findsNothing);
      expect(find.textContaining('22 Protokolle'), findsNothing);
      expect(find.textContaining('tvkill'), findsNothing);
      expect(find.textContaining('16 Marken'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Hardware erneut prüfen'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('IR-Hardware'), findsOneWidget);
      expect(find.text('IR-Blaster vorhanden'), findsOneWidget);
      expect(find.text('IR-Empfänger nicht vorhanden'), findsOneWidget);
      expect(find.text('Sendefrequenzen'), findsOneWidget);
      expect(find.text('30 kHz'), findsOneWidget);
      expect(find.text('33 kHz'), findsOneWidget);
      expect(find.text('36 kHz'), findsOneWidget);
      expect(find.text('38 kHz'), findsOneWidget);
      expect(find.text('40 kHz'), findsOneWidget);
      expect(find.text('56 kHz'), findsOneWidget);

      // Keine technischen oder lizenzrechtlichen Hinweise in der Oberfläche.
      expect(find.textContaining('ConsumerIrManager'), findsNothing);
      expect(find.textContaining('Lizenz'), findsNothing);
      expect(find.textContaining('CC0'), findsNothing);
      expect(find.textContaining('GPL'), findsNothing);
      expect(find.textContaining('inspiriert'), findsNothing);
      expect(find.textContaining('Inspiriert'), findsNothing);
    }, hasIrEmitter: true);
  });
}
