import 'dart:async';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für einen Plex-Client über die lokale
/// `/player/playback/*`-API. Das Token wird – falls hinterlegt –
/// unter dem Schlüssel `token` gelesen und sowohl als Kopf
/// `X-Plex-Token` als auch als Query-Parameter gesendet.
class PlexAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;
  final LanSecretStore? secrets;

  String? _token;
  int _commandId = 0;
  bool _muted = false;
  bool _connected = false;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  PlexAdapter({required this.device, SmartHttpClient? httpClient, this.secrets})
    : _http = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  int get _port => device.port > 0 ? device.port : 32400;

  Map<String, String> get _headers {
    final token = _token;
    if (token == null || token.isEmpty) return const <String, String>{};
    return <String, String>{'X-Plex-Token': token};
  }

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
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

  Future<SmartHttpResponse> _getPlayback(
    String command, {
    Map<String, String> extraQuery = const <String, String>{},
  }) async {
    _commandId += 1;
    final query = <String, String>{
      if (_token != null && _token!.isNotEmpty) 'X-Plex-Token': _token!,
      'commandID': '$_commandId',
      ...extraQuery,
    };
    final uri = Uri(
      scheme: 'http',
      host: device.host,
      port: _port,
      path: '/player/playback/$command',
      queryParameters: query,
    );
    return _http.get(uri, headers: _headers);
  }

  Future<SmartHttpResponse> _getPlaybackOk(
    String command, {
    Map<String, String> extraQuery = const <String, String>{},
  }) async {
    final response = await _getPlayback(command, extraQuery: extraQuery);
    ensureSmartHttpOk(response, device.name);
    return response;
  }

  @override
  Future<void> connect() async {
    if (_connected) return;
    _token = await secrets?.loadSecret(device.id, 'token');
    _commandId = 0;
    final response = await _getPlayback('getState');
    // Plex antwortet mit 404, solange kein Client aktiv ist (nichts
    // wird wiedergegeben). Das ist kein Fehler des Servers, sondern
    // ein Hinweis an den Nutzer – deshalb hier eine eigene Meldung
    // statt „Dienst nicht gefunden“ aus ensureSmartHttpOk.
    if (response.statusCode == 404) {
      throw const LanRemoteException(
        'Kein aktiver Plex-Client (nichts wird wiedergegeben).',
      );
    }
    ensureSmartHttpOk(response, device.name);
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.dpadUp:
        await _getPlaybackOk('moveUp');
      case RemoteKey.dpadDown:
        await _getPlaybackOk('moveDown');
      case RemoteKey.dpadLeft:
        await _getPlaybackOk('moveLeft');
      case RemoteKey.dpadRight:
        await _getPlaybackOk('moveRight');
      case RemoteKey.select:
        await _getPlaybackOk('select');
      case RemoteKey.back:
        await _getPlaybackOk('back');
      case RemoteKey.home:
        // Plex kennt kein Home-Kommando; das Hauptmenü ist der
        // nächstgelegene Ersatz.
        await _getPlaybackOk('menu');
      case RemoteKey.mediaPlayPause:
        await _getPlaybackOk('playpause');
      case RemoteKey.mediaNext:
        await _getPlaybackOk('skipNext');
      case RemoteKey.mediaPrev:
        await _getPlaybackOk('skipPrevious');
      case RemoteKey.volumeUp:
        await _changeVolume(10);
      case RemoteKey.volumeDown:
        await _changeVolume(-10);
      case RemoteKey.mute:
        final nextMuted = !_muted;
        await _getPlaybackOk(
          'setMute',
          extraQuery: <String, String>{'level': nextMuted ? '1' : '0'},
        );
        _muted = nextMuted;
      case RemoteKey.power:
      case RemoteKey.search:
      case RemoteKey.channelUp:
      case RemoteKey.channelDown:
      case RemoteKey.space:
      case RemoteKey.delete:
        throw LanRemoteException(
          'Diese Taste wird vom Plex-Client nicht unterstützt.',
        );
    }
  }

  Future<void> _changeVolume(int delta) async {
    final state = await _getPlaybackOk('getState');
    final match = RegExp(r'volume="(\d+)"').firstMatch(state.body);
    final current = match == null ? 50 : (int.tryParse(match.group(1)!) ?? 50);
    final next = (current + delta).clamp(0, 100);
    await _getPlaybackOk(
      'setVolume',
      extraQuery: <String, String>{'level': '$next'},
    );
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
    final state = await _getPlaybackOk('getState');
    // Titel aus dem aktiven <Video>- oder <Track>-Element lesen.
    var match = RegExp(r'<(?:Video|Track)\b[^>]*\btitle="([^"]*)"')
        .firstMatch(state.body);
    match ??= RegExp(r'\btitle="([^"]*)"').firstMatch(state.body);
    final title = match?.group(1)?.trim();
    final media = (title != null && title.isNotEmpty)
        ? MediaInfo(appLabel: 'Plex', textFieldLabel: _decodeXmlEntities(title))
        : MediaInfo.empty;
    _setMedia(media);
    return media;
  }

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird vom Plex-Client nicht unterstützt.',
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
