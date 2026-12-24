import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Kodi (JSON-RPC über HTTP POST `/jsonrpc`,
/// Standard-Port 8080). Zugang erfolgt optional per Basic-Auth
/// aus dem Secret `basic_auth` im Format `user:pass`.
class KodiAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;
  final LanSecretStore? _secrets;

  bool _connected = false;
  MediaInfo _media = MediaInfo.empty;
  int? _playerId;
  int _nextId = 1;
  String? _authHeader;
  bool _authLoaded = false;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  KodiAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    LanSecretStore? secrets,
  }) : _http = httpClient ?? IoSmartHttpClient(),
       // ignore: prefer_initializing_formals
       _secrets = secrets;

  @override
  String get deviceId => device.id;

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsKeyboard: true,
    supportsVolume: true,
    supportsPowerOff: true,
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

  /// Effektiver Port: Geräte-Port oder Kodi-Standard 8080.
  int get _port => device.port > 0 ? device.port : 8080;

  Uri _uri(String path) =>
      Uri.parse('http://${device.host.trim()}:$_port$path');

  void _requireConnected() {
    if (!_connected) {
      throw LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zu '
        '„${device.name}“ aufbauen.',
      );
    }
  }

  /// Basic-Auth einmalig aus dem Secret-Speicher laden; das
  /// Secret hat das Format `user:pass` (Trennung am ersten `:`).
  Future<void> _ensureAuth() async {
    if (_authLoaded) return;
    _authLoaded = true;
    final secret = await _secrets?.loadSecret(device.id, 'basic_auth');
    if (secret == null || secret.isEmpty) return;
    final separator = secret.indexOf(':');
    if (separator < 0) {
      _authHeader = basicAuthHeader(secret, '');
    } else {
      _authHeader = basicAuthHeader(
        secret.substring(0, separator),
        secret.substring(separator + 1),
      );
    }
  }

  /// JSON-RPC-Aufruf; liefert das `result`-Feld der Antwort und
  /// wandelt Fehler in eine deutsche [LanRemoteException] um.
  Future<dynamic> _rpc(
    String method, [
    Map<String, Object?> params = const <String, Object?>{},
  ]) async {
    await _ensureAuth();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Authorization': ?_authHeader,
    };
    final body = jsonEncode(<String, Object?>{
      'jsonrpc': '2.0',
      'id': _nextId++,
      'method': method,
      'params': params,
    });
    final response = await _http.post(
      _uri('/jsonrpc'),
      headers: headers,
      body: body,
      contentType: 'application/json',
    );
    ensureSmartHttpOk(response, device.name);
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw LanRemoteException(
        'Ungültige Antwort von „${device.name}“.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw LanRemoteException(
        'Ungültige Antwort von „${device.name}“.',
      );
    }
    if (decoded.containsKey('error')) {
      final error = decoded['error'];
      final message = error is Map
          ? (error['message']?.toString() ?? 'Unbekannter Fehler')
          : 'Unbekannter Fehler';
      throw LanRemoteException('Kodi meldet einen Fehler: $message');
    }
    return decoded['result'];
  }

  /// Aktiven Player per RPC ermitteln (`null`, wenn keiner läuft).
  Future<int?> _queryActivePlayerId() async {
    final result = await _rpc(
      'Player.GetActivePlayers',
      const <String, Object?>{},
    );
    if (result is List && result.isNotEmpty) {
      final first = result.first;
      if (first is Map) {
        final playerId = first['playerid'];
        if (playerId is num) return playerId.toInt();
      }
    }
    return null;
  }

  /// Aktive Player-ID laden und cachen (Standard 1).
  Future<int> _loadActivePlayerId() async {
    final playerId = await _queryActivePlayerId() ?? 1;
    _playerId = playerId;
    return playerId;
  }

  Future<int> _activePlayerId() async =>
      _playerId ?? await _loadActivePlayerId();

  @override
  Future<void> connect() async {
    if (_connected) return;
    await _rpc('JSONRPC.Version', const <String, Object?>{});
    await _loadActivePlayerId();
    _connected = true;
    if (!_connectionController.isClosed) _connectionController.add(true);
  }

  @override
  Future<void> disconnect() async {
    _playerId = null;
    if (!_connected) return;
    _connected = false;
    if (!_connectionController.isClosed) _connectionController.add(false);
  }

  /// Lautstärke um [delta] ändern (Kodi-Schritte von 5, 0–100).
  Future<void> _changeVolume(int delta) async {
    final result = await _rpc('Application.GetProperties', <String, Object?>{
      'properties': <String>['volume'],
    });
    var current = 0;
    if (result is Map) {
      final volume = result['volume'];
      if (volume is num) current = volume.toInt();
    } else if (result is num) {
      current = result.toInt();
    }
    final next = (current + delta).clamp(0, 100);
    await _rpc('Application.SetVolume', <String, Object?>{
      'volume': next,
    });
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.dpadUp:
        await _rpc('Input.Up');
      case RemoteKey.dpadDown:
        await _rpc('Input.Down');
      case RemoteKey.dpadLeft:
        await _rpc('Input.Left');
      case RemoteKey.dpadRight:
        await _rpc('Input.Right');
      case RemoteKey.select:
        await _rpc('Input.Select');
      case RemoteKey.back:
        await _rpc('Input.Back');
      case RemoteKey.home:
        await _rpc('Input.Home');
      case RemoteKey.volumeUp:
        await _changeVolume(5);
      case RemoteKey.volumeDown:
        await _changeVolume(-5);
      case RemoteKey.mute:
        await _rpc('Application.SetMute', <String, Object?>{
          'mute': 'toggle',
        });
      case RemoteKey.power:
        await _rpc('System.Shutdown');
      case RemoteKey.mediaPlayPause:
        await _rpc('Player.PlayPause', <String, Object?>{
          'playerid': await _activePlayerId(),
        });
      case RemoteKey.mediaNext:
        await _rpc('Player.PlayNext', <String, Object?>{
          'playerid': await _activePlayerId(),
        });
      case RemoteKey.mediaPrev:
        await _rpc('Player.PlayPrevious', <String, Object?>{
          'playerid': await _activePlayerId(),
        });
      case RemoteKey.search:
      case RemoteKey.channelUp:
      case RemoteKey.channelDown:
      case RemoteKey.space:
      case RemoteKey.delete:
        throw const LanRemoteException(
          'Diese Taste wird von Kodi nicht unterstützt.',
        );
    }
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    if (text.isEmpty) return;
    await _rpc('Input.SendText', <String, Object?>{
      'text': text,
      'done': true,
    });
  }

  @override
  Future<void> seekRelative(Duration delta) async {
    _requireConnected();
    await _rpc('Player.Seek', <String, Object?>{
      'playerid': await _activePlayerId(),
      'value': delta.isNegative ? 'smallbackward' : 'smallforward',
    });
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async {
    final playerId = await _queryActivePlayerId();
    if (playerId == null) {
      _media = MediaInfo.empty;
      if (!_mediaController.isClosed) _mediaController.add(_media);
      return _media;
    }
    _playerId = playerId;
    final result = await _rpc('Player.GetItem', <String, Object?>{
      'playerid': playerId,
      'properties': <String>['title', 'label', 'file'],
    });
    Map<dynamic, dynamic> item = <dynamic, dynamic>{};
    if (result is Map) {
      final inner = result['item'];
      item = inner is Map ? inner : result;
    }
    final title = item['title'] ?? item['label'] ?? item['file'];
    _media = MediaInfo(
      appLabel: 'Kodi',
      textFieldLabel: title?.toString(),
    );
    if (!_mediaController.isClosed) _mediaController.add(_media);
    return _media;
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
  }
}
