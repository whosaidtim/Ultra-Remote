import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/http_transport.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/lg_webos_adapter.dart';
import 'package:ultra_remote/backend/lan/samsung_tizen_adapter.dart';

/// Fake-WebSocket: aufgezeichnete Client-Nachrichten und vom
/// „Server“ (TV) zugestellte Nachrichten.
class FakeWebSocket implements LanWebSocket {
  final StreamController<dynamic> controller = StreamController<dynamic>();
  final List<String> sent = <String>[];
  bool closed = false;

  @override
  Stream<dynamic> get stream => controller.stream;

  @override
  void add(String data) {
    sent.add(data);
  }

  @override
  Future<void> close() async {
    closed = true;
    if (!controller.isClosed) await controller.close();
  }

  /// Nachricht so zustellen, wie sie der TV senden würde.
  void serverSend(String json) {
    if (!controller.isClosed) controller.add(json);
  }

  void serverSendJson(Map<String, Object?> value) {
    serverSend(jsonEncode(value));
  }

  /// Verbindung serverseitig schließen (ohne Client-Close).
  Future<void> serverClose() async {
    if (!controller.isClosed) await controller.close();
  }
}

/// Connector-Factory: merkt sich URIs/Flags und liefert Fakes.
class FakeConnectorFactory {
  final List<FakeWebSocket> sockets = <FakeWebSocket>[];
  final List<Uri> uris = <Uri>[];
  final List<bool> acceptBadCertificates = <bool>[];
  final List<Map<String, String>?> headers = <Map<String, String>?>[];

  Future<LanWebSocket> call(
    Uri uri, {
    Map<String, String>? headers,
    bool acceptBadCertificate = false,
  }) async {
    uris.add(uri);
    acceptBadCertificates.add(acceptBadCertificate);
    this.headers.add(headers);
    final socket = FakeWebSocket();
    sockets.add(socket);
    return socket;
  }

  LanWebSocketConnector get connector => call;
}

Future<void> _pump() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 500; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  fail('Die erwartete Bedingung wurde nicht erreicht.');
}

Map<String, dynamic> _decodeSent(String raw) =>
    jsonDecode(raw) as Map<String, dynamic>;

Map<String, dynamic> _lastSent(FakeWebSocket socket) =>
    _decodeSent(socket.sent.last);

Matcher _throwsLan(String substring) => throwsA(
  isA<LanRemoteException>().having(
    (error) => error.message,
    'message',
    contains(substring),
  ),
);

LanDevice _lgDevice({int port = 3000}) => LanDevice(
  id: 'lg-tv-1',
  name: 'LG Wohnzimmer',
  host: '192.168.1.20',
  port: port,
  type: LanDeviceType.lgWebOs,
);

LanDevice _samsungDevice({int port = 8001}) => LanDevice(
  id: 'samsung-tv-1',
  name: 'Samsung Wohnzimmer',
  host: '192.168.1.30',
  port: port,
  type: LanDeviceType.samsungTizen,
);

