import 'dart:async';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für VLC über die HTTP-Oberfläche
/// (`/requests/status.xml`).
///
/// Authentifizierung: Secret `basic_auth` als `user:pass` wird
/// bevorzugt; sonst wird das Secret `password` mit leerem
/// Benutzernamen als Basic-Auth gesendet (VLC-Standard).
/// Die Lautstärke läuft auf der VLC-Skala 0–512 (256 ≈ 100 %).
class VlcAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;
  final LanSecretStore? secrets;

  String? _authHeader;
  int? _volume;
  bool _connected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  VlcAdapter({required this.device, SmartHttpClient? httpClient, this.secrets})
    : _http = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  int get _port => device.port > 0 ? device.port : 8080;

  Map<String, String> get _headers {
    final header = _authHeader;
    if (header == null || header.isEmpty) return const <String, String>{};
    return <String, String>{'Authorization': header};
  }

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsVolume: true,
    supportsNowPlaying: true,
    supportsPlayback: true,
  );

  @override
  MediaInfo get currentMedia => _media;

  @override
  Stream<MediaInfo> get mediaStream => _mediaController.stream;

  @override
  Stream<bool> get connectionStream => _connectionController.stream;

  @override
  bool get isConnected => _connected;

  void _requireConnected() {
    if (!_connected) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Gerät aufbauen.',
      );
    }
  }

  void _setConnected(bool connected) {
    _connected = connected;
    if (!_connectionController.isClosed) {
      _connectionController.add(connected);
    }
  }

  void _setMedia(MediaInfo media) {
    _media = media;
    if (!_mediaController.isClosed) _mediaController.add(media);
  }

  Future<void> _loadAuth() async {
    _authHeader = null;
    final secrets = this.secrets;
    if (secrets == null) return;
    final basicAuth = await secrets.loadSecret(device.id, 'basic_auth');
    if (basicAuth != null && basicAuth.isNotEmpty) {
      final separator = basicAuth.indexOf(':');
      if (separator >= 0) {
        _authHeader = basicAuthHeader(
          basicAuth.substring(0, separator),
          basicAuth.substring(separator + 1),
        );
        return;
      }
      // Ohne Trennzeichen wird der Eintrag als reines Passwort mit
      // leerem Benutzernamen behandelt.
      _authHeader = basicAuthHeader('', basicAuth);
      return;
    }
    final password = await secrets.loadSecret(device.id, 'password');
    if (password != null && password.isNotEmpty) {
      _authHeader = basicAuthHeader('', password);
    }
  }

  Future<SmartHttpResponse> _getStatus([
    Map<String, String> queryParameters = const <String, String>{},
  ]) async {
    final uri = Uri(
      scheme: 'http',
      host: device.host,
      port: _port,
      path: '/requests/status.xml',
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final response = await _http.get(uri, headers: _headers);
    ensureSmartHttpOk(response, device.name);
    return response;
  }

  int? _parseVolume(String body) {
    final match = RegExp(r'<volume>(\d+)</volume>').firstMatch(body);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  Future<void> _loadVolume() async {
    final response = await _getStatus();
    final volume = _parseVolume(response.body);
    if (volume != null) _volume = volume;
  }

  @override
  Future<void> connect() async {
    if (_connected) return;
    await _loadAuth();
    final response = await _getStatus();
    final volume = _parseVolume(response.body);
    if (volume != null) _volume = volume;
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.mediaPlayPause:
        await _getStatus(<String, String>{'command': 'pl_pause'});
      case RemoteKey.mediaNext:
        await _getStatus(<String, String>{'command': 'pl_next'});
      case RemoteKey.mediaPrev:
        await _getStatus(<String, String>{'command': 'pl_previous'});
      case RemoteKey.volumeUp:
        await _changeVolume(32);
      case RemoteKey.volumeDown:
        await _changeVolume(-32);
      case RemoteKey.mute:
        await _getStatus(<String, String>{'command': 'volume', 'val': '-1'});
      case RemoteKey.power:
      case RemoteKey.home:
      case RemoteKey.back:
      case RemoteKey.dpadUp:
      case RemoteKey.dpadDown:
      case RemoteKey.dpadLeft:
      case RemoteKey.dpadRight:
      case RemoteKey.select:
      case RemoteKey.search:
      case RemoteKey.channelUp:
      case RemoteKey.channelDown:
      case RemoteKey.space:
      case RemoteKey.delete:
        throw LanRemoteException('Diese Taste wird von VLC nicht unterstützt.');
    }
  }

  Future<void> _changeVolume(int delta) async {
    await _loadVolume();
    final current = _volume ?? 256;
    final next = (current + delta).clamp(0, 512);
    await _getStatus(<String, String>{'command': 'volume', 'val': '$next'});
    _volume = next;
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    _requireConnected();
    final seconds = delta.inSeconds;
    final sign = seconds < 0 ? '-' : '+';
    final value = '$sign${seconds.abs()}s';
    await _getStatus(<String, String>{'command': 'seek', 'val': value});
  }

  static String _decodeXmlEntities(String value) {
    return value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async {
    _requireConnected();
    final response = await _getStatus();
    final volume = _parseVolume(response.body);
    if (volume != null) _volume = volume;
    final match = RegExp(r'<info name="filename">([^<]+)</info>')
        .firstMatch(response.body);
    final filename = match?.group(1)?.trim();
    final media = (filename != null && filename.isNotEmpty)
        ? MediaInfo(
            appLabel: 'VLC',
            textFieldLabel: _decodeXmlEntities(filename),
          )
        : MediaInfo.empty;
    _setMedia(media);
    return media;
  }

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird von VLC nicht unterstützt.',
    );
  }

  @override
  Future<void> disconnect() async {
    if (_connected) _setConnected(false);
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
  }
}
