import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'android_tv_messages.dart';
import 'lan_certificate.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'protobuf_codec.dart';
import 'remote_adapter.dart';

/// Erzeugt einen [LanByteTransport] (Produktion: TLS-Socket).
typedef LanTransportFactory =
    Future<LanByteTransport> Function(
      String host,
      int port,
      Uint8List certDer,
      Uint8List keyDer,
    );

/// Standard-Transport: TLS (mutual, mit Client-Zertifikat).
/// Das Server-Zertifikat des TVs ist selbstsigniert und wird
/// akzeptiert – die Sicherheit der Kopplung kommt aus dem
/// PIN-Secret, das an beide Zertifikate gebunden ist.
Future<LanByteTransport> secureSocketTransportFactory(
  String host,
  int port,
  Uint8List certDer,
  Uint8List keyDer,
) async {
  final context = SecurityContext()
    ..useCertificateChainBytes(certDer)
    ..usePrivateKeyBytes(keyDer);
  final socket = await SecureSocket.connect(
    host,
    port,
    context: context,
    onBadCertificate: (_) => true,
  );
  return SecureSocketLanTransport(socket);
}

/// [LanByteTransport] auf einem [SecureSocket].
class SecureSocketLanTransport implements LanByteTransport {
  final SecureSocket _socket;

  SecureSocketLanTransport(this._socket);

  @override
  Stream<List<int>> get stream => _socket.map((data) => List<int>.from(data));

  @override
  List<int>? get peerCertificateDer => _socket.peerCertificate?.der;

  @override
  void send(List<int> framedBytes) {
    _socket.add(framedBytes);
  }

  @override
  Future<void> close() async {
    await _socket.close();
  }
}

/// LAN-Adapter für Android TV / Google TV (Remote-Protokoll v2):
/// Verbindungsaufbau (Configure/SetActive/Start), Tasten- und
/// Text-Injektion sowie IME-/App-Status für die Now-Playing-Leiste.
class AndroidTvLanAdapter extends DeviceRemoteAdapter {
  @override
  final String deviceId;

  final LanDevice device;
  final LanCertificateStore certStore;
  final LanCertificateService certService;
  final LanTransportFactory transportFactory;

  LanByteTransport? _transport;
  StreamSubscription<List<int>>? _subscription;
  final PbFrameDecoder _decoder = PbFrameDecoder();
  final Completer<void> _startedCompleter = Completer<void>();
  bool _isConnected = false;
  MediaInfo _media = MediaInfo.empty;
  int _imeCounter = 0;
  int _fieldCounter = 0;

  final StreamController<MediaInfo> _mediaController =
      StreamController<MediaInfo>.broadcast();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();

  AndroidTvLanAdapter({
    required LanDevice device,
    required this.certStore,
    required this.certService,
    this.transportFactory = secureSocketTransportFactory,
  }) : device = device,
       deviceId = device.id;

