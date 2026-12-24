import 'dart:async';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Sonos über UPnP/SOAP (AVTransport und
/// RenderingControl auf Port 1400).
class SonosAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;

  /// Wird für eine einheitliche Konstruktion aller HTTP-Adapter
  /// akzeptiert; Sonos benötigt keine Zugangsdaten.
  final LanSecretStore? secrets;

  bool _connected = false;
  int? _volume;
  bool _muted = false;
  String? _transportState;
  MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  SonosAdapter({
    required this.device,
    SmartHttpClient? httpClient,
    this.secrets,
  }) : _http = httpClient ?? IoSmartHttpClient();

  @override
  String get deviceId => device.id;

  int get _port => device.port > 0 ? device.port : 1400;

  static const String _avTransportPath = '/MediaRenderer/AVTransport/Control';
  static const String _renderingControlPath =
      '/MediaRenderer/RenderingControl/Control';
  static const String _avTransportService =
      'urn:schemas-upnp-org:service:AVTransport:1';
  static const String _renderingControlService =
      'urn:schemas-upnp-org:service:RenderingControl:1';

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

  Future<SmartHttpResponse> _soap({
    required String path,
    required String service,
    required String action,
    String inner = '',
  }) async {
    final uri = Uri(scheme: 'http', host: device.host, port: _port, path: path);
    final body =
        '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body>'
        '<u:$action xmlns:u="$service">'
        '<InstanceID>0</InstanceID>'
        '$inner'
        '</u:$action>'
        '</s:Body>'
        '</s:Envelope>';
    final response = await _http.post(
      uri,
      headers: <String, String>{
        'Content-Type': 'text/xml; charset="utf-8"',
        'SOAPAction': '"$service#$action"',
      },
      body: body,
      contentType: 'text/xml; charset="utf-8"',
    );
    ensureSmartHttpOk(response, device.name);
    return response;
  }

  static String? _tagValue(String body, String tag) {
    final match = RegExp('<$tag>([^<]*)</$tag>').firstMatch(body);
    return match?.group(1)?.trim();
  }

  Future<String?> _loadTransportState() async {
    final response = await _soap(
      path: _avTransportPath,
      service: _avTransportService,
      action: 'GetTransportInfo',
    );
    final state = _tagValue(response.body, 'CurrentTransportState');
    if (state != null && state.isNotEmpty) _transportState = state;
    return _transportState;
  }

  Future<int?> _loadVolume() async {
    final response = await _soap(
      path: _renderingControlPath,
      service: _renderingControlService,
      action: 'GetVolume',
    );
    final value = int.tryParse(_tagValue(response.body, 'CurrentVolume') ?? '');
    if (value != null) _volume = value;
    return _volume;
  }

  Future<bool> _loadMuted() async {
    final response = await _soap(
      path: _renderingControlPath,
      service: _renderingControlService,
      action: 'GetMute',
    );
    final raw = (_tagValue(response.body, 'CurrentMute') ?? '').toLowerCase();
    _muted = raw == '1' || raw == 'true';
    return _muted;
  }

  @override
  Future<void> connect() async {
    if (_connected) return;
    await _loadTransportState();
    // Lautstärke/Mute sind Komfort-Informationen: Schlagen sie fehl,
    // bleibt die Steuerung trotzdem nutzbar.
    try {
      await _loadVolume();
    } catch (_) {
      // Bewusst ignoriert (siehe oben).
    }
    try {
      await _loadMuted();
    } catch (_) {
      // Bewusst ignoriert (siehe oben).
    }
    _setConnected(true);
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.mediaPlayPause:
        final state = await _loadTransportState();
        if (state == 'PLAYING') {
          await _soap(
            path: _avTransportPath,
            service: _avTransportService,
            action: 'Pause',
          );
        } else {
          await _soap(
            path: _avTransportPath,
            service: _avTransportService,
            action: 'Play',
            inner: '<Speed>1</Speed>',
          );
        }
      case RemoteKey.mediaNext:
        await _soap(
          path: _avTransportPath,
          service: _avTransportService,
          action: 'Next',
        );
      case RemoteKey.mediaPrev:
        await _soap(
          path: _avTransportPath,
          service: _avTransportService,
          action: 'Previous',
        );
      case RemoteKey.volumeUp:
        await _changeVolume(5);
      case RemoteKey.volumeDown:
        await _changeVolume(-5);
      case RemoteKey.mute:
        final muted = await _loadMuted();
        final next = !muted;
        await _soap(
          path: _renderingControlPath,
          service: _renderingControlService,
          action: 'SetMute',
          inner:
              '<Channel>Master</Channel>'
              '<DesiredMute>${next ? 1 : 0}</DesiredMute>',
        );
        _muted = next;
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
        throw LanRemoteException(
          'Diese Taste wird von Sonos nicht unterstützt.',
        );
    }
  }

  Future<void> _changeVolume(int delta) async {
    final current = await _loadVolume() ?? _volume ?? 50;
    final next = (current + delta).clamp(0, 100);
    await _soap(
      path: _renderingControlPath,
      service: _renderingControlService,
      action: 'SetVolume',
      inner:
          '<Channel>Master</Channel>'
          '<DesiredVolume>$next</DesiredVolume>',
    );
    _volume = next;
  }

  static String _decodeXmlEntities(String value) {
    // &amp; zuletzt ersetzen, damit keine doppelte Dekodierung folgt.
    return value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  static String? _extractTitle(String body) {
    final pattern = RegExp(r'<dc:title>([^<]+)</dc:title>');
    final direct = pattern.firstMatch(body);
    if (direct != null) {
      return _decodeXmlEntities(direct.group(1)!).trim();
    }
    // UPnP-Geräte betten die DIDL-Lite-Metadaten escaped ein
    // (&lt;dc:title&gt;…); nach einmaliger Dekodierung passt das
    // Muster auch dort. Der Titel ist dann bereits dekodiert.
    final decoded = _decodeXmlEntities(body);
    final escaped = pattern.firstMatch(decoded);
    return escaped?.group(1)?.trim();
  }

  @override
  Future<MediaInfo> refreshNowPlaying() async {
    _requireConnected();
    final response = await _soap(
      path: _avTransportPath,
      service: _avTransportService,
      action: 'GetCurrentTrackMetaData',
    );
    final title = _extractTitle(response.body);
    final media = (title != null && title.isNotEmpty)
        ? MediaInfo(appLabel: 'Sonos', textFieldLabel: title)
        : MediaInfo.empty;
    _setMedia(media);
    return media;
  }

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird von Sonos nicht unterstützt.',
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
