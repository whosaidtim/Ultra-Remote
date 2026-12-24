import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/http_transport.dart';
import 'package:ultra_remote/backend/lan/kodi_adapter.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/roku_adapter.dart';

/// Aufgezeichneter HTTP-Aufruf des Fake-Clients.
class _RecordedRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
  final String? contentType;

  const _RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
    required this.contentType,
  });
}

/// Fake-[SmartHttpClient]: zeichnet alle Anfragen auf und
/// beantwortet sie über den programmierbaren Handler.
class _FakeSmartHttpClient implements SmartHttpClient {
  final SmartHttpResponse Function(String method, Uri uri, String? body)
  handler;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];

  _FakeSmartHttpClient(this.handler);

  @override
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    requests.add(
      _RecordedRequest(
        method: 'GET',
        uri: uri,
        headers: headers,
        body: null,
        contentType: null,
      ),
    );
    return handler('GET', uri, null);
  }

  @override
  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    requests.add(
      _RecordedRequest(
        method: 'POST',
        uri: uri,
        headers: headers,
        body: body,
        contentType: contentType,
      ),
    );
    return handler('POST', uri, body);
  }

  @override
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    requests.add(
      _RecordedRequest(
        method: 'PUT',
        uri: uri,
        headers: headers,
        body: body,
        contentType: contentType,
      ),
    );
    return handler('PUT', uri, body);
  }

  @override
  Future<void> close() async {}
}

LanDevice _rokuDevice({int port = 8060}) {
  return LanDevice(
    id: 'roku-1',
    name: 'Roku Wohnzimmer',
    host: '192.168.1.20',
    port: port,
    type: LanDeviceType.roku,
  );
}

LanDevice _kodiDevice({int port = 8080}) {
  return LanDevice(
    id: 'kodi-1',
    name: 'Kodi Wohnzimmer',
    host: '192.168.1.30',
    port: port,
    type: LanDeviceType.kodi,
  );
}

/// Kodi-Antwort-Handler: wertet die RPC-Methode aus dem Body aus.
SmartHttpResponse Function(String method, Uri uri, String? body)
_kodiHandler({
  int volume = 40,
  int playerId = 1,
  String title = 'Der große Film',
  bool emptyPlayers = false,
  int status = 200,
}) {
  SmartHttpResponse ok(Object? result) {
    return SmartHttpResponse(
      200,
      jsonEncode(<String, Object?>{
        'jsonrpc': '2.0',
        'id': 1,
        'result': result,
      }),
    );
  }

  return (String method, Uri uri, String? body) {
    if (status != 200) {
      return SmartHttpResponse(status, 'fehler');
    }
    var rpcMethod = '';
    if (body != null && body.isNotEmpty) {
      final decoded = jsonDecode(body);
      if (decoded is Map) {
        rpcMethod = decoded['method']?.toString() ?? '';
      }
    }
    switch (rpcMethod) {
      case 'JSONRPC.Version':
        return ok(<String, Object?>{'major': 20, 'minor': 0});
      case 'Player.GetActivePlayers':
        return ok(
          emptyPlayers
              ? <Object?>[]
              : <Object?>[
                  <String, Object?>{'playerid': playerId, 'type': 'video'},
                ],
        );
      case 'Application.GetProperties':
        return ok(<String, Object?>{'volume': volume, 'muted': false});
      case 'Player.GetItem':
        return ok(<String, Object?>{
          'item': <String, Object?>{'title': title, 'label': title},
        });
      default:
        return ok(<String, Object?>{});
    }
  };
}

String _rpcMethodOf(_RecordedRequest request) {
  final decoded = jsonDecode(request.body!) as Map<String, dynamic>;
  return decoded['method'] as String;
}

