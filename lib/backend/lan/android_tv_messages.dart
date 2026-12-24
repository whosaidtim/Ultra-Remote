import 'dart:typed_data';

import 'protobuf_codec.dart';

/// Einheitliche Tasten der gemeinsamen Remote-Schnittstelle.
enum RemoteKey {
  power,
  home,
  back,
  dpadUp,
  dpadDown,
  dpadLeft,
  dpadRight,
  select,
  volumeUp,
  volumeDown,
  mute,
  search,
  mediaPlayPause,
  mediaNext,
  mediaPrev,
  channelUp,
  channelDown,
  space,
  delete;
}

/// Richtung einer Tasteninjektion (Android-TV-Protokoll).
enum RemoteDirection {
  startLong(1),
  endLong(2),
  short(3);

  final int value;

  const RemoteDirection(this.value);
}

/// Android-Keycode (RemoteKeyCode aus `remotemessage.proto`).
extension RemoteKeyAndroidCode on RemoteKey {
  int get androidKeyCode => switch (this) {
    RemoteKey.power => 26,
    RemoteKey.home => 3,
    RemoteKey.back => 4,
    RemoteKey.dpadUp => 19,
    RemoteKey.dpadDown => 20,
    RemoteKey.dpadLeft => 21,
    RemoteKey.dpadRight => 22,
    RemoteKey.select => 23,
    RemoteKey.volumeUp => 24,
    RemoteKey.volumeDown => 25,
    RemoteKey.mute => 164,
    RemoteKey.search => 84,
    RemoteKey.mediaPlayPause => 85,
    RemoteKey.mediaNext => 87,
    RemoteKey.mediaPrev => 88,
    RemoteKey.channelUp => 166,
    RemoteKey.channelDown => 167,
    RemoteKey.space => 62,
    RemoteKey.delete => 67,
  };
}

/// Feature-Bits für die Configure-Antwort (siehe Remote-Protokoll):
/// PING=1, KEY=2, IME=4, VOICE=8, POWER=32, VOLUME=64, APP_LINK=512.
/// VOICE bleibt aus: Sprache läuft lokal (Speech-to-Text), nicht
/// als Audio-Strom an den TV.
const int androidTvActiveFeatures = 1 | 2 | 4 | 32 | 64 | 512;

// ---------------------------------------------------------------------
// Remote-Nachrichten (RemoteMessage)
// ---------------------------------------------------------------------

Uint8List _wrapRemoteMessage(int field, List<int> inner) {
  final writer = PbWriter()..messageField(field, inner);
  return writer.toBytes();
}

/// `remote_key_inject` (Feld 10): {key_code=1, direction=2}.
Uint8List buildKeyInjectMessage(int keyCode, RemoteDirection direction) {
  final inner = PbWriter()
    ..varintField(1, keyCode)
    ..varintFieldAlways(2, direction.value);
  return _wrapRemoteMessage(10, inner.toBytes());
}

/// `remote_configure` (Feld 1): {code1=1, device_info=2}.
Uint8List buildConfigureMessage({
  required int code1,
  required String model,
  required String vendor,
  required String packageName,
  required String appVersion,
}) {
  final deviceInfo = PbWriter()
    ..stringField(1, model)
    ..stringField(2, vendor)
    ..varintField(3, 1)
    ..stringField(4, '1')
    ..stringField(5, packageName)
    ..stringField(6, appVersion);
  final inner = PbWriter()
    ..varintFieldAlways(1, code1)
    ..messageField(2, deviceInfo.toBytes());
  return _wrapRemoteMessage(1, inner.toBytes());
}

/// `remote_set_active` (Feld 2): {active=1}.
Uint8List buildSetActiveMessage(int active) {
  final inner = PbWriter()..varintFieldAlways(1, active);
  return _wrapRemoteMessage(2, inner.toBytes());
}

/// `remote_ping_response` (Feld 9): {val1=1} (Echo des Ping-Werts).
Uint8List buildPingResponseMessage(int val1) {
  final inner = PbWriter()..varintFieldAlways(1, val1);
  return _wrapRemoteMessage(9, inner.toBytes());
}

/// `remote_app_link_launch_request` (Feld 90): {app_link=1}.
Uint8List buildAppLinkLaunchMessage(String appLink) {
  final inner = PbWriter()..stringField(1, appLink);
  return _wrapRemoteMessage(90, inner.toBytes());
}

