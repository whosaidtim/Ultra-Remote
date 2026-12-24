import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/http_transport.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/panasonic_adapter.dart';
import 'package:ultra_remote/backend/lan/philips_adapter.dart';
import 'package:ultra_remote/backend/lan/sony_bravia_adapter.dart';

/// Aufgezeichneter Fake-Request.
class RecordedRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
  final String? contentType;

  const RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    this.body,
    this.contentType,
  });
}

/// Programmierbarer Handler des Fakes.
typedef FakeHttpHandler = SmartHttpResponse Function(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
);

/// [SmartHttpClient]-Fake: zeichnet Requests auf und antwortet
/// über den (austauschbaren) [handler].
class FakeSmartHttpClient implements SmartHttpClient {
  FakeHttpHandler handler;
  final List<RecordedRequest> requests = <RecordedRequest>[];
  bool closed = false;

  FakeSmartHttpClient(this.handler);

  @override
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    requests.add(
      RecordedRequest(
        method: 'GET',
        uri: uri,
        headers: Map<String, String>.from(headers),
      ),
    );
    return handler('GET', uri, headers, null);
  }

  @override
  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    requests.add(
      RecordedRequest(
        method: 'POST',
        uri: uri,
        headers: Map<String, String>.from(headers),
        body: body,
        contentType: contentType,
      ),
    );
    return handler('POST', uri, headers, body);
  }

  @override
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async {
    requests.add(
      RecordedRequest(
        method: 'PUT',
        uri: uri,
        headers: Map<String, String>.from(headers),
        body: body,
        contentType: contentType,
      ),
    );
    return handler('PUT', uri, headers, body);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

LanDevice _device({
  required String id,
  required String name,
  required String host,
  int port = 0,
  required LanDeviceType type,
}) {
  return LanDevice(id: id, name: name, host: host, port: port, type: type);
}

void main() {
  group('Sony BRAVIA', () {
    test('connect ruft getPowerStatus mit PSK-Kopf auf', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(
          200,
          '{"result":[{"status":"active"}],"id":1}',
        ),
      );
      final secrets = InMemoryLanSecretStore();
      const deviceId = 'sony-1';
      await secrets.saveSecret(deviceId, 'psk', '1234');
      final adapter = SonyBraviaAdapter(
        device: _device(
          id: deviceId,
          name: 'Sony TV',
          host: '192.168.1.60',
          type: LanDeviceType.sonyBravia,
        ),
        httpClient: fake,
        secrets: secrets,
      );

      await adapter.connect();

      expect(adapter.isConnected, isTrue);
      expect(adapter.deviceId, deviceId);
      expect(fake.requests, hasLength(1));
      final request = fake.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.scheme, 'http');
      expect(request.uri.host, '192.168.1.60');
      expect(request.uri.port, 80);
      expect(request.uri.path, '/sony/system');
      expect(request.headers['Content-Type'], 'application/json');
      expect(request.headers['X-Auth-PSK'], '1234');
      final payload = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(payload['method'], 'getPowerStatus');
      expect(payload['params'], isEmpty);

      await adapter.dispose();
      expect(fake.closed, isTrue);
    });

    test('sendKey volumeUp sendet IRCC-SOAP an /sony/IRCC', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) =>
            const SmartHttpResponse(200, '<s:Envelope/>'),
      );
      final adapter = SonyBraviaAdapter(
        device: _device(
          id: 'sony-2',
          name: 'Sony TV',
          host: '192.168.1.60',
          type: LanDeviceType.sonyBravia,
        ),
        httpClient: fake,
      );

      // Ohne Verbindung ehrlich ablehnen.
      await expectLater(
        adapter.sendKey(RemoteKey.volumeUp),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );

      await adapter.connect();
      fake.requests.clear();
      await adapter.sendKey(RemoteKey.volumeUp);

      expect(fake.requests, hasLength(1));
      final request = fake.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/sony/IRCC');
      expect(
        request.headers['SOAPAction'],
        '"urn:schemas-sony-com:service:IRCC:1#X_SendKey"',
      );
      expect(request.headers['Content-Type'], contains('text/xml'));
      expect(request.body, contains('<u:X_SendKey'));
      expect(request.body, contains('<Value>AAAAAQAAAAEAAAASAQ==</Value>'));

      // Unbekannte Taste (search hat keinen IRCC-Code in der Tabelle).
      await expectLater(
        adapter.sendKey(RemoteKey.search),
        throwsA(isA<LanRemoteException>()),
      );

      await adapter.dispose();
    });

    test('selectInput sendet setPlayContent mit extinput-uri', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) =>
            const SmartHttpResponse(200, '{"result":[],"id":1}'),
      );
      final adapter = SonyBraviaAdapter(
        device: _device(
          id: 'sony-3',
          name: 'Sony TV',
          host: '192.168.1.60',
          type: LanDeviceType.sonyBravia,
        ),
        httpClient: fake,
      );
      await adapter.connect();
      fake.requests.clear();

      await adapter.selectInput('HDMI1');

      expect(fake.requests, hasLength(1));
      final request = fake.requests.single;
      expect(request.uri.path, '/sony/avContent');
      final payload = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(payload['method'], 'setPlayContent');
      final params = payload['params'] as List<dynamic>;
      expect((params.single as Map<String, dynamic>)['uri'], 'extinput:hdmi1');

      await adapter.dispose();
    });

    test('401 bei connect meldet abgelehnten Zugriff', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(401, ''),
      );
      final adapter = SonyBraviaAdapter(
        device: _device(
          id: 'sony-4',
          name: 'Sony TV',
          host: '192.168.1.60',
          type: LanDeviceType.sonyBravia,
        ),
        httpClient: fake,
      );

      await expectLater(
        adapter.connect(),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('abgelehnt'),
          ),
        ),
      );
      expect(adapter.isConnected, isFalse);

      await adapter.dispose();
    });

    test('capabilities und ehrliche Fehler der Basis', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) =>
            const SmartHttpResponse(200, '{"result":[],"id":1}'),
      );
      final adapter = SonyBraviaAdapter(
        device: _device(
          id: 'sony-5',
          name: 'Sony TV',
          host: '192.168.1.60',
          type: LanDeviceType.sonyBravia,
        ),
        httpClient: fake,
      );

      final caps = adapter.capabilities;
      expect(caps.supportsDpad, isTrue);
      expect(caps.supportsVolume, isTrue);
      expect(caps.supportsChannels, isTrue);
      expect(caps.supportsPowerOff, isTrue);
      expect(caps.supportsPlayback, isTrue);
      expect(caps.supportsDiscreteInputs, isTrue);
      expect(caps.discreteInputs, <String>['HDMI1', 'HDMI2', 'TV']);
      expect(caps.supportsKeyboard, isFalse);
      expect(caps.supportsAppLaunch, isFalse);
      expect(caps.supportsNowPlaying, isFalse);
      expect(caps.supportsTouchpad, isFalse);
      expect(caps.supportsWakeOnLan, isFalse);

      // sendText ist abstrakt und wird ehrlich abgelehnt.
      await expectLater(
        adapter.sendText('Hallo'),
        throwsA(isA<LanRemoteException>()),
      );

      await adapter.dispose();
    });
  });

  group('Philips JointSpace', () {
    test('connect ruft deviceinfo ab', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) =>
            const SmartHttpResponse(200, '{"name":"Philips TV"}'),
      );
      final adapter = PhilipsAdapter(
        device: _device(
          id: 'philips-1',
          name: 'Philips TV',
          host: '192.168.1.61',
          type: LanDeviceType.philipsJointSpace,
        ),
        httpClient: fake,
      );

      await adapter.connect();

      expect(adapter.isConnected, isTrue);
      final request = fake.requests.single;
      expect(request.method, 'GET');
      expect(request.uri.port, 1925);
      expect(request.uri.path, '/6/system/deviceinfo');
      // Ohne basic_auth-Secret kein Authorization-Kopf.
      expect(request.headers.containsKey('Authorization'), isFalse);

      await adapter.dispose();
      expect(fake.closed, isTrue);
    });

    test('sendKey sendet JointSpace-Tastennamen', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(204, ''),
      );
      final adapter = PhilipsAdapter(
        device: _device(
          id: 'philips-2',
          name: 'Philips TV',
          host: '192.168.1.61',
          type: LanDeviceType.philipsJointSpace,
        ),
        httpClient: fake,
      );
      await adapter.connect();
      fake.requests.clear();

      // JointSpace erwartet PUT /6/input/key.
      await adapter.sendKey(RemoteKey.select);
      expect(fake.requests.single.method, 'PUT');
      expect(fake.requests.single.uri.path, '/6/input/key');
      expect(jsonDecode(fake.requests.single.body!), <String, Object?>{
        'key': 'Ok',
      });
      expect(fake.requests.single.headers['Content-Type'], 'application/json');

      fake.requests.clear();
      await adapter.sendKey(RemoteKey.power);
      expect(fake.requests.single.uri.path, '/6/input/key');
      expect(jsonDecode(fake.requests.single.body!), <String, Object?>{
        'key': 'Standby',
      });

      fake.requests.clear();
      await adapter.sendKey(RemoteKey.volumeDown);
      expect(jsonDecode(fake.requests.single.body!), <String, Object?>{
        'key': 'VolumeDown',
      });

      // space/delete haben keinen JointSpace-Namen.
      await expectLater(
        adapter.sendKey(RemoteKey.space),
        throwsA(isA<LanRemoteException>()),
      );

      await adapter.dispose();
    });

    test('basic_auth-Secret setzt den Authorization-Kopf', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(200, '{}'),
      );
      final secrets = InMemoryLanSecretStore();
      await secrets.saveSecret('philips-3', 'basic_auth', 'user:pass');
      final adapter = PhilipsAdapter(
        device: _device(
          id: 'philips-3',
          name: 'Philips TV',
          host: '192.168.1.61',
          type: LanDeviceType.philipsJointSpace,
        ),
        httpClient: fake,
        secrets: secrets,
      );

      await adapter.connect();
      await adapter.sendKey(RemoteKey.select);

      final expected = basicAuthHeader('user', 'pass');
      expect(fake.requests.first.headers['Authorization'], expected);
      expect(fake.requests.last.headers['Authorization'], expected);

      await adapter.dispose();
    });

    test('selectInput startet app:-Eingänge, sonst ehrlicher Fehler', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(200, '{}'),
      );
      final adapter = PhilipsAdapter(
        device: _device(
          id: 'philips-4',
          name: 'Philips TV',
          host: '192.168.1.61',
          type: LanDeviceType.philipsJointSpace,
        ),
        httpClient: fake,
      );
      await adapter.connect();
      fake.requests.clear();

      await adapter.selectInput('app:xyz');
      expect(fake.requests.single.uri.path, '/6/activities/launch');
      expect(jsonDecode(fake.requests.single.body!), <String, Object?>{
        'app_id': 'xyz',
      });

      await expectLater(
        adapter.selectInput('HDMI1'),
        throwsA(isA<LanRemoteException>()),
      );

      await adapter.dispose();
    });

    test('capabilities', () async {
      final adapter = PhilipsAdapter(
        device: _device(
          id: 'philips-5',
          name: 'Philips TV',
          host: '192.168.1.61',
          type: LanDeviceType.philipsJointSpace,
        ),
        httpClient: FakeSmartHttpClient(
          (method, uri, headers, body) => const SmartHttpResponse(200, '{}'),
        ),
      );

      final caps = adapter.capabilities;
      expect(caps.supportsDpad, isTrue);
      expect(caps.supportsVolume, isTrue);
      expect(caps.supportsChannels, isTrue);
      expect(caps.supportsPowerOff, isTrue);
      expect(caps.supportsPlayback, isTrue);
      expect(caps.supportsKeyboard, isFalse);
      expect(caps.supportsAppLaunch, isFalse);
      expect(caps.supportsNowPlaying, isFalse);
      expect(caps.supportsTouchpad, isFalse);
      expect(caps.supportsWakeOnLan, isFalse);
      expect(caps.supportsDiscreteInputs, isFalse);

      // Nicht verbunden: sendKey/sendText melden „Nicht verbunden“.
      await expectLater(
        adapter.sendKey(RemoteKey.select),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );
      await expectLater(
        adapter.sendText('Hallo'),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );

      await adapter.dispose();
    });
  });

  group('Panasonic VIERA', () {
    test('connect prüft Erreichbarkeit über GET /', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(200, 'ok'),
      );
      final adapter = PanasonicAdapter(
        device: _device(
          id: 'pana-1',
          name: 'Panasonic TV',
          host: '192.168.1.62',
          type: LanDeviceType.panasonicViera,
        ),
        httpClient: fake,
      );

      await adapter.connect();

      expect(adapter.isConnected, isTrue);
      final request = fake.requests.single;
      expect(request.method, 'GET');
      expect(request.uri.port, 1060);
      expect(request.uri.path, '/');

      await adapter.dispose();
      expect(fake.closed, isTrue);
    });

    test('sendKey dpadUp sendet VIERA-SOAP mit NRC_UP-ONOFF', () async {
      final fake = FakeSmartHttpClient(
        (method, uri, headers, body) => const SmartHttpResponse(200, ''),
      );
      final adapter = PanasonicAdapter(
        device: _device(
          id: 'pana-2',
          name: 'Panasonic TV',
          host: '192.168.1.62',
          type: LanDeviceType.panasonicViera,
        ),
        httpClient: fake,
      );

      await expectLater(
        adapter.sendKey(RemoteKey.dpadUp),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );

      await adapter.connect();
      fake.requests.clear();
      await adapter.sendKey(RemoteKey.dpadUp);

      final request = fake.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/upnp/control/mrRenderer/control');
      expect(
        request.headers['SOAPAction'],
        '"urn:panasonic-com:service:p00NetworkControl:1#X_SendKey"',
      );
      expect(request.body, contains('X_SendKey'));
      expect(request.body, contains('NRC_UP-ONOFF'));
      expect(request.body, contains('<X_KeyEvent>NRC_UP-ONOFF</X_KeyEvent>'));

      await adapter.dispose();
    });

    test('capabilities', () async {
      final adapter = PanasonicAdapter(
        device: _device(
          id: 'pana-3',
          name: 'Panasonic TV',
          host: '192.168.1.62',
          type: LanDeviceType.panasonicViera,
        ),
        httpClient: FakeSmartHttpClient(
          (method, uri, headers, body) => const SmartHttpResponse(200, ''),
        ),
      );

      final caps = adapter.capabilities;
      expect(caps.supportsDpad, isTrue);
      expect(caps.supportsVolume, isTrue);
      expect(caps.supportsChannels, isTrue);
      expect(caps.supportsPowerOff, isTrue);
      expect(caps.supportsPlayback, isTrue);
      expect(caps.supportsKeyboard, isFalse);
      expect(caps.supportsAppLaunch, isFalse);
      expect(caps.supportsNowPlaying, isFalse);
      expect(caps.supportsTouchpad, isFalse);
      expect(caps.supportsWakeOnLan, isFalse);
      expect(caps.supportsDiscreteInputs, isFalse);

      await expectLater(
        adapter.sendText('Hallo'),
        throwsA(
          isA<LanRemoteException>().having(
            (error) => error.message,
            'message',
            contains('Nicht verbunden'),
          ),
        ),
      );

      await adapter.dispose();
    });
  });
}
