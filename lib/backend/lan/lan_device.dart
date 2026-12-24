import 'dart:async';

/// Art eines smarten Netzwerk-Geräts.
enum LanDeviceType {
  /// Android TV / Google TV über das Remote-Protokoll v2.
  androidTv('androidtv'),

  /// Über den Cast-Dienst gefunden (Kandidat für Android TV).
  googleCast('googlecast'),

  /// Roku (ECP über HTTP).
  roku('roku'),

  /// LG webOS TV (WebSocket-API).
  lgWebOs('lgwebos'),

  /// Samsung Smart TV (Tizen, WebSocket-API).
  samsungTizen('samsungtizen'),

  /// Sony BRAVIA (REST/JSON-RPC + IRCC-SOAP).
  sonyBravia('sonybravia'),

  /// Philips Smart TV (JointSpace).
  philipsJointSpace('philips'),

  /// Panasonic VIERA (LAN-SOAP).
  panasonicViera('panasonic'),

  /// Kodi Media Center (JSON-RPC).
  kodi('kodi'),

  /// Jellyfin (lokale REST-API).
  jellyfin('jellyfin'),

  /// Plex-Client (lokale REST-API).
  plex('plex'),

  /// VLC Media Player (HTTP-Remote).
  vlc('vlc'),

  /// Sonos (UPnP/SOAP).
  sonos('sonos'),

  /// Denon/Marantz AV-Receiver (HTTP-API).
  denonMarantz('denonmarantz'),

  /// Yamaha AV-Receiver (YNCA über TCP).
  yamahaYnca('yamaha'),

  /// Onkyo/Integra AV-Receiver (eISCP über TCP).
  onkyoEiscp('onkyo');

  /// Gespeicherte Kennung.
  final String id;

  const LanDeviceType(this.id);

  static LanDeviceType fromId(String? id) {
    for (final type in values) {
      if (type.id == id) return type;
    }
    return LanDeviceType.androidTv;
  }
}

/// Ein im lokalen Netz gefundenes oder gekoppeltes LAN-Gerät.
///
/// Die Kennung ist stabil (MAC-Adresse, sonst Host/Port), damit ein
/// Gerät nach einem Neustart wiedergefunden wird. [roomId] ordnet
/// das Gerät optional einem Raum zu (Hybrid-Räume mit IR-Geräten).
class LanDevice {
  final String id;
  final String name;
  final String host;
  final int port;
  final LanDeviceType type;
  final String? macAddress;
  final String? roomId;

  /// Ob die TLS-Kopplung mit diesem Gerät abgeschlossen ist
  /// (Zertifikat liegt im sicheren Speicher).
  final bool paired;

  /// Ob das Gerät über den Cast-Dienst (`_googlecast._tcp`)
  /// gefunden wurde (Anzeige: Google-G statt Android-Maskottchen).
  final bool viaCast;

  /// Modellbezeichnung aus dem mDNS-TXT-Eintrag (`md`), wenn
  /// vorhanden (z. B. „Chromecast“); sonst `null`.
  final String? model;

  const LanDevice({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    required this.type,
    this.macAddress,
    this.roomId,
    this.paired = false,
    this.viaCast = false,
    this.model,
  });

  /// Stabile Kennung aus MAC (bevorzugt) oder Host/Port.
  static String stableId({
    String? macAddress,
    required String host,
    required int port,
  }) {
    final mac = macAddress?.trim().toLowerCase();
    if (mac != null && mac.isNotEmpty) return 'mac:$mac';
    return 'host:$host:$port';
  }

