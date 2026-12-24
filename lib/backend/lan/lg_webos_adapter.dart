import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für LG webOS TVs (SSAP über WebSocket).
///
/// Der TV erwartet eine `register`-Nachricht und zeigt bei der
/// ersten Kopplung einen Bestätigungsdialog. Der dabei erhaltene
/// `client-key` wird im [LanSecretStore] abgelegt und bei späteren
/// Verbindungen wieder mitgesendet.
class LgWebOsAdapter extends DeviceRemoteAdapter {
  final LanDevice device;

  final LanWebSocketConnector _connector;

  /// Ablage der Kopplungs-Geheimwerte (optional, für Tests).
  final LanSecretStore? secrets;

  /// Wartezeit auf die Bestätigung der Kopplung am TV.
  final Duration connectTimeout;

  LanWebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Completer<String?>? _registerCompleter;
  String? _sentClientKey;
  bool _isConnected = false;
  bool _muted = false;
  int _requestCounter = 0;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  LgWebOsAdapter({
    required this.device,
    LanWebSocketConnector? connector,
    this.secrets,
    this.connectTimeout = const Duration(seconds: 30),
  }) : _connector = connector ?? defaultLanWebSocketConnector;

  @override
  String get deviceId => device.id;

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsTouchpad: false,
    supportsKeyboard: true,
    supportsVolume: true,
    supportsChannels: true,
    supportsPowerOff: true,
    supportsWakeOnLan: false,
    supportsNowPlaying: false,
    supportsPlayback: true,
    supportsAppLaunch: true,
    supportsDiscreteInputs: false,
  );

  @override
  MediaInfo get currentMedia => MediaInfo.empty;

  @override
  Stream<MediaInfo> get mediaStream => _mediaController.stream;

  @override
  Stream<bool> get connectionStream => _connectionController.stream;

  @override
  bool get isConnected => _isConnected;

  Uri get _uri {
    final secure = device.port == 3001;
    final port = device.port == 0 ? 3000 : device.port;
    // Vorgabe: 3001 = wss, sonst ws auf dem hinterlegten Port
    // (Standard 3000).
    return Uri.parse(
      '${secure ? 'wss' : 'ws'}://${device.host}:${secure ? 3001 : port}',
    );
  }

  @override
  Future<void> connect() async {
    if (_isConnected) return;

    final storedKey = await secrets?.loadSecret(device.id, 'client_key');
    _sentClientKey = (storedKey != null && storedKey.trim().isNotEmpty)
        ? storedKey
        : null;

    final secure = device.port == 3001;
    final LanWebSocket socket;
    try {
      socket = await _connector(_uri, acceptBadCertificate: secure);
    } on LanRemoteException {
      rethrow;
    } catch (_) {
      throw LanRemoteException(
        'Verbindung zu „${device.name}“ fehlgeschlagen. Bitte prüfen, '
        'ob der TV eingeschaltet und im selben Netzwerk ist.',
      );
    }
    _socket = socket;
    _registerCompleter = Completer<String?>();
    _subscription = socket.stream.listen(
      _handleMessage,
      onError: (_) => _handleStreamClosed(),
      onDone: _handleStreamClosed,
    );

    final payload = <String, Object?>{
      'forcePairing': false,
      'pairingType': 'PROMPT',
      if (_sentClientKey != null) 'client-key': _sentClientKey,
    };
    _sendJson(<String, Object?>{
      'type': 'register',
      'id': 'register',
      'payload': payload,
    });

    final String? receivedKey;
    try {
      receivedKey = await _registerCompleter!.future.timeout(connectTimeout);
    } on TimeoutException {
      _registerCompleter = null;
      await _closeSocket();
      throw const LanRemoteException(
        'Bitte am TV die Kopplung bestätigen (Code/Prompt) und erneut '
        'verbinden.',
      );
    } on LanRemoteException {
      _registerCompleter = null;
      await _closeSocket();
      rethrow;
    }
    _registerCompleter = null;
    if (receivedKey != null) {
      _sentClientKey = receivedKey;
      final secretStore = secrets;
      if (secretStore != null) {
        try {
          await secretStore.saveSecret(device.id, 'client_key', receivedKey);
        } catch (_) {
          // Die Verbindung steht bereits; ein fehlgeschlagenes
          // Speichern darf sie nicht wieder trennen.
        }
      }
    }

    _isConnected = true;
    if (!_connectionController.isClosed) {
      _connectionController.add(true);
    }

    // Optionalen Mute-Stand abfragen. Die Antwort wertet
    // _handleMessage aus; ein Ausbleiben der Antwort blockiert
    // die Verbindung nicht.
    _sendJson(<String, Object?>{
      'type': 'request',
      'id': 'getStatus',
      'uri': 'ssap://audio/getStatus',
      'payload': <String, Object?>{},
    });
  }

  void _handleMessage(dynamic data) {
    final decoded = _decode(data);
    if (decoded == null) return;

    if (decoded['id'] == 'getStatus' &&
        decoded['type'] == 'response' &&
        decoded['payload'] is Map<String, dynamic>) {
      final payload = decoded['payload'] as Map<String, dynamic>;
      final mute = payload['mute'];
      if (mute is bool) _muted = mute;
      return;
    }

    if (decoded['id'] != 'register') return;

    final completer = _registerCompleter;
    if (completer == null || completer.isCompleted) return;

    if (decoded['type'] == 'error') {
      completer.completeError(
        const LanRemoteException(
          'Bitte die Kopplung am TV bestätigen oder erneut koppeln.',
        ),
      );
      return;
    }

    if (decoded['type'] == 'response' &&
        decoded['payload'] is Map<String, dynamic>) {
      final payload = decoded['payload'] as Map<String, dynamic>;
      final key = payload['client-key'];
      final keyText = key is String && key.trim().isNotEmpty ? key : null;
      if (keyText == null && _sentClientKey == null) {
        // Ohne Schlüssel und ohne gespeicherten Schlüssel ist die
        // Kopplung noch nicht abgeschlossen – auf den TV warten.
        return;
      }
      completer.complete(keyText);
    }
  }

  void _handleStreamClosed() {
    _markDisconnected();
    final completer = _registerCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(
        const LanRemoteException(
          'Die Verbindung zum TV wurde getrennt. Bitte erneut verbinden.',
        ),
      );
    }
  }

  Map<String, dynamic>? _decode(dynamic data) {
    try {
      dynamic value = data;
      if (data is String) {
        value = jsonDecode(data);
      }
      if (value is Map<String, dynamic>) return value;
      if (value is Map) {
        return Map<String, dynamic>.from(value);
      }
    } catch (_) {
      // Fehlerhafte Nachrichten werden ignoriert.
    }
    return null;
  }

  void _markDisconnected() {
    if (!_isConnected) return;
    _isConnected = false;
    if (!_connectionController.isClosed) {
      _connectionController.add(false);
    }
  }

  Future<void> _closeSocket() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
    final socket = _socket;
    _socket = null;
    try {
      await socket?.close();
    } catch (_) {
      // Schließen darf die Verbindungstrennung nicht scheitern lassen.
    }
  }

  void _requireConnected() {
    if (!_isConnected || _socket == null) {
      throw const LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum TV aufbauen.',
      );
    }
  }

  void _sendJson(Map<String, Object?> message) {
    _socket?.add(jsonEncode(message));
  }

  String _nextId([String prefix = 'req']) {
    _requestCounter += 1;
    return '$prefix$_requestCounter';
  }

  void _sendRequest(String uri, Map<String, Object?> payload) {
    _sendJson(<String, Object?>{
      'type': 'request',
      'id': _nextId(),
      'uri': uri,
      'payload': payload,
    });
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    switch (key) {
      case RemoteKey.power:
        _sendRequest('ssap://system/turnOff', const <String, Object?>{});
      case RemoteKey.home:
        _sendKeyName('HOME');
      case RemoteKey.back:
        _sendKeyName('BACK');
      case RemoteKey.dpadUp:
        _sendKeyName('UP');
      case RemoteKey.dpadDown:
        _sendKeyName('DOWN');
      case RemoteKey.dpadLeft:
        _sendKeyName('LEFT');
      case RemoteKey.dpadRight:
        _sendKeyName('RIGHT');
      case RemoteKey.select:
        _sendKeyName('ENTER');
      case RemoteKey.volumeUp:
        _sendRequest('ssap://audio/volumeUp', const <String, Object?>{});
      case RemoteKey.volumeDown:
        _sendRequest('ssap://audio/volumeDown', const <String, Object?>{});
      case RemoteKey.mute:
        final next = !_muted;
        _sendRequest('ssap://audio/setMute', <String, Object?>{'mute': next});
        _muted = next;
      case RemoteKey.channelUp:
        _sendRequest('ssap://tv/channelUp', const <String, Object?>{});
      case RemoteKey.channelDown:
        _sendRequest('ssap://tv/channelDown', const <String, Object?>{});
      case RemoteKey.mediaPlayPause:
        _sendKeyName('PLAY');
      case RemoteKey.mediaNext:
      case RemoteKey.mediaPrev:
      case RemoteKey.search:
      case RemoteKey.space:
      case RemoteKey.delete:
        throw const LanRemoteException(
          'Diese Taste wird von diesem TV nicht unterstützt.',
        );
    }
  }

  void _sendKeyName(String name) {
    _sendRequest('ssap://input/key', <String, Object?>{'key': name});
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    _sendJson(<String, Object?>{
      'type': 'request',
      'id': _nextId('text'),
      'uri': 'ssap://com.webos.input/keyboard/insertText',
      'payload': <String, Object?>{'text': text},
    });
  }

  @override
  Future<void> launchApp(String appId) async {
    _requireConnected();
    _sendRequest('ssap://system.launcher/launch', <String, Object?>{
      'id': appId,
    });
  }

  @override
  Future<void> disconnect() async {
    _markDisconnected();
    await _closeSocket();
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
  }
}

/// Alternativer Name für [LgWebOsAdapter].
typedef LgWebosAdapter = LgWebOsAdapter;

/// Alternativer Name für [LgWebOsAdapter].
typedef LgWebOsLanAdapter = LgWebOsAdapter;

/// Alternativer Name für [LgWebOsAdapter].
typedef LgWebOSAdapter = LgWebOsAdapter;
