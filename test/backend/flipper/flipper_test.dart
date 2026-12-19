import 'package:flutter_test/flutter_test.dart';
import 'package:ultra_remote/backend/flipper/flipper_importer.dart';
import 'package:ultra_remote/backend/flipper/flipper_ir_parser.dart';
import 'package:ultra_remote/backend/flipper/flipper_signal_converter.dart';
import 'package:ultra_remote/backend/ir/ir_encoder_registry.dart';
import 'package:ultra_remote/backend/ir/ir_validation_exception.dart';
import 'package:ultra_remote/backend/models/ir_code.dart';
import 'package:ultra_remote/backend/models/remote_device.dart';

const String _sampleIr = '''
Filetype: IR signals file
Version: 1
#
# Samsung TV Beispiel
#
name: Power
type: parsed
protocol: Samsung32
address: 07 00 00 00
command: 02 00 00 00
#
name: Vol_up
type: parsed
protocol: Samsung32
address: 07 00 00 00
command: 07 00 00 00
#
name: Up
type: raw
frequency: 38000
duty_cycle: 0.330000
data: 9040 4479 596 1648 597 538
#
name: Exotisch
type: parsed
protocol: QUATSCH99
address: 01 00 00 00
command: 02 00 00 00
''';

void main() {
  group('FlipperIrParser', () {
    test('liest geparste und Raw-Signale aus einer .ir-Datei', () {
      final file = FlipperIrParser.parse(_sampleIr);
      expect(file.version, 1);
      expect(file.signals.length, 4);

      final power = file.signals[0];
      expect(power.name, 'Power');
      expect(power.type, FlipperSignalType.parsed);
      expect(power.protocol, 'Samsung32');
      expect(power.addressHex, '07 00 00 00');
      expect(power.commandHex, '02 00 00 00');

      final raw = file.signals[2];
      expect(raw.name, 'Up');
      expect(raw.type, FlipperSignalType.raw);
      expect(raw.frequencyHz, 38000);
      expect(raw.dutyCycle, closeTo(0.33, 0.0001));
      expect(raw.rawTimings, <int>[9040, 4479, 596, 1648, 597, 538]);
    });

    test('akzeptiert BOM, Windows-Zeilenenden und kleine HEX-Buchstaben', () {
      final content = '\uFEFFFiletype: IR signals file\r\nVersion: 1\r\n'
          'name: Power\r\ntype: parsed\r\nprotocol: NEC\r\n'
          'address: 0a 00 00 00\r\ncommand: 1b 00 00 00\r\n';
      final file = FlipperIrParser.parse(content);
      expect(file.signals.single.addressHex, '0A 00 00 00');
      expect(file.signals.single.commandHex, '1B 00 00 00');
    });

    test('meldet Fehler mit Zeilenangabe auf Deutsch', () {
      expect(
        () => FlipperIrParser.parse('Hallo Welt'),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          contains('Zeile 1'),
        )),
      );
      expect(
        () => FlipperIrParser.parse('Version: 1\n'),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          contains('Filetype'),
        )),
      );
      expect(
        () => FlipperIrParser.parse('Filetype: IR signals file\nVersion: 2\n'),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          contains('Dateiversion 2'),
        )),
      );
      expect(
        FlipperIrParser.parse(
          'Filetype: IR signals file\nVersion: 1\nname: A\ntype: parsed\n'
          'protocol: NEC\naddress: 04 00 00 00\ncommand: 08 00 00 00\n',
        ),
        isA<FlipperIrFile>(),
      );
      expect(
        () => FlipperIrParser.parse(
          'Filetype: IR signals file\nVersion: 1\nname: A\ntype: parsed\n'
          'protocol: NEC\naddress: 04 00 00 00\n',
        ),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          allOf(contains('Kommando'), contains('A')),
        )),
      );
      expect(
        () => FlipperIrParser.parse(
          'Filetype: IR signals file\nVersion: 1\nname: A\ntype: raw\n'
          'frequency: 38000\ndata: 9000 4500 560 abc\n',
        ),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          contains('Ungültiger Timing-Wert „abc“'),
        )),
      );
      expect(
        () => FlipperIrParser.parse(
          'Filetype: IR signals file\nVersion: 1\nname: A\ntype: geheim\n',
        ),
        throwsA(isA<FlipperParseException>().having(
          (e) => e.message,
          'message',
          contains('Unbekannter Signaltyp'),
        )),
      );
    });
  });

  group('FlipperSignalConverter', () {
    FlipperSignal parsed(String protocol, String address, String command) =>
        FlipperSignal(
          name: 'Test',
          type: FlipperSignalType.parsed,
          line: 1,
          protocol: protocol,
          addressHex: address,
          commandHex: command,
        );

    test('wandelt alle unterstützten Protokolle in kompilierbare Codes um', () {
      final samples = <FlipperSignal>[
        parsed('NEC', '04 00 00 00', '08 00 00 00'),
        parsed('NECext', '01 72 00 00', '1E E1 00 00'),
        parsed('NEC42', '51 00 00 00', '20 00 00 00'),
        parsed('Samsung32', '07 00 00 00', '02 00 00 00'),
        parsed('RC5', '10 00 00 00', '0C 00 00 00'),
        parsed('RC5X', '10 00 00 00', '10 00 00 00'),
        parsed('RC6', '20 00 00 00', '0C 00 00 00'),
        parsed('SIRC', '01 00 00 00', '15 00 00 00'),
        parsed('SIRC15', '30 00 00 00', '15 00 00 00'),
        parsed('SIRC20', '3A 07 00 00', '32 00 00 00'),
        parsed('Kaseikyo', '41 54 32 00', '05 00 00 00'),
        parsed('Pioneer', 'A5 00 00 00', '1C 00 00 00'),
        parsed('RCA', '0F 00 00 00', '54 00 00 00'),
      ];
      for (final signal in samples) {
        final code = FlipperSignalConverter.toIrCode(signal);
        expect(code.format, IrCodeFormat.protocol, reason: signal.protocol);
        final compiled = IrEncoderRegistry.instance.compile(code, preview: true);
        expect(compiled.pattern.length, greaterThan(4), reason: signal.protocol);
        expect(compiled.pattern.length.isEven, isTrue, reason: signal.protocol);
      }
    });

    test('übernimmt Flipper-Werte korrekt in die Encoder-Parameter', () {
      final necExt = FlipperSignalConverter.toIrCode(
        parsed('NECext', '01 72 00 00', '1E E1 00 00'),
      );
      expect(necExt.protocolId, 'necext');
      expect(necExt.params, <String, dynamic>{'address': '7201', 'command': '1E'});

      final sirc20 = FlipperSignalConverter.toIrCode(
        parsed('SIRC20', '3A 07 00 00', '32 00 00 00'),
      );
      expect(sirc20.params, <String, dynamic>{'address': '073A', 'command': '32'});

      final kaseikyo = FlipperSignalConverter.toIrCode(
        parsed('Kaseikyo', '41 54 32 00', '05 00 00 00'),
      );
      expect(kaseikyo.protocolId, 'kaseikyo');
      expect(
        kaseikyo.params,
        <String, dynamic>{'address': '41 54 32 00', 'command': '05 00'},
      );

      final rc5x = FlipperSignalConverter.toIrCode(
        parsed('RC5X', '10 00 00 00', '50 00 00 00'),
      );
      expect(rc5x.protocolId, 'rc5x');
      expect(rc5x.params['command'], '50');
    });

    test('lehnt unbekannte Protokolle mit deutscher Meldung ab', () {
      expect(
        () => FlipperSignalConverter.toIrCode(
          parsed('NEC42ext', '00 00 00 00', '00 00 00 00'),
        ),
        throwsA(isA<IrValidationException>().having(
          (e) => e.message,
          'message',
          'Das Flipper-Protokoll „NEC42ext“ wird nicht unterstützt.',
        )),
      );
    });

    test('ergänzt bei ungeraden Raw-Aufnahmen eine Abschlusspause', () {
      const signal = FlipperSignal(
        name: 'Raw',
        type: FlipperSignalType.raw,
        line: 1,
        frequencyHz: 38000,
        rawTimings: <int>[9000, 4500, 560],
      );
      final code = FlipperSignalConverter.toIrCode(signal);
      expect(code.format, IrCodeFormat.raw);
      expect(code.pattern, <int>[9000, 4500, 560, 30000]);
    });

    test('Hin- und Rückwandlung über das Flipper-Format bleibt stabil', () {
      final original = FlipperSignalConverter.toIrCode(
        parsed('NECext', '01 72 00 00', '1E E1 00 00'),
      );
      final flipper = FlipperSignalConverter.fromIrCode(name: 'Power', code: original);
      expect(flipper!.protocol, 'NECext');
      final again = FlipperSignalConverter.toIrCode(flipper);
      expect(again.params, original.params);
    });
  });

  group('FlipperImporter', () {
    test('baut eine Fernbedienung und sammelt übersprungene Signale', () {
      final file = FlipperIrParser.parse(_sampleIr);
      final ids = <String>['remote-1', 'key-1', 'key-2', 'key-3'];
      var counter = 0;
      final result = FlipperImporter.buildRemote(
        file: file,
        remoteName: 'Samsung TV',
        category: DeviceCategory.tv,
        newId: () => ids[counter++],
        clock: () => DateTime(2026, 5, 1),
      );

      expect(result.remote.device.id, 'remote-1');
      expect(result.remote.device.name, 'Samsung TV');
      expect(result.remote.device.category, DeviceCategory.tv);
      expect(result.importedCount, 3);
      expect(result.skippedCount, 1);
      expect(result.skipped.single, contains('QUATSCH99'));

      final keys = result.remote.keys;
      expect(keys.map((k) => k.label), <String>['Ein/Aus', 'Lauter', 'Hoch']);
      expect(keys.map((k) => k.iconKey), <String?>['power', 'vol_up', 'up']);
      expect(keys.map((k) => k.position), <int>[0, 1, 2]);
      expect(keys[2].code.format, IrCodeFormat.raw);
    });

    test('leitet Dateinamen in lesbare Namen um', () {
      expect(
        FlipperImporter.remoteNameFromFileName(r'C:\ir\Samsung_TV.ir'),
        'Samsung TV',
      );
      expect(FlipperImporter.remoteNameFromFileName('LG.IR'), 'LG');
      expect(FlipperImporter.remoteNameFromFileName('.ir'), 'Flipper-Fernbedienung');
    });
  });
}
