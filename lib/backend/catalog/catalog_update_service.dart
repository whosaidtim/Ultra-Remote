import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../flipper/flipper_ir_parser.dart';
import '../flipper/flipper_signal_converter.dart';
import '../ir/ir_validation_exception.dart';
import '../models/catalog_models.dart';
import '../util/button_naming.dart';
import 'catalog_database.dart';
import 'catalog_loader.dart';
import 'catalog_repository.dart';
import 'catalog_schema.dart';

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

/// Aktualisiert die Gerätedatenbank direkt aus dem öffentlichen
/// Upstream-Repository `Lucaslhm/Flipper-IRDB` (CC0-1.0), ohne dass die
/// App neu gestartet werden muss.
///
/// Ablauf: Zunächst wird über die GitHub-API der aktuelle Commit der
/// Upstream-Hauptversion gelesen. Stimmen Commit und der in der aktiven
/// Datenbank gespeicherte `source_commit` überein, ist der Katalog
/// bereits aktuell und es wird nichts heruntergeladen. Andernfalls wird
/// das Quellcode-Archiv (Zip) dieses Commits geladen und die
/// Katalogdatenbank in einem eigenen Isolate lokal neu aufgebaut –
/// exakt wie im Build-Tool `tool/build_catalog.dart`, nur im Speicher
/// aus dem Zip statt aus einem Ordner auf der Platte, damit die
/// Oberfläche während des Neuaufbaus flüssig bleibt. Die neu gebaute
/// Datenbank wird erst
/// nach erfolgreicher Prüfung (Marken, Geräte und Signale müssen
/// vorhanden sein) an die Zielposition im App-Datenverzeichnis
/// übernommen; die aktive [CatalogRepository]-Instanz wird dabei auf
/// die neue Datei umgeschaltet.
class CatalogUpdateService {
  /// Maximale Größe des heruntergeladenen Quellcode-Archivs (150 MB).
  static const int _maxArchiveBytes = 150 * 1024 * 1024;

  /// App-Datenverzeichnis, in dem die Katalogdatenbank gecacht wird.
  final Directory supportDirectory;

  /// GitHub-API-Adresse für den aktuellen Commit (überschreibbar für
  /// Tests).
  final String commitsUrl;

  /// Adresse des Quellcode-Archivs als Vorlage mit `{sha}`-Platzhalter
  /// (wird durch die Commit-Kennung ersetzt; überschreibbar für Tests).
  final String archiveUrlTemplate;

  CatalogUpdateService(
    this.supportDirectory, {
    this.commitsUrl =
        'https://api.github.com/repos/Lucaslhm/Flipper-IRDB/commits/main',
    this.archiveUrlTemplate =
        'https://github.com/Lucaslhm/Flipper-IRDB/archive/{sha}.zip',
  });

