import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_lan_adapter.dart';
import 'package:ultra_remote/backend/lan/lan_certificate.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/protobuf_codec.dart';

class _FakeCertService implements LanCertificateService {
  @override
  Future<LanClientCertificate> generate(String clientName) async {
    return LanClientCertificate(
      certPem: '-----BEGIN CERTIFICATE-----\nAA==\n-----END CERTIFICATE-----',
      keyPem: '-----BEGIN PRIVATE KEY-----\nAA==\n-----END PRIVATE KEY-----',
      modulus: BigInt.from(0xC1D2),
      exponent: BigInt.from(65537),
    );
  }
}

List<int> _der(int tag, List<int> content) =>
    <int>[tag, content.length, ...content];

Uint8List _serverCertificateDer() {
  final algorithm = _der(0x30, <int>[
    ..._der(0x06, <int>[0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01]),
    ..._der(0x05, <int>[]),
  ]);
  final rsaKey = _der(0x30, <int>[
    ..._der(0x02, <int>[0x00, 0xBE, 0xEF]),
    ..._der(0x02, <int>[0x01, 0x00, 0x01]),
  ]);
  final spki = _der(0x30, <int>[
    ...algorithm,
    ..._der(0x03, <int>[0x00, ...rsaKey]),
  ]);
  final tbs = _der(0x30, <int>[
    ..._der(0xa0, _der(0x02, <int>[0x02])),
    ..._der(0x02, <int>[0x01]),
    ..._der(0x30, <int>[]),
    ..._der(0x30, <int>[]),
    ...spki,
  ]);
  return Uint8List.fromList(_der(0x30, <int>[...tbs, ..._der(0x30, <int>[])]));
}

Uint8List _serverMessage(int field) {
  final writer = PbWriter()
    ..varintFieldAlways(1, 2)
    ..varintFieldAlways(2, 200)
    ..messageField(field, const <int>[]);
  return framePbMessage(writer.toBytes());
}

List<int> _intBytes(BigInt value) {
  final bytes = <int>[];
  var remaining = value;
  while (remaining > BigInt.zero) {
    bytes.insert(0, (remaining & BigInt.from(0xff)).toInt());
    remaining >>= 8;
  }
  return bytes.isEmpty ? <int>[0] : bytes;
}

Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  test('Pairing läuft bis zum Code und dann zum Secret', () async {
    final device = LanDevice(
      id: 'mac:aa:bb',
      name: 'Wohnzimmer TV',
      host: '192.168.1.50',
      port: 6466,
      type: LanDeviceType.androidTv,
    );
    final certStore = InMemoryLanCertificateStore();
    final fakeTransport = FakeLanByteTransport()
      ..peerCertificateDer = _serverCertificateDer();
    var factoryPort = 0;
    final service = AndroidTvPairingService(
      device: device,
      certStore: certStore,
      certService: _FakeCertService(),
      transportFactory: (host, port, certDer, keyDer) async {
        factoryPort = port;
        return fakeTransport;
      },
    );

    final startFuture = service.start();
    await _pump();
    expect(factoryPort, 6467);
    expect(fakeTransport.sent, hasLength(1)); // pairing_request
    fakeTransport.deliver(_serverMessage(11)); // pairing_request_ack
    await _pump();
    expect(fakeTransport.sent, hasLength(2)); // options
    fakeTransport.deliver(_serverMessage(20)); // options
    await _pump();
    expect(fakeTransport.sent, hasLength(3)); // configuration
    fakeTransport.deliver(_serverMessage(31)); // configuration_ack
    await startFuture;
    expect(service.state, LanPairingState.waitingForCode);

    // Erwarteten Code aus dem Secret-Hash ableiten (Suffix 0102).
    final hash = crypto.sha256
        .convert(<int>[
          ..._intBytes(BigInt.from(0xC1D2)),
          ..._intBytes(BigInt.from(65537)),
          ..._intBytes(BigInt.from(0xBEEF)),
          ..._intBytes(BigInt.from(65537)),
          0x01,
          0x02,
        ])
        .bytes;
    final correctCode =
        '${hash[0].toRadixString(16).padLeft(2, '0').toUpperCase()}0102';
    final wrongCode =
        '${((hash[0] + 1) % 256).toRadixString(16).padLeft(2, '0').toUpperCase()}0102';

    await expectLater(
      service.finish(wrongCode),
      throwsA(isA<LanRemoteException>()),
    );
    expect(service.state, LanPairingState.waitingForCode);

    final finishFuture = service.finish(correctCode);
    await _pump();
    // Gesendete Secret-Nachricht prüfen.
    final lastSent = fakeTransport.sent.last;
    final decoder = PbFrameDecoder();
    final outer = parsePbFields(decoder.add(lastSent).single);
    final secret = parsePbFields(pbBytes(outer, 40)!);
    expect(pbBytes(secret, 1), hash);
    fakeTransport.deliver(_serverMessage(41)); // secret_ack
    await finishFuture;
    expect(service.state, LanPairingState.paired);

    final saved = await certStore.load(device.id);
    expect(saved, isNotNull);
    expect(saved!.modulus, BigInt.from(0xC1D2));
    await service.dispose();
  });

  test('Zu kurzer Code wird ohne Transport abgelehnt', () async {
    final service = AndroidTvPairingService(
      device: const LanDevice(
        id: 'mac:cc:dd',
        name: 'TV',
        host: '192.168.1.51',
        port: 6466,
        type: LanDeviceType.androidTv,
      ),
      certStore: InMemoryLanCertificateStore(),
      certService: _FakeCertService(),
      transportFactory: (host, port, certDer, keyDer) async =>
          FakeLanByteTransport(),
    );
    await expectLater(
      service.finish('123'),
      throwsA(isA<LanRemoteException>()),
    );
  });
}
