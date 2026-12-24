import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:multicast_dns/multicast_dns.dart' as mdns;

import 'http_transport.dart';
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
  int _generation = 0;

  @override
  Stream<LanDevice> discover() {
    final generation = ++_generation;
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      // Kein await auf controller.close() hier: Das würde mit
      // dem eigenen onCancel deadlocken.
      onCancel: () {
        unawaited(stop());
      },
    );
    unawaited(_start(controller, generation));
    return controller.stream;
  }

  /// Letzter fehlgeschlagener Start (z. B. `reusePort` wird auf
  /// diesem Gerät nicht unterstützt): Für 30 s nicht erneut
  /// versuchen, sonst spamt jeder Refresh denselben Fehler.
  static DateTime? _lastStartFailedAt;

  Future<void> _start(
    StreamController<LanDevice> controller,
    int generation,
  ) async {
    final lastFailed = _lastStartFailedAt;
    if (lastFailed != null &&
        DateTime.now().difference(lastFailed) < const Duration(seconds: 30)) {
      if (!controller.isClosed) {
        controller.addError(
          const LanRemoteException(
            'Die mDNS-Suche ist auf diesem Gerät nicht verfügbar. '
            'Andere Suchwege werden weiter versucht.',
          ),
        );
      }
      return;
    }
    try {
      await _lock.acquire();
      if (generation != _generation) return;
      final client = mdns.MDnsClient();
      await client.start();
      if (generation != _generation) {
        client.stop();
        return;
      }
      _client = client;
      _running = true;
      _listenPtr(client, androidTvServiceType, LanDeviceType.androidTv, controller);
      _listenPtr(client, googleCastServiceType, LanDeviceType.googleCast, controller);
    } catch (_) {
      _lastStartFailedAt = DateTime.now();
      // Suche nicht möglich (z. B. kein Netz oder Socket-Rechte):
      // Fehler sichtbar melden, andere Quellen (SSDP/Scan) laufen
      // unabhängig weiter.
      if (!controller.isClosed) {
        controller.addError(
          const LanRemoteException(
            'Die mDNS-Suche ist auf diesem Gerät nicht verfügbar. '
            'Andere Suchwege werden weiter versucht.',
          ),
        );
      }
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
    _generation++;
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
    final client = _client;
    _client = null;
    client?.stop();
    await _lock.release();
  }
}

/// Fasst mehrere Discovery-Quellen (mDNS, SSDP) zu einem
/// gemeinsamen Strom zusammen.
class CompositeLanDiscoveryService implements LanDiscoveryService {
  final List<LanDiscoveryService> _services;
  final List<StreamSubscription<LanDevice>> _subscriptions =
      <StreamSubscription<LanDevice>>[];
  int _generation = 0;

  CompositeLanDiscoveryService(this._services);