/// `remote_ime_batch_edit` (Feld 21) zum Einfügen von [text] am
/// Cursor: {ime_counter=1, field_counter=2, edit_info=3:
/// {insert=1, text_field_status=2: {start=1, end=2, value=3}}}.
Uint8List buildImeBatchEditMessage(
  String text, {
  required int imeCounter,
  required int fieldCounter,
}) {
  final length = text.runes.length;
  final imeObject = PbWriter()
    ..varintField(1, length)
    ..varintField(2, length)
    ..stringField(3, text);
  final editInfo = PbWriter()
    ..varintFieldAlways(1, 1)
    ..messageField(2, imeObject.toBytes());
  final batchEdit = PbWriter()
    ..varintField(1, imeCounter)
    ..varintField(2, fieldCounter)
    ..messageField(3, editInfo.toBytes());
  return _wrapRemoteMessage(21, batchEdit.toBytes());
}

// ---------------------------------------------------------------------
// Polo-Pairing-Nachrichten (OuterMessage)
// ---------------------------------------------------------------------

PbWriter _outerBase() =>
    PbWriter()
      ..varintFieldAlways(1, 2)
      ..varintFieldAlways(2, 200);

/// `pairing_request` (Feld 10): {service_name=1, client_name=2}.
Uint8List buildPairingRequestMessage(String clientName) {
  final inner = PbWriter()
    ..stringField(1, 'atvremote')
    ..stringField(2, clientName);
  return (_outerBase()..messageField(10, inner.toBytes())).toBytes();
}

Uint8List _poloEncoding() =>
    (PbWriter()
          ..varintFieldAlways(1, 3) // ENCODING_TYPE_HEXADECIMAL
          ..varintFieldAlways(2, 6))
        .toBytes();

/// `options` (Feld 20): hexadezimale Eingabe mit 6 Symbolen,
/// bevorzugte Rolle INPUT (1).
Uint8List buildPairingOptionsMessage() {
  final inner = PbWriter()
    ..messageField(1, _poloEncoding())
    ..varintFieldAlways(3, 1);
  return (_outerBase()..messageField(20, inner.toBytes())).toBytes();
}

/// `configuration` (Feld 30): {encoding=1, client_role=2=INPUT}.
Uint8List buildPairingConfigurationMessage() {
  final inner = PbWriter()
    ..messageField(1, _poloEncoding())
    ..varintFieldAlways(2, 1);
  return (_outerBase()..messageField(30, inner.toBytes())).toBytes();
}

/// `secret` (Feld 40): {secret=1} mit dem SHA-256-Hash der Kopplung.
Uint8List buildPairingSecretMessage(List<int> secretHash) {
  final inner = PbWriter()..bytesField(1, secretHash);
  return (_outerBase()..messageField(40, inner.toBytes())).toBytes();
}

/// Gelesene Polo-Nachricht des TVs (Status + vorhandenes Feld).
class PoloMessage {
  final int? status;
  final bool hasPairingRequestAck;
  final bool hasOptions;
  final bool hasConfigurationAck;
  final bool hasSecretAck;

  const PoloMessage({
    required this.status,
    required this.hasPairingRequestAck,
    required this.hasOptions,
    required this.hasConfigurationAck,
    required this.hasSecretAck,
  });

  bool get isOk => status == 200;
}

PoloMessage parsePoloMessage(Uint8List data) {
  final fields = parsePbFields(data);
  return PoloMessage(
    status: pbInt(fields, 2),
    hasPairingRequestAck: pbHasField(fields, 11),
    hasOptions: pbHasField(fields, 20),
    hasConfigurationAck: pbHasField(fields, 31),
    hasSecretAck: pbHasField(fields, 41),
  );
}

// ---------------------------------------------------------------------
// Ereignisse aus eingehenden Remote-Nachrichten
// ---------------------------------------------------------------------

sealed class RemoteMessageEvent {
  const RemoteMessageEvent();
}

/// Server-`remote_configure`: Geräteinfo + unterstützte Features.
class RemoteConfigureEvent extends RemoteMessageEvent {
  final int supportedFeatures;
  final String? vendor;
  final String? model;
  final String? appVersion;

  const RemoteConfigureEvent({
    required this.supportedFeatures,
    this.vendor,
    this.model,
    this.appVersion,
  });
}