void main() {
  group('LG webOS', () {
    test('ohne gespeicherten Key: Register speichert client-key, '
        'Status/Mute/Tasten/Text/AppLaunch funktionieren', () async {
      final secrets = InMemoryLanSecretStore();
      final factory = FakeConnectorFactory();
      final adapter = LgWebOsAdapter(
        device: _lgDevice(),
        connector: factory.connector,
        secrets: secrets,
      );

      final connectFuture = adapter.connect();
      await _until(
        () =>
            factory.sockets.isNotEmpty &&
            factory.sockets.single.sent.isNotEmpty,
      );
      final socket = factory.sockets.single;
      expect(factory.uris.single.toString(), 'ws://192.168.1.20:3000');
      expect(factory.acceptBadCertificates.single, isFalse);

      final register = _decodeSent(socket.sent.first);
      expect(register['type'], 'register');
      expect(register['id'], 'register');
      final registerPayload = register['payload'] as Map<String, dynamic>;
      expect(registerPayload['forcePairing'], isFalse);
      expect(registerPayload['pairingType'], 'PROMPT');
      expect(registerPayload.containsKey('client-key'), isFalse);

      socket.serverSendJson(<String, Object?>{
        'type': 'response',
        'id': 'register',
        'payload': <String, Object?>{'client-key': 'lg-key-123'},
      });
      await connectFuture;

      expect(adapter.isConnected, isTrue);
      expect(await secrets.loadSecret('lg-tv-1', 'client_key'), 'lg-key-123');

      // Nach der Kopplung wird der Mute-Stand abgefragt.
      final statusRequest = socket.sent
          .map(_decodeSent)
          .firstWhere((entry) => entry['id'] == 'getStatus');
      expect(statusRequest['type'], 'request');
      expect(statusRequest['uri'], 'ssap://audio/getStatus');

      socket.serverSendJson(<String, Object?>{
        'type': 'response',
        'id': 'getStatus',
        'payload': <String, Object?>{'mute': false},
      });
      await _pump();

      await adapter.sendKey(RemoteKey.mute);
      var sent = _lastSent(socket);
      expect(sent['uri'], 'ssap://audio/setMute');
      expect((sent['payload'] as Map<String, dynamic>)['mute'], isTrue);

      // Zweites Mute schaltet zurück.
      await adapter.sendKey(RemoteKey.mute);
      sent = _lastSent(socket);
      expect((sent['payload'] as Map<String, dynamic>)['mute'], isFalse);

      await adapter.sendKey(RemoteKey.dpadUp);
      sent = _lastSent(socket);
      expect(sent['type'], 'request');
      expect(sent['uri'], 'ssap://input/key');
      expect((sent['payload'] as Map<String, dynamic>)['key'], 'UP');

      await adapter.sendKey(RemoteKey.volumeUp);
      sent = _lastSent(socket);
      expect(sent['uri'], 'ssap://audio/volumeUp');

      await adapter.sendKey(RemoteKey.volumeDown);
      expect(_lastSent(socket)['uri'], 'ssap://audio/volumeDown');

      await adapter.sendKey(RemoteKey.power);
      expect(_lastSent(socket)['uri'], 'ssap://system/turnOff');

      await adapter.sendKey(RemoteKey.channelUp);
      expect(_lastSent(socket)['uri'], 'ssap://tv/channelUp');

      await adapter.sendKey(RemoteKey.mediaPlayPause);
      sent = _lastSent(socket);
      expect(sent['uri'], 'ssap://input/key');
      expect((sent['payload'] as Map<String, dynamic>)['key'], 'PLAY');

      await adapter.sendText('Hallo TV');
      sent = _lastSent(socket);
      expect(sent['uri'], 'ssap://com.webos.input/keyboard/insertText');
      expect((sent['id'] as String), startsWith('text'));
      expect((sent['payload'] as Map<String, dynamic>)['text'], 'Hallo TV');

      await adapter.launchApp('netflix');
      sent = _lastSent(socket);
      expect(sent['uri'], 'ssap://system.launcher/launch');
      expect((sent['payload'] as Map<String, dynamic>)['id'], 'netflix');

      final capabilities = adapter.capabilities;
      expect(capabilities.supportsDpad, isTrue);
      expect(capabilities.supportsKeyboard, isTrue);
      expect(capabilities.supportsVolume, isTrue);
      expect(capabilities.supportsChannels, isTrue);
      expect(capabilities.supportsPowerOff, isTrue);
      expect(capabilities.supportsAppLaunch, isTrue);
      expect(capabilities.supportsPlayback, isTrue);
      expect(capabilities.supportsNowPlaying, isFalse);
      expect(capabilities.supportsTouchpad, isFalse);
      expect(capabilities.supportsWakeOnLan, isFalse);
      expect(capabilities.supportsDiscreteInputs, isFalse);
      expect(capabilities.discreteInputs, isEmpty);

      await expectLater(
        adapter.sendKey(RemoteKey.mediaNext),
        _throwsLan('nicht unterstützt'),
      );

      await adapter.dispose();
    });

    test('mit gespeichertem Key über wss (Port 3001) verbinden', () async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('lg-tv-1', 'client_key', 'bestehender-key');
      final factory = FakeConnectorFactory();
      final adapter = LgWebOsAdapter(
        device: _lgDevice(port: 3001),
        connector: factory.connector,
        secrets: secrets,
      );

      final connectFuture = adapter.connect();
      await _until(
        () =>
            factory.sockets.isNotEmpty &&
            factory.sockets.single.sent.isNotEmpty,
      );
      expect(factory.uris.single.toString(), 'wss://192.168.1.20:3001');
      expect(factory.acceptBadCertificates.single, isTrue);

      final register = _decodeSent(factory.sockets.single.sent.first);
      final payload = register['payload'] as Map<String, dynamic>;
      expect(payload['client-key'], 'bestehender-key');

      // Antwort ganz ohne neuen Schlüssel genügt mit gespeichertem Key.
      factory.sockets.single.serverSendJson(<String, Object?>{
        'type': 'response',
        'id': 'register',
        'payload': <String, Object?>{},
      });
      await connectFuture;
      expect(adapter.isConnected, isTrue);

      await adapter.dispose();
    });

    test('sendKey/sendText vor connect werfen „Nicht verbunden“', () async {
      final adapter = LgWebOsAdapter(
        device: _lgDevice(),
        connector: FakeConnectorFactory().connector,
        secrets: InMemoryLanSecretStore(),
      );

      await expectLater(
        adapter.sendKey(RemoteKey.dpadUp),
        _throwsLan('Nicht verbunden'),
      );
      await expectLater(
        adapter.sendText('Hallo'),
        _throwsLan('Nicht verbunden'),
      );

      await adapter.dispose();
    });

    test('Register-Fehler des TVs meldet deutsche Kopplungs-Meldung', () async {
      final factory = FakeConnectorFactory();
      final adapter = LgWebOsAdapter(
        device: _lgDevice(),
        connector: factory.connector,
        secrets: InMemoryLanSecretStore(),
      );

      final connectFuture = adapter.connect();
      final expectation = expectLater(
        connectFuture,
        _throwsLan('erneut koppeln'),
      );
      await _until(
        () =>
            factory.sockets.isNotEmpty &&
            factory.sockets.single.sent.isNotEmpty,
      );
      factory.sockets.single.serverSendJson(<String, Object?>{
        'type': 'error',
        'id': 'register',
        'payload': <String, Object?>{'errorCode': 999},
      });

      await expectation;
      expect(adapter.isConnected, isFalse);

      await adapter.dispose();
    });

    test('Timeout ohne Register-Antwort meldet Kopplungs-Hinweis', () async {
      final factory = FakeConnectorFactory();
      final adapter = LgWebOsAdapter(
        device: _lgDevice(),
        connector: factory.connector,
        secrets: InMemoryLanSecretStore(),
        connectTimeout: const Duration(milliseconds: 200),
      );

      final connectFuture = adapter.connect();
      final expectation = expectLater(
        connectFuture,
        _throwsLan('Kopplung bestätigen'),
      );
      await _until(() => factory.sockets.isNotEmpty);
      await expectation;
      expect(adapter.isConnected, isFalse);
      expect(factory.sockets.single.closed, isTrue);

      await adapter.dispose();
    });
  });

  group('Samsung Tizen', () {
    test('ohne Token: Token abholen, speichern, mit ?token= erneut '
        'verbinden, dann Tasten/Text/AppLaunch', () async {
      final secrets = InMemoryLanSecretStore();
      final factory = FakeConnectorFactory();
      final adapter = SamsungTizenAdapter(
        device: _samsungDevice(),
        connector: factory.connector,
        secrets: secrets,
      );

      final connectFuture = adapter.connect();
      await _until(() => factory.sockets.isNotEmpty);
      expect(
        factory.uris.single.toString(),
        contains(
          'ws://192.168.1.30:8001/api/v2/channels/samsung.remote.control',
        ),
      );
      expect(factory.uris.single.toString(), isNot(contains('?token=')));
      expect(factory.acceptBadCertificates.single, isFalse);

      factory.sockets[0].serverSendJson(<String, Object?>{
        'event': 'ms.channel.connect',
        'data': <String, Object?>{'token': 'tok-abc'},
      });

      await _until(() => factory.sockets.length >= 2);
      expect(factory.sockets[0].closed, isTrue);
      expect(factory.uris[1].toString(), contains('?token=tok-abc'));
      expect(
        factory.uris[1].toString(),
        contains('/api/v2/channels/samsung.remote.control?token='),
      );
      expect(await secrets.loadSecret('samsung-tv-1', 'token'), 'tok-abc');

      factory.sockets[1].serverSendJson(<String, Object?>{
        'event': 'ms.channel.connect',
        'data': <String, Object?>{},
      });
      await connectFuture;
      expect(adapter.isConnected, isTrue);
      expect(factory.sockets.length, 2);

      await adapter.sendKey(RemoteKey.home);
      var sent = _lastSent(factory.sockets[1]);
      expect(sent['method'], 'ms.remote.control');
      var params = sent['params'] as Map<String, dynamic>;
      expect(params['Cmd'], 'Click');
      expect(params['DataOfCmd'], 'KEY_HOME');
      expect(params['Option'], 'false');
      expect(params['TypeOfRemote'], 'SendRemoteKey');

      await adapter.sendKey(RemoteKey.mediaNext);
      params = _lastSent(factory.sockets[1])['params'] as Map<String, dynamic>;
      expect(params['DataOfCmd'], 'KEY_FORWARD');

      await adapter.sendKey(RemoteKey.mediaPrev);
      params = _lastSent(factory.sockets[1])['params'] as Map<String, dynamic>;
      expect(params['DataOfCmd'], 'KEY_REWIND');

      await adapter.sendText('Hallo TV');
      sent = _lastSent(factory.sockets[1]);
      expect(sent['method'], 'ms.channel.sendtext');
      expect((sent['params'] as Map<String, dynamic>)['text'], 'Hallo TV');

      await adapter.launchApp('111299001912');
      sent = _lastSent(factory.sockets[1]);
      expect(sent['method'], 'ms.channel.emit');
      params = sent['params'] as Map<String, dynamic>;
      expect(params['event'], 'ed.apps.launch');
      expect(params['to'], 'host');
      final data = params['data'] as Map<String, dynamic>;
      expect(data['appId'], '111299001912');
      expect(data['appType'], 2);

      final capabilities = adapter.capabilities;
      expect(capabilities.supportsDpad, isTrue);
      expect(capabilities.supportsKeyboard, isTrue);
      expect(capabilities.supportsVolume, isTrue);
      expect(capabilities.supportsChannels, isTrue);
      expect(capabilities.supportsPowerOff, isTrue);
      expect(capabilities.supportsAppLaunch, isTrue);
      expect(capabilities.supportsPlayback, isTrue);
      expect(capabilities.supportsNowPlaying, isFalse);
      expect(capabilities.supportsTouchpad, isFalse);
      expect(capabilities.supportsWakeOnLan, isFalse);
      expect(capabilities.supportsDiscreteInputs, isFalse);

      await adapter.dispose();
    });

    test('mit vorhandenem Token nur ein Connect (wss, Port 8002)', () async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('samsung-tv-1', 'token', 'bestehendes-token');
      final factory = FakeConnectorFactory();
      final adapter = SamsungTizenAdapter(
        device: _samsungDevice(port: 8002),
        connector: factory.connector,
        secrets: secrets,
      );

      final connectFuture = adapter.connect();
      await _until(() => factory.sockets.isNotEmpty);
      expect(factory.uris.single.scheme, 'wss');
      expect(
        factory.uris.single.toString(),
        contains('?token=bestehendes-token'),
      );
      expect(factory.acceptBadCertificates.single, isTrue);

      factory.sockets.single.serverSendJson(<String, Object?>{
        'event': 'ms.channel.connect',
        'data': <String, Object?>{},
      });
      await connectFuture;

      expect(adapter.isConnected, isTrue);
      expect(factory.sockets.length, 1);

      await adapter.dispose();
    });

    test('sendKey vor connect wirft „Nicht verbunden“', () async {
      final adapter = SamsungTizenAdapter(
        device: _samsungDevice(),
        connector: FakeConnectorFactory().connector,
        secrets: InMemoryLanSecretStore(),
      );

      await expectLater(
        adapter.sendKey(RemoteKey.home),
        _throwsLan('Nicht verbunden'),
      );

      await adapter.dispose();
    });

    test('mit Token und ohne Connect-Ereignis: „erneut koppeln“', () async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('samsung-tv-1', 'token', 'abgelaufen');
      final factory = FakeConnectorFactory();
      final adapter = SamsungTizenAdapter(
        device: _samsungDevice(),
        connector: factory.connector,
        secrets: secrets,
      );

      final connectFuture = adapter.connect();
      final expectation = expectLater(
        connectFuture,
        _throwsLan('erneut koppeln'),
      );
      await _until(() => factory.sockets.isNotEmpty);
      // TV trennt, ohne ein Connect-Ereignis zu senden.
      await factory.sockets.single.serverClose();

      await expectation;
      expect(adapter.isConnected, isFalse);

      await adapter.dispose();
    });

    test(
      'mit Token und Timeout: „Token abgelaufen … erneut koppeln“',
      () async {
        final secrets = InMemoryLanSecretStore();
        await secrets.saveSecret('samsung-tv-1', 'token', 'abgelaufen');
        final factory = FakeConnectorFactory();
        final adapter = SamsungTizenAdapter(
          device: _samsungDevice(),
          connector: factory.connector,
          secrets: secrets,
          connectTimeout: const Duration(milliseconds: 200),
        );

        final connectFuture = adapter.connect();
        final expectation = expectLater(
          connectFuture,
          throwsA(
            isA<LanRemoteException>().having(
              (error) => error.message,
              'message',
              allOf(<Matcher>[
                contains('Token abgelaufen'),
                contains('erneut koppeln'),
              ]),
            ),
          ),
        );
        await _until(() => factory.sockets.isNotEmpty);
        await expectation;
        expect(adapter.isConnected, isFalse);

        await adapter.dispose();
      },
    );
  });
}