  @override
  Stream<LanDevice> discover() {
    final generation = ++_generation;
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      // Kein await auf controller.close() hier: Das würde mit
      // dem eigenen onCancel deadlocken.
      onCancel: () {
        unawaited(stop());
      },
    );
    for (final service in _services) {
      _subscriptions.add(
        service.discover().listen(
          (device) {
            if (generation != _generation || controller.isClosed) return;
            controller.add(device);
          },
          // Fehler einer Quelle weiterreichen, ohne die anderen
          // Quellen zu beenden (cancelOnError bleibt aus).
          onError: (Object error, StackTrace stack) {
            if (generation != _generation || controller.isClosed) return;
            controller.addError(error, stack);
          },
        ),
      );
    }
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    _generation++;
    // Erst kopieren und leeren, dann kündigen: Ein gleichzeitiges
    // discover() (z. B. per Aktualisieren) darf nicht mitten in
    // der Iteration neue Abos hinzufügen oder schon gekündigte
    // erneut treffen.
    final subscriptions = List<StreamSubscription<LanDevice>>.from(
      _subscriptions,
    );
    _subscriptions.clear();
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    for (final service in _services) {
      try {
        await service.stop();
      } catch (_) {
        // Eine fehlerhafte Quelle darf die anderen nicht stoppen.
      }
    }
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

String _xmlUnescape(String value) => value
    .replaceAll('&amp;', '&')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'");

String? _xmlTagValue(String xml, String tag) {
  final match = RegExp('<$tag>([^<]+)</$tag>').firstMatch(xml);
  return match == null ? null : _xmlUnescape(match.group(1)!).trim();
}

/// Klassifiziert eine SSDP-Antwort anhand von ST/Headern und der
/// Gerätebeschreibung (reine Funktion, per Test abgesichert).
/// Gibt `null` zurück, wenn die Plattform unbekannt ist.
LanDevice? lanDeviceFromSsdp({
  required String location,
  required String st,
  required String server,
  String? friendlyName,
  String? modelName,
  String? manufacturer,
}) {
  Uri? uri;
  try {
    uri = Uri.parse(location);
  } on FormatException {
    return null;
  }
  final host = uri.host.trim();
  if (host.isEmpty) return null;
  final haystack =
      '${st.toLowerCase()} ${server.toLowerCase()} '
      '${(manufacturer ?? '').toLowerCase()} '
      '${(friendlyName ?? '').toLowerCase()} '
      '${(modelName ?? '').toLowerCase()}';
  final LanDeviceType type;
  final int port;
  if (haystack.contains('roku')) {
    type = LanDeviceType.roku;
    port = 8060;
  } else if (haystack.contains('samsung') ||
      haystack.contains('remotercontrolreceiver')) {
    type = LanDeviceType.samsungTizen;
    port = 8002;
  } else if (haystack.contains('sonos')) {
    type = LanDeviceType.sonos;
    port = 1400;
  } else if (haystack.contains('panasonic') || haystack.contains('viera')) {
    type = LanDeviceType.panasonicViera;
    port = 1060;
  } else if (haystack.contains('denon') || haystack.contains('marantz')) {
    type = LanDeviceType.denonMarantz;
    port = 80;
  } else if (haystack.contains('yamaha')) {
    type = LanDeviceType.yamahaYnca;
    port = 50000;
  } else if (haystack.contains('onkyo') || haystack.contains('integra')) {
    type = LanDeviceType.onkyoEiscp;
    port = 60128;
  } else if (haystack.contains('philips')) {
    type = LanDeviceType.philipsJointSpace;
    port = 1925;
  } else if (haystack.contains('sony') || haystack.contains('bravia')) {
    type = LanDeviceType.sonyBravia;
    port = 80;
  } else if (haystack.contains('lge') ||
      haystack.contains('lg electronics') ||
      haystack.contains('webos')) {
    type = LanDeviceType.lgWebOs;
    port = 3000;
  } else {
    return null;
  }
  final name =
      (friendlyName != null && friendlyName.trim().isNotEmpty)
      ? friendlyName.trim()
      : (modelName != null && modelName.trim().isNotEmpty
            ? modelName.trim()
            : host);
  return LanDevice(
    id: LanDevice.stableId(host: host, port: port),
    name: name,
    host: host,
    port: port,
    type: type,
    model: modelName?.trim().isNotEmpty == true ? modelName!.trim() : null,
  );
}

class SsdpLanDiscoveryService implements LanDiscoveryService {
  final SmartHttpClient _http;

  SsdpLanDiscoveryService({SmartHttpClient? httpClient})
    : _http = httpClient ?? IoSmartHttpClient();

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _subscription;
  final Set<String> _emittedHosts = <String>{};
  bool _running = false;
  int _generation = 0;

  static const List<String> _searchTargets = <String>[
    'ssdp:all',
    'roku:ecp',
    'urn:samsung.com:device:remoteControlReceiver:1',
    'urn:upnp-org:device:MediaRenderer:1',
    'urn:schemas-upnp-org:device:MediaRenderer:1',
  ];