  @override
  RemoteCapabilities get capabilities => const RemoteCapabilities(
    supportsDpad: true,
    supportsTouchpad: true,
    supportsKeyboard: true,
    supportsVolume: true,
    supportsChannels: true,
    supportsPowerOff: true,
    supportsNowPlaying: true,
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
  bool get isConnected => _isConnected;

  Future<LanClientCertificate> _certificate() async {
    final existing = await certStore.load(device.id);
    if (existing != null) return existing;
    final generated = await certService.generate('Ultra Remote');
    await certStore.save(device.id, generated);
    return generated;
  }

  @override
  Future<void> connect() async {
    if (_isConnected) return;
    final certificate = await _certificate();
    final LanByteTransport transport;
    try {
      transport = await transportFactory(
        device.host,
        device.port,
        pemToDer(certificate.certPem),
        pemToDer(certificate.keyPem),
      );
    } catch (_) {
      throw LanRemoteException(
        'Verbindung zu „${device.name}“ fehlgeschlagen. Bitte prüfen, '
        'ob der TV eingeschaltet und im selben Netz ist.',
      );
    }
    _transport = transport;
    _subscription = transport.stream.listen(
      (data) {
        for (final message in _decoder.add(data)) {
          _handleMessage(message);
        }
      },
      onError: (_) => _markDisconnected(),
      onDone: _markDisconnected,
    );
    try {
      await _startedCompleter.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      await disconnect();
      throw LanRemoteException(
        'Der TV „${device.name}“ hat sich nicht gemeldet. Bitte '
        'prüfen, ob die Kopplung abgeschlossen ist.',
      );
    }
  }

  void _markDisconnected() {
    if (!_isConnected) return;
    _isConnected = false;
    if (!_connectionController.isClosed) _connectionController.add(false);
  }

  void _handleMessage(Uint8List raw) {
    final event = parseRemoteMessage(raw);
    switch (event) {
      case RemoteConfigureEvent():
        _sendRaw(
          buildConfigureMessage(
            code1: androidTvActiveFeatures,
            model: 'Ultra Remote',
            vendor: 'whosaidtim',
            packageName: 'de.whosaidtim.ultraremote',
            appVersion: '1.1',
          ),
        );
      case RemoteSetActiveEvent():
        _sendRaw(buildSetActiveMessage(androidTvActiveFeatures));
      case RemotePingRequestEvent(:final val1):
        _sendRaw(buildPingResponseMessage(val1));
      case RemoteStartEvent(:final started):
        if (started) {
          _isConnected = true;
          if (!_connectionController.isClosed) _connectionController.add(true);
          if (!_startedCompleter.isCompleted) _startedCompleter.complete();
        }
      case RemoteImeKeyInjectEvent(:final counter, :final appLabel, :final appPackage):
        _imeCounter = counter;
        _media = _media.copyWith(appLabel: appLabel, appPackage: appPackage);
        if (!_mediaController.isClosed) _mediaController.add(_media);
      case RemoteImeShowRequestEvent(:final fieldCounter, :final label, :final value):
        _fieldCounter = fieldCounter;
        _media = _media.copyWith(textFieldLabel: label, textFieldValue: value);
        if (!_mediaController.isClosed) _mediaController.add(_media);
      case RemoteVolumeEvent():
      case RemoteUnknownEvent():
        break;
    }
  }

  void _sendRaw(List<int> messageBytes) {
    _transport?.send(framePbMessage(messageBytes));
  }

  void _requireConnected() {
    if (!_isConnected || _transport == null) {
      throw LanRemoteException(
        'Nicht verbunden. Bitte zuerst die Verbindung zum TV aufbauen.',
      );
    }
  }

  @override
  Future<void> sendKey(RemoteKey key) async {
    _requireConnected();
    _sendRaw(
      buildKeyInjectMessage(key.androidKeyCode, RemoteDirection.short),
    );
  }

  /// Lange Taste (z. B. Lautstärke halten): Start/End-Richtung.
  Future<void> sendLongKey(RemoteKey key, {required bool end}) async {
    _requireConnected();
    _sendRaw(
      buildKeyInjectMessage(
        key.androidKeyCode,
        end ? RemoteDirection.endLong : RemoteDirection.startLong,
      ),
    );
  }

  @override
  Future<void> launchApp(String appId) async {
    _requireConnected();
    _sendRaw(buildAppLinkLaunchMessage(appId));
  }

  @override
  Future<void> sendText(String text) async {
    _requireConnected();
    if (text.isEmpty) return;
    _sendRaw(
      buildImeBatchEditMessage(
        text,
        imeCounter: _imeCounter,
        fieldCounter: _fieldCounter,
      ),
    );
  }

  @override
  Future<void> disconnect() async {
    _markDisconnected();
    await _subscription?.cancel();
    _subscription = null;
    await _transport?.close();
    _transport = null;
  }

  @override
  Future<void> dispose() async {
    await disconnect();
    await _mediaController.close();
    await _connectionController.close();
  }
}

// ---------------------------------------------------------------------
// Pairing (Google „Polo“-Protokoll, Port 6467)
// ---------------------------------------------------------------------

enum LanPairingState { idle, connecting, waitingForCode, verifying, paired, failed }

/// Kopplungs-Ablauf mit 6-stelligem Code vom TV:
/// Request → Options → Configuration (TV zeigt den Code) →
/// Secret (SHA-256 über beide RSA-Schlüssel und Code) →
/// SecretAck. Der Zustand wird als Stream veröffentlicht.
class AndroidTvPairingService {
  final LanDevice device;
  final LanCertificateStore certStore;
  final LanCertificateService certService;
  final LanTransportFactory transportFactory;

