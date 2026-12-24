import 'dart:async';

import 'package:flutter/services.dart';
import 'package:multicast_dns/multicast_dns.dart' as mdns;

import 'lan_device.dart';

/// Gerätesuche im lokalen Netz per mDNS.
abstract interface class LanDiscoveryService {
  /// Startet die Suche und liefert gefundene Geräte fortlaufend.
  Stream<LanDevice> discover();

  Future<void> stop();
}

/// Hält die WLAN-Multicast-Sperre (Android) während der Suche,
/// damit mDNS-Antworten nicht vom System verworfen werden.
abstract interface class MulticastLock {
  Future<void> acquire();
  Future<void> release();
}

/// [MulticastLock] über den nativen Kanal der MainActivity;
/// ohne Android-Plattform (Tests/Desktop) stillschweigend leer.
class MethodChannelMulticastLock implements MulticastLock {
  static const MethodChannel _channel = MethodChannel(
    'de.whosaidtim.ultraremote/multicast',
  );

  @override
  Future<void> acquire() async {
    try {
      await _channel.invokeMethod<void>('acquire');
    } on PlatformException {
      // Sperre nicht verfügbar – Suche läuft bestmöglich weiter.
    } on MissingPluginException {
      // Keine native Plattform (Tests) – nichts zu tun.
    }
  }

  @override
  Future<void> release() async {
    try {
      await _channel.invokeMethod<void>('release');
    } on PlatformException {
      // Bereits freigegeben – ignorieren.
    } on MissingPluginException {
      // Keine native Plattform (Tests) – nichts zu tun.
    }
  }
}

/// Parst TXT-Einträge (`key=value`) in eine Map mit
/// Kleinbuchstaben-Schlüsseln. Einträge sind durch Steuerzeichen
/// getrennt (Werte dürfen Leerzeichen enthalten, z. B. `fn=`).
Map<String, String> parseMdnsTxt(String text) {
  final result = <String, String>{};
  final entries = text
      .split(RegExp(r'[\x00-\x08\r\n\x0b-\x1f]+'))
      .map((entry) => entry.trim())
      .where((entry) => entry.isNotEmpty);
  for (final entry in entries) {
    final equals = entry.indexOf('=');
    if (equals <= 0) continue;
    final key = entry.substring(0, equals).trim().toLowerCase();
    final value = entry.substring(equals + 1).trim();
    if (key.isNotEmpty) result[key] = value;
  }
  if (result.isEmpty) {
    // Fallback: alles in einem String ohne Trennzeichen.
    for (final match in RegExp(
      r'([A-Za-z0-9_-]+)=([^\x00-\x1f\s]+)',
    ).allMatches(text)) {
      result[match.group(1)!.toLowerCase()] = match.group(2)!;
    }
  }
  return result;
}

/// Baut ein [LanDevice] aus den mDNS-Feldern eines Dienstes
/// (reine Zuordnung, per Test abgesichert).
LanDevice lanDeviceFromMdns({
  required String instanceName,
  required String host,
  required int port,
  required LanDeviceType type,
  required Map<String, String> txt,
  bool viaCast = false,
}) {
  String txtValue(String key) => (txt[key.toLowerCase()] ?? '').trim();
  // MAC nur aus bt/mac – das Cast-TXT-Feld "md" ist das Modell.
  final macText = txtValue('bt').isNotEmpty ? txtValue('bt') : txtValue('mac');
  final friendlyName = txtValue('fn');
  final trimmedInstance = instanceName.trim();
  final name = friendlyName.isNotEmpty
      ? friendlyName
      : (trimmedInstance.isNotEmpty ? trimmedInstance : host);
  return LanDevice(
    id: LanDevice.stableId(
      macAddress: macText.isEmpty ? null : macText,
      host: host,
      port: port,
    ),
    name: name,
    host: host,
    port: port,
    type: type,
    macAddress: macText.isEmpty ? null : macText,
    viaCast: viaCast,
    model: txtValue('md').isEmpty ? null : txtValue('md'),
  );
}

/// Wandelt einen Fund in ein anzuzeigendes Gerät um: Gefundene
/// Cast-Geräte werden als Android-TV-Kandidaten behandelt
/// (Remote-Port 6466), weil moderne Chromecasts/Google TVs den
/// Fernbedienungsdienst auf demselben Host anbieten. Gibt `null`
/// zurück, wenn kein Host bekannt ist.
LanDevice? deviceToEmit({
  required LanDeviceType discoveredType,
  required String instanceName,
  required String host,
  required int port,
  required Map<String, String> txt,
}) {
  if (host.trim().isEmpty) return null;
  if (discoveredType == LanDeviceType.googleCast) {
    return lanDeviceFromMdns(
      instanceName: instanceName,
      host: host,
      port: 6466,
      type: LanDeviceType.androidTv,
      txt: txt,
      viaCast: true,
    );
  }
  return lanDeviceFromMdns(
    instanceName: instanceName,
    host: host,
    port: port,
    type: discoveredType,
    txt: txt,
  );
}

class _Candidate {
  String instanceName;
  String? hostIp;
  int? port;
  Map<String, String> txt = <String, String>{};

  _Candidate(this.instanceName);
}