  @override
  Stream<LanDevice> discover() {
    final generation = ++_generation;
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      onCancel: () {
        unawaited(stop());
      },
    );
    unawaited(_start(controller, generation));
    return controller.stream;
  }

  Future<void> _start(
    StreamController<LanDevice> controller,
    int generation,
  ) async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
      );
      if (generation != _generation) {
        socket.close();
        return;
      }
      _socket = socket;
      _running = true;
      socket.broadcastEnabled = true;
      _subscription = socket.listen(
        (event) {
          if (event == RawSocketEvent.read) {
            final datagram = socket.receive();
            if (datagram != null) {
              unawaited(_handleDatagram(datagram.data, controller));
            }
          }
        },
        onError: (_) {},
      );
      for (final target in _searchTargets) {
        final packet =
            'M-SEARCH * HTTP/1.1\r\n'
            'HOST: 239.255.255.250:1900\r\n'
            'MAN: "ssdp:discover"\r\n'
            'MX: 3\r\n'
            'ST: $target\r\n'
            '\r\n';
        socket.send(
          packet.codeUnits,
          InternetAddress('239.255.255.250'),
          1900,
        );
      }
    } catch (_) {
      // SSDP nicht möglich (kein Netz) – mDNS läuft separat weiter.
    }
  }

  Future<void> _handleDatagram(
    List<int> data,
    StreamController<LanDevice> controller,
  ) async {
    if (!_running || controller.isClosed) return;
    final text = String.fromCharCodes(data);
    final headers = <String, String>{};
    for (final line in text.split('\r\n')) {
      final colon = line.indexOf(':');
      if (colon > 0) {
        headers[line.substring(0, colon).trim().toLowerCase()] = line
            .substring(colon + 1)
            .trim();
      }
    }
    final location = headers['location'];
    final st = headers['st'] ?? '';
    final server = headers['server'] ?? '';
    if (location == null || location.isEmpty) return;
    String? friendlyName;
    String? modelName;
    String? manufacturer;
    try {
      final response = await _http.get(Uri.parse(location));
      friendlyName = _xmlTagValue(response.body, 'friendlyName');
      modelName = _xmlTagValue(response.body, 'modelName');
      manufacturer = _xmlTagValue(response.body, 'manufacturer');
    } catch (_) {
      // Beschreibung nicht ladbar – Klassifikation nur aus Headern.
    }
    if (!_running || controller.isClosed) return;
    final device = lanDeviceFromSsdp(
      location: location,
      st: st,
      server: server,
      friendlyName: friendlyName,
      modelName: modelName,
      manufacturer: manufacturer,
    );
    if (device == null) return;
    if (!_emittedHosts.add(device.host)) return;
    controller.add(device);
  }

  @override
  Future<void> stop() async {
    _generation++;
    _running = false;
    final subscription = _subscription;
    _subscription = null;
    final socket = _socket;
    _socket = null;
    await subscription?.cancel();
    socket?.close();
    _emittedHosts.clear();
  }
}

// ---------------------------------------------------------------------
// Port-Scan-Fallback (wenn mDNS/SSDP blockiert sind)
// ---------------------------------------------------------------------

/// Ein HTTP-Probe-Ziel der Portsuche (Plattform, Port, Pfad,
/// Erkennungsmuster oder erwarteter Status).
class _PortProbe {
  final LanDeviceType type;
  final int port;
  final String path;
  final RegExp? marker;
  final int? expectedStatus;
  final RegExp? nameRegex;

  /// Reine TCP-Verbindung statt HTTP (z. B. Android-TV-Port).
  final bool tcp;

  _PortProbe(
    this.type,
    this.port,
    this.path, {
    this.marker,
    this.expectedStatus,
    this.nameRegex,
    this.tcp = false,
  });
}

