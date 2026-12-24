import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_discovery.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/remote_adapter.dart';
import 'package:ultra_remote/backend/platform/lan_speech.dart';
import 'package:ultra_remote/frontend/providers/lan_providers.dart';
import 'package:ultra_remote/frontend/screens/lan/lan_devices_screen.dart';
import 'package:ultra_remote/frontend/screens/lan/lan_remote_screen.dart';
import 'package:ultra_remote/frontend/theme/app_theme.dart';

import 'app_smoke_test.dart' as smoke;

class _FakeAdapter extends DeviceRemoteAdapter {
  RemoteCapabilities caps = const RemoteCapabilities(
    supportsDpad: true,
    supportsTouchpad: true,
    supportsKeyboard: true,
    supportsVolume: true,
    supportsNowPlaying: true,
    supportsPlayback: true,
  );
  final List<String> inputs = <String>[];

  @override
  RemoteCapabilities get capabilities => caps;

  @override
  Future<void> selectInput(String inputId) async {
    inputs.add(inputId);
  }
  final StreamController<MediaInfo> _media =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connection =
      StreamController<bool>.broadcast();
  final List<RemoteKey> keys = <RemoteKey>[];
  final List<String> texts = <String>[];
  bool connected = true;
  Object? textError;

  @override
  String get deviceId => 'fake1';

  @override
  MediaInfo get currentMedia => MediaInfo.empty;

  @override
  Stream<MediaInfo> get mediaStream => _media.stream;

  @override
  Stream<bool> get connectionStream => _connection.stream;

  @override
  bool get isConnected => connected;

  void emitMedia(MediaInfo media) => _media.add(media);

  @override
  Future<void> connect() async {
    connected = true;
    _connection.add(true);
  }

  @override
  Future<void> disconnect() async {
    connected = false;
    _connection.add(false);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    keys.add(key);
  }

  @override
  Future<void> sendText(String text) async {
    final error = textError;
    if (error != null) throw error;
    texts.add(text);
  }

  @override
  Future<void> dispose() async {
    await _media.close();
    await _connection.close();
  }
}

class _FakeSpeech implements LanSpeechService {
  final String? result;
  final Object? error;

  _FakeSpeech({this.result, this.error});

