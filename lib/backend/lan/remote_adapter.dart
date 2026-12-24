import '../models/ir_code.dart';
import '../models/remote_device.dart';
import '../util/button_naming.dart';
import 'android_tv_messages.dart';
import 'lan_device.dart';

/// Gemeinsame Transport-Schnittstelle einer Fernbedienung –
/// unabhängig davon, ob per IR oder per LAN gesteuert wird.
abstract interface class DeviceRemoteAdapter {
  String get deviceId;

  /// Gegenwärtiger Medien-/App-Stand (leer, wenn nichts vorliegt).
  MediaInfo get currentMedia;

  /// Laufende Medien-Ereignisse (nur LAN; IR meldet nichts).
  Stream<MediaInfo> get mediaStream;

  /// Verbindungsstand (true = bereit zum Senden).
  Stream<bool> get connectionStream;

  bool get isConnected;

  Future<void> connect();
  Future<void> disconnect();
  Future<void> sendKey(RemoteKey key);

  /// Text an das fokussierte Feld senden (IME-Injektion).
  /// Wirft [LanRemoteException], wenn nicht unterstützt.
  Future<void> sendText(String text);

  Future<void> dispose();
}

/// Sender für IR-Codes; `true` = erfolgreich gesendet.
typedef IrCodeSender = Future<bool> Function(IrCode code);

/// IR-Adapter: übersetzt [RemoteKey] über die kanonischen
/// Funktionsnamen der Tasten (`ButtonNaming`) in die
/// hinterlegten IR-Codes der Fernbedienung.
class IrRemoteAdapter implements DeviceRemoteAdapter {
  @override
  final String deviceId;

  final Map<String, IrCode> codesByCanonical;
  final IrCodeSender sendCode;

  IrRemoteAdapter({
    required this.deviceId,
    required this.codesByCanonical,
    required this.sendCode,
  });

  static const Map<RemoteKey, String> _canonicalByKey = <RemoteKey, String>{
    RemoteKey.power: 'power',
    RemoteKey.home: 'home',
    RemoteKey.back: 'back',
    RemoteKey.dpadUp: 'up',
    RemoteKey.dpadDown: 'down',
    RemoteKey.dpadLeft: 'left',
    RemoteKey.dpadRight: 'right',
    RemoteKey.select: 'ok',
    RemoteKey.volumeUp: 'vol_up',
    RemoteKey.volumeDown: 'vol_dn',
    RemoteKey.mute: 'mute',
    RemoteKey.search: 'search',
    RemoteKey.mediaPlayPause: 'play',
  };

  @override
  MediaInfo get currentMedia => MediaInfo.empty;

  @override
  Stream<MediaInfo> get mediaStream => Stream<MediaInfo>.empty();

  @override
  Stream<bool> get connectionStream => Stream<bool>.value(true);

  @override
  bool get isConnected => true;

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<void> dispose() async {}

  @override
  Future<void> sendKey(RemoteKey key) async {
    final canonical = _canonicalByKey[key];
    final code = canonical == null ? null : codesByCanonical[canonical];
    if (code == null) {
      throw LanRemoteException(
        'Diese Taste ist auf der IR-Fernbedienung nicht belegt.',
      );
    }
    final ok = await sendCode(code);
    if (!ok) {
      throw const LanRemoteException(
        'IR-Senden fehlgeschlagen. Bitte prüfen, ob das Gerät einen '
        'IR-Blaster hat und er nicht verdeckt ist.',
      );
    }
  }

  @override
  Future<void> sendText(String text) async {
    throw const LanRemoteException(
      'Texteingabe wird über IR nicht unterstützt. Bitte die '
      'On-Screen-Tastatur auf dem Gerät mit dem D-Pad bedienen.',
    );
  }
}

/// Baut die kanonische Code-Liste einer IR-Fernbedienung für
/// [IrRemoteAdapter] (erste Taste je kanonischem Namen gewinnt).
Map<String, IrCode> codesByCanonicalForRemote(RemoteWithKeys remote) {
  final codes = <String, IrCode>{};
  for (final key in remote.keys) {
    final canonical = ButtonNaming.canonicalFor(key.label);
    if (canonical != null) {
      codes.putIfAbsent(canonical, () => key.code);
    }
  }
  return codes;
}

/// Erzeugt den passenden Adapter für eine IR-Fernbedienung.
IrRemoteAdapter createIrRemoteAdapter(
  RemoteWithKeys remote,
  IrCodeSender sendCode,
) {
  return IrRemoteAdapter(
    deviceId: remote.device.id,
    codesByCanonical: codesByCanonicalForRemote(remote),
    sendCode: sendCode,
  );
}