/// Sucht bekannte Smart-Dienste durch sanftes Abtasten der
/// lokalen Netz-Strecke (HTTP-Probes je Plattform). Nur als
/// Fallback gedacht, wenn mDNS/SSDP nichts finden.
class PortScanLanDiscoveryService implements LanDiscoveryService {
  final SmartHttpClient _http;
  final Future<List<String>> Function()? hostsProvider;
  bool _running = false;
  int _generation = 0;

  PortScanLanDiscoveryService({
    SmartHttpClient? httpClient,
    this.hostsProvider,
  }) : _http =
           httpClient ??
           IoSmartHttpClient(timeout: const Duration(milliseconds: 1500));

  static final List<_PortProbe> _probes = <_PortProbe>[
    _PortProbe(LanDeviceType.androidTv, 6466, '', tcp: true),
    _PortProbe(
      LanDeviceType.googleCast,
      8009,
      '/setup/eureka_info?format=json',
      marker: _castMarker,
      nameRegex: _castName,
    ),
    _PortProbe(
      LanDeviceType.roku,
      8060,
      '/query/device-info',
      marker: _rokuMarker,
      nameRegex: _rokuName,
    ),
    _PortProbe(
      LanDeviceType.lgWebOs,
      3000,
      '/',
      expectedStatus: 426,
    ),
    _PortProbe(
      LanDeviceType.samsungTizen,
      8001,
      '/api/v2/',
      marker: _samsungMarker,
      nameRegex: _samsungName,
    ),
    _PortProbe(
      LanDeviceType.sonyBravia,
      80,
      '/',
      marker: _sonyMarker,
    ),
    _PortProbe(
      LanDeviceType.philipsJointSpace,
      1925,
      '/6/system/deviceinfo',
      marker: _philipsMarker,
    ),
    _PortProbe(
      LanDeviceType.panasonicViera,
      1060,
      '/',
      marker: _panasonicMarker,
    ),
    _PortProbe(
      LanDeviceType.kodi,
      8080,
      '/',
      marker: _kodiMarker,
    ),
    _PortProbe(
      LanDeviceType.jellyfin,
      8096,
      '/System/Info/Public',
      marker: _jellyfinMarker,
      nameRegex: _jellyfinName,
    ),
    _PortProbe(
      LanDeviceType.plex,
      32400,
      '/identity',
      marker: _plexMarker,
    ),
    _PortProbe(
      LanDeviceType.vlc,
      8080,
      '/requests/status.xml',
      expectedStatus: 401,
    ),
    _PortProbe(
      LanDeviceType.sonos,
      1400,
      '/status',
      marker: _sonosMarker,
    ),
    _PortProbe(
      LanDeviceType.denonMarantz,
      80,
      '/goform/formiPhoneAppDirect.xml',
      marker: _denonMarker,
    ),
  ];

  static final RegExp _castMarker = RegExp(r'"name"\s*:');
  static final RegExp _castName = RegExp(r'"name"\s*:\s*"([^"]+)"');
  static final RegExp _rokuMarker = RegExp(r'roku', caseSensitive: false);
  static final RegExp _rokuName = RegExp(
    r'<friendly-device-name>([^<]+)</friendly-device-name>',
    caseSensitive: false,
  );
  static final RegExp _samsungMarker = RegExp(r'"device"\s*:\s*\{');
  static final RegExp _samsungName = RegExp(r'"name"\s*:\s*"([^"]+)"');
  static final RegExp _sonyMarker = RegExp(r'sony|bravia', caseSensitive: false);
  static final RegExp _philipsMarker = RegExp(
    r'serialnumber|deviceinfo',
    caseSensitive: false,
  );
  static final RegExp _panasonicMarker = RegExp(
    r'panasonic|viera',
    caseSensitive: false,
  );
  static final RegExp _kodiMarker = RegExp(r'kodi', caseSensitive: false);
  static final RegExp _jellyfinMarker = RegExp(
    r'jellyfin|"ProductName"',
    caseSensitive: false,
  );
  static final RegExp _jellyfinName = RegExp(r'"ServerName"\s*:\s*"([^"]+)"');
  static final RegExp _plexMarker = RegExp(r'plex', caseSensitive: false);
  static final RegExp _sonosMarker = RegExp(
    r'ZoneGroup|Sonos',
    caseSensitive: false,
  );
  static final RegExp _denonMarker = RegExp(
    r'Denon|Marantz|MainZone',
    caseSensitive: false,
  );

