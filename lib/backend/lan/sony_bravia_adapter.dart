import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Sony BRAVIA (REST/JSON-RPC + IRCC-SOAP).
///
/// Steuerung über `POST /sony/system` und `POST /sony/avContent`
/// (JSON-RPC) sowie `POST /sony/IRCC` (SOAP `X_SendKey`). Falls ein
/// PSK im Geheimnis-Speicher unter dem Schlüssel `psk` hinterlegt
/// ist, wird er als Kopf `X-Auth-PSK` mitgesendet. Die
/// IRCC-Tastencodes sind die bekannten Sony-Codes (Base64) – sie
/// sind modellübergreifend stabil, können aber je nach Modell
/// einzelne Tasten nicht kennen.
///
/// Texteingabe ist in der Basisklasse abstrakt; sie wird hier
/// ehrlich mit einer deutschen [LanRemoteException] abgelehnt.
class SonyBraviaAdapter extends DeviceRemoteAdapter {
  /// Zugehöriges LAN-Gerät (Host/Port/Name).
  final LanDevice device;

  final SmartHttpClient _httpClient;

  /// Geheimnis-Speicher (z. B. PSK unter dem Schlüssel `psk`).
  final LanSecretStore? secrets;

  bool _isConnected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  SonyBraviaAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    this.secrets,
  }) : _httpClient = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  /// Sony-IRCC-Codes (bekannte Tabelle) je Remote-Taste.
  static const Map<RemoteKey, String> _irccCodes = <RemoteKey, String>{
    RemoteKey.power: 'AAAAAQAAAAEAAAAVAw==',
    RemoteKey.home: 'AAAAAQAAAAEAAAAJaA==',
    RemoteKey.back: 'AAAAAQAAAAEAAABiAA==',
    RemoteKey.dpadUp: 'AAAAAQAAAAEAAABPAA==',
    RemoteKey.dpadDown: 'AAAAAQAAAAEAAABQAA==',
    RemoteKey.dpadLeft: 'AAAAAQAAAAEAAABNAA==',
    RemoteKey.dpadRight: 'AAAAAQAAAAEAAABOAA==',
    RemoteKey.select: 'AAAAAQAAAAEAAABlAA==',
    RemoteKey.volumeUp: 'AAAAAQAAAAEAAAASAQ==',
    RemoteKey.volumeDown: 'AAAAAQAAAAEAAAATAA==',
    RemoteKey.mute: 'AAAAAQAAAAEAAAAXAw==',
    RemoteKey.channelUp: 'AAAAAQAAAAEAAAAdAA==',
    RemoteKey.channelDown: 'AAAAAQAAAAEAAABZAA==',
    RemoteKey.mediaPlayPause: 'AAAAAgAAAJcAAAAaAw==',
  };

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsVolume: true,
    supportsChannels: true,
    supportsPowerOff: true,
    supportsPlayback: true,
    supportsDiscreteInputs: true,
    discreteInputs: <String>['HDMI1', 'HDMI2', 'TV'],
  );

  @override
  MediaInfo get currentMedia => _media;

  @override
  Stream<MediaInfo> get mediaStream => _mediaController.stream;

  @override
  Stream<bool> get connectionStream => _connectionController.stream;

  @override
  bool get isConnected => _isConnected;

  /// Effektiver Port: Geräte-Port, sonst der Sony-Standard 80.
  int get _port => device.port > 0 ? device.port : 80;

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

  /// Kopf mit PSK, falls ein Geheimnis `psk` hinterlegt ist.
  Future<Map<String, String>> _pskHeaders() async {
    final headers = <String, String>{};
    final psk = await secrets?.loadSecret(device.id, 'psk');
    if (psk != null && psk.isNotEmpty) {
      headers['X-Auth-PSK'] = psk;
    }
    return headers;
  }

  /// JSON-RPC an `system`/`avContent`; prüft HTTP-Status und das
  /// `error`-Feld der Antwort (Sony liefert Fehler als
  /// `[code, message, ...]`).
  Future<Map<String, dynamic>?> _rpc(
    String service,
    String method,
    List<Object?> params,
  ) async {
    final headers = await _pskHeaders();
    headers['Content-Type'] = 'application/json';
    final body = jsonEncode(<String, Object?>{
      'method': method,
      'params': params,
      'id': 1,
      'version': '1.0',
    });
    final response = await _httpClient.post(
      _uri('/sony/$service'),
      headers: headers,
      body: body,
      contentType: 'application/json',
    );
    ensureSmartHttpOk(response, device.name);
    if (response.body.trim().isEmpty) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      // Keine JSON-Antwort – der HTTP-Status war bereits ok.
      return null;
    }
    if (decoded is Map<String, dynamic> && decoded['error'] != null) {
      final error = decoded['error'];
      String detail = 'Unbekannter Fehler des TVs.';
      if (error is List && error.length > 1) {
        detail = '${error[1]}';
      } else if (error is Map && error['message'] != null) {
        detail = '${error['message']}';
      } else if (error != null) {
        detail = '$error';
      }
      throw LanRemoteException('„${device.name}“ meldet einen Fehler: $detail');
    }
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  @override
  Future<void> connect() async {
    if (_isConnected) return;
    await _rpc('system', 'getPowerStatus', const <Object?>[]);
    _media = MediaInfo.empty;
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    final code = _irccCodes[key];
    if (code == null) {
      throw const LanRemoteException(
        'Diese Taste wird von diesem Gerät nicht unterstützt.',
      );
    }
    final headers = await _pskHeaders();
    headers['Content-Type'] = 'text/xml; charset=utf-8';
    headers['SOAPAction'] = '"urn:schemas-sony-com:service:IRCC:1#X_SendKey"';
    final body =
        '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body>'
        '<u:X_SendKey xmlns:u="urn:schemas-sony-com:service:IRCC:1">'
        '<Value>$code</Value>'
        '</u:X_SendKey>'
        '</s:Body>'
        '</s:Envelope>';
    final response = await _httpClient.post(
      _uri('/sony/IRCC'),
      headers: headers,
      body: body,
      contentType: 'text/xml; charset=utf-8',
    );
    ensureSmartHttpOk(response, device.name);
  }

  @override
  Future<void> selectInput(String inputId) async {
    _requireConnected();
    final uri = inputId.contains(':')
        ? inputId
        : 'extinput:${inputId.toLowerCase()}';
    await _rpc('avContent', 'setPlayContent', <Object?>[
      <String, Object?>{'uri': uri},
    ]);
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
