import 'dart:async';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Panasonic VIERA (LAN-SOAP, `p00NetworkControl`).
///
/// Basis ist `http://<host>:1060` (Geräte-Port, sonst 1060).
/// Tasten werden per SOAP `X_SendKey` an
/// `/upnp/control/mrRenderer/control` gesendet. Die Verbindung
/// gilt als aufgebaut, sobald der TV unter `GET /` antwortet
/// (Status < 500; IO-Fehler meldet der Transport bereits auf
/// Deutsch).
class PanasonicAdapter extends DeviceRemoteAdapter {
  /// Zugehöriges LAN-Gerät (Host/Port/Name).
  final LanDevice device;

  final SmartHttpClient _httpClient;

  bool _isConnected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  // Der Geheimnis-Speicher wird für künftige VIERA-Auth-Verfahren
  // bereits durchgereicht, ist aktuell aber ohne Verwendung.
  PanasonicAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    LanSecretStore? secrets,
  }) : _httpClient = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  /// VIERA-Tastencodes je Remote-Taste.
  static const Map<RemoteKey, String> _keyCodes = <RemoteKey, String>{
    RemoteKey.power: 'NRC_POWER-ONOFF',
    RemoteKey.home: 'NRC_HOME-ONOFF',
    RemoteKey.back: 'NRC_BACK-ONOFF',
    RemoteKey.dpadUp: 'NRC_UP-ONOFF',
    RemoteKey.dpadDown: 'NRC_DOWN-ONOFF',
    RemoteKey.dpadLeft: 'NRC_LEFT-ONOFF',
    RemoteKey.dpadRight: 'NRC_RIGHT-ONOFF',
    RemoteKey.select: 'NRC_OK-ONOFF',
    RemoteKey.volumeUp: 'NRC_VOLUP-ONOFF',
    RemoteKey.volumeDown: 'NRC_VOLDN-ONOFF',
    RemoteKey.mute: 'NRC_MUTE-ONOFF',
    RemoteKey.channelUp: 'NRC_CHUP-ONOFF',
    RemoteKey.channelDown: 'NRC_CHDOWN-ONOFF',
    RemoteKey.mediaPlayPause: 'NRC_PLAY-ONOFF',
    RemoteKey.mediaNext: 'NRC_FF-ONOFF',
    RemoteKey.mediaPrev: 'NRC_REW-ONOFF',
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

  /// Effektiver Port: Geräte-Port, sonst der VIERA-Port 1060.
  int get _port => device.port > 0 ? device.port : 1060;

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

  @override
  Future<void> connect() async {
    if (_isConnected) return;
    // Erreichbarkeit zählt: Erst ab HTTP 500 gilt die Verbindung
    // als gescheitert (auch 404 heißt: Der TV antwortet).
    final response = await _httpClient.get(_uri('/'));
    if (response.statusCode >= 500) {
      throw LanRemoteException(
        '„${device.name}“ meldet einen Fehler '
        '(HTTP ${response.statusCode}).',
      );
    }
    _media = MediaInfo.empty;
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    final code = _keyCodes[key];
    if (code == null) {
      throw const LanRemoteException(
        'Diese Taste wird von diesem Gerät nicht unterstützt.',
      );
    }
    final headers = <String, String>{
      'Content-Type': 'text/xml; charset=utf-8',
      'SOAPAction': '"urn:panasonic-com:service:p00NetworkControl:1#X_SendKey"',
    };
    final body =
        '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body>'
        '<u:X_SendKey xmlns:u="urn:panasonic-com:service:p00NetworkControl:1">'
        '<X_KeyEvent>$code</X_KeyEvent>'
        '</u:X_SendKey>'
        '</s:Body>'
        '</s:Envelope>';
    final response = await _httpClient.post(
      _uri('/upnp/control/mrRenderer/control'),
      headers: headers,
      body: body,
      contentType: 'text/xml; charset=utf-8',
    );
    ensureSmartHttpOk(response, device.name);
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