  Future<List<String>> _localHosts() async {
    if (hostsProvider != null) return hostsProvider!();
    final hosts = <String>[];
    try {
      for (final iface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        for (final address in iface.addresses) {
          final parts = address.address.split('.');
          if (parts.length != 4) continue;
          final first = int.tryParse(parts[0]) ?? 0;
          final second = int.tryParse(parts[1]) ?? 0;
          final isPrivate =
              first == 10 ||
              (first == 192 && second == 168) ||
              (first == 172 && second >= 16 && second <= 31);
          if (!isPrivate || address.isLoopback) continue;
          final prefix = parts.sublist(0, 3).join('.');
          for (var i = 1; i <= 254; i++) {
            hosts.add('$prefix.$i');
          }
          return hosts;
        }
      }
    } catch (_) {
      // Keine Schnittstelle ermittelbar – leere Liste.
    }
    return hosts;
  }

  @override
  Stream<LanDevice> discover() {
    final generation = ++_generation;
    late StreamController<LanDevice> controller;
    controller = StreamController<LanDevice>(
      onCancel: () {
        _running = false;
      },
    );
    unawaited(_scan(controller, generation));
    return controller.stream;
  }

  Future<void> _scan(
    StreamController<LanDevice> controller,
    int generation,
  ) async {
    _running = true;
    final hosts = await _localHosts();
    const chunkSize = 24;
    for (
      var start = 0;
      start < hosts.length && _running && generation == _generation;
      start += chunkSize
    ) {
      final chunk = hosts.skip(start).take(chunkSize);
      await Future.wait(<Future<void>>[
        for (final host in chunk) _probeHost(host, controller),
      ]);
    }
    if (!controller.isClosed) unawaited(controller.close());
  }

  void _emitProbe(
    StreamController<LanDevice> controller,
    _PortProbe probe,
    String host,
    String? name,
  ) {
    if (controller.isClosed) return;
    final device = deviceToEmit(
      discoveredType: probe.type,
      instanceName: (name != null && name.isNotEmpty) ? name : host,
      host: host,
      port: probe.port,
      txt: <String, String>{
        if (name != null && name.isNotEmpty) 'fn': name,
      },
    );
    if (device != null) controller.add(device);
  }

  Future<void> _probeHost(
    String host,
    StreamController<LanDevice> controller,
  ) async {
    for (final probe in _probes) {
      if (!_running || controller.isClosed) return;
      try {
        if (probe.tcp) {
          final socket = await Socket.connect(
            host,
            probe.port,
          ).timeout(const Duration(milliseconds: 400));
          socket.destroy();
          _emitProbe(controller, probe, host, null);
          return;
        }
        final uri = Uri.parse('http://$host:${probe.port}${probe.path}');
        final response = await _http.get(uri);
        final statusMatches =
            probe.expectedStatus != null &&
            response.statusCode == probe.expectedStatus;
        final markerMatches =
            probe.marker != null && probe.marker!.hasMatch(response.body);
        if (!statusMatches && !markerMatches) continue;
        String? name;
        final nameRegex = probe.nameRegex;
        if (nameRegex != null) {
          name = nameRegex.firstMatch(response.body)?.group(1)?.trim();
        }
        _emitProbe(controller, probe, host, name);
        return; // Erster Treffer je Host genügt.
      } catch (_) {
        // Host/Port nicht erreichbar – nächste Sonde.
      }
    }
  }

  @override
  Future<void> stop() async {
    _generation++;
    _running = false;
  }
}
