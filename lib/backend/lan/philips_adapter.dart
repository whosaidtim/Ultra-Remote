import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Philips Smart TVs (JointSpace-API).
///
/// Basis ist `http://<host>:1925` (Geräte-Port, sonst 1925). Falls
/// ein Geheimnis `basic_auth` im Format `user:pass` hinterlegt
/// ist, wird bei jedem Request ein Basic-Auth-Kopf mitgesendet;
/// ohne Geheimnis bleibt die Anfrage offen (neuere TVs ohne
/// Pairing), sonst meldet [ensureSmartHttpOk] die 401-Meldung.
///
/// Tasten und App-Start laufen über HTTP-PUT (`_putJson`) –
/// so, wie es die JointSpace-API erwartet.
class PhilipsAdapter extends DeviceRemoteAdapter {
  /// Zugehöriges LAN-Gerät (Host/Port/Name).
  final LanDevice device;

  final SmartHttpClient _httpClient;

  /// Geheimnis-Speicher (Basic-Auth unter `basic_auth`).
  final LanSecretStore? secrets;

  bool _isConnected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  PhilipsAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    this.secrets,
  }) : _httpClient = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  /// JointSpace-Tastennamen je Remote-Taste.
  static const Map<RemoteKey, String> _keyNames = <RemoteKey, String>{
    // Ausschalten; Einschalten läuft separat über Wake-on-LAN.
    RemoteKey.power: 'Standby',
    RemoteKey.home: 'Home',
    RemoteKey.back: 'Back',
    RemoteKey.dpadUp: 'Up',
    RemoteKey.dpadDown: 'Down',
    RemoteKey.dpadLeft: 'Left',
    RemoteKey.dpadRight: 'Right',
    RemoteKey.select: 'Ok',
    RemoteKey.volumeUp: 'VolumeUp',
    RemoteKey.volumeDown: 'VolumeDown',
    RemoteKey.mute: 'Mute',
    RemoteKey.channelUp: 'ChannelUp',
    RemoteKey.channelDown: 'ChannelDown',
    RemoteKey.mediaPlayPause: 'Play',
    RemoteKey.mediaNext: 'Next',
    RemoteKey.mediaPrev: 'Previous',
    RemoteKey.search: 'Search',
  };

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsVolume: true,
    supportsChannels: true,
    supportsPowerOff: true,
    supportsPlayback: true,
  );

  @override
  MediaInfo get currentMedia => _media;

  @override
  Stream<MediaInfo> get mediaStream => _mediaController.stream;

  @override
  Stream<bool> get connectionStream => _connectionController.stream;

  @override
  bool get isConnected => _isConnected;

  /// Effektiver Port: Geräte-Port, sonst der JointSpace-Port 1925.
  int get _port => device.port > 0 ? device.port : 1925;

  Uri _uri(String path) =>
      Uri(scheme: 'http', host: device.host, port: _port, path: path);

  void _setConnected(bool connected) {
    if (_isConnected == connected) return;
    _isConnected = connected;
    if (!_connectionController.isClosed) {
      _connectionController.add(connected);
    }
  }

  void _requireConnected() {
    if (!_isConnected) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum TV aufbauen.',
      );
    }
  }

  /// Kopf mit Basic-Auth aus dem Geheimnis `basic_auth`
  /// (`user:pass`), falls hinterlegt.
  Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final headers = <String, String>{};
    final secret = await secrets?.loadSecret(device.id, 'basic_auth');
    if (secret != null && secret.isNotEmpty) {
      final separator = secret.indexOf(':');
      final user = separator >= 0 ? secret.substring(0, separator) : secret;
      final password = separator >= 0 ? secret.substring(separator + 1) : '';
      headers['Authorization'] = basicAuthHeader(user, password);
    }
    if (json) headers['Content-Type'] = 'application/json';
    return headers;
  }

  /// JointSpace-PUT als JSON.
  Future<void> _putJson(String path, Map<String, Object?> payload) async {
    final headers = await _authHeaders(json: true);
    final response = await _httpClient.put(
      _uri(path),
      headers: headers,
      body: jsonEncode(payload),
      contentType: 'application/json',
    );
    ensureSmartHttpOk(response, device.name);
  }

  @override
  Future<void> connect() async {
    if (_isConnected) return;
    final headers = await _authHeaders();
    final response = await _httpClient.get(
      _uri('/6/system/deviceinfo'),
      headers: headers,
    );
    ensureSmartHttpOk(response, device.name);
    _media = MediaInfo.empty;
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    final name = _keyNames[key];
    if (name == null) {
      throw const LanRemoteException(
        'Diese Taste wird von diesem Gerät nicht unterstützt.',
      );
    }
    await _putJson('/6/input/key', <String, Object?>{'key': name});
  }

  @override
  Future<void> selectInput(String inputId) async {
    _requireConnected();
    if (inputId.startsWith('app:')) {
      await _putJson('/6/activities/launch', <String, Object?>{
        'app_id': inputId.substring(4),
      });
      return;
    }
    // Explizit wie die Basisklasse: ehrliche deutsche Meldung.
    throw const LanRemoteException(
      'Eingänge wählen wird von diesem Gerät nicht unterstützt.',
    );
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    throw const LanRemoteException(
      'Texteingabe wird von diesem Gerät nicht unterstützt. Bitte die '
      'On-Screen-Tastatur auf dem Gerät mit dem D-Pad bedienen.',
    );
  }

  @override
  Future<void> disconnect() async {
    _setConnected(false);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
    await _httpClient.close();
  }
}