class RemoteSetActiveEvent extends RemoteMessageEvent {
  final int active;

  const RemoteSetActiveEvent(this.active);
}

/// `remote_start` (Feld 40): Der TV ist bereit für Befehle.
class RemoteStartEvent extends RemoteMessageEvent {
  final bool started;

  const RemoteStartEvent(this.started);
}

class RemotePingRequestEvent extends RemoteMessageEvent {
  final int val1;

  const RemotePingRequestEvent(this.val1);
}

/// IME-Status der aktiven App (für Now-Playing-Leiste/Textzähler).
class RemoteImeKeyInjectEvent extends RemoteMessageEvent {
  final int counter;
  final String? appLabel;
  final String? appPackage;

  const RemoteImeKeyInjectEvent({
    required this.counter,
    this.appLabel,
    this.appPackage,
  });
}

/// Status des fokussierten Textfelds (für IME-Zähler und Anzeige).
class RemoteImeShowRequestEvent extends RemoteMessageEvent {
  final int fieldCounter;
  final String? label;
  final String? value;

  const RemoteImeShowRequestEvent({
    required this.fieldCounter,
    this.label,
    this.value,
  });
}

class RemoteVolumeEvent extends RemoteMessageEvent {
  final int? volumeMax;
  final int? volumeLevel;
  final bool muted;
  final String? playerModel;

  const RemoteVolumeEvent({
    this.volumeMax,
    this.volumeLevel,
    this.muted = false,
    this.playerModel,
  });
}

class RemoteUnknownEvent extends RemoteMessageEvent {
  const RemoteUnknownEvent();
}

/// Zerlegt eine eingehende Remote-Nachricht in ein Ereignis.
RemoteMessageEvent parseRemoteMessage(Uint8List data) {
  final fields = parsePbFields(data);
  if (pbHasField(fields, 1)) {
    final configure = parsePbFields(pbBytes(fields, 1) ?? Uint8List(0));
    final deviceInfo = parsePbFields(pbBytes(configure, 2) ?? Uint8List(0));
    return RemoteConfigureEvent(
      supportedFeatures: pbInt(configure, 1) ?? 0,
      vendor: pbString(deviceInfo, 2),
      model: pbString(deviceInfo, 1),
      appVersion: pbString(deviceInfo, 6),
    );
  }
  if (pbHasField(fields, 2)) {
    final setActive = parsePbFields(pbBytes(fields, 2) ?? Uint8List(0));
    return RemoteSetActiveEvent(pbInt(setActive, 1) ?? 0);
  }
  if (pbHasField(fields, 8)) {
    final ping = parsePbFields(pbBytes(fields, 8) ?? Uint8List(0));
    return RemotePingRequestEvent(pbInt(ping, 1) ?? 0);
  }
  if (pbHasField(fields, 20)) {
    final inject = parsePbFields(pbBytes(fields, 20) ?? Uint8List(0));
    final appInfo = parsePbFields(pbBytes(inject, 1) ?? Uint8List(0));
    return RemoteImeKeyInjectEvent(
      counter: pbInt(appInfo, 1) ?? 0,
      appLabel: pbString(appInfo, 10),
      appPackage: pbString(appInfo, 12),
    );
  }
  if (pbHasField(fields, 22)) {
    final show = parsePbFields(pbBytes(fields, 22) ?? Uint8List(0));
    final status = parsePbFields(pbBytes(show, 2) ?? Uint8List(0));
    return RemoteImeShowRequestEvent(
      fieldCounter: pbInt(status, 1) ?? 0,
      label: pbString(status, 6),
      value: pbString(status, 2),
    );
  }
  if (pbHasField(fields, 40)) {
    final start = parsePbFields(pbBytes(fields, 40) ?? Uint8List(0));
    return RemoteStartEvent((pbInt(start, 1) ?? 0) != 0);
  }
  if (pbHasField(fields, 50)) {
    final volume = parsePbFields(pbBytes(fields, 50) ?? Uint8List(0));
    return RemoteVolumeEvent(
      volumeMax: pbInt(volume, 6),
      volumeLevel: pbInt(volume, 7),
      muted: (pbInt(volume, 8) ?? 0) != 0,
      playerModel: pbString(volume, 3),
    );
  }
  return const RemoteUnknownEvent();
}
