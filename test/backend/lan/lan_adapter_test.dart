import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ultra_remote/backend/lan/android_tv_lan_adapter.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/lan_certificate.dart';
import 'package:ultra_remote/backend/lan/lan_device.dart';
import 'package:ultra_remote/backend/lan/lan_stores.dart';
import 'package:ultra_remote/backend/lan/protobuf_codec.dart';
import 'package:ultra_remote/backend/lan/remote_adapter.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_key.dart';
import 'package:ultra_remote/backend/models/remote_device.dart';

class _FakeCertService implements LanCertificateService {
  @override
  Future<LanClientCertificate> generate(String clientName) async {
    return LanClientCertificate(
      certPem: '-----BEGIN CERTIFICATE-----\nAA==\n-----END CERTIFICATE-----',
      keyPem: '-----BEGIN PRIVATE KEY-----\nAA==\n-----END PRIVATE KEY-----',
      modulus: BigInt.from(12345),
      exponent: BigInt.from(65537),
    );
  }
}

Future<void> _pump() => Future<void>.delayed(Duration.zero);

void main() {
  group('IR-Adapter-Routing', () {
    test('sendKey nutzt den Code der kanonischen Taste', () async {
      const expectedCode = IrCode.protocol(
        protocolId: 'nec',
        params: <String, Object?>{'address': 1, 'command': 2},
      );
      final sent = <IrCode>[];
      final remote = RemoteWithKeys(
        device: RemoteDevice(
          id: 'r1',
          name: 'TV',
          category: DeviceCategory.tv,
          iconKey: 'tv',
          isFavorite: false,
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        ),
        keys: <IrKey>[
          IrKey(
            id: 'k1',
            remoteId: 'r1',
            label: 'Ein/Aus',
            position: 0,
            code: expectedCode,
            createdAt: DateTime(2026),
          ),
        ],
      );
      final adapter = createIrRemoteAdapter(remote, (code) async {
        sent.add(code);
        return true;
      });
      await adapter.sendKey(RemoteKey.power);
      expect(sent, hasLength(1));
      expect(sent.single.protocolId, 'nec');

      await expectLater(
        adapter.sendKey(RemoteKey.home),
        throwsA(isA<LanRemoteException>()),
      );
      await expectLater(
        adapter.sendText('Hallo'),
        throwsA(isA<LanRemoteException>()),
      );
    });
  });

  group('AndroidTV-LAN-Adapter', () {
    test('Connect-Handshake, Tasten und Text über Fake-Transport', () async {
      final fakeTransport = FakeLanByteTransport();
      final adapter = AndroidTvLanAdapter(
        device: const LanDevice(
          id: 'mac:aa:bb',
          name: 'Wohnzimmer TV',
          host: '192.168.1.50',
          port: 6466,
          type: LanDeviceType.androidTv,
          paired: true,
        ),
        certStore: InMemoryLanCertificateStore(),
        certService: _FakeCertService(),
        transportFactory: (host, port, certDer, keyDer) async =>
            fakeTransport,
      );

      await expectLater(
        adapter.sendKey(RemoteKey.home),
        throwsA(isA<LanRemoteException>()),
      );

      final connectFuture = adapter.connect();
      await _pump();
      fakeTransport.deliver(
        framePbMessage(
          buildConfigureMessage(
            code1: 615,
            model: 'Bravia',
            vendor: 'Sony',
            packageName: 'com.google.android.tvlauncher',
            appVersion: '2.0',
          ),
        ),
      );
      fakeTransport.deliver(
        framePbMessage(buildSetActiveMessage(androidTvActiveFeatures)),
      );
      final startInner = PbWriter()..varintFieldAlways(1, 1);
      final startWriter = PbWriter()..messageField(40, startInner.toBytes());
      fakeTransport.deliver(framePbMessage(startWriter.toBytes()));
      await connectFuture;
      expect(adapter.isConnected, isTrue);

      await adapter.sendKey(RemoteKey.dpadUp);
      final decoder = PbFrameDecoder();
      final keyOuter = parsePbFields(decoder.add(fakeTransport.sent.last).single);
      final keyInner = parsePbFields(pbBytes(keyOuter, 10)!);
      expect(pbInt(keyInner, 1), 19);
      expect(pbInt(keyInner, 2), 3);

      await adapter.sendText('Hallo TV');
      final textOuter = parsePbFields(decoder.add(fakeTransport.sent.last).single);
      expect(pbHasField(textOuter, 21), isTrue);

      // App-Status aus IME-Key-Inject als MediaInfo.
      final appInfo = PbWriter()
        ..varintFieldAlways(1, 9)
        ..stringField(10, 'YouTube')
        ..stringField(12, 'com.google.android.youtube.tv');
      final inject = PbWriter()..messageField(1, appInfo.toBytes());
      final injectOuter = PbWriter()..messageField(20, inject.toBytes());
      fakeTransport.deliver(framePbMessage(injectOuter.toBytes()));
      await _pump();
      expect(adapter.currentMedia.appLabel, 'YouTube');
      expect(adapter.currentMedia.hasData, isTrue);

      await adapter.dispose();
    });
  });

  group('Persistenz', () {
    test('Geräte-Store speichert, aktualisiert und löscht', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = SharedPreferencesLanDeviceStore(
        () async => SharedPreferences.getInstance(),
      );
      const device = LanDevice(
        id: 'mac:aa:bb',
        name: 'TV',
        host: '192.168.1.50',
        port: 6466,
        type: LanDeviceType.androidTv,
      );
      await store.upsert(device);
      await store.upsert(device.copyWith(roomId: 'room-1', paired: true));
      var loaded = await store.loadAll();
      expect(loaded, hasLength(1));
      expect(loaded.single.roomId, 'room-1');
      expect(loaded.single.paired, isTrue);
      await store.deleteById(device.id);
      loaded = await store.loadAll();
      expect(loaded, isEmpty);
    });

    test('Zertifikat-Store (In-Memory) rundläuft', () async {
      final store = InMemoryLanCertificateStore();
      final cert = LanClientCertificate(
        certPem: 'C',
        keyPem: 'K',
        modulus: BigInt.from(42),
        exponent: BigInt.from(65537),
      );
      await store.save('d1', cert);
      expect((await store.load('d1'))!.modulus, BigInt.from(42));
      await store.delete('d1');
      expect(await store.load('d1'), isNull);
    });
  });
}
