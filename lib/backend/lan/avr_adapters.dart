import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// Erzeugt eine TCP-Verbindung für die AVR-Adapter (Injektion für
/// Tests). Standard ist `Socket.connect` mit 10 s Timeout.
typedef AvrSocketConnector = Future<Socket> Function(String host, int port);

Future<Socket> _defaultAvrSocketConnector(String host, int port) {
  return Socket.connect(host, port, timeout: const Duration(seconds: 10));
}

/// Gemeinsamer Verbindungs-/Medien-Stand der AVR-Adapter.
class _AdapterState {
  bool connected = false;
  MediaInfo media = MediaInfo.empty;

  final StreamController<MediaInfo> mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> connectionController =
      StreamController<bool>.broadcast();

  void requireConnected() {
    if (!connected) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
  }

  void setConnected(bool value) {
    connected = value;
    if (!connectionController.isClosed) connectionController.add(value);
  }

  void setMedia(MediaInfo value) {
    media = value;
    if (!mediaController.isClosed) mediaController.add(value);
  }

  Future<void> close() async {
    await mediaController.close();
    await connectionController.close();
  }
}

/// Zeilenbasierter TCP-Transport für YNCA und eISCP: sendet eine
/// Nachricht und wartet auf die nächste vollständige Zeile
/// (nach `\n` getrennt, leere Zeilen werden ignoriert).
class _LineSocket {
  final Socket _socket;
  StreamSubscription<List<int>>? _subscription;
  String _buffer = '';
  final Queue<String> _lines = Queue<String>();
  Completer<String>? _waiting;
  Object? _error;
  bool _closed = false;

  _LineSocket(this._socket) {
    _subscription = _socket.listen(_onData, onError: _onError, onDone: _onDone);
  }

  void _onData(List<int> data) {
    if (_closed) return;
    _buffer += utf8.decode(data, allowMalformed: true);
    _drain();
  }

  void _drain() {
    while (true) {
      final index = _buffer.indexOf('\n');
      if (index < 0) return;
      final line = _buffer.substring(0, index).trim();
      _buffer = _buffer.substring(index + 1);
      if (line.isEmpty) continue;
      final waiting = _waiting;
      if (waiting != null && !waiting.isCompleted) {
        _waiting = null;
        waiting.complete(line);
      } else {
        _lines.add(line);
      }
    }
  }

  void _fail(Object error) {
    _error = error;
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(error);
    }
  }

  void _onError(Object _) {
    _fail(
      const LanRemoteException('Die Verbindung zum Gerät wurde unterbrochen.'),
    );
  }

  void _onDone() {
    if (!_closed) {
      _fail(
        const LanRemoteException('Die Verbindung zum Gerät wurde getrennt.'),
      );
    }
  }

  /// Nachricht senden, ohne eine Antwort abzuwarten (Befehle, auf
  /// die das Gerät nicht antwortet, z. B. eISCP-Aktionen).
  Future<void> send(String message) async {
    try {
      _socket.add(utf8.encode(message));
      await _socket.flush();
    } catch (_) {
      throw const LanRemoteException(
        'Befehl konnte nicht an das Gerät gesendet werden.',
      );
    }
  }

  /// Nachricht senden und auf die nächste Antwortzeile warten
  /// (5 s Timeout).
  Future<String> request(
    String message, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    await send(message);
    if (_lines.isNotEmpty) return _lines.removeFirst();
    final error = _error;
    if (error != null) {
      if (error is LanRemoteException) throw error;
      throw const LanRemoteException(
        'Die Verbindung zum Gerät wurde getrennt.',
      );
    }
    final completer = Completer<String>();
    _waiting = completer;
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      if (_waiting == completer) _waiting = null;
      throw const LanRemoteException(
        'Das Gerät hat nicht geantwortet. Bitte prüfen, ob es '
        'eingeschaltet und im selben Netzwerk ist.',
      );
    }
  }

  Future<void> close() async {
    _closed = true;
    await _subscription?.cancel();
    _subscription = null;
    _fail(const LanRemoteException('Die Verbindung zum Gerät wurde getrennt.'));
    try {
      await _socket.close();
    } catch (_) {
      _socket.destroy();
    }
  }
}

LanRemoteException _unsupportedKey() {
  return const LanRemoteException(
    'Diese Taste wird von diesem AV-Receiver nicht unterstützt. Nur '
    'Ein/Aus, Lautstärke und Stumm sind verfügbar.',
  );
}

