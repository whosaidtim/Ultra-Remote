import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_lan_adapter.dart';
import 'package:ultra_remote/backend/lan/avr_adapters.dart';
import 'package:ultra_remote/backend/lan/http_transport.dart';
import 'package:ultra_remote/backend/lan/jellyfin_adapter.dart';
import 'package:ultra_remote/backend/lan/kodi_adapter.dart';
import 'package:ultra_remote/backend/lan/lan_certificate.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_discovery.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/lg_webos_adapter.dart';
import 'package:ultra_remote/backend/lan/plex_adapter.dart';
import 'package:ultra_remote/backend/lan/remote_adapter.dart';
import 'package:ultra_remote/backend/lan/roku_adapter.dart';
import 'package:ultra_remote/backend/lan/samsung_tizen_adapter.dart';
import 'package:ultra_remote/backend/lan/smart_adapter_factory.dart';
import 'package:ultra_remote/backend/lan/sonos_adapter.dart';
import 'package:ultra_remote/backend/lan/vlc_adapter.dart';
import 'package:ultra_remote/backend/lan/wake_on_lan.dart';

class _FakeCertService implements LanCertificateService {
  @override
  Future<LanClientCertificate> generate(String clientName) async =>
      LanClientCertificate(
        certPem: 'CERT',
        keyPem: 'KEY',
        modulus: BigInt.from(42),
        exponent: BigInt.from(65537),
      );
}

class _FakeHttp implements SmartHttpClient {
  final SmartHttpResponse Function(Uri uri) handler;

  _FakeHttp(this.handler);

  @override
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) async => handler(uri);

  @override
  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async => handler(uri);

  @override
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) async => handler(uri);

  @override
  Future<void> close() async {}
}

LanDevice _device(LanDeviceType type) => LanDevice(
  id: 'test-${type.id}',
  name: 'Test',
  host: '192.168.1.20',
  port: 0,
  type: type,
);

DeviceRemoteAdapter _create(LanDeviceType type) {
  return createSmartAdapter(
    _device(type),
    httpClient: _FakeHttp((_) => const SmartHttpResponse(200, '{}')),
    secrets: InMemoryLanSecretStore(),
    certStore: InMemoryLanCertificateStore(),
    certService: _FakeCertService(),
  );
}

void main() {
  test('Factory routet jede Plattform zum richtigen Adapter', () {
    expect(_create(LanDeviceType.androidTv), isA<AndroidTvLanAdapter>());
    expect(_create(LanDeviceType.googleCast), isA<AndroidTvLanAdapter>());
    expect(_create(LanDeviceType.roku), isA<RokuAdapter>());
    expect(_create(LanDeviceType.lgWebOs), isA<LgWebOsAdapter>());
    expect(_create(LanDeviceType.samsungTizen), isA<SamsungTizenAdapter>());
    expect(_create(LanDeviceType.kodi), isA<KodiAdapter>());
    expect(_create(LanDeviceType.jellyfin), isA<JellyfinAdapter>());
    expect(_create(LanDeviceType.plex), isA<PlexAdapter>());
    expect(_create(LanDeviceType.vlc), isA<VlcAdapter>());
    expect(_create(LanDeviceType.sonos), isA<SonosAdapter>());
    expect(_create(LanDeviceType.denonMarantz), isA<DenonMarantzAdapter>());
    expect(_create(LanDeviceType.yamahaYnca), isA<YamahaYncaAdapter>());
    expect(_create(LanDeviceType.onkyoEiscp), isA<OnkyoEiscpAdapter>());
  });

  test('Capabilities je Plattform', () {
    final roku = _create(LanDeviceType.roku);
    expect(roku.capabilities.supportsKeyboard, isTrue);
    expect(roku.capabilities.supportsDpad, isTrue);
    expect(roku.capabilities.supportsNowPlaying, isFalse);

    final sonos = _create(LanDeviceType.sonos);
    expect(sonos.capabilities.supportsDpad, isFalse);
    expect(sonos.capabilities.supportsVolume, isTrue);
    expect(sonos.capabilities.supportsNowPlaying, isTrue);

    final denon = _create(LanDeviceType.denonMarantz) as AvrRemoteAdapter;
    expect(denon.zones, <int>[1, 2, 3]);
    expect(denon.capabilities.supportsDiscreteInputs, isTrue);
    expect(denon.capabilities.supportsWakeOnLan, isTrue);

    final android = _create(LanDeviceType.androidTv);
    expect(android.capabilities.supportsTouchpad, isTrue);
    expect(android.capabilities.supportsAppLaunch, isTrue);
  });

  test('SSDP-Klassifikation', () {
    final roku = lanDeviceFromSsdp(
      location: 'http://192.168.1.30:8060/',
      st: 'roku:ecp',
      server: 'Roku',
      friendlyName: 'Living Room Roku',
    );
    expect(roku, isNotNull);
    expect(roku!.type, LanDeviceType.roku);
    expect(roku.port, 8060);
    expect(roku.name, 'Living Room Roku');

    final unknown = lanDeviceFromSsdp(
      location: 'http://192.168.1.31:80/desc.xml',
      st: 'urn:unknown:device:1',
      server: 'SomethingElse',
    );
    expect(unknown, isNull);
  });

  test('Port-Scan findet Jellyfin per HTTP-Probe', () async {
    final service = PortScanLanDiscoveryService(
      httpClient: _FakeHttp(
        (uri) => uri.host == '192.168.1.20' && uri.port == 8096
            ? const SmartHttpResponse(
                200,
                '{"ProductName":"Jellyfin","ServerName":"MediaBox"}',
              )
            : const SmartHttpResponse(404, ''),
      ),
      hostsProvider: () async => <String>['192.168.1.20'],
    );
    final found = await service.discover().toList();
    expect(found, hasLength(1));
    expect(found.single.type, LanDeviceType.jellyfin);
    expect(found.single.name, 'MediaBox');
  });

  test('Wake-on-LAN-Paket hat 102 Byte mit MAC-Wiederholung', () {
    final packet = buildMagicPacket('AA:BB:CC:DD:EE:FF');
    expect(packet, hasLength(102));
    expect(packet.sublist(0, 6), everyElement(0xff));
    expect(packet.sublist(6, 12), <int>[0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF]);
    expect(packet.sublist(96), packet.sublist(6, 12));
    expect(
      () => buildMagicPacket('keine-mac'),
      throwsA(isA<LanRemoteException>()),
    );
  });
}
