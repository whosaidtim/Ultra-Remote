import 'dart:async';
import 'dart:convert';

import 'android_tv_messages.dart';
import 'http_transport.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'remote_adapter.dart';

/// LAN-Adapter für Samsung Smart TVs (Tizen, WebSocket-API).
///
/// Ohne gespeichertes Token verbindet sich der Adapter zuerst
/// ohne Token; der TV meldet im `ms.channel.connect`-Ereignis ein
/// Token, das gespeichert wird. Danach wird die Verbindung mit
/// `?token=…` erneut aufgebaut.
class SamsungTizenAdapter extends DeviceRemoteAdapter {
  final LanDevice device;

  final LanWebSocketConnector _connector;

  /// Ablage der Kopplungs-Geheimwerte (optional, für Tests).
  final LanSecretStore? secrets;

  /// Wartezeit je Verbindungsschritt auf das Connect-Ereignis des TVs.
  final Duration connectTimeout;

  LanWebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Completer<String?>? _connectCompleter;
  bool _awaitingToken = false;
  bool _connectHadToken = false;
  bool _isConnected = false;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  SamsungTizenAdapter({
    required this.device,
    LanWebSocketConnector? connector,
    this.secrets,
    this.connectTimeout = const Duration(seconds: 15),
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

  bool get _secure => device.port == 8002;

  Uri _uriForToken(String? token) {
    final scheme = _secure ? 'wss' : 'ws';
    final base =
        '$scheme://${device.host}:${device.port}'
        '/api/v2/channels/samsung.remote.control';
    if (token == null || token.isEmpty) return Uri.parse(base);
    return Uri.parse('$base?token=${Uri.encodeQueryComponent(token)}');
  }

  @override
  Future<void> connect() async {
    if (_isConnected) return;

    final stored = await secrets?.loadSecret(device.id, 'token');
    final existingToken = (stored != null && stored.trim().isNotEmpty)
        ? stored
        : null;

    if (existingToken == null) {
      // Erster Schritt: ohne Token verbinden und Token abholen.
      final received = await _connectOnce(
        token: null,
        awaitingToken: true,
        hadToken: false,
      );
      final token = (received != null && received.trim().isNotEmpty)
          ? received
          : null;
      if (token == null) {
        await _closeSocket();
        throw const LanRemoteException(
          'Der TV hat kein Token gemeldet. Bitte die Kopplung erneut '
          'starten und die Meldung am TV bestätigen.',
        );
      }
      final secretStore = secrets;
      if (secretStore != null) {
        try {
          await secretStore.saveSecret(device.id, 'token', token);
        } catch (_) {
          // Token für diese Verbindung trotzdem weiterverwenden.
        }
      }
      await _closeSocket();
      await _connectOnce(token: token, awaitingToken: false, hadToken: true);
    } else {
      await _connectOnce(
        token: existingToken,
        awaitingToken: false,
        hadToken: true,
      );
    }

    _isConnected = true;
    if (!_connectionController.isClosed) {
      _connectionController.add(true);
    }
  }

  /// Öffnet eine Verbindung und wartet auf `ms.channel.connect`.
  /// Gibt das gemeldete Token zurück (im Token-Schritt) bzw. das
  /// Token aus dem Ereignis, falls vorhanden.
  Future<String?> _connectOnce({
    required String? token,
    required bool awaitingToken,
    required bool hadToken,
  }) async {
    final LanWebSocket socket;
    try {
      socket = await _connector(
        _uriForToken(token),
        acceptBadCertificate: _secure,
      );
    } on LanRemoteException {
      rethrow;
    } catch (_) {
      throw LanRemoteException(
        'Verbindung zu „${device.name}“ fehlgeschlagen. Bitte prüfen, '
        'ob der TV eingeschaltet und im selben Netzwerk ist.',
      );
    }
    _socket = socket;
    _awaitingToken = awaitingToken;
    _connectHadToken = hadToken;
    _connectCompleter = Completer<String?>();
    _subscription = socket.stream.listen(
      _handleMessage,
      onError: (_) => _handleStreamClosed(),
      onDone: _handleStreamClosed,
    );
    try {
      final result = await _connectCompleter!.future.timeout(connectTimeout);
      _connectCompleter = null;
      return result;
    } on TimeoutException {
      _connectCompleter = null;
      await _closeSocket();
      if (hadToken) {
        throw const LanRemoteException(
          'Token abgelaufen oder ungültig – bitte erneut koppeln.',
        );
      }
      throw LanRemoteException(
        'Der TV „${device.name}“ hat sich nicht gemeldet. Bitte Meldung '
        'am TV bestätigen und erneut verbinden (erneut koppeln).',
      );
    } on LanRemoteException {
      _connectCompleter = null;
      await _closeSocket();
      rethrow;
    }
  }

  void _handleMessage(dynamic data) {
    final decoded = _decode(data);
    if (decoded == null) return;
    if (decoded['event'] != 'ms.channel.connect') return;

    String? token;
    final payload = decoded['data'];
    if (payload is Map) {
      final value = payload['token'];
      if (value is String && value.trim().isNotEmpty) token = value;
    }

    final completer = _connectCompleter;
    if (completer == null || completer.isCompleted) return;
    if (_awaitingToken) {
      if (token == null) return;
      completer.complete(token);
    } else {
      completer.complete(token);
    }
  }

  void _handleStreamClosed() {
    _markDisconnected();
    final completer = _connectCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(
        _connectHadToken
            ? const LanRemoteException(
                'Token abgelaufen oder ungültig – bitte erneut koppeln.',
              )
            : const LanRemoteException(
                'Die Verbindung zum TV wurde getrennt. Bitte erneut '
                'verbinden.',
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

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    final dataOfCmd = switch (key) {
      RemoteKey.power => 'KEY_POWER',
      RemoteKey.home => 'KEY_HOME',
      RemoteKey.back => 'KEY_RETURN',
      RemoteKey.dpadUp => 'KEY_UP',
      RemoteKey.dpadDown => 'KEY_DOWN',
      RemoteKey.dpadLeft => 'KEY_LEFT',
      RemoteKey.dpadRight => 'KEY_RIGHT',
      RemoteKey.select => 'KEY_ENTER',
      RemoteKey.volumeUp => 'KEY_VOLUP',
      RemoteKey.volumeDown => 'KEY_VOLDOWN',
      RemoteKey.mute => 'KEY_MUTE',
      RemoteKey.channelUp => 'KEY_CHUP',
      RemoteKey.channelDown => 'KEY_CHDOWN',
      RemoteKey.mediaPlayPause => 'KEY_PLAY',
      // KEY_NEXT gibt es nicht sicher; KEY_FORWARD/KEY_REWIND sind
      // die auf Samsung-TVs üblichen Vor-/Rücklauf-Tasten.
      RemoteKey.mediaNext => 'KEY_FORWARD',
      RemoteKey.mediaPrev => 'KEY_REWIND',
      RemoteKey.search => 'KEY_SEARCH',
      RemoteKey.space || RemoteKey.delete => null,
    };
    if (dataOfCmd == null) {
      throw const LanRemoteException(
        'Diese Taste wird von diesem TV nicht unterstützt.',
      );
    }
    _sendJson(<String, Object?>{
      'method': 'ms.remote.control',
      'params': <String, Object?>{
        'Cmd': 'Click',
        'DataOfCmd': dataOfCmd,
        'Option': 'false',
        'TypeOfRemote': 'SendRemoteKey',
      },
    });
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    _sendJson(<String, Object?>{
      'method': 'ms.channel.sendtext',
      'params': <String, Object?>{'text': text},
    });
  }

  @override
  Future<void> launchApp(String appId) async {
    _requireConnected();
    _sendJson(<String, Object?>{
      'method': 'ms.channel.emit',
      'params': <String, Object?>{
        'event': 'ed.apps.launch',
        'to': 'host',
        'data': <String, Object?>{'appId': appId, 'appType': 2},
      },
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

/// Alternativer Name für [SamsungTizenAdapter].
typedef SamsungLanAdapter = SamsungTizenAdapter;

/// Alternativer Name für [SamsungTizenAdapter].
typedef SamsungTizenLanAdapter = SamsungTizenAdapter;