  LanDevice copyWith({
    String? name,
    String? host,
    int? port,
    String? roomId,
    bool clearRoom = false,
    bool? paired,
    bool? viaCast,
    String? model,
  }) {
    return LanDevice(
      id: id,
      name: name ?? this.name,
      host: host ?? this.host,
      port: port ?? this.port,
      type: type,
      macAddress: macAddress,
      roomId: clearRoom ? null : (roomId ?? this.roomId),
      paired: paired ?? this.paired,
      viaCast: viaCast ?? this.viaCast,
      model: model ?? this.model,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'host': host,
    'port': port,
    'type': type.id,
    'macAddress': macAddress,
    'roomId': roomId,
    'paired': paired,
    'viaCast': viaCast,
    'model': model,
  };

  static LanDevice fromJson(Map<String, dynamic> json) {
    final host = (json['host'] as String? ?? '').trim();
    final port = (json['port'] as num?)?.toInt() ?? 6466;
    final mac = json['macAddress'] as String?;
    return LanDevice(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? json['id'] as String
          : stableId(macAddress: mac, host: host, port: port),
      name: (json['name'] as String?)?.trim().isNotEmpty == true
          ? json['name'] as String
          : host,
      host: host,
      port: port,
      type: LanDeviceType.fromId(json['type'] as String?),
      macAddress: mac,
      roomId: json['roomId'] as String?,
      paired: json['paired'] == true,
      viaCast: json['viaCast'] == true,
      model: json['model'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LanDevice &&
      other.id == id &&
      other.name == name &&
      other.host == host &&
      other.port == port &&
      other.type == type &&
      other.macAddress == macAddress &&
      other.roomId == roomId &&
      other.paired == paired &&
      other.viaCast == viaCast &&
      other.model == model;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    host,
    port,
    type,
    macAddress,
    roomId,
    paired,
    viaCast,
    model,
  );
}

/// Anzeige-Bezeichnung des Gerätetyps für Listen (Modell aus
/// dem TXT-Eintrag bevorzugt, sonst die Plattform-Art).
String lanDeviceTypeLabel(LanDevice device) {
  final model = device.model?.trim() ?? '';
  if (model.isNotEmpty) return model;
  return switch (device.type) {
    LanDeviceType.googleCast => 'Chromecast',
    LanDeviceType.roku => 'Roku',
    LanDeviceType.lgWebOs => 'LG webOS',
    LanDeviceType.samsungTizen => 'Samsung TV',
    LanDeviceType.sonyBravia => 'Sony BRAVIA',
    LanDeviceType.philipsJointSpace => 'Philips TV',
    LanDeviceType.panasonicViera => 'Panasonic VIERA',
    LanDeviceType.kodi => 'Kodi',
    LanDeviceType.jellyfin => 'Jellyfin',
    LanDeviceType.plex => 'Plex',
    LanDeviceType.vlc => 'VLC',
    LanDeviceType.sonos => 'Sonos',
    LanDeviceType.denonMarantz => 'Denon/Marantz AVR',
    LanDeviceType.yamahaYnca => 'Yamaha AVR',
    LanDeviceType.onkyoEiscp => 'Onkyo AVR',
    LanDeviceType.androidTv => device.viaCast ? 'Chromecast' : 'Android TV',
  };
}

/// Aktueller Medien-/App-Stand eines LAN-Geräts für die
/// Now-Playing-Leiste. Bleibt leer, solange das Gerät keine
/// App-Informationen meldet – dann zeigt die Oberfläche nichts an.
class MediaInfo {
  final String? appLabel;
  final String? appPackage;
  final String? textFieldLabel;
  final String? textFieldValue;

  const MediaInfo({
    this.appLabel,
    this.appPackage,
    this.textFieldLabel,
    this.textFieldValue,
  });

  static const MediaInfo empty = MediaInfo();

  static bool _present(String? value) => value != null && value.trim().isNotEmpty;

  bool get hasData =>
      _present(appLabel) ||
      _present(appPackage) ||
      _present(textFieldLabel) ||
      _present(textFieldValue);

  MediaInfo copyWith({
    String? appLabel,
    String? appPackage,
    String? textFieldLabel,
    String? textFieldValue,
  }) {
    return MediaInfo(
      appLabel: appLabel ?? this.appLabel,
      appPackage: appPackage ?? this.appPackage,
      textFieldLabel: textFieldLabel ?? this.textFieldLabel,
      textFieldValue: textFieldValue ?? this.textFieldValue,
    );
  }
}

/// Fehler mit deutscher Meldung für die LAN-Steuerung.
class LanRemoteException implements Exception {
  final String message;

  const LanRemoteException(this.message);

  @override
  String toString() => message;
}

/// Gemeinsame Transport-Schnittstelle einer Zeile aus
/// [Stream] (Bytes) und Sender für das Android-TV-Protokoll.
///
/// Produktion: `SecureSocket`; Tests: In-Memory-Fake. Nachrichten
/// sind bereits gerahmt (Varint-Längenpräfix), siehe
/// `protobuf_codec.dart`.
abstract interface class LanByteTransport {
  Stream<List<int>> get stream;
  List<int>? get peerCertificateDer;
  void send(List<int> framedBytes);
  Future<void> close();
}

/// Ein Byte-Transport, dessen Ein-/Ausgang in Tests gesteuert wird.
class FakeLanByteTransport implements LanByteTransport {
  final StreamController<List<int>> _controller =
      StreamController<List<int>>.broadcast();
  final List<List<int>> sent = <List<int>>[];

  @override
  List<int>? peerCertificateDer;

  @override
  Stream<List<int>> get stream => _controller.stream;

  /// Eingehende Bytes an den Client zustellen (wie vom TV).
  void deliver(List<int> bytes) {
    if (!_controller.isClosed) _controller.add(bytes);
  }

  @override
  void send(List<int> framedBytes) {
    sent.add(List<int>.from(framedBytes));
  }

  @override
  Future<void> close() async {
    if (!_controller.isClosed) await _controller.close();
  }
}