// ---------------------------------------------------------------------
// Denon / Marantz (HTTP)
// ---------------------------------------------------------------------

/// LAN-Adapter für Denon/Marantz AV-Receiver über die
/// HTTP-API `formiPhoneAppDirect.xml` (Port 80). Befehle stehen
/// als Query hinter dem `?`, z. B. `?MVUP` oder `?SIHDMI1`.
class DenonMarantzAdapter extends DeviceRemoteAdapter
    implements AvrRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;

  /// Wird für eine einheitliche Konstruktion aller HTTP-Adapter
  /// akzeptiert; Denon/Marantz benötigt keine Zugangsdaten.
  final LanSecretStore? secrets;
  final _AdapterState _state = _AdapterState();

  bool? _powerOn;

  DenonMarantzAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    this.secrets,
  }) : _http = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  @override
  List<int> get zones => const <int>[1, 2, 3];

  int get _port => device.port > 0 ? device.port : 80;

  static const Map<String, String> _inputCodes = <String, String>{
    'HDMI1': 'HDMI1',
    'HDMI2': 'HDMI2',
    'HDMI3': 'HDMI3',
    'TV': 'TV',
    'NET': 'NET',
    'BLURAY': 'BD',
  };

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsVolume: true,
    supportsPowerOff: true,
    supportsWakeOnLan: true,
    supportsDiscreteInputs: true,
    discreteInputs: <String>['HDMI1', 'HDMI2', 'HDMI3', 'TV', 'NET', 'BLURAY'],
  );

  @override
  MediaInfo get currentMedia => _state.media;

  @override
  Stream<MediaInfo> get mediaStream => _state.mediaController.stream;

  @override
  Stream<bool> get connectionStream => _state.connectionController.stream;

  @override
  bool get isConnected => _state.connected;

  Uri _uri(String command) {
    return Uri(
      scheme: 'http',
      host: device.host,
      port: _port,
      path: '/goform/formiPhoneAppDirect.xml',
      query: command,
    );
  }

  Future<String> _get(String command) async {
    final response = await _http.get(_uri(command));
    ensureSmartHttpOk(response, device.name);
    return response.body;
  }

  Future<bool> _loadPower() async {
    final body = await _get('');
    final match = RegExp(r'<Power>([^<]+)</Power>').firstMatch(body);
    final value = match?.group(1)?.trim().toUpperCase();
    if (value != null && value.isNotEmpty) {
      _powerOn = value == 'ON';
    }
    return _powerOn ?? false;
  }

  @override
  Future<void> connect() async {
    if (_state.connected) return;
    await _loadPower();
    _state.setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _state.requireConnected();
    switch (key) {
      case RemoteKey.power:
        final on = await _loadPower();
        await _get(on ? 'PWSTANDBY' : 'PWON');
        _powerOn = !on;
      case RemoteKey.volumeUp:
        await _get('MVUP');
      case RemoteKey.volumeDown:
        await _get('MVDOWN');
      case RemoteKey.mute:
        await _get('MU');
      default:
        throw _unsupportedKey();
    }
  }

  @override
  Future<void> selectInput(String inputId) async {
    _state.requireConnected();
    final code = _inputCodes[inputId.trim().toUpperCase()];
    if (code == null) {
      throw LanRemoteException(
        'Eingang „$inputId“ wird von diesem AV-Receiver nicht '
        'unterstützt.',
      );
    }
    await _get('SI$code');
  }

  @override
  Future<void> setZonePower(int zone, bool on) async {
    _state.requireConnected();
    switch (zone) {
      case 1:
        await _get(on ? 'PWON' : 'PWSTANDBY');
        _powerOn = on;
      case 2:
        await _get(on ? 'Z2ON' : 'Z2OFF');
      case 3:
        await _get(on ? 'Z3ON' : 'Z3OFF');
      default:
        throw LanRemoteException(
          'Zone $zone wird von diesem AV-Receiver nicht unterstützt.',
        );
    }
  }

  // Die Klasse erbt zwar von DeviceRemoteAdapter, muss die
  // Basis-Defaults von AvrRemoteAdapter (Interface) aber selbst
  // bereitstellen; sie entsprechen den Defaults der Basisklasse.

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird von diesem AV-Receiver nicht unterstützt.',
    );
  }

  @override
  Future<void> launchApp(String appId) async {
    throw const LanRemoteException(
      'App-Start wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    throw const LanRemoteException(
      'Spulen wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async => currentMedia;

  @override
  Future<void> disconnect() async {
    if (_state.connected) _state.setConnected(false);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _state.close();
  }
}

// ---------------------------------------------------------------------
// Yamaha (YNCA über TCP)
// ---------------------------------------------------------------------

/// LAN-Adapter für Yamaha AV-Receiver über das YNCA-Protokoll
/// (TCP, Port 50000). Nachrichten sind XML-Zeilen, die mit
/// `\r\n` getrennt werden; Abfragen tragen `GetParam`, Befehle
/// (PUT) den Zielwert.
class YamahaYncaAdapter extends DeviceRemoteAdapter
    implements AvrRemoteAdapter {
  final LanDevice device;
  final AvrSocketConnector _connector;

  /// Wird für eine einheitliche Konstruktion akzeptiert; YNCA
  /// benötigt keine Zugangsdaten.
  final LanSecretStore? secrets;
  final _AdapterState _state = _AdapterState();

  _LineSocket? _lineSocket;
  bool? _powerOn;
  double? _volume;
  bool _muted = false;

  YamahaYncaAdapter({
    required this.device,
    AvrSocketConnector? socketConnector,
    this.secrets,
  }) : _connector = socketConnector ?? _defaultAvrSocketConnector;

  @override
  String get deviceId => device.id;

  @override
  List<int> get zones => const <int>[1, 2, 3];

  int get _port => device.port > 0 ? device.port : 50000;

  static const List<String> _knownInputs = <String>[
    'HDMI1',
    'HDMI2',
    'HDMI3',
    'TV',
    'NET',
  ];

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsVolume: true,
    supportsPowerOff: true,
    supportsWakeOnLan: true,
    supportsDiscreteInputs: true,
    discreteInputs: <String>['HDMI1', 'HDMI2', 'HDMI3', 'TV', 'NET'],
  );

  @override
  MediaInfo get currentMedia => _state.media;

  @override
  Stream<MediaInfo> get mediaStream => _state.mediaController.stream;

  @override
  Stream<bool> get connectionStream => _state.connectionController.stream;

  @override
  bool get isConnected => _state.connected;

  void _requireConnected() {
    _state.requireConnected();
    if (_lineSocket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
  }

  String _zoneElement(int zone) => zone == 1 ? 'Main' : 'Zone$zone';

  String _xmlGet(String zoneElement, String group, String param) {
    return '<?xml version="1.0" encoding="UTF-8"?>'
        '<YNCA><$zoneElement><$group><$param>GetParam</$param>'
        '</$group></$zoneElement></YNCA>';
  }

  String _xmlPut(String zoneElement, String group, String param, String value) {
    return '<?xml version="1.0" encoding="UTF-8"?>'
        '<YNCA><$zoneElement><$group><$param>$value</$param>'
        '</$group></$zoneElement></YNCA>';
  }

  Future<String> _request(String xml) async {
    final socket = _lineSocket;
    if (socket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
    return socket.request('$xml\r\n');
  }

  Future<void> _send(String xml) async {
    final socket = _lineSocket;
    if (socket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
    await socket.send('$xml\r\n');
  }

  Future<bool> _loadPower() async {
    final response = await _request(_xmlGet('Main', 'Power_Control', 'Power'));
    final match = RegExp(r'<Power>([^<]+)</Power>').firstMatch(response);
    final value = match?.group(1)?.trim().toLowerCase();
    if (value != null && value.isNotEmpty) {
      _powerOn = value == 'on';
    }
    return _powerOn ?? false;
  }

  Future<double> _loadVolume() async {
    final response = await _request(_xmlGet('Main', 'Main_Volume', 'Lvl'));
    final match = RegExp(r'Val=(-?[\d.]+)').firstMatch(response);
    final value = match == null ? null : double.tryParse(match.group(1)!);
    if (value != null) _volume = value;
    return _volume ?? -30.0;
  }

  Future<bool> _loadMuted() async {
    final response = await _request(
      '<?xml version="1.0" encoding="UTF-8"?>'
      '<YNCA><Main><Mute>GetParam</Mute></Main></YNCA>',
    );
    final match = RegExp(r'<Mute>([^<]+)</Mute>').firstMatch(response);
    final value = match?.group(1)?.trim().toLowerCase();
    if (value != null && value.isNotEmpty) {
      _muted = value == 'on';
    }
    return _muted;
  }

  @override
  Future<void> connect() async {
    if (_state.connected) return;
    Socket socket;
    try {
      socket = await _connector(device.host, _port);
    } catch (_) {
      throw LanRemoteException(
        'Verbindung zu „${device.name}“ fehlgeschlagen. Bitte prüfen, '
        'ob der Receiver eingeschaltet und im selben Netz ist.',
      );
    }
    _lineSocket = _LineSocket(socket);
    try {
      await _loadPower();
    } catch (_) {
      await _lineSocket?.close();
      _lineSocket = null;
      rethrow;
    }
    _state.setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.power:
        final on = _powerOn ?? await _loadPower();
        final next = !on;
        await _send(
          _xmlPut('Main', 'Power_Control', 'Power', next ? 'On' : 'Standby'),
        );
        _powerOn = next;
      case RemoteKey.volumeUp:
        await _changeVolume(2.0);
      case RemoteKey.volumeDown:
        await _changeVolume(-2.0);
      case RemoteKey.mute:
        final muted = await _loadMuted();
        final next = !muted;
        await _send(
          '<?xml version="1.0" encoding="UTF-8"?>'
          '<YNCA><Main><Mute>${next ? 'On' : 'Off'}</Mute></Main></YNCA>',
        );
        _muted = next;
      default:
        throw _unsupportedKey();
    }
  }

  Future<void> _changeVolume(double delta) async {
    final current = await _loadVolume();
    final next = (current + delta).clamp(-70.5, 16.5);
    await _send(
      _xmlPut('Main', 'Main_Volume', 'Lvl', 'Val=${next.toStringAsFixed(1)}'),
    );
    _volume = next;
  }

  @override
  Future<void> selectInput(String inputId) async {
    _requireConnected();
    final id = inputId.trim().toUpperCase();
    if (!_knownInputs.contains(id)) {
      throw LanRemoteException(
        'Eingang „$inputId“ wird von diesem AV-Receiver nicht '
        'unterstützt.',
      );
    }
    await _send(_xmlPut('Main', 'Input', 'Input_Sel', id));
  }

  @override
  Future<void> setZonePower(int zone, bool on) async {
    _requireConnected();
    if (!zones.contains(zone)) {
      throw LanRemoteException(
        'Zone $zone wird von diesem AV-Receiver nicht unterstützt.',
      );
    }
    await _send(
      _xmlPut(
        _zoneElement(zone),
        'Power_Control',
        'Power',
        on ? 'On' : 'Standby',
      ),
    );
    if (zone == 1) _powerOn = on;
  }

  // Basis-Defaults (siehe Denon oben).

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird von diesem AV-Receiver nicht unterstützt.',
    );
  }

  @override
  Future<void> launchApp(String appId) async {
    throw const LanRemoteException(
      'App-Start wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    throw const LanRemoteException(
      'Spulen wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async => currentMedia;

  @override
  Future<void> disconnect() async {
    if (_state.connected) _state.setConnected(false);
    await _lineSocket?.close();
    _lineSocket = null;
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _state.close();
  }
}

// ---------------------------------------------------------------------
// Onkyo / Integra (eISCP über TCP)
// ---------------------------------------------------------------------

/// LAN-Adapter für Onkyo/Integra AV-Receiver über eISCP
/// (TCP, Port 60128). Nachrichten beginnen mit `!1` und enden
/// auf `\r`; Abfragen enden auf `QSTN` und werden beantwortet.
class OnkyoEiscpAdapter extends DeviceRemoteAdapter
    implements AvrRemoteAdapter {
  final LanDevice device;
  final AvrSocketConnector _connector;

  /// Wird für eine einheitliche Konstruktion akzeptiert; eISCP
  /// benötigt keine Zugangsdaten.
  final LanSecretStore? secrets;
  final _AdapterState _state = _AdapterState();

  _LineSocket? _lineSocket;
  bool? _powerOn;
  bool _muted = false;

  OnkyoEiscpAdapter({
    required this.device,
    AvrSocketConnector? socketConnector,
    this.secrets,
  }) : _connector = socketConnector ?? _defaultAvrSocketConnector;

  @override
  String get deviceId => device.id;

  @override
  List<int> get zones => const <int>[1, 2];

  int get _port => device.port > 0 ? device.port : 60128;

  /// eISCP-Selector-Codes (SLI) für die diskreten Eingänge.
  static const Map<String, String> _inputCodes = <String, String>{
    'HDMI1': '10',
    'HDMI2': '11',
    'HDMI3': '12',
    'TV': '20',
    'NET': '30',
  };

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsVolume: true,
    supportsPowerOff: true,
    supportsWakeOnLan: true,
    supportsDiscreteInputs: true,
    discreteInputs: <String>['HDMI1', 'HDMI2', 'HDMI3', 'TV', 'NET'],
  );

  @override
  MediaInfo get currentMedia => _state.media;

  @override
  Stream<MediaInfo> get mediaStream => _state.mediaController.stream;

  @override
  Stream<bool> get connectionStream => _state.connectionController.stream;

  @override
  bool get isConnected => _state.connected;

  void _requireConnected() {
    _state.requireConnected();
    if (_lineSocket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
  }

  Future<String> _request(String command) async {
    final socket = _lineSocket;
    if (socket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
    return socket.request('!1$command\r');
  }

  Future<void> _send(String command) async {
    final socket = _lineSocket;
    if (socket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
    await socket.send('!1$command\r');
  }

  Future<bool> _loadPower() async {
    final response = await _request('PWRQSTN');
    if (response.contains('PWR01')) {
      _powerOn = true;
    } else if (response.contains('PWR00')) {
      _powerOn = false;
    }
    return _powerOn ?? false;
  }

  Future<bool> _loadMuted() async {
    final response = await _request('AMTQSTN');
    // eISCP-Mute-Status: AMT00 = stumm geschaltet, AMT01 = Ton an.
    if (response.contains('AMT00')) {
      _muted = true;
    } else if (response.contains('AMT01')) {
      _muted = false;
    }
    return _muted;
  }

  @override
  Future<void> connect() async {
    if (_state.connected) return;
    Socket socket;
    try {
      socket = await _connector(device.host, _port);
    } catch (_) {
      throw LanRemoteException(
        'Verbindung zu „${device.name}“ fehlgeschlagen. Bitte prüfen, '
        'ob der Receiver eingeschaltet und im selben Netz ist.',
      );
    }
    _lineSocket = _LineSocket(socket);
    try {
      await _loadPower();
    } catch (_) {
      await _lineSocket?.close();
      _lineSocket = null;
      rethrow;
    }
    _state.setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.power:
        final on = await _loadPower();
        await _send(on ? 'PWR00' : 'PWR01');
        _powerOn = !on;
      case RemoteKey.volumeUp:
        // Relative Befehle: kein vorheriges Abfragen nötig.
        await _send('MVLUP');
      case RemoteKey.volumeDown:
        await _send('MVLDN');
      case RemoteKey.mute:
        final muted = await _loadMuted();
        final next = !muted;
        await _send(next ? 'AMT00' : 'AMT01');
        _muted = next;
      default:
        throw _unsupportedKey();
    }
  }

  @override
  Future<void> selectInput(String inputId) async {
    _requireConnected();
    final code = _inputCodes[inputId.trim().toUpperCase()];
    if (code == null) {
      throw LanRemoteException(
        'Eingang „$inputId“ wird von diesem AV-Receiver nicht '
        'unterstützt.',
      );
    }
    await _send('SLI$code');
  }

  @override
  Future<void> setZonePower(int zone, bool on) async {
    _requireConnected();
    switch (zone) {
      case 1:
        await _send(on ? 'PWR01' : 'PWR00');
        _powerOn = on;
      case 2:
        await _send(on ? 'ZPWR01' : 'ZPWR00');
      case 3:
        throw const LanRemoteException('Zone 3 wird nicht unterstützt.');
      default:
        throw LanRemoteException(
          'Zone $zone wird von diesem AV-Receiver nicht unterstützt.',
        );
    }
  }

  // Basis-Defaults (siehe Denon oben).

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird von diesem AV-Receiver nicht unterstützt.',
    );
  }

  @override
  Future<void> launchApp(String appId) async {
    throw const LanRemoteException(
      'App-Start wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    throw const LanRemoteException(
      'Spulen wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async => currentMedia;

  @override
  Future<void> disconnect() async {
    if (_state.connected) _state.setConnected(false);
    await _lineSocket?.close();
    _lineSocket = null;
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _state.close();
  }
}
