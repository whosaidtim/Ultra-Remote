import '../models/ir_code.dart';
import '../models/remote_device.dart';
import '../util/button_naming.dart';
import 'android_tv_messages.dart';
import 'lan_device.dart';

/// Fähigkeiten einer Smart-Fernbedienung. Die Oberfläche zeigt
/// nur Steuerelemente, die der aktive Adapter unterstützt.
class RemoteCapabilities {
  final bool supportsDpad;
  final bool supportsTouchpad;
  final bool supportsKeyboard;
  final bool supportsVolume;
  final bool supportsChannels;
  final bool supportsPowerOff;
  final bool supportsWakeOnLan;
  final bool supportsNowPlaying;
  final bool supportsPlayback;
  final bool supportsAppLaunch;
  final bool supportsDiscreteInputs;

  /// Namen diskreter Eingänge (z. B. HDMI1), falls unterstützt.
  final List<String> discreteInputs;

  const RemoteCapabilities({
    this.supportsDpad = false,
    this.supportsTouchpad = false,
    this.supportsKeyboard = false,
    this.supportsVolume = false,
    this.supportsChannels = false,
    this.supportsPowerOff = false,
    this.supportsWakeOnLan = false,
    this.supportsNowPlaying = false,
    this.supportsPlayback = false,
    this.supportsAppLaunch = false,
    this.supportsDiscreteInputs = false,
    this.discreteInputs = const <String>[],
  });
}

/// Gemeinsame Transport-Schnittstelle einer Fernbedienung –
/// unabhängig davon, ob per IR oder per Netzwerk gesteuert wird.
/// Nicht unterstützte Zusatzaktionen werfen eine ehrliche
/// deutsche [LanRemoteException] statt still zu scheitern.
abstract class DeviceRemoteAdapter {
  String get deviceId;

  /// Fähigkeiten dieses Adapters (für die adaptive Oberfläche).
  RemoteCapabilities get capabilities;

  /// Gegenwärtiger Medien-/App-Stand (leer, wenn nichts vorliegt).
  MediaInfo get currentMedia;

  /// Laufende Medien-Ereignisse (nur Netzwerk; IR meldet nichts).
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

  /// App per ID/Link starten (nur wenn unterstützt).
  Future<void> launchApp(String appId) async {
    throw const LanRemoteException(
      'App-Start wird von diesem Gerät nicht unterstützt.',
    );
  }

  /// Diskreten Eingang wählen (nur wenn unterstützt).
  Future<void> selectInput(String inputId) async {
    throw const LanRemoteException(
      'Eingänge wählen wird von diesem Gerät nicht unterstützt.',
    );
  }

  /// Zone eines AV-Receivers ein-/ausschalten (nur AVRs).
  Future<void> setZonePower(int zone, bool on) async {
    throw const LanRemoteException(
      'Zonen werden von diesem Gerät nicht unterstützt.',
    );
  }

  /// Relativ im Medium spulen (nur Media-Adapter, falls möglich).
  Future<void> seekRelative(Duration delta) async {
    throw const LanRemoteException(
      'Spulen wird von diesem Gerät nicht unterstützt.',
    );
  }

  /// Now-Playing-Stand aktuell abfragen (falls unterstützt).
  Future<MediaInfo> refreshNowPlaying() async => currentMedia;

  Future<void> dispose();
}

/// Verständlicher Name des gemeinsamen Adapter-Modells.
typedef SmartRemoteAdapter = DeviceRemoteAdapter;

/// AV-Receiver-Adapter mit Zonen (Denon/Marantz, Yamaha, Onkyo).
abstract interface class AvrRemoteAdapter extends DeviceRemoteAdapter {
  /// Verfügbare Zonen (z. B. `[1, 2]` = Hauptzone + Zone 2).
  List<int> get zones;
}

/// Sender für IR-Codes; `true` = erfolgreich gesendet.
typedef IrCodeSender = Future<bool> Function(IrCode code);

/// IR-Adapter: übersetzt [RemoteKey] über die kanonischen
/// Funktionsnamen der Tasten (`ButtonNaming`) in die
/// hinterlegten IR-Codes der Fernbedienung.
class IrRemoteAdapter extends DeviceRemoteAdapter {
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
    RemoteKey.mediaNext: 'forward',
    RemoteKey.mediaPrev: 'rewind',
    RemoteKey.channelUp: 'ch_up',
    RemoteKey.channelDown: 'ch_dn',
  };

  @override
  RemoteCapabilities get capabilities {
    bool has(RemoteKey key) {
      final canonical = _canonicalByKey[key];
      return canonical != null && codesByCanonical.containsKey(canonical);
    }

    return RemoteCapabilities(
      supportsDpad: has(RemoteKey.dpadUp) && has(RemoteKey.select),
      supportsVolume:
          has(RemoteKey.volumeUp) || has(RemoteKey.volumeDown),
      supportsChannels: has(RemoteKey.channelUp) || has(RemoteKey.channelDown),
      supportsPowerOff: has(RemoteKey.power),
      supportsPlayback: has(RemoteKey.mediaPlayPause),
    );
  }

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
