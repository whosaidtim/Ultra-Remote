import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/lan/android_tv_messages.dart';
import 'package:ultra_remote/backend/lan/lan_certificate.dart';
import 'package:ultra_remote/backend/lan/protobuf_codec.dart';

List<int> _der(int tag, List<int> content) =>
    <int>[tag, content.length, ...content];

Uint8List _fakeCertificateDer() {
  final algorithm = _der(0x30, <int>[
    ..._der(0x06, <int>[0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01]),
    ..._der(0x05, <int>[]),
  ]);
  final rsaKey = _der(0x30, <int>[
    ..._der(0x02, <int>[0x00, 0xc1]),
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

void main() {
  group('Protobuf-Codec und Framing', () {
    test('KeyInject für HOME hat die erwarteten Bytes', () {
      final message = buildKeyInjectMessage(
        RemoteKey.home.androidKeyCode,
        RemoteDirection.short,
      );
      expect(message, <int>[0x52, 0x04, 0x08, 0x03, 0x10, 0x03]);
      expect(framePbMessage(message), <int>[
        0x06,
        0x52,
        0x04,
        0x08,
        0x03,
        0x10,
        0x03,
      ]);
    });

    test('Frame-Decoder übersteht byteweise Zustellung', () {
      final framed = framePbMessage(
        buildKeyInjectMessage(26, RemoteDirection.short),
      );
      final decoder = PbFrameDecoder();
      final messages = <Uint8List>[];
      for (final byte in framed) {
        messages.addAll(decoder.add(<int>[byte]));
      }
      expect(messages, hasLength(1));
      final fields = parsePbFields(messages.single);
      // Äußeres Feld 10 umhüllt die KeyInject-Nachricht.
      final inner = parsePbFields(pbBytes(fields, 10)!);
      expect(pbInt(inner, 1), 26);
      expect(pbInt(inner, 2), 3);
    });

    test('IME-Batch-Edit trägt Text und Zähler', () {
      final message = buildImeBatchEditMessage(
        'Hallo',
        imeCounter: 7,
        fieldCounter: 3,
      );
      final fields = parsePbFields(message);
      final batch = parsePbFields(pbBytes(fields, 21)!);
      expect(pbInt(batch, 1), 7);
      expect(pbInt(batch, 2), 3);
      final editInfo = parsePbFields(pbBytes(batch, 3)!);
      expect(pbInt(editInfo, 1), 1);
      final imeObject = parsePbFields(pbBytes(editInfo, 2)!);
      expect(pbInt(imeObject, 1), 5);
      expect(pbInt(imeObject, 2), 5);
      expect(pbString(imeObject, 3), 'Hallo');
    });

    test('Configure-Antwort enthält Geräteinfo', () {
      final message = buildConfigureMessage(
        code1: androidTvActiveFeatures,
        model: 'Ultra Remote',
        vendor: 'whosaidtim',
        packageName: 'de.whosaidtim.ultraremote',
        appVersion: '1.1',
      );
      final event = parseRemoteMessage(message);
      expect(event, isA<RemoteConfigureEvent>());
      final configure = event as RemoteConfigureEvent;
      expect(configure.supportedFeatures, androidTvActiveFeatures);
      expect(configure.model, 'Ultra Remote');
      expect(configure.vendor, 'whosaidtim');
      expect(configure.appVersion, '1.1');
    });

    test('Eingehende Configure-Nachricht wird gelesen', () {
      final deviceInfo = PbWriter()
        ..stringField(1, 'Bravia')
        ..stringField(2, 'Sony')
        ..stringField(6, '2.0');
      final configure = PbWriter()
        ..varintFieldAlways(1, 615)
        ..messageField(2, deviceInfo.toBytes());
      final message = PbWriter()..messageField(1, configure.toBytes());
      final event = parseRemoteMessage(message.toBytes())
          as RemoteConfigureEvent;
      expect(event.supportedFeatures, 615);
      expect(event.model, 'Bravia');
      expect(event.vendor, 'Sony');
    });

    test('Polo-Nachrichten: Request, Options und Configuration', () {
      final request = parsePoloMessage(
        buildPairingRequestMessage('Ultra Remote'),
      );
      expect(request.status, 200);
      final requestFields = parsePbFields(
        buildPairingRequestMessage('Ultra Remote'),
      );
      final inner = parsePbFields(pbBytes(requestFields, 10)!);
      expect(pbString(inner, 1), 'atvremote');
      expect(pbString(inner, 2), 'Ultra Remote');

      final options = parsePoloMessage(buildPairingOptionsMessage());
      expect(options.hasOptions, isTrue);
      final configuration = parsePoloMessage(
        buildPairingConfigurationMessage(),
      );
      expect(configuration.isOk, isTrue);
      final configFields = parsePbFields(
        buildPairingConfigurationMessage(),
      );
      final configInner = parsePbFields(pbBytes(configFields, 30)!);
      expect(pbInt(configInner, 2), 1);
    });
  });

  group('Zertifikat-Hilfen', () {
    test('RSA-Zahlen werden aus der DER-Struktur gelesen', () {
      final numbers = parseRsaPublicNumbersFromCertificateDer(
        _fakeCertificateDer(),
      );
      expect(numbers.modulus, BigInt.from(0xc1));
      expect(numbers.exponent, BigInt.from(65537));
    });

    test('PEM wird zu DER', () {
      final der = pemToDer(
        '-----BEGIN CERTIFICATE-----\nAAEC\n-----END CERTIFICATE-----\n',
      );
      expect(der, <int>[0, 1, 2]);
    });
  });
}
