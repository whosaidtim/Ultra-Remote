import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/ir_signal.dart';
import 'package:ultra_remote/backend/platform/file_intent_channel.dart';
import 'package:ultra_remote/backend/platform/ir_transmitter.dart';
import 'package:ultra_remote/frontend/providers/app_providers.dart';

const IrSignal _signal = IrSignal(
  frequencyHz: 38000,
  pattern: <int>[9000, 4500, 562, 562],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const irChannel = MethodChannel(IrTransmitter.channelName);
  const fileChannel = MethodChannel(FileIntentChannel.channelName);

  tearDown(() {
    messenger.setMockMethodCallHandler(irChannel, null);
    messenger.setMockMethodCallHandler(fileChannel, null);
  });

  group('IrTransmitter', () {
    test('liest Emitter-Status und Frequenzbereiche', () async {
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        switch (call.method) {
          case 'hasIrEmitter':
            return true;
          case 'hasIrReceiver':
            return false;
          case 'getCarrierFrequencies':
            return <Map<String, int>>[
              <String, int>{'min': 30000, 'max': 60000},
            ];
        }
        return null;
      });

      final info = await IrTransmitter().probeHardware();
      expect(info.hasIrEmitter, isTrue);
      expect(info.hasIrReceiver, isFalse);
      expect(info.carrierRanges.single.minHz, 30000);
      expect(info.carrierRanges.single.maxHz, 60000);
      expect(info.supportsFrequency(38000), isTrue);
      expect(info.supportsFrequency(20000), isFalse);
    });

    test('liest IR-Empfänger-Status auch ohne Sender', () async {
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        switch (call.method) {
          case 'hasIrEmitter':
            return false;
          case 'hasIrReceiver':
            return true;
        }
        return null;
      });
      final info = await IrTransmitter().probeHardware();
      expect(info.hasIrEmitter, isFalse);
      expect(info.hasIrReceiver, isTrue);
      expect(info.carrierRanges, isEmpty);
    });

    test('meldet fehlenden IR-Blaster korrekt', () async {
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        if (call.method == 'hasIrEmitter') return false;
        return null;
      });
      final info = await IrTransmitter().probeHardware();
      expect(info.hasIrEmitter, isFalse);
    });

    test('fängt fehlende Plugin-Implementierung ab', () async {
      final info = await IrTransmitter().probeHardware();
      expect(info.hasIrEmitter, isFalse);
      await expectLater(
        IrTransmitter().transmit(_signal),
        throwsA(isA<IrTransmissionException>().having(
          (e) => e.message,
          'message',
          contains('nicht verfügbar'),
        )),
      );
    });

    test('sendet Frequenz und Muster über den Kanal', () async {
      MethodCall? captured;
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        captured = call;
        return null;
      });
      await IrTransmitter().transmit(_signal);
      expect(captured!.method, 'transmit');
      final args = Map<String, dynamic>.from(captured!.arguments as Map);
      expect(args['frequencyHz'], 38000);
      expect(args['pattern'], <int>[9000, 4500, 562, 562]);
    });

    test('übersetzt Platformfehler in deutsche Meldungen', () async {
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        throw PlatformException(code: 'IR_TRANSMIT', message: 'busy');
      });
      await expectLater(
        IrTransmitter().transmit(_signal),
        throwsA(isA<IrTransmissionException>().having(
          (e) => e.message,
          'message',
          'Das IR-Signal konnte nicht gesendet werden: busy',
        )),
      );
    });
  });

  group('IrSendService', () {
    const code = IrCode.raw(
      frequencyHz: 38000,
      pattern: <int>[9000, 4500],
    );

    test('sendet erfolgreich über den Kanal', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(irChannel, (call) async {
        calls.add(call);
        return null;
      });
      final outcome =
          await IrSendService(transmitter: IrTransmitter()).sendCode(code);
      expect(outcome.ok, isTrue);
      expect(outcome.errorMessage, isNull);
      expect(calls.single.method, 'transmit');
    });

    test('meldet fehlende native Schnittstelle', () async {
      final outcome =
          await IrSendService(transmitter: IrTransmitter()).sendCode(code);
      expect(outcome.ok, isFalse);
      expect(outcome.errorMessage, contains('nicht verfügbar'));
    });

    test('meldet ungültige Codes', () async {
      final outcome = await IrSendService(transmitter: IrTransmitter()).sendCode(
        const IrCode.raw(frequencyHz: 38000, pattern: <int>[9000]),
      );
      expect(outcome.ok, isFalse);
      expect(outcome.errorMessage, isNotEmpty);
    });
  });

  group('FileIntentChannel', () {
    test('holt eine vorgemerkte Datei ab', () async {
      messenger.setMockMethodCallHandler(fileChannel, (call) async {
        if (call.method == 'getPendingImport') {
          return <String, dynamic>{
            'name': 'Fernbedienung.ultraremote',
            'content': '{"format":"ultraremote"}',
            'mimeType': 'application/x-ultraremote',
          };
        }
        return null;
      });
      final incoming = await FileIntentChannel().getPendingImport();
      expect(incoming, isNotNull);
      expect(incoming!.name, 'Fernbedienung.ultraremote');
      expect(incoming.content, contains('ultraremote'));
      expect(incoming.hasError, isFalse);
    });

    test('teilt Dateien über den Kanal', () async {
      MethodCall? captured;
      messenger.setMockMethodCallHandler(fileChannel, (call) async {
        captured = call;
        return true;
      });
      final ok = await FileIntentChannel().shareFile(
        path: r'C:\cache\test.ultraremote',
        title: 'Meine Fernbedienung',
      );
      expect(ok, isTrue);
      expect(captured!.method, 'shareFile');
      final args = Map<String, dynamic>.from(captured!.arguments as Map);
      expect(args['path'], r'C:\cache\test.ultraremote');
      expect(args['mimeType'], 'application/x-ultraremote');
      expect(args['title'], 'Meine Fernbedienung');
    });

    test('empfängt Rückrufe bei neuen Dateien', () async {
      var calls = 0;
      final channel = FileIntentChannel();
      channel.setIncomingHandler(() => calls++);
      await messenger.handlePlatformMessage(
        FileIntentChannel.channelName,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('onFileImport')),
        (_) {},
      );
      expect(calls, 1);
    });

    test('verhält sich ohne Plugin neutral', () async {
      final channel = FileIntentChannel();
      expect(await channel.getPendingImport(), isNull);
      expect(await channel.shareFile(path: 'x.ultraremote'), isFalse);
    });
  });
}
