import 'package:uuid/uuid.dart';

import '../ir/ir_validation_exception.dart';
import '../models/ir_key.dart';
import '../models/remote_device.dart';
import '../util/button_naming.dart';
import 'flipper_ir_parser.dart';
import 'flipper_signal_converter.dart';

/// Ergebnis eines Flipper-Imports: fertige Fernbedienung plus übersprungene
/// Signale mit Begründung.
class FlipperImportResult {
  final RemoteWithKeys remote;
  final List<String> skipped;

  const FlipperImportResult({required this.remote, required this.skipped});

  int get importedCount => remote.keys.length;

  int get skippedCount => skipped.length;
}

/// Baut aus einer geparsten Flipper-`.ir`-Datei eine Fernbedienung.
class FlipperImporter {
  /// Erzeugt eine neue Fernbedienung samt Tasten.
  ///
  /// Nicht unterstützte Signale werden nicht abgebrochen, sondern in
  /// [FlipperImportResult.skipped] mit Begründung gesammelt.
  static FlipperImportResult buildRemote({
    required FlipperIrFile file,
    required String remoteName,
    DeviceCategory category = DeviceCategory.other,
    String? roomId,
    String? id,
    String Function()? newId,
    DateTime Function()? clock,
  }) {
    final name = remoteName.trim();
    if (name.isEmpty) {
      throw ArgumentError('Der Name der Fernbedienung darf nicht leer sein.');
    }
    final generateId = newId ?? const Uuid().v4;
    final now = (clock ?? DateTime.now)();
    final deviceId = id ?? generateId();

    final keys = <IrKey>[];
    final skipped = <String>[];
    for (final signal in file.signals) {
      try {
        final code = FlipperSignalConverter.toIrCode(signal);
        final naming = ButtonNaming.describe(signal.name);
        keys.add(
          IrKey(
            id: generateId(),
            remoteId: deviceId,
            label: naming.label,
            iconKey: naming.iconKey,
            position: keys.length,
            code: code,
            createdAt: now,
          ),
        );
      } on IrValidationException catch (error) {
        skipped.add('${signal.name}: ${error.message}');
      }
    }

    final device = RemoteDevice(
      id: deviceId,
      name: name,
      roomId: roomId,
      category: category,
      iconKey: category.iconKey,
      isFavorite: false,
      createdAt: now,
      updatedAt: now,
    );
    return FlipperImportResult(
      remote: RemoteWithKeys(device: device, keys: keys),
      skipped: skipped,
    );
  }

  /// Leitet einen Fernbedienungsnamen aus einem Dateinamen ab
  /// (z. B. `Samsung_TV.ir` → `Samsung TV`).
  static String remoteNameFromFileName(String fileName) {
    var base = fileName.replaceAll('\\', '/');
    final slash = base.lastIndexOf('/');
    if (slash >= 0) base = base.substring(slash + 1);
    if (base.toLowerCase().endsWith('.ir')) {
      base = base.substring(0, base.length - 3);
    }
    base = base.replaceAll(RegExp(r'[_]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return base.isEmpty ? 'Flipper-Fernbedienung' : base;
  }
}