Map<String, dynamic> _rpcParamsOf(_RecordedRequest request) {
  final decoded = jsonDecode(request.body!) as Map<String, dynamic>;
  return (decoded['params'] as Map?)?.cast<String, dynamic>() ??
      <String, dynamic>{};
}

Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  group('Roku-Adapter (ECP)', () {
    test('connect, Tasten, Text, App-Start und Fähigkeiten', () async {
      final http = _FakeSmartHttpClient(
        (method, uri, body) => const SmartHttpResponse(200, '<deviceInfo/>'),
      );
      final adapter = RokuAdapter(device: _rokuDevice(), httpClient: http);

      final connectionEvents = <bool>[];
      final subscription = adapter.connectionStream.listen(
        connectionEvents.add,
      );

      await adapter.connect();
      await _pump();
      expect(adapter.isConnected, isTrue);
      expect(connectionEvents, <bool>[true]);
      expect(http.requests, hasLength(1));
      expect(http.requests.single.method, 'GET');
      expect(http.requests.single.uri.path, '/query/device-info');
      expect(http.requests.single.uri.port, 8060);

      await adapter.sendKey(RemoteKey.home);
      expect(http.requests.last.method, 'POST');
      expect(http.requests.last.uri.path, '/keypress/Home');

      await adapter.sendKey(RemoteKey.volumeUp);
      expect(http.requests.last.uri.path, '/keypress/VolumeUp');

      final beforeText = http.requests.length;
      await adapter.sendText('Ab');
      final litRequests = http.requests
          .skip(beforeText)
          .where((r) => r.uri.path.startsWith('/keypress/Lit_'))
          .toList();
      expect(litRequests, hasLength(2));
      expect(litRequests[0].uri.path, '/keypress/Lit_A');
      expect(litRequests[1].uri.path, '/keypress/Lit_b');

      await adapter.launchApp('12');
      expect(http.requests.last.method, 'POST');
      expect(http.requests.last.uri.path, '/launch/12');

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

      await subscription.cancel();
      await adapter.dispose();
    });

    test('Port-Fallback 8060 bei port 0', () async {
      final http = _FakeSmartHttpClient(
        (method, uri, body) => const SmartHttpResponse(200, 'ok'),
      );
      final adapter = RokuAdapter(
        device: _rokuDevice(port: 0),
        httpClient: http,
      );
      await adapter.connect();
      expect(http.requests.single.uri.port, 8060);
      await adapter.dispose();
    });

    test('sendKey ohne connect wirft, unbekannte Taste wirft', () async {
      final http = _FakeSmartHttpClient(
        (method, uri, body) => const SmartHttpResponse(200, 'ok'),
      );
      final adapter = RokuAdapter(device: _rokuDevice(), httpClient: http);

      await expectLater(
        adapter.sendKey(RemoteKey.home),
        throwsA(isA<LanRemoteException>()),
      );
      expect(http.requests, isEmpty);

      await adapter.connect();
      await expectLater(
        adapter.sendKey(RemoteKey.space),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Roku'),
          ),
        ),
      );

      await adapter.dispose();
    });
  });

  group('Kodi-Adapter (JSON-RPC)', () {
    test('connect mit Version und aktiven Playern', () async {
      final http = _FakeSmartHttpClient(_kodiHandler(playerId: 2));
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);

      await adapter.connect();
      expect(adapter.isConnected, isTrue);
      expect(http.requests, hasLength(2));
      expect(http.requests[0].uri.path, '/jsonrpc');
      expect(http.requests[0].uri.port, 8080);
      expect(_rpcMethodOf(http.requests[0]), 'JSONRPC.Version');
      expect(_rpcMethodOf(http.requests[1]), 'Player.GetActivePlayers');

      await adapter.dispose();
    });

    test('Tasten: D-Pad, Lautstärke, Stumm und Wiedergabe', () async {
      final http = _FakeSmartHttpClient(
        _kodiHandler(volume: 40, playerId: 2),
      );
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);
      await adapter.connect();

      await adapter.sendKey(RemoteKey.dpadUp);
      expect(_rpcMethodOf(http.requests.last), 'Input.Up');

      final beforeVolume = http.requests.length;
      await adapter.sendKey(RemoteKey.volumeUp);
      expect(http.requests.length, beforeVolume + 2);
      expect(
        _rpcMethodOf(http.requests[beforeVolume]),
        'Application.GetProperties',
      );
      expect(
        (_rpcParamsOf(http.requests[beforeVolume])['properties'] as List)
            .single,
        'volume',
      );
      expect(_rpcMethodOf(http.requests.last), 'Application.SetVolume');
      expect(_rpcParamsOf(http.requests.last)['volume'], 45);

      await adapter.sendKey(RemoteKey.mute);
      expect(_rpcMethodOf(http.requests.last), 'Application.SetMute');
      expect(_rpcParamsOf(http.requests.last)['mute'], 'toggle');

      await adapter.sendKey(RemoteKey.mediaPlayPause);
      expect(_rpcMethodOf(http.requests.last), 'Player.PlayPause');
      expect(_rpcParamsOf(http.requests.last)['playerid'], 2);

      await adapter.dispose();
    });

    test('Lautstärke wird bei 0 geklemmt', () async {
      final http = _FakeSmartHttpClient(_kodiHandler(volume: 3));
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);
      await adapter.connect();

      await adapter.sendKey(RemoteKey.volumeDown);
      expect(_rpcMethodOf(http.requests.last), 'Application.SetVolume');
      expect(_rpcParamsOf(http.requests.last)['volume'], 0);

      await adapter.dispose();
    });

    test('Text, Spulen und Fähigkeiten', () async {
      final http = _FakeSmartHttpClient(_kodiHandler());
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);
      await adapter.connect();

      await adapter.sendText('Hallo');
      expect(_rpcMethodOf(http.requests.last), 'Input.SendText');
      expect(_rpcParamsOf(http.requests.last)['text'], 'Hallo');
      expect(_rpcParamsOf(http.requests.last)['done'], isTrue);

      await adapter.seekRelative(const Duration(seconds: 10));
      expect(_rpcMethodOf(http.requests.last), 'Player.Seek');
      expect(_rpcParamsOf(http.requests.last)['value'], 'smallforward');

      await adapter.seekRelative(const Duration(seconds: -10));
      expect(_rpcParamsOf(http.requests.last)['value'], 'smallbackward');

      final capabilities = adapter.capabilities;
      expect(capabilities.supportsDpad, isTrue);
      expect(capabilities.supportsKeyboard, isTrue);
      expect(capabilities.supportsVolume, isTrue);
      expect(capabilities.supportsPowerOff, isTrue);
      expect(capabilities.supportsNowPlaying, isTrue);
      expect(capabilities.supportsPlayback, isTrue);
      expect(capabilities.supportsChannels, isFalse);
      expect(capabilities.supportsAppLaunch, isFalse);
      expect(capabilities.supportsTouchpad, isFalse);
      expect(capabilities.supportsWakeOnLan, isFalse);
      expect(capabilities.supportsDiscreteInputs, isFalse);

      await adapter.dispose();
    });

    test('refreshNowPlaying zeigt Titel aus dem aktiven Element', () async {
      final http = _FakeSmartHttpClient(
        _kodiHandler(playerId: 1, title: 'Der große Film'),
      );
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);
      await adapter.connect();

      final mediaEvents = <MediaInfo>[];
      final subscription = adapter.mediaStream.listen(mediaEvents.add);

      final info = await adapter.refreshNowPlaying();
      await _pump();
      expect(info.appLabel, 'Kodi');
      expect(info.textFieldLabel, 'Der große Film');
      expect(info.hasData, isTrue);
      expect(adapter.currentMedia.textFieldLabel, 'Der große Film');
      expect(mediaEvents, hasLength(1));
      expect(mediaEvents.single.textFieldLabel, 'Der große Film');

      await subscription.cancel();
      await adapter.dispose();
    });

    test('refreshNowPlaying ohne aktiven Player ist leer', () async {
      final http = _FakeSmartHttpClient(_kodiHandler(emptyPlayers: true));
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);
      await adapter.connect();

      final info = await adapter.refreshNowPlaying();
      expect(info.hasData, isFalse);
      expect(adapter.currentMedia.hasData, isFalse);

      await adapter.dispose();
    });

    test('Basic-Auth wird aus dem Secret gesendet', () async {
      final http = _FakeSmartHttpClient(_kodiHandler());
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('kodi-1', 'basic_auth', 'kodi:geheim');
      final adapter = KodiAdapter(
        device: _kodiDevice(),
        httpClient: http,
        secrets: secrets,
      );

      await adapter.connect();
      expect(
        http.requests.first.headers['Authorization'],
        basicAuthHeader('kodi', 'geheim'),
      );

      await adapter.dispose();
    });

    test('401-Antwort ergibt deutsche Zugriffsmeldung', () async {
      final http = _FakeSmartHttpClient(_kodiHandler(status: 401));
      final adapter = KodiAdapter(device: _kodiDevice(), httpClient: http);

      await expectLater(
        adapter.connect(),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            allOf(contains('abgelehnt'), contains('erneut')),
          ),
        ),
      );
      expect(adapter.isConnected, isFalse);

      await adapter.dispose();
    });

    test('Port-Fallback 8080 bei port 0', () async {
      final http = _FakeSmartHttpClient(_kodiHandler());
      final adapter = KodiAdapter(
        device: _kodiDevice(port: 0),
        httpClient: http,
      );

      await adapter.connect();
      expect(http.requests.first.uri.port, 8080);

      await adapter.dispose();
    });
  });
}