  @override
  Future<String?> listenOnce() async {
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}

Future<void> _pumpRemote(
  WidgetTester tester,
  _FakeAdapter adapter, {
  LanSpeechService? speech,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: LanRemoteScreen(
          deviceId: 'fake1',
          initialLabel: 'Schlafzimmer',
          adapterOverride: adapter,
          speechOverride: speech ?? _FakeSpeech(result: 'Hallo TV'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Swipe-Modus: Wischen sendet D-Pad, Tippen OK', (
    tester,
  ) async {
    final adapter = _FakeAdapter();
    await _pumpRemote(tester, adapter);
    expect(find.text('Zum Navigieren wischen'), findsOneWidget);
    expect(find.text('Schlafzimmer'), findsOneWidget);

    final pad = find.ancestor(
      of: find.text('Zum Navigieren wischen'),
      matching: find.byType(GestureDetector),
    );
    await tester.drag(pad, const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(adapter.keys, contains(RemoteKey.dpadRight));

    await tester.tap(pad);
    await tester.pumpAndSettle();
    expect(adapter.keys, contains(RemoteKey.select));
  });

  testWidgets('Umschalter im Geräte-Menü wechselt zum D-Pad', (
    tester,
  ) async {
    final adapter = _FakeAdapter();
    await _pumpRemote(tester, adapter);

    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(find.text('Gerät auswählen'), findsOneWidget);
    expect(find.text('Verbindung trennen'), findsOneWidget);
    expect(find.text('Swipe-Steuerung'), findsOneWidget);
    expect(find.text('D-Pad-Steuerung'), findsOneWidget);

    await tester.tap(find.text('D-Pad-Steuerung'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.keyboard_arrow_up), findsOneWidget);

    await tester.tap(find.byIcon(Icons.keyboard_arrow_up));
    await tester.pumpAndSettle();
    expect(adapter.keys, contains(RemoteKey.dpadUp));
  });

  testWidgets('Now-Playing-Leiste nur bei vorhandenen Daten', (
    tester,
  ) async {
    final adapter = _FakeAdapter();
    await _pumpRemote(tester, adapter);
    expect(find.byIcon(Icons.play_circle_outline), findsNothing);

    adapter.emitMedia(
      const MediaInfo(appLabel: 'YouTube', appPackage: 'com.google.tv'),
    );
    await tester.pumpAndSettle();
    expect(find.text('YouTube'), findsOneWidget);
  });

  testWidgets('Mikrofon: erkannter Text wird gesendet', (tester) async {
    final adapter = _FakeAdapter();
    await _pumpRemote(tester, adapter, speech: _FakeSpeech(result: 'Hallo TV'));
    await tester.tap(find.byTooltip('Spracheingabe'));
    await tester.pumpAndSettle();
    expect(adapter.texts, contains('Hallo TV'));
    expect(find.text('Hallo TV'), findsWidgets);
  });

  testWidgets('Mikrofon-Fallback bei fehlender Erkennung', (tester) async {
    final adapter = _FakeAdapter();
    await _pumpRemote(
      tester,
      adapter,
      speech: _FakeSpeech(
        error: const LanRemoteException(
          'Spracherkennung ist auf diesem Gerät nicht verfügbar. '
          'Bitte die Tastatur verwenden.',
        ),
      ),
    );
    await tester.tap(find.byTooltip('Spracheingabe'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Spracherkennung ist auf diesem Gerät nicht verfügbar'),
      findsOneWidget,
    );
    expect(adapter.texts, isEmpty);
  });

  testWidgets('Hinzufügen-Sheet enthält LAN-Fernbedienung', (tester) async {
    await smoke.runAppTest(tester, (_) async {
      await tester.tap(
        find.widgetWithText(FloatingActionButton, 'Fernbedienung'),
      );
      await tester.pumpAndSettle();
      expect(find.text('IR-Fernbedienung · offline'), findsOneWidget);
      // Abschnittsüberschrift und Eintrag heißen gleich.
      expect(find.text('Smart-Fernbedienung'), findsNWidgets(2));
      expect(
        find.text('Gerät im Netzwerk finden, koppeln und steuern'),
        findsOneWidget,
      );
    });
  });

  testWidgets('Smart-Sheet listet Geräte und meldet Auswahl', (
    tester,
  ) async {
    String? openedId;
    final device = LanDevice(
      id: 'mac:aa:bb',
      name: 'Schlafzimmer',
      host: '192.168.1.50',
      port: 6466,
      type: LanDeviceType.androidTv,
      paired: true,
      viaCast: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          lanDiscoveryServiceProvider.overrideWithValue(
            FakeLanDiscoveryService(const <LanDevice>[]),
          ),
          lanDeviceStoreProvider.overrideWithValue(
            InMemoryLanDeviceStore(<LanDevice>[device]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: LanDevicesSheet(onOpenDevice: (id) => openedId = id),
          ),
        ),
      ),
    );
    // Kein pumpAndSettle: Der Such-Spinner animiert dauerhaft.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Smart-Fernbedienung'), findsOneWidget);
    expect(find.text('Im Netzwerk entdeckt'), findsOneWidget);
    expect(find.text('Schlafzimmer'), findsOneWidget);
    expect(find.text('Chromecast · Gekoppelt'), findsOneWidget);

    // Info-Symbol öffnet die Verbindungsdetails mit IP:Port.
    await tester.tap(find.byTooltip('Verbindungsdetails'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Verbindungsdetails'), findsOneWidget);
    expect(find.text('IP:Port: 192.168.1.50:6466'), findsOneWidget);
    expect(find.text('Typ: Chromecast'), findsOneWidget);

    // Popup per Außentap schließen, dann Gerät antippen.
    await tester.tapAt(const Offset(30, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Schlafzimmer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(openedId, 'mac:aa:bb');
  });

  testWidgets('Nur unterstützte Elemente ohne D-Pad (AVR)', (tester) async {
    final adapter = _FakeAdapter()
      ..caps = const RemoteCapabilities(
        supportsVolume: true,
        supportsDiscreteInputs: true,
        discreteInputs: <String>['HDMI1', 'TV'],
      );
    await _pumpRemote(tester, adapter);
    // Kein D-Pad, kein Mikrofon, keine Wiedergabe-Zeile.
    expect(find.byIcon(Icons.keyboard_arrow_up), findsNothing);
    expect(find.byTooltip('Spracheingabe'), findsNothing);
    expect(find.byIcon(Icons.play_arrow), findsNothing);
    // Stattdessen Eingänge zur Auswahl.
    expect(find.text('HDMI1'), findsOneWidget);
    await tester.tap(find.text('HDMI1'));
    await tester.pumpAndSettle();
    expect(adapter.inputs, <String>['HDMI1']);
  });

  testWidgets('Text-Fallback sendet Enter bei IME-Fehler', (tester) async {
    final adapter = _FakeAdapter()
      ..textError = const LanRemoteException(
        'Die Tastatur-Eingabe wurde vom TV abgelehnt.',
      );
    await _pumpRemote(tester, adapter);
    await tester.tap(find.byTooltip('Tastatur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Fußball');
    await tester.tap(find.widgetWithText(FilledButton, 'Senden'));
    await tester.pumpAndSettle();
    expect(adapter.keys, contains(RemoteKey.select));
    expect(
      find.textContaining('Enter wurde stattdessen gesendet'),
      findsOneWidget,
    );
  });
}
