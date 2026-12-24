import 'dart:io';

import 'lan_device.dart';

/// Baut ein Wake-on-LAN-Magic-Packet für eine MAC-Adresse:
/// 6 × 0xFF gefolgt von der MAC-Adresse 16-mal wiederholt.
/// Wirft [LanRemoteException] bei ungültiger Adresse.
List<int> buildMagicPacket(String macAddress) {
  final cleaned = macAddress.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
  if (cleaned.length != 12) {
    throw const LanRemoteException(
      'Die MAC-Adresse ist ungültig (Format XX:XX:XX:XX:XX:XX).',
    );
  }
  final mac = <int>[
    for (var i = 0; i < 12; i += 2)
      int.parse(cleaned.substring(i, i + 2), radix: 16),
  ];
  return <int>[
    ...List<int>.filled(6, 0xff),
    for (var i = 0; i < 16; i++) ...mac,
  ];
}

/// Sendet ein Magic-Packet per UDP-Broadcast (Port 9).
class WakeOnLanService {
  final Future<RawDatagramSocket> Function() _bind;

  WakeOnLanService({Future<RawDatagramSocket> Function()? bind})
    : _bind = bind ?? (() => RawDatagramSocket.bind(InternetAddress.anyIPv4, 0));

  Future<void> send(String macAddress) async {
    final packet = buildMagicPacket(macAddress);
    RawDatagramSocket? socket;
    try {
      socket = await _bind();
      socket.broadcastEnabled = true;
      for (final target in <String>['192.168.255.255', '255.255.255.255']) {
        socket.send(packet, InternetAddress(target), 9);
      }
    } catch (_) {
      throw const LanRemoteException(
        'Aufweck-Signal (Wake-on-LAN) konnte nicht gesendet werden.',
      );
    } finally {
      socket?.close();
    }
  }
}