  LanPairingState _state = LanPairingState.idle;
  String? _errorMessage;
  LanByteTransport? _transport;
  StreamSubscription<List<int>>? _subscription;
  final PbFrameDecoder _decoder = PbFrameDecoder();
  Completer<void>? _configurationCompleter;
  Completer<void>? _secretCompleter;
  LanClientCertificate? _certificate;

  final StreamController<LanPairingState> _stateController =
      StreamController<LanPairingState>.broadcast();

  AndroidTvPairingService({
    required this.device,
    required this.certStore,
    required this.certService,
    this.transportFactory = secureSocketTransportFactory,
  });

  LanPairingState get state => _state;
  String? get errorMessage => _errorMessage;
  Stream<LanPairingState> get stateStream => _stateController.stream;

  void _setState(LanPairingState next, [String? error]) {
    _state = next;
    _errorMessage = error;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  void _failAll(Object error) {
    for (final completer in <Completer<void>?>[
      _configurationCompleter,
      _secretCompleter,
    ]) {
      if (completer != null && !completer.isCompleted) {
        completer.completeError(error);
      }
    }
  }

  Future<void> start() async {
    _setState(LanPairingState.connecting);
    _configurationCompleter = Completer<void>();
    _secretCompleter = Completer<void>();
    try {
      _certificate =
          await certStore.load(device.id) ??
          await certService.generate('Ultra Remote');
      await certStore.save(device.id, _certificate!);
      final transport = await transportFactory(
        device.host,
        device.port + 1,
        pemToDer(_certificate!.certPem),
        pemToDer(_certificate!.keyPem),
      );
      _transport = transport;
      _subscription = transport.stream.listen((data) {
        for (final message in _decoder.add(data)) {
          _handleMessage(message);
        }
      }, onError: (_) => _failAll(_connectionLost()));
      _sendRaw(buildPairingRequestMessage('Ultra Remote'));
      await _configurationCompleter!.future.timeout(
        const Duration(seconds: 15),
      );
      _setState(LanPairingState.waitingForCode);
    } on TimeoutException {
      _setState(
        LanPairingState.failed,
        'Der TV hat bei der Kopplung nicht geantwortet. Bitte prüfen, '
        'ob der TV eingeschaltet und im selben Netz ist.',
      );
      await _closeTransport();
      rethrow;
    } catch (error) {
      final message = error is LanRemoteException
          ? error.message
          : 'Die Kopplung konnte nicht gestartet werden.';
      _setState(LanPairingState.failed, message);
      await _closeTransport();
      if (error is LanRemoteException) rethrow;
      throw LanRemoteException(message);
    }
  }

  LanRemoteException _connectionLost() => const LanRemoteException(
    'Die Verbindung zum TV wurde während der Kopplung getrennt.',
  );

  void _handleMessage(Uint8List raw) {
    final message = parsePoloMessage(raw);
    if (!message.isOk) {
      final error = LanRemoteException(
        'Der TV hat die Kopplung abgelehnt (Status ${message.status}). '
        'Bitte versuche es erneut.',
      );
      _setState(LanPairingState.failed, error.message);
      _failAll(error);
      return;
    }
    if (message.hasPairingRequestAck) {
      _sendRaw(buildPairingOptionsMessage());
      return;
    }
    if (message.hasOptions) {
      _sendRaw(buildPairingConfigurationMessage());
      return;
    }
    if (message.hasConfigurationAck) {
      if (_configurationCompleter != null &&
          !_configurationCompleter!.isCompleted) {
        _configurationCompleter!.complete();
      }
      return;
    }
    if (message.hasSecretAck) {
      if (_secretCompleter != null && !_secretCompleter!.isCompleted) {
        _secretCompleter!.complete();
      }
    }
  }

  void _sendRaw(List<int> messageBytes) {
    _transport?.send(framePbMessage(messageBytes));
  }

  static Uint8List _intToBytes(BigInt value) {
    if (value == BigInt.zero) return Uint8List.fromList(<int>[0]);
    final bytes = <int>[];
    var remaining = value;
    while (remaining > BigInt.zero) {
      bytes.insert(0, (remaining & BigInt.from(0xff)).toInt());
      remaining >>= 8;
    }
    return Uint8List.fromList(bytes);
  }

  static Uint8List _hexDecode(String hex) {
    final bytes = <int>[];
    for (var i = 0; i + 1 < hex.length; i += 2) {
      bytes.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return Uint8List.fromList(bytes);
  }

  /// Schließt die Kopplung mit dem 6-stelligen Code ab, den der
  /// TV anzeigt (hexadezimal, erstes Byte ist Prüfbyte des Hashes).
  Future<void> finish(String pairingCode) async {
    final code = pairingCode.trim().toUpperCase();
    if (code.length != 6) {
      throw const LanRemoteException(
        'Bitte gib den 6-stelligen Code vom TV ein.',
      );
    }
    Uint8List codeBytes;
    try {
      codeBytes = _hexDecode(code);
    } on FormatException {
      throw const LanRemoteException(
        'Der Code vom TV besteht nur aus Ziffern und Buchstaben A–F.',
      );
    }
    final certificate = _certificate ?? await certStore.load(device.id);
    if (certificate == null) {
      throw const LanRemoteException(
        'Kein Kopplungs-Zertifikat vorhanden. Bitte die Kopplung neu starten.',
      );
    }
    final serverDer = _transport?.peerCertificateDer;
    if (serverDer == null) {
      throw const LanRemoteException(
        'Das Zertifikat des TVs konnte nicht gelesen werden.',
      );
    }
    final serverNumbers = parseRsaPublicNumbersFromCertificateDer(
      Uint8List.fromList(serverDer),
    );
    final hash = crypto.sha256.convert(<int>[
      ..._intToBytes(certificate.modulus),
      ..._intToBytes(certificate.exponent),
      ..._intToBytes(serverNumbers.modulus),
      ..._intToBytes(serverNumbers.exponent),
      ...codeBytes.sublist(1),
    ]).bytes;
    if (hash[0] != codeBytes[0]) {
      _setState(
        LanPairingState.waitingForCode,
        'Der Code stimmt nicht mit dem TV überein. Bitte prüfe die '
        'Anzeige auf dem TV und versuche es erneut.',
      );
      throw const LanRemoteException(
        'Der Code stimmt nicht mit dem TV überein. Bitte prüfe die '
        'Anzeige auf dem TV und versuche es erneut.',
      );
    }
    _setState(LanPairingState.verifying);
    _sendRaw(buildPairingSecretMessage(hash));
    try {
      await _secretCompleter!.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      _setState(
        LanPairingState.failed,
        'Der TV hat die Kopplung nicht bestätigt. Bitte versuche es erneut.',
      );
      await _closeTransport();
      throw const LanRemoteException(
        'Der TV hat die Kopplung nicht bestätigt. Bitte versuche es erneut.',
      );
    }
    _setState(LanPairingState.paired);
    await _closeTransport();
  }

  Future<void> cancel() async {
    _failAll(_connectionLost());
    _setState(LanPairingState.idle);
    await _closeTransport();
  }

  Future<void> _closeTransport() async {
    await _subscription?.cancel();
    _subscription = null;
    await _transport?.close();
    _transport = null;
  }

  Future<void> dispose() async {
    await _closeTransport();
    await _stateController.close();
  }
}