/// [LanDiscoveryService] über das reine Dart-Paket `multicast_dns`
/// (Flutter-Team, keine native Plugin-Abhängigkeit). Gesucht
/// werden Android-TV-Remote v2 (`_androidtvremote2._tcp`) sowie
/// ergänzend Google Cast (`_googlecast._tcp`) als Kandidaten
/// für denselben Fernbedienungsdienst.
class MulticastDnsLanDiscoveryService implements LanDiscoveryService {
  final MulticastLock _lock;

  MulticastDnsLanDiscoveryService({MulticastLock? lock})
    : _lock = lock ?? MethodChannelMulticastLock();

  static const String androidTvServiceType = '_androidtvremote2._tcp.local';
  static const String googleCastServiceType = '_googlecast._tcp.local';

  mdns.MDnsClient? _client;
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];
  final Map<String, _Candidate> _candidates = <String,_Candidate>{};
  final Set<String> _listeningInstances = <String>{};
  final Set<String> _emittedHosts = <String>{};
  bool _running = false;

  @override
  Stream<LanDevice> discover() {
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      onCancel: () async {
        await stop();
        await controller.close();
      },
    );
    unawaited(_start(controller));
    return controller.stream;
  }

  Future<void> _start(StreamController<LanDevice> controller) async {
    try {
      await _lock.acquire();
      final client = mdns.MDnsClient();
      await client.start();
      _client = client;
      _running = true;
      _listenPtr(client, androidTvServiceType, LanDeviceType.androidTv, controller);
      _listenPtr(client, googleCastServiceType, LanDeviceType.googleCast, controller);
    } catch (_) {
      // Suche nicht möglich (z. B. kein Netz) – die UI zeigt dann
      // „nichts gefunden“ statt einer Fehlerschleife.
    }
  }

  void _listenPtr(
    mdns.MDnsClient client,
    String serviceType,
    LanDeviceType type,
    StreamController<LanDevice> controller,
  ) {
    _subscriptions.add(
      client
          .lookup<mdns.PtrResourceRecord>(
            mdns.ResourceRecordQuery.serverPointer(serviceType),
          )
          .listen(
            (ptr) => _onPtr(client, ptr.domainName, type, controller),
            onError: (_) {},
          ),
    );
  }

  String _displayName(String instance) {
    final dot = instance.indexOf('._');
    return dot > 0 ? instance.substring(0, dot) : instance;
  }

  void _onPtr(
    mdns.MDnsClient client,
    String instance,
    LanDeviceType type,
    StreamController<LanDevice> controller,
  ) {
    if (!_running) return;
    final key = '${type.id}:$instance';
    if (!_listeningInstances.add(key)) return;
    final candidate = _candidates.putIfAbsent(
      key,
      () => _Candidate(_displayName(instance)),
    );
    _subscriptions.add(
      client
          .lookup<mdns.SrvResourceRecord>(
            mdns.ResourceRecordQuery.service(instance),
          )
          .listen(
            (srv) {
              candidate.port = srv.port;
              _listenAddress(client, srv.target, candidate, type, controller, key);
              _maybeEmit(candidate, type, controller);
            },
            onError: (_) {},
          ),
    );
    _subscriptions.add(
      client
          .lookup<mdns.TxtResourceRecord>(
            mdns.ResourceRecordQuery.text(instance),
          )
          .listen(
            (txt) {
              candidate.txt = parseMdnsTxt(txt.text);
              _maybeEmit(candidate, type, controller);
            },
            onError: (_) {},
          ),
    );
  }

  void _listenAddress(
    mdns.MDnsClient client,
    String target,
    _Candidate candidate,
    LanDeviceType type,
    StreamController<LanDevice> controller,
    String candidateKey,
  ) {
    _subscriptions.add(
      client
          .lookup<mdns.IPAddressResourceRecord>(
            mdns.ResourceRecordQuery.addressIPv4(target),
          )
          .listen(
            (record) {
              candidate.hostIp = record.address.address;
              _maybeEmit(candidate, type, controller);
            },
            onError: (_) {},
          ),
    );
  }

  void _maybeEmit(
    _Candidate candidate,
    LanDeviceType type,
    StreamController<LanDevice> controller,
  ) {
    final host = candidate.hostIp;
    final port = candidate.port;
    if (host == null || port == null || controller.isClosed) return;
    // Ein Host einmalig melden (Cast- und Android-TV-Fund desselben
    // Geräts nicht doppeln).
    if (!_emittedHosts.add(host)) return;
    final device = deviceToEmit(
      discoveredType: type,
      instanceName: candidate.instanceName,
      host: host,
      port: port,
      txt: candidate.txt,
    );
    if (device != null) controller.add(device);
  }

  @override
  Future<void> stop() async {
    _running = false;
    // Erst kopieren und leeren, dann kündigen: Laufende
    // mDNS-Ereignisse oder ein zweiter stop()-Aufruf
    // (Controller-onCancel plus dispose) dürfen die
    // Iteration nicht mit ConcurrentModificationError stören.
    final subscriptions = List<StreamSubscription<dynamic>>.from(
      _subscriptions,
    );
    _subscriptions.clear();
    _listeningInstances.clear();
    _candidates.clear();
    _emittedHosts.clear();
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    _client?.stop();
    _client = null;
    await _lock.release();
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
