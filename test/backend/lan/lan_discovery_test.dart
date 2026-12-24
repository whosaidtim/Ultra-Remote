import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_discovery.dart';

class _FailingDiscoveryService implements LanDiscoveryService {
  @override
  Stream<LanDevice> discover() => Stream<LanDevice>.error(
    Exception('Quelle defekt'),
  );

  @override
  Future<void> stop() async {}
}

class _FakeLock implements MulticastLock {
  int acquires = 0;
  int releases = 0;

  @override
  Future<void> acquire() async => acquires++;

  @override
  Future<void> release() async => releases++;
}

void main() {
  test('TXT-Parsing mit Steuerzeichen und Leerzeichen im Wert', () {
    final txt = parseMdnsTxt('bt=AA:BB:CC\x00fn=Mein TV\x00md=X90');
    expect(txt['bt'], 'AA:BB:CC');
    expect(txt['fn'], 'Mein TV');
    expect(txt['md'], 'X90');
  });

  test('Gerät aus mDNS-Feldern: Friendly-Name und MAC-ID', () {
    final device = lanDeviceFromMdns(
      instanceName: 'Living Room',
      host: '192.168.1.50',
      port: 6466,
      type: LanDeviceType.androidTv,
      txt: <String, String>{'fn': 'Wohnzimmer', 'bt': 'AA:BB:CC'},
    );
    expect(device.name, 'Wohnzimmer');
    expect(device.id, 'mac:aa:bb:cc');
    expect(device.macAddress, 'AA:BB:CC');
    expect(device.host, '192.168.1.50');
  });

  test('Cast-Fund wird Android-TV-Kandidat auf Port 6466', () {
    final device = deviceToEmit(
      discoveredType: LanDeviceType.googleCast,
      instanceName: 'Schlafzimmer',
      host: '192.168.1.119',
      port: 8009,
      txt: <String, String>{'fn': 'Schlafzimmer', 'md': 'Chromecast'},
    );
    expect(device, isNotNull);
    expect(device!.type, LanDeviceType.androidTv);
    expect(device.viaCast, isTrue);
    expect(device.model, 'Chromecast');
    expect(lanDeviceTypeLabel(device), 'Chromecast');
    expect(device.port, 6466);
    expect(device.name, 'Schlafzimmer');
    // "md" ist das Modell, keine MAC-Adresse.
    expect(device.macAddress, isNull);
    expect(device.id, 'host:192.168.1.119:6466');
  });

  test('SSDP-Klassifikation erkennt Roku und Samsung', () {
    final roku = lanDeviceFromSsdp(
      location: 'http://192.168.1.30:8060/',
      st: 'roku:ecp',
      server: 'Roku',
      friendlyName: 'Living Room Roku',
    );
    expect(roku, isNotNull);
    expect(roku!.type, LanDeviceType.roku);
    expect(roku.port, 8060);

    final samsung = lanDeviceFromSsdp(
      location: 'http://192.168.1.31:8001/description.xml',
      st: 'urn:samsung.com:device:remoteControlReceiver:1',
      server: 'SAMSUNG',
      modelName: 'QN90B',
      manufacturer: 'Samsung Electronics',
    );
    expect(samsung!.type, LanDeviceType.samsungTizen);
    expect(samsung.port, 8002);

    final unknown = lanDeviceFromSsdp(
      location: 'http://192.168.1.32/desc.xml',
      st: 'urn:unknown:device:1',
      server: 'SomethingElse',
    );
    expect(unknown, isNull);
  });

  test('Composite liefert trotz Fehler einer Quelle Geräte', () async {
    final device = LanDevice(
      id: 'host:192.168.1.20:6466',
      name: 'TV',
      host: '192.168.1.20',
      port: 6466,
      type: LanDeviceType.androidTv,
    );
    final composite = CompositeLanDiscoveryService(<LanDiscoveryService>[
      _FailingDiscoveryService(),
      FakeLanDiscoveryService(<LanDevice>[device]),
    ]);
    final completer = Completer<LanDevice>();
    final sub = composite.discover().listen(
      (d) {
        if (d.id == device.id && !completer.isCompleted) {
          completer.complete(d);
        }
      },
      onError: (Object _, StackTrace _) {},
    );
    final first = await completer.future.timeout(const Duration(seconds: 5));
    expect(first.host, '192.168.1.20');
    await sub.cancel();
    await composite.stop();
    // Doppeltes Stoppen bleibt folgenlos.
    await composite.stop();
  });

  test('stop() ist doppel- und nebenläufig sicher', () async {
    final lock = _FakeLock();
    final service = MulticastDnsLanDiscoveryService(lock: lock);
    final subscription = service.discover().listen((_) {});
    // Zweifaches stop() plus Stream-Abbruch parallel (wie beim
    // Verlassen der LAN-Übersicht) darf nicht mit
    // ConcurrentModificationError scheitern.
    await Future.wait(<Future<void>>[
      service.stop(),
      service.stop(),
      subscription.cancel(),
    ]);
    await service.stop();
    expect(lock.releases, greaterThanOrEqualTo(1));
  });

  test('Gerät ohne TXT fällt auf Instanzname und Host-ID zurück', () {
    final device = lanDeviceFromMdns(
      instanceName: 'Studio',
      host: '192.168.1.60',
      port: 6466,
      type: LanDeviceType.androidTv,
      txt: const <String, String>{},
    );
    expect(device.name, 'Studio');
    expect(device.id, 'host:192.168.1.60:6466');
    expect(device.macAddress, isNull);
  });
}
