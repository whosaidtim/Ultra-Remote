import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Jellyfin über die REST-API des Servers.
///
/// Es wird die erste Sitzung gewählt, die ferngesteuert werden darf
/// („SupportsRemoteControl“); Befehle laufen dann über die
/// `/Sessions/{id}/Remote/Control/*`-Endpunkte. Das Token wird –
/// falls hinterlegt – unter dem Schlüssel `token` gelesen und als
/// Kopf `X-Emby-Token` gesendet.
class JellyfinAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;
  final LanSecretStore? secrets;

  String? _token;
  String? _sessionId;
  String? _deviceId;
  int? _volumeLevel;
  bool _isMuted = false;
  bool _connected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  JellyfinAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    this.secrets,
  }) : _http = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  int get _port => device.port > 0 ? device.port : 8096;

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    return Uri(
      scheme: 'http',
      host: device.host,
      port: _port,
      path: path,
      queryParameters: queryParameters,
    );
  }

  Map<String, String> get _tokenHeaders {
    final token = _token;
    if (token == null || token.isEmpty) return const <String, String>{};
    return <String, String>{'X-Emby-Token': token};
  }

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsKeyboard: true,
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

  Future<List<Map<String, dynamic>>> _loadSessions() async {
    final response = await _http.get(_uri('/Sessions'), headers: _tokenHeaders);
    ensureSmartHttpOk(response, device.name);
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const LanRemoteException(
        'Die Antwort von Jellyfin konnte nicht gelesen werden.',
      );
    }
    return decoded.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  Map<String, dynamic> _pickSession(List<Map<String, dynamic>> sessions) {
    for (final session in sessions) {
      if (session['SupportsRemoteControl'] == true) return session;
    }
    if (sessions.isNotEmpty) return sessions.first;
    throw const LanRemoteException(
      'Keine fernsteuerbare Jellyfin-Sitzung gefunden. Bitte am Client '
      'die Fernbedienung erlauben.',
    );
  }

  void _applySession(Map<String, dynamic> session) {
    _sessionId = session['Id']?.toString();
    _deviceId = session['DeviceId']?.toString();
    final volume = session['VolumeLevel'];
    if (volume is num) _volumeLevel = volume.toInt();
    _isMuted = session['IsMuted'] == true;
  }

  Map<String, dynamic> _findCurrentSession(
    List<Map<String, dynamic>> sessions,
  ) {
    for (final session in sessions) {
      if (session['Id']?.toString() == _sessionId) return session;
    }
    for (final session in sessions) {
      if (session['DeviceId']?.toString() == _deviceId) return session;
    }
    return _pickSession(sessions);
  }

  Future<void> _postControl(String path, Map<String, Object?> body) async {
    _requireConnected();
    final sessionId = _sessionId;
    if (sessionId == null || sessionId.isEmpty) {
      throw const LanRemoteException(
        'Keine fernsteuerbare Jellyfin-Sitzung gefunden. Bitte am Client '
        'die Fernbedienung erlauben.',
      );
    }
    final response = await _http.post(
      _uri('/Sessions/$sessionId$path'),
      headers: <String, String>{
        ..._tokenHeaders,
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
      contentType: 'application/json',
    );
    ensureSmartHttpOk(response, device.name);
  }

  @override
  Future<void> connect() async {
    if (_connected) return;
    _token = await secrets?.loadSecret(device.id, 'token');

    final info = await _http.get(_uri('/System/Info/Public'));
    ensureSmartHttpOk(info, device.name);

    final session = _pickSession(await _loadSessions());
    _applySession(session);
    if (_sessionId == null || _sessionId!.isEmpty) {
      throw const LanRemoteException(
        'Keine fernsteuerbare Jellyfin-Sitzung gefunden. Bitte am Client '
        'die Fernbedienung erlauben.',
      );
    }
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.mediaPlayPause:
        await _postControl('/Remote/Control/Playstate', <String, Object?>{
          'Command': 'PlayPause',
        });
      case RemoteKey.mediaNext:
        await _postControl('/Remote/Control/Playstate', <String, Object?>{
          'Command': 'NextTrack',
        });
      case RemoteKey.mediaPrev:
        await _postControl('/Remote/Control/Playstate', <String, Object?>{
          'Command': 'PreviousTrack',
        });
      case RemoteKey.dpadUp:
        await _sendKeyName('Up');
      case RemoteKey.dpadDown:
        await _sendKeyName('Down');
      case RemoteKey.dpadLeft:
        await _sendKeyName('Left');
      case RemoteKey.dpadRight:
        await _sendKeyName('Right');
      case RemoteKey.select:
        await _sendKeyName('Enter');
      case RemoteKey.back:
        await _sendKeyName('Back');
      case RemoteKey.home:
        await _sendKeyName('Home');
      case RemoteKey.volumeUp:
        await _changeVolume(5);
      case RemoteKey.volumeDown:
        await _changeVolume(-5);
      case RemoteKey.mute:
        final command = _isMuted ? 'Unmute' : 'Mute';
        await _postControl('/Remote/Control/Playstate', <String, Object?>{
          'Command': command,
        });
        _isMuted = !_isMuted;
      case RemoteKey.power:
      case RemoteKey.search:
      case RemoteKey.channelUp:
      case RemoteKey.channelDown:
      case RemoteKey.space:
      case RemoteKey.delete:
        throw LanRemoteException(
          'Diese Taste wird von Jellyfin nicht unterstützt.',
        );
    }
  }

  Future<void> _sendKeyName(String name) {
    return _postControl('/Remote/Control/SendKey', <String, Object?>{
      'Key': name,
    });
  }

  Future<void> _changeVolume(int delta) async {
    final session = _findCurrentSession(await _loadSessions());
    _applySession(session);
    final current = _volumeLevel ?? 50;
    final next = (current + delta).clamp(0, 100);
    await _postControl('/Remote/Control/SetVolume', <String, Object?>{
      'Volume': next,
    });
    _volumeLevel = next;
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    _requireConnected();
    await _postControl('/Remote/Control/Playstate', <String, Object?>{
      'Command': 'Seek',
      'SeekPositionTicks': delta.inMicroseconds * 10,
    });
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    await _postControl('/Remote/Control/SendString', <String, Object?>{
      'String': text,
    });
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async {
    _requireConnected();
    final session = _findCurrentSession(await _loadSessions());
    _applySession(session);
    final item = session['NowPlayingItem'];
    String? name;
    if (item is Map<String, dynamic>) {
      name = item['Name']?.toString();
    }
    // PlayState.IsPaused ist Teil der Antwort, wird für die
    // Now-Playing-Anzeige aber nicht benötigt.
    final media = (name != null && name.trim().isNotEmpty)
        ? MediaInfo(appLabel: 'Jellyfin', textFieldLabel: name)
        : MediaInfo.empty;
    _setMedia(media);
    return media;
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
