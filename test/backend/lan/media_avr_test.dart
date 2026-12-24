import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/avr_adapters.dart';
import 'package:ultra_remote/backend/lan/http_transport.dart';
import 'package:ultra_remote/backend/lan/jellyfin_adapter.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/plex_adapter.dart';
import 'package:ultra_remote/backend/lan/sonos_adapter.dart';
import 'package:ultra_remote/backend/lan/vlc_adapter.dart';

/// Aufgezeichnete HTTP-Anfrage des [FakeSmartHttpClient].
class RecordedRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;

  const RecordedRequest(this.method, this.uri, this.headers, this.body);
}

/// Fake-[SmartHttpClient]: zeichnet Anfragen auf und antwortet
/// über den übergebenen Handler.
class FakeSmartHttpClient implements SmartHttpClient {
  final SmartHttpResponse Function(RecordedRequest request) handler;
  final List<RecordedRequest> requests = <RecordedRequest>[];

  FakeSmartHttpClient(this.handler);

  List<RecordedRequest> requestsWhere(
    bool Function(RecordedRequest request) test,
  ) {
    return requests.where(test).toList();
  }

  RecordedRequest? lastWhere(bool Function(RecordedRequest request) test) {
    final matches = requestsWhere(test);
    return matches.isEmpty ? null : matches.last;
  }

  @override
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    final request = RecordedRequest('GET', uri, headers, null);
    requests.add(request);
    return handler(request);
  }

  @override
  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    final request = RecordedRequest('POST', uri, headers, body);
    requests.add(request);
    return handler(request);
  }

  @override
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    final request = RecordedRequest('PUT', uri, headers, body);
    requests.add(request);
    return handler(request);
  }

  @override
  Future<void> close() async {}
}

LanDevice _device(
  LanDeviceType type, {
  int port = 0,
  String host = '192.168.1.20',
}) {
  return LanDevice(
    id: 'test-${type.id}',
    name: 'Testgerät',
    host: host,
    port: port,
    type: type,
  );
}

/// Wartet, bis der Loopback-Server eine Zeile mit [needle]
/// empfangen hat (TCP-Zustellung ist asynchron).
Future<void> _expectServerLine(_LineServer server, String needle) async {
  for (var i = 0; i < 100; i++) {
    if (server.lines.any((line) => line.contains(needle))) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail(
    'Server erhielt keine Zeile mit: $needle '
    '(empfangen: ${server.lines})',
  );
}

/// Einfacher zeilenbasierter TCP-Testserver (Yamaha/Onkyo).
/// Trennt Nachrichten an `\r` oder `\n` und antwortet über den
/// Responder (null = keine Antwort, wie bei eISCP-Befehlen).
class _LineServer {
  final String? Function(String line) _responder;
  final List<Socket> _sockets = <Socket>[];
  final List<String> lines = <String>[];
  ServerSocket? _server;

  _LineServer(this._responder);

  int get port => _server!.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((socket) {
      _sockets.add(socket);
      var buffer = '';
      socket.listen(
        (data) {
          buffer += utf8.decode(data);
          while (true) {
            final indexR = buffer.indexOf('\r');
            final indexN = buffer.indexOf('\n');
            int index;
            if (indexR < 0) {
              index = indexN;
            } else if (indexN < 0) {
              index = indexR;
            } else {
              index = indexR < indexN ? indexR : indexN;
            }
            if (index < 0) break;
            final line = buffer.substring(0, index).trim();
            buffer = buffer.substring(index + 1);
            if (line.isEmpty) continue;
            lines.add(line);
            final response = _responder(line);
            if (response != null) socket.write(response);
          }
        },
        onError: (_) {},
        onDone: () => _sockets.remove(socket),
      );
    });
  }

  Future<void> close() async {
    for (final socket in List<Socket>.from(_sockets)) {
      socket.destroy();
    }
    _sockets.clear();
    await _server?.close();
    _server = null;
  }
}

