import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/catalog_models.dart';
import 'catalog_database.dart';
import 'catalog_loader.dart';
import 'catalog_repository.dart';

/// Ergebnis einer Katalog-Aktualisierung über [CatalogUpdateService].
class CatalogUpdateOutcome {
  /// Ob die Datenbank ersetzt wurde oder bereits aktuell war.
  final CatalogUpdateStatus status;

  /// Version der (nun) aktiven Datenbank.
  final int version;

  /// Kennzahlen der neuen Datenbank; nur bei `updated` gesetzt.
  final CatalogStats? stats;

  const CatalogUpdateOutcome({
    required this.status,
    required this.version,
    this.stats,
  });
}

/// Status einer Katalog-Aktualisierung.
enum CatalogUpdateStatus { updated, upToDate }

/// Fehler bei der Katalog-Aktualisierung mit deutscher Nutzermeldung.
class CatalogUpdateException implements Exception {
  final String message;

  const CatalogUpdateException(this.message);

  @override
  String toString() => message;
}

/// Lädt eine neuere Gerätedatenbank von GitHub herunter und ersetzt die
/// lokal gecachte Kopie, ohne dass die App neu gestartet werden muss.
///
/// Die heruntergeladene Datei wird zunächst als temporäre Datenbank
/// geprüft (Version und Kennzahlen müssen plausibel sein) und erst dann
/// an die Zielposition im App-Datenverzeichnis übernommen.
class CatalogUpdateService {
  /// Download-Adresse der neuesten Katalogdatenbank (GitHub-Release).
  static const String downloadUrl =
      'https://github.com/whosaidtim/Ultra-Remote/releases/latest/download/flipper_irdb.db';

  /// Maximale Größe der heruntergeladenen Datenbank (40 MB).
  static const int _maxBytes = 40 * 1024 * 1024;

  /// App-Datenverzeichnis, in dem die Katalogdatenbank gecacht wird.
  final Directory supportDirectory;

  CatalogUpdateService(this.supportDirectory);

  /// Prüft, ob eine neuere Katalogdatenbank verfügbar ist, und übernimmt
  /// sie bei Bedarf. [url] überschreibt die Standard-Download-Adresse
  /// (nur für Tests).
  ///
  /// Wirft eine [CatalogUpdateException] mit deutscher Meldung, wenn der
  /// Download oder die Prüfung der Datei fehlschlägt.
  Future<CatalogUpdateOutcome> checkAndUpdate(
    CatalogRepository repository, {
    String? url,
  }) async {
    final catalogDir = Directory(p.join(supportDirectory.path, 'catalog'));
    await catalogDir.create(recursive: true);
    final tempFile = File(p.join(catalogDir.path, 'update_tmp.db'));

    CatalogRepository? tempRepository;
    try {
      await _download(url ?? downloadUrl, tempFile);

      // Heruntergeladene Datei als Datenbank prüfen, bevor sie die
      // bisherige Kopie ersetzt.
      final int newVersion;
      final CatalogStats newStats;
      try {
        tempRepository = CatalogRepository(
          CatalogDatabase.openFile(tempFile.path),
        );
        newVersion = tempRepository.catalogVersion;
        newStats = tempRepository.getStats();
      } catch (_) {
        throw const CatalogUpdateException(
          'Die heruntergeladene Datenbank ist ungültig.',
        );
      }
      if (newVersion <= 0 ||
          newStats.brandCount <= 0 ||
          newStats.deviceCount <= 0 ||
          newStats.signalCount <= 0) {
        throw const CatalogUpdateException(
          'Die heruntergeladene Datenbank ist ungültig.',
        );
      }

      final currentVersion = repository.catalogVersion;
      if (newVersion <= currentVersion) {
        return CatalogUpdateOutcome(
          status: CatalogUpdateStatus.upToDate,
          version: currentVersion,
        );
      }

      // Temp-Datenbank schließen, damit die Datei kopiert und danach
      // gelöscht werden kann.
      tempRepository.dispose();
      tempRepository = null;

      final targetFile = CatalogLoader.databaseFileIn(supportDirectory);
      await targetFile.parent.create(recursive: true);
      if (await targetFile.exists()) await targetFile.delete();
      await tempFile.copy(targetFile.path);
      await CatalogLoader.markerFileIn(
        supportDirectory,
      ).writeAsString('$newVersion', flush: true);
      await repository.reopenFromFile(targetFile.path);

      return CatalogUpdateOutcome(
        status: CatalogUpdateStatus.updated,
        version: newVersion,
        stats: newStats,
      );
    } finally {
      tempRepository?.dispose();
      if (await tempFile.exists()) await tempFile.delete();
    }
  }

  /// Lädt [url] nach [tempFile]. Redirects folgt der HttpClient selbst;
  /// der Download ist auf [_maxBytes] begrenzt. Der HttpClient wird immer
  /// geschlossen.
  Future<void> _download(String url, File tempFile) async {
    final client = HttpClient();
    try {
      client.connectionTimeout = const Duration(seconds: 15);
      final uri = Uri.parse(url);
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 30));
      final response = await request
          .close()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        throw CatalogUpdateException(
          'Download fehlgeschlagen (HTTP ${response.statusCode}). '
          'Bitte später erneut versuchen.',
        );
      }
      var received = 0;
      final sink = tempFile.openWrite();
      try {
        await for (final chunk in response) {
          received += chunk.length;
          if (received > _maxBytes) {
            throw const CatalogUpdateException(
              'Die heruntergeladene Datei ist zu groß.',
            );
          }
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
    } on CatalogUpdateException {
      rethrow;
    } on FormatException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } on SocketException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } on HttpException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } on TimeoutException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } finally {
      client.close(force: true);
    }
  }
}