  /// Lädt das Upstream-Archiv herunter und baut daraus die
  /// Katalogdatenbank in einer Temp-Datei (`update_tmp.db`) auf.
  ///
  /// [sha] kann den aktuellen Commit vorgeben; ohne Angabe wird er über
  /// die GitHub-API gelesen. [onProgress] erhält deutsche Stufen-Texte
  /// (z. B. „Wird heruntergeladen …“, „Wird entpackt …“,
  /// „Verarbeite Signale … 1.234/8.901 Dateien“) für die Anzeige.
  /// Zurückgegeben werden SHA und Temp-Datei; das Archiv wird in allen
  /// Pfaden aufgeräumt, die Temp-Datenbank bleibt bis zur Installation
  /// über [installBuiltDatabase] erhalten und wird bei Fehlern gelöscht.
  ///
  /// Der Download läuft im Haupt-Isolate; der eigentliche Neuaufbau
  /// (Zip dekodieren, `.ir`-Dateien parsen/konvertieren, SQLite
  /// schreiben) läuft komplett in einem eigenen Isolate, damit die
  /// Oberfläche nicht einfriert. Fortschrittsmeldungen des Isolates
  /// kommen über einen [SendPort] zurück und werden an [onProgress]
  /// weitergereicht.
  Future<({String sha, File file})> downloadAndBuildUpstream({
    String? sha,
    void Function(String stage)? onProgress,
  }) async {
    final catalogDir = Directory(p.join(supportDirectory.path, 'catalog'));
    await catalogDir.create(recursive: true);
    final tempZipFile = File(p.join(catalogDir.path, 'update_tmp.zip'));
    final tempDbFile = File(p.join(catalogDir.path, 'update_tmp.db'));

    try {
      if (sha == null || sha.trim().isEmpty) {
        onProgress?.call('Verbinde mit GitHub …');
      }
      final commitSha = (sha != null && sha.trim().isNotEmpty)
          ? sha.trim()
          : await _fetchLatestCommitSha();

      // Quellcode-Archiv dieses Commits herunterladen (begrenzt).
      // Netzwerk-IO ist async und läuft im Haupt-Isolate.
      onProgress?.call('Wird heruntergeladen …');
      await _downloadArchive(commitSha, tempZipFile, onProgress: onProgress);

      // Katalogdatenbank in einem Isolate neu aufbauen (wie
      // build_catalog.dart): Zip dekodieren, `.ir`-Dateien
      // parsen/konvertieren und SQLite schreiben – komplett außerhalb
      // des Haupt-Isolates, Fortschritt über SendPort.
      await _buildInIsolate(
        zipFile: tempZipFile,
        dbFile: tempDbFile,
        commitSha: commitSha,
        onProgress: onProgress,
      );

      if (await tempZipFile.exists()) await tempZipFile.delete();

      return (sha: commitSha, file: tempDbFile);
    } catch (_) {
      // Temporäre Dateien bei Fehlern aufräumen.
      try {
        if (await tempZipFile.exists()) await tempZipFile.delete();
      } catch (_) {}
      try {
        if (await tempDbFile.exists()) await tempDbFile.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Baut die Katalogdatenbank aus der heruntergeladenen
  /// [zipFile] in einem eigenen Isolate in [dbFile] auf.
  ///
  /// Dem Isolate werden nur transferierbare Werte übergeben
  /// (Dateipfade, Commit-SHA und der [SendPort] für Fortschritt);
  /// die Top-Level-Funktion [_buildCatalogIsolateEntry] dekodiert
  /// das Zip, parst und konvertiert die `.ir`-Dateien und schreibt
  /// die SQLite-Datenbank komplett eigenständig. Deren
  /// Stufenmeldungen werden hier an [onProgress] weitergereicht.
  ///
  /// Fehler aus dem Isolate werden als [CatalogUpdateException] mit
  /// deutscher Meldung gemeldet – ein roher Isolate-Fehler gelangt
  /// nie zum Aufrufer.
  Future<void> _buildInIsolate({
    required File zipFile,
    required File dbFile,
    required String commitSha,
    void Function(String stage)? onProgress,
  }) async {
    ReceivePort? progressPort;
    StreamSubscription<dynamic>? subscription;
    if (onProgress != null) {
      progressPort = ReceivePort();
      subscription = progressPort.listen((message) {
        if (message is String) {
          try {
            onProgress(message);
          } catch (_) {
            // Ein Fehler in der Fortschrittsanzeige darf den
            // Neuaufbau nicht abbrechen.
          }
        }
      });
    }

    final args = <String, Object?>{
      'zipPath': zipFile.path,
      'outDbPath': dbFile.path,
      'commitSha': commitSha,
      if (progressPort != null) 'progressPort': progressPort.sendPort,
    };

    try {
      final result = await Isolate.run(() => _buildCatalogIsolateEntry(args));
      if (result['ok'] != true) {
        final message = result['message'];
        stderr.writeln(
          'Katalog-Aufbau im Isolate fehlgeschlagen: '
          '${result['detail'] ?? message}',
        );
        throw CatalogUpdateException(
          message is String && message.isNotEmpty
              ? message
              : 'Die heruntergeladene Datenbank ist ungültig.',
        );
      }
    } on CatalogUpdateException {
      rethrow;
    } catch (error) {
      stderr.writeln('Katalog-Aufbau im Isolate fehlgeschlagen: $error');
      throw const CatalogUpdateException(
        'Die heruntergeladene Datenbank ist ungültig.',
      );
    } finally {
      // Kurz auf ausstehende Fortschrittsmeldungen warten, damit die
      // letzten Stufen (z. B. die Gesamtzählung) noch ankommen.
      await Future<void>.delayed(Duration.zero);
      await subscription?.cancel();
      progressPort?.close();
    }
  }

  /// Kopiert eine fertig gebaute Datenbankdatei [builtFile] an die
  /// Zielposition (`<support>/catalog/flipper_irdb.db`, ersetzt sie),
  /// öffnet sie schreibgeschützt und gibt sie zurück.
  ///
  /// Stammt [builtFile] aus [downloadAndBuildUpstream] (Temp-Datei
  /// `update_tmp.db`), wird sie nach erfolgreicher Kopie aufgeräumt.
  Future<CatalogDatabase> installBuiltDatabase(File builtFile) async {
    final targetFile = CatalogLoader.databaseFileIn(supportDirectory);
    await targetFile.parent.create(recursive: true);

    final builtPath = p.normalize(p.absolute(builtFile.path));
    final targetPath = p.normalize(p.absolute(targetFile.path));
    final isSameFile = p.equals(builtPath, targetPath);

    if (!isSameFile) {
      if (await targetFile.exists()) await targetFile.delete();
      await builtFile.copy(targetFile.path);
    }

    final database = CatalogDatabase.openFile(targetFile.path);

    if (!isSameFile) {
      final tempDbFile = File(
        p.join(supportDirectory.path, 'catalog', 'update_tmp.db'),
      );
      final tempPath = p.normalize(p.absolute(tempDbFile.path));
      if (p.equals(builtPath, tempPath)) {
        try {
          if (await builtFile.exists()) await builtFile.delete();
        } catch (_) {
          // Aufräumen der Temp-Datei ist best-effort.
        }
      }
    }

    return database;
  }

  /// Lädt die Gerätedatenbank frisch aus dem Upstream, installiert sie
  /// und baut daraus ein Repository inklusive aktiver Zusatzdatenbanken.
  ///
  /// Wird für die Erste Einrichtung verwendet, wenn noch keine Datenbank
  /// im App-Datenverzeichnis existiert.
  Future<CatalogRepository> downloadAndInstall({
    void Function(String stage)? onProgress,
  }) async {
    final built = await downloadAndBuildUpstream(onProgress: onProgress);
    onProgress?.call('Wird eingerichtet …');
    try {
      final database = await installBuiltDatabase(built.file);
      return await CatalogLoader.buildRepository(supportDirectory, database);
    } finally {
      // Sicherheitsnetz: installBuiltDatabase räumt die Temp-Datei in
      // der Regel bereits auf; bei einem Fehler vor dem Aufräumen hier
      // nachholen.
      final tempDbFile = File(
        p.join(supportDirectory.path, 'catalog', 'update_tmp.db'),
      );
      if (p.equals(
        p.normalize(p.absolute(built.file.path)),
        p.normalize(p.absolute(tempDbFile.path)),
      )) {
        try {
          if (await built.file.exists()) await built.file.delete();
        } catch (_) {}
      }
    }
  }

  /// Prüft, ob der Katalog hinter dem aktuellen Stand des Upstream-
  /// Repositories zurückliegt, und baut ihn bei Bedarf neu auf.
  ///
  /// Wirft eine [CatalogUpdateException] mit deutscher Meldung, wenn
  /// der Download oder der Neuaufbau fehlschlägt. In diesem Fall bleibt
  /// die bisherige Datenbank unverändert aktiv.
  Future<CatalogUpdateOutcome> checkAndUpdate(
    CatalogRepository repository,
  ) async {
    // 1) Aktuellen Upstream-Commit über die GitHub-API lesen.
    final commitSha = await _fetchLatestCommitSha();

    // 2) Ist die aktive Datenbank bereits auf diesem Stand, gibt es
    //    nichts zu tun – und es wird kein Archiv heruntergeladen.
    final currentSourceCommit = repository.getStats().sourceCommit.trim();
    if (commitSha == currentSourceCommit) {
      return CatalogUpdateOutcome(
        status: CatalogUpdateStatus.upToDate,
        version: repository.catalogVersion,
      );
    }

    // 3) Datenbank neu bauen, installieren und das Repository auf die
    //    neue Datei umschalten.
    final built = await downloadAndBuildUpstream(sha: commitSha);
    try {
      final targetFile = CatalogLoader.databaseFileIn(supportDirectory);
      final installed = await installBuiltDatabase(built.file);
      installed.dispose();
      await repository.replaceWithFile(targetFile.path);

      return CatalogUpdateOutcome(
        status: CatalogUpdateStatus.updated,
        version: repository.catalogVersion,
        stats: repository.getStats(),
      );
    } finally {
      // Temporäre Dateien in allen Pfaden aufräumen (auch bei Fehlern).
      // Das Zip wurde bereits in downloadAndBuildUpstream gelöscht.
      final tempZipFile = File(
        p.join(supportDirectory.path, 'catalog', 'update_tmp.zip'),
      );
      if (await tempZipFile.exists()) await tempZipFile.delete();
      if (await built.file.exists()) await built.file.delete();
    }
  }

  /// Liest den aktuellen Commit-SHA des Upstream-Repositories über die
  /// GitHub-API. Fehler werden als [CatalogUpdateException] mit
  /// deutscher Meldung gemeldet.
  Future<String> _fetchLatestCommitSha() async {
    final client = HttpClient();
    try {
      client.connectionTimeout = const Duration(seconds: 15);
      final request = await client
          .getUrl(Uri.parse(commitsUrl))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // Die GitHub-API verlangt einen User-Agent.
      request.headers.set(HttpHeaders.userAgentHeader, 'UltraRemote');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw _httpStatusException(response.statusCode);
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));

      Object? decoded;
      try {
        decoded = jsonDecode(body);
      } on FormatException catch (error) {
        throw CatalogUpdateException(
          'Die Antwort der Datenbank-Quelle ist ungültig. ($error)',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw CatalogUpdateException(
          'Die Antwort der Datenbank-Quelle ist unerwartet '
          '(${decoded.runtimeType}).',
        );
      }
      final sha = decoded['sha'];
      if (sha is! String || sha.trim().isEmpty) {
        throw CatalogUpdateException(
          'Die Antwort der Datenbank-Quelle enthält keine '
          'Versionskennung (Felder: '
          '${decoded.keys.take(8).join(', ')}).',
        );
      }
      return sha.trim();
    } on CatalogUpdateException {
      rethrow;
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
    } on FormatException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Lädt das Quellcode-Archiv für [commitSha] nach [tempZipFile].
  /// Redirects folgt der HttpClient selbst; der Download ist auf
  /// [_maxArchiveBytes] begrenzt. Der HttpClient wird immer
  /// geschlossen.
  Future<void> _downloadArchive(
    String commitSha,
    File tempZipFile, {
    void Function(String stage)? onProgress,
  }) async {
    final url = archiveUrlTemplate.replaceAll('{sha}', commitSha);
    final client = HttpClient();
    try {
      client.connectionTimeout = const Duration(seconds: 15);
      final request = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      request.headers.set(HttpHeaders.userAgentHeader, 'UltraRemote');
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw _httpStatusException(response.statusCode);
      }
      final expectedBytes = response.contentLength;
      var received = 0;
      var lastReportedMb = -1;
      final sink = tempZipFile.openWrite();
      try {
        await for (final chunk in response.timeout(
          const Duration(seconds: 60),
        )) {
          received += chunk.length;
          if (received > _maxArchiveBytes) {
            throw const CatalogUpdateException(
              'Die heruntergeladene Datei ist zu groß.',
            );
          }
          sink.add(chunk);
          final mb = received ~/ (1024 * 1024);
          if (mb != lastReportedMb) {
            lastReportedMb = mb;
            onProgress?.call('Wird heruntergeladen … $mb MB');
          }
        }
      } finally {
        await sink.close();
      }
      if (expectedBytes > 0 && received != expectedBytes) {
        throw CatalogUpdateException(
          'Download unvollständig ($received von $expectedBytes Bytes). '
          'Bitte erneut versuchen.',
        );
      }
      stderr.writeln(
        'Katalog-Zip geladen: $received Bytes '
        '(Content-Length: ${response.contentLength})',
      );
    } on CatalogUpdateException {
      rethrow;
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
    } on FormatException {
      throw const CatalogUpdateException(
        'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Fehler für einen unerwarteten HTTP-Status. `404` bedeutet hier:
  /// Die angeforderte Ressource wurde nicht gefunden.
  static CatalogUpdateException _httpStatusException(int statusCode) {
    return CatalogUpdateException(
      statusCode == HttpStatus.notFound
          ? 'Die Gerätedatenbank konnte nicht gefunden werden (404).'
          : 'Download fehlgeschlagen (HTTP $statusCode). '
                'Bitte später erneut versuchen.',
    );
  }

  /// Liest die heruntergeladene Zip-Datei [tempZipFile] ins
  /// Speicher-Archiv ein. Ungültige Archive werden als ungültige
  /// Datenbank gemeldet.
  static Archive _decodeZip(File tempZipFile) {
    final List<int> bytes;
    try {
      bytes = tempZipFile.readAsBytesSync();
    } on FileSystemException {
      throw const CatalogUpdateException(
        'Die heruntergeladene Datenbank ist ungültig.',
      );
    }
    try {
      return ZipDecoder().decodeBytes(bytes, throwOnError: true);
    } on Exception catch (error) {
      throw CatalogUpdateException(
        'Die heruntergeladene Datenbank ist ungültig. '
        '(Zip-Fehler bei ${bytes.length} Bytes: '
        '${error.toString().length > 160 ? '${error.toString().substring(0, 160)}…' : error})',
      );
    }
  }

  /// Baut die Katalogdatenbank aus den `.ir`-Dateien des [archive] neu
  /// auf und speichert sie in [tempDbFile]. Die Logik spiegelt
  /// `tool/build_catalog.dart`: Einträge werden nach Pfad sortiert,
  /// Marken nach Namen dedupliziert (Kleinschreibung als
  /// Sortierschlüssel), Geräte je `.ir`-Datei angelegt (Kategorie =
  /// erstes Pfadsegment, Marke = zweites Segment, Gerätebezeichnung =
  /// Dateiname) und Signale in Dateireihenfolge eingefügt.
  /// Parser-/Konverterfehler werden je Datei bzw. Signal übersprungen
  /// statt den Aufbau abzubrechen.
  ///
  /// Gibt die Kennzahlen der neuen Datenbank zurück und wirft eine
  /// [CatalogUpdateException], wenn der Aufbau keine plausiblen
  /// Inhalte (Marken, Geräte und Signale müssen vorhanden sein)
  /// erbracht hat. Die Datenbank wird in jedem Fall geschlossen, damit
  /// die Temp-Datei danach gelöscht werden kann.
  ///
  /// [onProgress] erhält – nur alle 100 Dateien sowie zum Start und
  /// zum Ende – deutsche Stufen-Texte mit echten Zählerständen
  /// („Verarbeite Signale … 1.234/8.901 Dateien“); im Isolate werden
  /// sie über den SendPort an das Haupt-Isolate weitergereicht.
  static CatalogStats _buildCatalogDatabase({
    required File tempDbFile,
    required Archive archive,
    required String commitSha,
    void Function(String stage)? onProgress,
  }) {
    // .ir-Einträge sammeln: Endung `.ir` (Groß-/Kleinschreibung egal),
    // keine `_Converted_`- oder `.git`-Segmente – wie build_catalog.dart.
    final entries = <_IrArchiveEntry>[];
    for (final file in archive.files) {
      if (!file.isFile) continue;
      final segments = file.name
          .replaceAll('\\', '/')
          .split('/')
          .where((segment) => segment.isNotEmpty && segment != '.')
          .toList();
      if (segments.isEmpty) continue;
      if (segments.contains('_Converted_') || segments.contains('.git')) {
        continue;
      }
      if (!segments.last.toLowerCase().endsWith('.ir')) continue;
      // Der erste Eintrag ist der Repo-Wurzelordner des GitHub-Archivs
      // (z. B. `Flipper-IRDB-<sha>`); der relative Pfad beginnt danach.
      final relativeSegments = segments.skip(1).toList();
      if (relativeSegments.length < 3) continue;
      entries.add(
        _IrArchiveEntry(
          relativePath: relativeSegments.join('/'),
          segments: relativeSegments,
          file: file,
        ),
      );
    }
    entries.sort((a, b) => a.relativePath.compareTo(b.relativePath));

    if (tempDbFile.existsSync()) tempDbFile.deleteSync();

    final db = sqlite3.open(tempDbFile.path);
    try {
      db.execute('PRAGMA journal_mode = OFF');
      db.execute('PRAGMA synchronous = OFF');
      for (final statement in CatalogSchema.createStatements) {
        db.execute(statement);
      }

      final insertBrand = db.prepare(
        'INSERT INTO brands (id, name, sort_name) VALUES (?, ?, ?)',
      );
      final insertDevice = db.prepare(
        'INSERT INTO devices (id, brand_id, name, category, source_path) '
        'VALUES (?, ?, ?, ?, ?)',
      );
      final insertSignal = db.prepare(
        'INSERT INTO signals (id, device_id, name, canonical, format, '
        'code_json, position) VALUES (?, ?, ?, ?, ?, ?, ?)',
      );

      final brandIds = <String, int>{};
      var deviceId = 0;
      var signalId = 0;
      var signalsImported = 0;
      final builtAt = DateTime.now().toUtc().toIso8601String();

      try {
        db.execute('BEGIN');
        final totalFiles = entries.length;
        var reportedFiles = 0;
        onProgress?.call(
          'Verarbeite Signale … 0/${_formatGermanCount(totalFiles)} Dateien',
        );
        for (var entryIndex = 0; entryIndex < totalFiles; entryIndex++) {
          if (entryIndex - reportedFiles >= 100) {
            reportedFiles = entryIndex;
            onProgress?.call(
              'Verarbeite Signale … '
              '${_formatGermanCount(entryIndex)}/'
              '${_formatGermanCount(totalFiles)} Dateien',
            );
          }
          final entry = entries[entryIndex];
          final parts = entry.segments;
          final category = parts.first;
          final brandName = _prettify(parts[1]);
          final deviceName = _prettify(
            parts.last.replaceAll(RegExp(r'\.ir$', caseSensitive: false), ''),
          );

          final FlipperIrFile parsed;
          try {
            final bytes = entry.file.readBytes();
            if (bytes == null) continue;
            parsed = FlipperIrParser.parse(utf8.decode(bytes));
          } on Exception {
            // Datei nicht lesbar oder fehlerhaft – überspringen.
            continue;
          }

          final brandKey = brandName.toLowerCase();
          final brandId = brandIds.putIfAbsent(brandKey, () {
            final id = brandIds.length + 1;
            insertBrand.execute(<Object?>[id, brandName, brandKey]);
            return id;
          });

          deviceId++;
          insertDevice.execute(<Object?>[
            deviceId,
            brandId,
            deviceName,
            category,
            entry.relativePath,
          ]);

          var position = 0;
          for (final signal in parsed.signals) {
            try {
              final code = FlipperSignalConverter.toIrCode(signal);
              final naming = ButtonNaming.describe(signal.name);
              signalId++;
              insertSignal.execute(<Object?>[
                signalId,
                deviceId,
                signal.name,
                naming.canonical,
                code.format.name,
                jsonEncode(code.toJson()),
                position,
              ]);
              position++;
              signalsImported++;
            } on IrValidationException {
              // Einzelnes Signal ungültig – überspringen und weiter.
              continue;
            }
          }
        }
        if (reportedFiles != totalFiles) {
          onProgress?.call(
            'Verarbeite Signale … '
            '${_formatGermanCount(totalFiles)}/'
            '${_formatGermanCount(totalFiles)} Dateien',
          );
        }
        db.execute('COMMIT');

        final metaInsert = db.prepare(
          'INSERT INTO meta (key, value) VALUES (?, ?)',
        );
        try {
          final meta = <String, String>{
            'schema_version': '${CatalogSchema.version}',
            'catalog_version': CatalogSchema.catalogVersion,
            'source': 'Lucaslhm/Flipper-IRDB (CC0-1.0)',
            'source_commit': commitSha,
            'built_at': builtAt,
            'device_count': '$deviceId',
            'signal_count': '$signalsImported',
            'brand_count': '${brandIds.length}',
          };
          meta.forEach(
            (key, value) => metaInsert.execute(<Object?>[key, value]),
          );
        } finally {
          metaInsert.close();
        }

        if (brandIds.isEmpty || deviceId <= 0 || signalsImported <= 0) {
          throw CatalogUpdateException(
            'Die heruntergeladene Datenbank ist ungültig. '
            '(Marken: ${brandIds.length}, Geräte: $deviceId, '
            'Signale: $signalsImported, Dateien: $totalFiles)',
          );
        }
      } finally {
        insertBrand.close();
        insertDevice.close();
        insertSignal.close();
      }

      db.execute('VACUUM');

      return CatalogStats(
        sourceCommit: commitSha,
        builtAt: builtAt,
        brandCount: brandIds.length,
        deviceCount: deviceId,
        signalCount: signalsImported,
      );
    } finally {
      db.close();
    }
  }

  /// Formatiert eine Zahl deutsch mit Tausenderpunkten
  /// (z. B. `8.901`) für die Fortschrittsanzeige.
  static String _formatGermanCount(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[index]);
    }
    return buffer.toString();
  }

  /// Verschönert einen Pfadbestandteil zu einer Anzeige-Überschrift.
  /// Übernommen aus `tool/build_catalog.dart`, damit ein lokaler
  /// Neuaufbau exakt dieselben Namen liefert wie die gebündelte
  /// Datenbank.
  static String _prettify(String raw) {
    final text = raw
        .replaceAll(RegExp(r'[_]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return raw;
    // Wörter mit mehr als einem Buchstaben groß beginnen, kurze
    // Wörter (z. B. "TV") erhalten.
    return text
        .split(' ')
        .map((word) {
          if (word.length <= 2 && word == word.toUpperCase()) return word;
          return word.isEmpty
              ? word
              : word[0].toUpperCase() + word.substring(1);
        })
        .join(' ');
  }
}

/// Einstiegspunkt für den Neuaufbau der Katalogdatenbank in einem
/// eigenen Isolate (siehe [CatalogUpdateService.downloadAndBuildUpstream]).
///
/// Als Top-Level-Funktion, weil ein Isolate sie nicht als Instanz- oder
/// Closure-Methode starten kann. [args] enthält nur transferierbare
/// Werte: `zipPath` und `outDbPath` (Dateipfade), `commitSha` sowie
/// optional einen [SendPort] unter `progressPort` für Fortschritts-
/// Stufen-Texte. Das Isolate dekodiert das Zip, parst/konvertiert alle
/// `.ir`-Dateien und schreibt die SQLite-Datenbank komplett
/// eigenständig – das Haupt-Isolate (und damit die Oberfläche) bleibt
/// frei.
///
/// Rückgabe ist eine übertragbare Ergebnis-Karte: `{'ok': true}` bei
/// Erfolg oder `{'ok': false, 'message': …}` mit deutscher Meldung
/// bei einem Fehler. So gelangt kein roher Isolate-Fehler nach außen;
/// der Aufrufer macht daraus eine [CatalogUpdateException].
Map<String, Object?> _buildCatalogIsolateEntry(Map<String, Object?> args) {
  final zipPath = args['zipPath'] as String;
  final outDbPath = args['outDbPath'] as String;
  final commitSha = args['commitSha'] as String;
  final progressPort = args['progressPort'];

  void progress(String stage) {
    if (progressPort is SendPort) progressPort.send(stage);
  }

  try {
    progress('Wird entpackt …');
    final archive = CatalogUpdateService._decodeZip(File(zipPath));
    CatalogUpdateService._buildCatalogDatabase(
      tempDbFile: File(outDbPath),
      archive: archive,
      commitSha: commitSha,
      onProgress: progress,
    );
    return const <String, Object?>{'ok': true};
  } on CatalogUpdateException catch (error) {
    return <String, Object?>{
      'ok': false,
      'message': error.message,
      'detail': error.message,
    };
  } catch (error) {
    final detail = error.toString();
    return <String, Object?>{
      'ok': false,
      'message':
          'Die heruntergeladene Datenbank ist ungültig. '
          '(${detail.length > 160 ? '${detail.substring(0, 160)}…' : detail})',
      'detail': detail,
    };
  }
}

/// Ein `.ir`-Eintrag aus dem heruntergeladenen Archiv mit seinem
/// relativen Pfad (ohne Repo-Wurzelordner) und seinen Pfadsegmenten.
class _IrArchiveEntry {
  /// Relativer Pfad, z. B. `TVs/Samsung/Samsung_TV.ir`.
  final String relativePath;

  /// Pfadsegmente des relativen Pfads (Kategorie, Marke, …, Datei).
  final List<String> segments;

  /// Der Archiveintrag selbst (Inhalt wird erst beim Neuaufbau gelesen).
  final ArchiveFile file;

  const _IrArchiveEntry({
    required this.relativePath,
    required this.segments,
    required this.file,
  });
}
