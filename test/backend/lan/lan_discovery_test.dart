import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_discovery.dart';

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