void main() {
  group('Jellyfin-Adapter', () {
    FakeSmartHttpClient makeClient() {
      return FakeSmartHttpClient((request) {
        if (request.method == 'GET' && request.uri.path == '/Sessions') {
          return SmartHttpResponse(
            200,
            jsonEncode(<Map<String, Object?>>[
              <String, Object?>{
                'Id': 's1',
                'DeviceId': 'd1',
                'SupportsRemoteControl': false,
                'VolumeLevel': 40,
                'IsMuted': false,
                'NowPlayingItem': <String, Object?>{'Name': 'Film A'},
                'PlayState': <String, Object?>{'IsPaused': false},
              },
              <String, Object?>{
                'Id': 's2',
                'DeviceId': 'd2',
                'SupportsRemoteControl': true,
                'VolumeLevel': 30,
                'IsMuted': true,
                'NowPlayingItem': <String, Object?>{'Name': 'Film B'},
                'PlayState': <String, Object?>{'IsPaused': true},
              },
            ]),
          );
        }
        return const SmartHttpResponse(200, '{}');
      });
    }

    Future<JellyfinAdapter> connectedAdapter(FakeSmartHttpClient client) async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('test-jellyfin', 'token', 'geheim');
      final adapter = JellyfinAdapter(
        device: _device(LanDeviceType.jellyfin),
        httpClient: client,
        secrets: secrets,
      );
      await adapter.connect();
      return adapter;
    }

    test('connect wählt die fernsteuerbare Sitzung', () async {
      final client = makeClient();
      final adapter = await connectedAdapter(client);
      addTearDown(adapter.dispose);

      expect(adapter.isConnected, isTrue);
      expect(adapter.deviceId, 'test-jellyfin');
      final sessionsRequest = client.lastWhere(
        (r) => r.method == 'GET' && r.uri.path == '/Sessions',
      );
      expect(sessionsRequest?.headers['X-Emby-Token'], 'geheim');

      await expectLater(
        JellyfinAdapter(
          device: _device(LanDeviceType.jellyfin),
          httpClient: makeClient(),
        ).sendKey(RemoteKey.mediaPlayPause),
        throwsA(
          isA<LanRemoteException>().having(
            (e) => e.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );
    });

    test('PlayPause, Lautstärke, Mute, Text und Now Playing', () async {
      final client = makeClient();
      final adapter = await connectedAdapter(client);
      addTearDown(adapter.dispose);

      await adapter.sendKey(RemoteKey.mediaPlayPause);
      var request = client.lastWhere(
        (r) => r.uri.path.contains('/Remote/Control/Playstate'),
      );
      expect(request?.method, 'POST');
      expect(request?.uri.path, '/Sessions/s2/Remote/Control/Playstate');
      expect(request?.headers['X-Emby-Token'], 'geheim');
      expect(request?.body, contains('"Command":"PlayPause"'));

      await adapter.sendKey(RemoteKey.volumeUp);
      request = client.lastWhere(
        (r) => r.uri.path.contains('/Remote/Control/SetVolume'),
      );
      // Sitzung s2 meldet 30 → 35.
      expect(request?.body, contains('"Volume":35'));

      // Sitzung s2 ist stumm (IsMuted true) → Unmute, dann Mute.
      await adapter.sendKey(RemoteKey.mute);
      expect(
        client.lastWhere((r) => r.body?.contains('Unmute') ?? false),
        isNotNull,
      );
      await adapter.sendKey(RemoteKey.mute);
      final muteBodies = client
          .requestsWhere(
            (r) =>
                r.uri.path.contains('/Remote/Control/Playstate') &&
                (r.body?.contains('Mute') ?? false),
          )
          .map((r) => r.body!)
          .toList();
      expect(muteBodies.last, contains('"Command":"Mute"'));

      await adapter.sendText('Hallo Welt');
      request = client.lastWhere(
        (r) => r.uri.path.contains('/Remote/Control/SendString'),
      );
      expect(request?.body, contains('"String":"Hallo Welt"'));

      await adapter.seekRelative(const Duration(seconds: 10));
      request = client.lastWhere((r) => (r.body?.contains('"Seek"') ?? false));
      expect(request?.body, contains('"SeekPositionTicks":100000000'));

      final media = await adapter.refreshNowPlaying();
      expect(media.appLabel, 'Jellyfin');
      expect(media.textFieldLabel, 'Film B');
      expect(adapter.currentMedia.textFieldLabel, 'Film B');
    });

    test('Fähigkeiten', () async {
      final adapter = JellyfinAdapter(
        device: _device(LanDeviceType.jellyfin),
        httpClient: makeClient(),
      );
      final capabilities = adapter.capabilities;
      expect(capabilities.supportsDpad, isTrue);
      expect(capabilities.supportsKeyboard, isTrue);
      expect(capabilities.supportsVolume, isTrue);
      expect(capabilities.supportsNowPlaying, isTrue);
      expect(capabilities.supportsPlayback, isTrue);
      expect(capabilities.supportsPowerOff, isFalse);
      expect(capabilities.supportsAppLaunch, isFalse);
      await adapter.dispose();
    });
  });

  group('Plex-Adapter', () {
    FakeSmartHttpClient makeClient({bool notFound = false}) {
      return FakeSmartHttpClient((request) {
        if (request.uri.path.endsWith('/getState')) {
          if (notFound) return const SmartHttpResponse(404, '');
          return const SmartHttpResponse(
            200,
            '<MediaContainer>'
            '<Video title="Big Buck Bunny" volume="40"/>'
            '</MediaContainer>',
          );
        }
        return const SmartHttpResponse(200, '');
      });
    }

    Future<PlexAdapter> connectedAdapter(FakeSmartHttpClient client) async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('test-plex', 'token', 'plextoken');
      final adapter = PlexAdapter(
        device: _device(LanDeviceType.plex),
        httpClient: client,
        secrets: secrets,
      );
      await adapter.connect();
      return adapter;
    }

    test('D-Pad mit Token, Lautstärke und Titel', () async {
      final client = makeClient();
      final adapter = await connectedAdapter(client);
      addTearDown(adapter.dispose);

      await adapter.sendKey(RemoteKey.dpadUp);
      final moveUp = client.lastWhere((r) => r.uri.path.endsWith('/moveUp'));
      expect(moveUp, isNotNull);
      expect(moveUp?.headers['X-Plex-Token'], 'plextoken');
      expect(moveUp?.uri.queryParameters['X-Plex-Token'], 'plextoken');
      expect(moveUp?.uri.queryParameters['commandID'], isNotNull);

      await adapter.sendKey(RemoteKey.volumeUp);
      final setVolume = client.lastWhere(
        (r) => r.uri.path.endsWith('/setVolume'),
      );
      // getState meldet volume=40 → level=50.
      expect(setVolume?.uri.queryParameters['level'], '50');

      final media = await adapter.refreshNowPlaying();
      expect(media.appLabel, 'Plex');
      expect(media.textFieldLabel, 'Big Buck Bunny');
    });

    test('404 beim Verbinden meldet keinen aktiven Client', () async {
      final adapter = PlexAdapter(
        device: _device(LanDeviceType.plex),
        httpClient: makeClient(notFound: true),
        secrets: InMemoryLanSecretStore(),
      );
      await expectLater(
        adapter.connect(),
        throwsA(
          isA<LanRemoteException>().having(
            (e) => e.message,
            'message',
            contains('Kein aktiver Plex-Client'),
          ),
        ),
      );
      await adapter.dispose();
    });

    test('Fähigkeiten', () async {
      final adapter = PlexAdapter(
        device: _device(LanDeviceType.plex),
        httpClient: makeClient(),
      );
      expect(adapter.capabilities.supportsDpad, isTrue);
      expect(adapter.capabilities.supportsVolume, isTrue);
      expect(adapter.capabilities.supportsKeyboard, isFalse);
      await adapter.dispose();
    });
  });

  group('VLC-Adapter', () {
    const statusXml =
        '<root><state>playing</state><volume>256</volume>'
        '<info name="filename">Film.mp4</info></root>';

    FakeSmartHttpClient makeClient() {
      return FakeSmartHttpClient((request) {
        return const SmartHttpResponse(200, statusXml);
      });
    }

    Future<VlcAdapter> connectedAdapter(FakeSmartHttpClient client) async {
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('test-vlc', 'password', 'passwort');
      final adapter = VlcAdapter(
        device: _device(LanDeviceType.vlc),
        httpClient: client,
        secrets: secrets,
      );
      await adapter.connect();
      return adapter;
    }

    test('Status, Lautstärke, Mute, Seek und Dateiname', () async {
      final client = makeClient();
      final adapter = await connectedAdapter(client);
      addTearDown(adapter.dispose);

      final connectRequest = client.requests.first;
      expect(
        connectRequest.headers['Authorization'],
        basicAuthHeader('', 'passwort'),
      );

      await adapter.sendKey(RemoteKey.volumeUp);
      var request = client.lastWhere(
        (r) => r.uri.queryParameters['command'] == 'volume',
      );
      // 256 (Verbindungsstand) + 32 = 288.
      expect(request?.uri.queryParameters['val'], '288');

      await adapter.sendKey(RemoteKey.mute);
      request = client.lastWhere(
        (r) => r.uri.queryParameters['command'] == 'volume',
      );
      expect(request?.uri.queryParameters['val'], '-1');

      await adapter.seekRelative(const Duration(seconds: 10));
      request = client.lastWhere(
        (r) => r.uri.queryParameters['command'] == 'seek',
      );
      expect(request?.uri.queryParameters['val'], '+10s');
      expect(request?.uri.toString(), contains('command=seek'));

      final media = await adapter.refreshNowPlaying();
      expect(media.appLabel, 'VLC');
      expect(media.textFieldLabel, 'Film.mp4');
    });

    test('Fähigkeiten', () async {
      final adapter = VlcAdapter(
        device: _device(LanDeviceType.vlc),
        httpClient: makeClient(),
      );
      expect(adapter.capabilities.supportsVolume, isTrue);
      expect(adapter.capabilities.supportsPlayback, isTrue);
      expect(adapter.capabilities.supportsDpad, isFalse);
      await adapter.dispose();
    });
  });

  group('Sonos-Adapter', () {
    FakeSmartHttpClient makeClient() {
      return FakeSmartHttpClient((request) {
        final action = request.headers['SOAPAction'] ?? '';
        if (action.contains('#GetTransportInfo')) {
          return const SmartHttpResponse(
            200,
            '<s:Envelope><s:Body><u:GetTransportInfoResponse>'
            '<CurrentTransportState>PAUSED_PLAYBACK</CurrentTransportState>'
            '</u:GetTransportInfoResponse></s:Body></s:Envelope>',
          );
        }
        if (action.contains('#GetVolume')) {
          return const SmartHttpResponse(
            200,
            '<s:Envelope><s:Body><u:GetVolumeResponse>'
            '<CurrentVolume>30</CurrentVolume>'
            '</u:GetVolumeResponse></s:Body></s:Envelope>',
          );
        }
        if (action.contains('#GetMute')) {
          return const SmartHttpResponse(
            200,
            '<s:Envelope><s:Body><u:GetMuteResponse>'
            '<CurrentMute>0</CurrentMute>'
            '</u:GetMuteResponse></s:Body></s:Envelope>',
          );
        }
        if (action.contains('#GetCurrentTrackMetaData')) {
          return const SmartHttpResponse(
            200,
            '<s:Envelope><s:Body><u:GetCurrentTrackMetaDataResponse>'
            '<CurrentTrackMetaData>'
            '<dc:title>Tom &amp; Jerry</dc:title>'
            '</CurrentTrackMetaData>'
            '</u:GetCurrentTrackMetaDataResponse></s:Body></s:Envelope>',
          );
        }
        return const SmartHttpResponse(200, '');
      });
    }

    test('Play bei Pause, Lautstärke und dekodierter Titel', () async {
      final client = makeClient();
      final adapter = SonosAdapter(
        device: _device(LanDeviceType.sonos),
        httpClient: client,
      );
      addTearDown(adapter.dispose);
      await adapter.connect();
      expect(adapter.isConnected, isTrue);

      await adapter.sendKey(RemoteKey.mediaPlayPause);
      final play = client.lastWhere(
        (r) => (r.headers['SOAPAction'] ?? '').contains('#Play"'),
      );
      expect(play, isNotNull);
      expect(play?.body, contains('<Speed>1</Speed>'));

      await adapter.sendKey(RemoteKey.volumeUp);
      final setVolume = client.lastWhere(
        (r) => (r.headers['SOAPAction'] ?? '').contains('#SetVolume'),
      );
      // GetVolume meldet 30 → DesiredVolume 35.
      expect(setVolume?.body, contains('<DesiredVolume>35</DesiredVolume>'));

      final media = await adapter.refreshNowPlaying();
      expect(media.appLabel, 'Sonos');
      expect(media.textFieldLabel, 'Tom & Jerry');
    });

    test('Fähigkeiten', () async {
      final adapter = SonosAdapter(
        device: _device(LanDeviceType.sonos),
        httpClient: makeClient(),
      );
      expect(adapter.capabilities.supportsVolume, isTrue);
      expect(adapter.capabilities.supportsPlayback, isTrue);
      expect(adapter.capabilities.supportsDpad, isFalse);
      await adapter.dispose();
    });
  });

  group('Denon/Marantz-Adapter', () {
    FakeSmartHttpClient makeClient() {
      return FakeSmartHttpClient((request) {
        if (request.uri.query.isEmpty) {
          return const SmartHttpResponse(
            200,
            '<Denon><Power>STANDBY</Power></Denon>',
          );
        }
        return const SmartHttpResponse(200, '');
      });
    }

    test('Power-Umschaltung, Lautstärke, Eingang und Zone', () async {
      final client = makeClient();
      final adapter = DenonMarantzAdapter(
        device: _device(LanDeviceType.denonMarantz),
        httpClient: client,
      );
      addTearDown(adapter.dispose);
      await adapter.connect();

      // Status ist STANDBY → PWON.
      await adapter.sendKey(RemoteKey.power);
      expect(client.lastWhere((r) => r.uri.query == 'PWON'), isNotNull);

      await adapter.sendKey(RemoteKey.volumeUp);
      expect(client.lastWhere((r) => r.uri.query == 'MVUP'), isNotNull);

      await adapter.selectInput('HDMI1');
      expect(client.lastWhere((r) => r.uri.query == 'SIHDMI1'), isNotNull);

      await adapter.setZonePower(2, false);
      expect(client.lastWhere((r) => r.uri.query == 'Z2OFF'), isNotNull);

      expect(adapter.zones, <int>[1, 2, 3]);
      expect(adapter.capabilities.supportsVolume, isTrue);
      expect(adapter.capabilities.supportsDiscreteInputs, isTrue);
      expect(
        adapter.capabilities.discreteInputs,
        containsAll(<String>['HDMI1', 'TV', 'NET', 'BLURAY']),
      );
      expect(adapter.capabilities.supportsWakeOnLan, isTrue);
      expect(adapter.capabilities.supportsDpad, isFalse);
    });
  });

  group('Yamaha-YNCA-Adapter (Loopback)', () {
    test('Power-Standby und Lautstärke über TCP', () async {
      final server = _LineServer((line) {
        if (line.contains('<Power>GetParam</Power>')) {
          return '<YNCA><Main><Power_Control><Power>On</Power>'
              '</Power_Control></Main></YNCA>\r\n';
        }
        if (line.contains('<Lvl>GetParam</Lvl>')) {
          return '<YNCA><Main><Main_Volume><Lvl>Val=-30.0</Lvl>'
              '</Main_Volume></Main></YNCA>\r\n';
        }
        if (line.contains('<Mute>GetParam</Mute>')) {
          return '<YNCA><Main><Mute>Off</Mute></Main></YNCA>\r\n';
        }
        return null;
      });
      await server.start();
      final adapter = YamahaYncaAdapter(
        device: _device(
          LanDeviceType.yamahaYnca,
          host: '127.0.0.1',
          port: server.port,
        ),
        socketConnector: (host, port) => Socket.connect(host, port),
      );
      try {
        await adapter.connect();
        expect(adapter.isConnected, isTrue);

        await adapter.sendKey(RemoteKey.power);
        await _expectServerLine(server, '<Power>Standby</Power>');

        await adapter.sendKey(RemoteKey.volumeUp);
        // GET meldet Val=-30.0 → PUT mit +2.0.
        await _expectServerLine(server, 'Val=-28.0');

        await adapter.selectInput('HDMI1');
        await _expectServerLine(server, '<Input_Sel>HDMI1</Input_Sel>');
        expect(adapter.zones, <int>[1, 2, 3]);
      } finally {
        await adapter.dispose();
        await server.close();
      }
    });
  });

  group('Onkyo-eISCP-Adapter (Loopback)', () {
    test('Power, Lautstärke und Eingang über TCP', () async {
      final server = _LineServer((line) {
        if (line.contains('PWRQSTN')) return '!1PWR01\r\n';
        if (line.contains('AMTQSTN')) return '!1AMT01\r\n';
        return null;
      });
      await server.start();
      final adapter = OnkyoEiscpAdapter(
        device: _device(
          LanDeviceType.onkyoEiscp,
          host: '127.0.0.1',
          port: server.port,
        ),
        socketConnector: (host, port) => Socket.connect(host, port),
      );
      try {
        await adapter.connect();
        expect(adapter.isConnected, isTrue);

        // Query meldet PWR01 (an) → Toggle sendet PWR00.
        await adapter.sendKey(RemoteKey.power);
        await _expectServerLine(server, '!1PWR00');

        await adapter.sendKey(RemoteKey.volumeUp);
        await _expectServerLine(server, '!1MVLUP');

        await adapter.selectInput('HDMI1');
        await _expectServerLine(server, '!1SLI10');

        await adapter.setZonePower(2, true);
        await _expectServerLine(server, '!1ZPWR01');

        expect(adapter.zones, <int>[1, 2]);
      } finally {
        await adapter.dispose();
        await server.close();
      }
    });
  });
}
