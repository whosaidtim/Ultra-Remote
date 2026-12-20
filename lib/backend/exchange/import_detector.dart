import 'dart:convert';

import '../flipper/flipper_ir_parser.dart';
import '../models/remote_device.dart';
import '../models/ultra_remote_package.dart';
import 'iodn_importer.dart';
import 'ultraremote_codec.dart';

/// Erkannte Dateiformate für den allgemeinen Datei-Import.
enum ImportFileFormat {
  /// Eigene Sicherung (`.ultraremote`, `format: "ultraremote"`).
  ultraRemote,

  /// Sicherung der App „IR Blaster“ (`schema: "irblaster.backup"`).
  iodnBackup,

  /// Flipper-Datei (`.ir`, Kopfzeile `Filetype: IR signals file`).
  flipperIr,

  /// Kein bekanntes Format.
  unknown,
}

/// Ergebnis der Format-Erkennung einer importierten Datei.
///
/// Genau ein Fachfeld ist je nach [format] gefüllt:
/// [ultraRemotePackage] bei `ultraRemote`, [iodnRemotes] (bereits
/// umgewandelt) bei `iodnBackup` und [flipperFile] bei `flipperIr`.
/// Bei einem erkannten, aber fehlerhaften Format ist das Fachfeld leer und
/// [errorMessage] enthält eine deutsche Meldung für die Oberfläche.
class DetectedImport {
  final ImportFileFormat format;
  final String fileName;
  final String content;
  final UltraRemotePackage? ultraRemotePackage;
  final List<RemoteWithKeys> iodnRemotes;
  final FlipperIrFile? flipperFile;
  final String? errorMessage;

  const DetectedImport({
    required this.format,
    required this.fileName,
    required this.content,
    this.ultraRemotePackage,
    this.iodnRemotes = const <RemoteWithKeys>[],
    this.flipperFile,
    this.errorMessage,
  });
}

/// Erkennt das Format einer Datei und liest sie – soweit möglich – ein.
///
/// Reihenfolge: JSON-Formate (Ultra Remote und IR Blaster) vor dem
/// Flipper-Kopfzeilen-Format. Die Erkennung wirft niemals eine Ausnahme;
/// Fehler werden als deutsche Meldung in [DetectedImport.errorMessage]
/// zurückgegeben.
class ImportDetector {
  /// Kopfzeile einer Flipper-`.ir`-Datei.
  static const String flipperHeader = 'Filetype: IR signals file';

  const ImportDetector();

  /// Erkennt das Format von [content] (Dateiname nur zur Anzeige).
  static DetectedImport detect({
    required String fileName,
    required String content,
  }) {
    // Eine führende UTF-8-Markierung (BOM) kann JSON-Parser stören.
    final text = content.startsWith('\uFEFF')
        ? content.substring(1)
        : content;

    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      // Kein JSON: weiter mit der Prüfung auf das Flipper-Format.
      decoded = null;
    }

    if (decoded is Map) {
      final json = Map<String, dynamic>.from(decoded);

      if (json['schema'] == IodnImporter.schemaId) {
        return _detectIodn(fileName, content, json);
      }
      if (json['format'] == UltraRemoteCodec.formatId) {
        return _detectUltraRemote(fileName, content, text);
      }
      // JSON ohne bekannte Kennung: weiter zur Flipper-Prüfung.
    }

    if (text.contains(flipperHeader)) {
      return _detectFlipper(fileName, content, text);
    }

    return DetectedImport(
      format: ImportFileFormat.unknown,
      fileName: fileName,
      content: content,
      errorMessage:
          'Die Datei konnte nicht erkannt werden. Unterstützt werden '
          'Ultra-Remote-Sicherungen (.ultraremote), Sicherungen der App '
          '„IR Blaster“ und Flipper-IR-Dateien (.ir).',
    );
  }

  /// IR-Blaster-Backup: Umwandlung ausführen, Fehler abfangen.
  static DetectedImport _detectIodn(
    String fileName,
    String content,
    Map<String, dynamic> json,
  ) {
    try {
      final result = IodnImporter.convertMap(json);
      return DetectedImport(
        format: ImportFileFormat.iodnBackup,
        fileName: fileName,
        content: content,
        iodnRemotes: result.remotes,
      );
    } on IodnImportException catch (error) {
      return DetectedImport(
        format: ImportFileFormat.iodnBackup,
        fileName: fileName,
        content: content,
        errorMessage: error.message,
      );
    } catch (_) {
      return DetectedImport(
        format: ImportFileFormat.iodnBackup,
        fileName: fileName,
        content: content,
        errorMessage:
            'Die IR-Blaster-Sicherung konnte nicht gelesen werden.',
      );
    }
  }

  /// Ultra-Remote-Paket: Dekodieren, Fehler behalten das Format bei.
  static DetectedImport _detectUltraRemote(
    String fileName,
    String content,
    String text,
  ) {
    try {
      final package = const UltraRemoteCodec().decode(text);
      return DetectedImport(
        format: ImportFileFormat.ultraRemote,
        fileName: fileName,
        content: content,
        ultraRemotePackage: package,
      );
    } on UltraRemoteFormatException catch (error) {
      return DetectedImport(
        format: ImportFileFormat.ultraRemote,
        fileName: fileName,
        content: content,
        errorMessage: error.message,
      );
    } catch (_) {
      return DetectedImport(
        format: ImportFileFormat.ultraRemote,
        fileName: fileName,
        content: content,
        errorMessage: 'Die Ultra-Remote-Datei konnte nicht gelesen werden.',
      );
    }
  }

  /// Flipper-Datei: Parsen, Fehler als Meldung zurückgeben.
  static DetectedImport _detectFlipper(
    String fileName,
    String content,
    String text,
  ) {
    try {
      final file = FlipperIrParser.parse(text);
      return DetectedImport(
        format: ImportFileFormat.flipperIr,
        fileName: fileName,
        content: content,
        flipperFile: file,
      );
    } on FlipperParseException catch (error) {
      return DetectedImport(
        format: ImportFileFormat.flipperIr,
        fileName: fileName,
        content: content,
        errorMessage: error.message,
      );
    } catch (_) {
      return DetectedImport(
        format: ImportFileFormat.flipperIr,
        fileName: fileName,
        content: content,
        errorMessage: 'Die Flipper-Datei konnte nicht gelesen werden.',
      );
    }
  }
}
