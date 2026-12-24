import 'dart:async';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Roku (ECP über HTTP, Standard-Port 8060):
/// Verbindungsprobe über `/query/device-info`, Tasten über
/// `/keypress/<Name>` und App-Start über `/launch/<id>`.
class RokuAdapter extends DeviceRemoteAdapter {
  final LanDevice device;
  final SmartHttpClient _http;

  // Roku-ECP braucht keine Zugangsdaten; der Parameter bleibt nur
  // für die einheitliche Adapter-Konstruktion bestehen.
  // ignore: unused_field
  final LanSecretStore? _secrets;

  bool _connected = false;
  final MediaInfo _media = MediaInfo.empty;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  RokuAdapter({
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
    supportsChannels: true,
    supportsPowerOff: true,
    supportsPlayback: true,
    supportsAppLaunch: true,
  );

  @override
  MediaInfo get currentMedia => _media;

  @override
  Stream<MediaInfo> get mediaStream => _mediaController.stream;

  @override
  Stream<bool> get connectionStream => _connectionController.stream;

  @override
  bool get isConnected => _connected;

  /// Effektiver Port: Geräte-Port oder ECP-Standard 8060.
  int get _port => device.port > 0 ? device.port : 8060;

  Uri _uri(String path) =>
      Uri.parse('http://${device.host.trim()}:$_port$path');

  void _requireConnected() {
    if (!_connected) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum Roku aufbauen.',
      );
    }
  }

  Future<SmartHttpResponse> _post(String path) async {
    final response = await _http.post(_uri(path));
    ensureSmartHttpOk(response, device.name);
    return response;
  }

  @override
  Future<void> connect() async {
    if (_connected) return;
    final response = await _http.get(_uri('/query/device-info'));
    ensureSmartHttpOk(response, device.name);
    _connected = true;
    if (!_connectionController.isClosed) _connectionController.add(true);
  }

  @override
  Future<void> disconnect() async {
    if (!_connected) return;
    _connected = false;
    if (!_connectionController.isClosed) _connectionController.add(false);
  }

  /// ECP-Tastennamen je einheitlicher RemoteKey.
  static const Map<RemoteKey, String> _keyNames = <RemoteKey, String>{
    RemoteKey.power: 'Power',
    RemoteKey.home: 'Home',
    RemoteKey.back: 'Back',
    RemoteKey.dpadUp: 'Up',
    RemoteKey.dpadDown: 'Down',
    RemoteKey.dpadLeft: 'Left',
    RemoteKey.dpadRight: 'Right',
    RemoteKey.select: 'Select',
    RemoteKey.volumeUp: 'VolumeUp',
    RemoteKey.volumeDown: 'VolumeDown',
    RemoteKey.mute: 'VolumeMute',
    RemoteKey.search: 'Search',
    RemoteKey.mediaPlayPause: 'Play',
    RemoteKey.channelUp: 'ChannelUp',
    RemoteKey.channelDown: 'ChannelDown',
  };

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    final name = _keyNames[key];
    if (name == null) {
      throw const LanRemoteException(
        'Diese Taste wird von Roku nicht unterstützt.',
      );
    }
    await _post('/keypress/$name');
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    for (final rune in text.runes) {
      final character = Uri.encodeComponent(String.fromCharCode(rune));
      await _post('/keypress/Lit_$character');
    }
  }

  @override
  Future<void> launchApp(String appId) async {
    _requireConnected();
    await _post('/launch/${Uri.encodeComponent(appId)}');
  }

  // refreshNowPlaying bleibt bewusst die Basis-Implementierung:
  // ECP liefert hier keinen Now-Playing-Stand, daher bleibt
  // currentMedia leer.

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
  }
}
