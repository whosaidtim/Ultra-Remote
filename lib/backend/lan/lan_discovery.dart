import 'dart:async';

import 'package:nsd/nsd.dart' as nsd;

import 'lan_device.dart';

/// Gerätesuche im lokalen Netz per mDNS.
abstract interface class LanDiscoveryService {
  /// Startet die Suche und liefert gefundene Geräte fortlaufend.
  Stream<LanDevice> discover();

  Future<void> stop();
}

/// [LanDiscoveryService] über das `nsd`-Paket (plattformnative
/// mDNS/OS-Discovery). Gesucht werden Android-TV-Remote v2
/// (`_androidtvremote2._tcp`) sowie ergänzend Google Cast
/// (`_googlecast._tcp`, nur als Status-/Hinweisquelle).
class NsdLanDiscoveryService implements LanDiscoveryService {
  final List<nsd.Discovery> _discoveries = <nsd.Discovery>[];

  static const String androidTvServiceType = '_androidtvremote2._tcp';
  static const String googleCastServiceType = '_googlecast._tcp';

  LanDevice _mapService(nsd.Service service, LanDeviceType type) {
    final txt = service.txt ?? const <String, String>{};
    String txtValue(String key) => (txt[key]?.toString().trim() ?? '');
    final hostRaw =
        service.addresses?.firstOrNull?.toString() ?? service.host;
    final host = (hostRaw ?? '').trim();
    final defaultPort = type == LanDeviceType.androidTv ? 6466 : 8009;
    final port = service.port ?? defaultPort;
    final macText = txtValue('bt').isNotEmpty
        ? txtValue('bt')
        : (txtValue('mac').isNotEmpty ? txtValue('mac') : txtValue('md'));
    final mac = macText.isEmpty ? null : macText;
    final friendlyName = txtValue('fn');
    final serviceName = (service.name ?? '').trim();
    final name = friendlyName.isNotEmpty
        ? friendlyName
        : (serviceName.isNotEmpty ? serviceName : host);
    return LanDevice(
      id: LanDevice.stableId(macAddress: mac, host: host, port: port),
      name: name,
      host: host,
      port: port,
      type: type,
      macAddress: mac,
    );
  }

  @override
  Stream<LanDevice> discover() {
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      onCancel: () async {
        await stop();
        await controller.close();
      },
    );
    Future<void> attach(String serviceType, LanDeviceType type) async {
      try {
        final discovery = await nsd.startDiscovery(
          serviceType,
          ipLookupType: nsd.IpLookupType.any,
        );
        _discoveries.add(discovery);
        // Bereits gefundene Dienste sofort melden.
        for (final service in discovery.services) {
          if (!controller.isClosed) controller.add(_mapService(service, type));
        }
        discovery.addListener(() {
          for (final service in discovery.services) {
            if (!controller.isClosed) {
              controller.add(_mapService(service, type));
            }
          }
        });
      } catch (_) {
        // Suche für diesen Typ nicht verfügbar – der andere Typ
        // läuft ggf. weiter; Fehler werden in der UI als
        // „nichts gefunden“ sichtbar.
      }
    }

    unawaited(attach(androidTvServiceType, LanDeviceType.androidTv));
    unawaited(attach(googleCastServiceType, LanDeviceType.googleCast));
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    for (final discovery in _discoveries) {
      try {
        await nsd.stopDiscovery(discovery);
      } catch (_) {
        // Bereits gestoppt – ignorieren.
      }
    }
    _discoveries.clear();
  }
}

/// Feste Geräte-Liste für Tests und Vorschau.
class FakeLanDiscoveryService implements LanDiscoveryService {
  final List<LanDevice> devices;

  FakeLanDiscoveryService(this.devices);

  @override
  Stream<LanDevice> discover() => Stream<LanDevice>.fromIterable(devices);

  @override
  Future<void> stop() async {}
}
