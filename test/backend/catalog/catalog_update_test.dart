import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:ultra_remote/backend/catalog/catalog_database.dart';
import 'package:ultra_remote/backend/catalog/catalog_loader.dart';
import 'package:ultra_remote/backend/catalog/catalog_repository.dart';
import 'package:ultra_remote/backend/catalog/catalog_schema.dart';
import 'package:ultra_remote/backend/catalog/catalog_update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Die Test-Bindung ersetzt den HttpClient durch einen Mock, der immer
  // HTTP 400 liefert. Für die echten Loopback-Server-Tests wird hier der
  // echte HttpClient benötigt.
  setUp(() {
    HttpOverrides.global = null;
  });

  const alterSha = '1111111111111111111111111111111111111111';
  const neuerSha = '2222222222222222222222222222222222222222';

  /// Erzeugt eine minimale Ausgangs-Katalogdatenbank mit dem gegebenen
  /// `source_commit` (Meta) und gibt die Datei zurück.
  Future<File> ausgangsKatalogDatei(Directory dir, String sourceCommit) async {
    final file = File(p.join(dir.path, 'ausgang.db'));
    final db = sqlite3.open(file.path);
    try {
      for (final statement in CatalogSchema.createStatements) {
        db.execute(statement);
      }
      db.execute(
        "INSERT INTO meta (key, value) VALUES "
        "('catalog_version', '${CatalogSchema.catalogVersion}'), "
        "('brand_count', '1'), ('device_count', '1'), "
        "('signal_count', '1'), "
        "('source_commit', '$sourceCommit'), ('built_at', 'test')",
      );
    } finally {
      db.close();
    }
    return file;
  }

  /// Repository auf einer minimalen Ausgangsdatenbank mit
  /// [sourceCommit] als aktuellem Upstream-Stand.
  Future<CatalogRepository> ausgangsRepository(
    Directory dir,
    String sourceCommit,
  ) async {
    final file = await ausgangsKatalogDatei(dir, sourceCommit);
    return CatalogRepository(CatalogDatabase.openFile(file.path));
  }

  /// Erzeugt Zip-Bytes aus [eintraege] (Pfad → Inhalt) mit demselben
  /// `archive`-Paket, das der Update-Dienst zum Auslesen verwendet.
  List<int> zipBytes(Map<String, String> eintraege) {
    final archive = Archive();
    eintraege.forEach((name, inhalt) {
      archive.addFile(ArchiveFile.string(name, inhalt));
    });
    return ZipEncoder().encode(archive);
  }

  /// Startet einen lokalen HTTP-Server, der die GitHub-API-Pfade des
  /// Update-Dienstes nachstellt:
  /// - `GET /commits/main` → `{sha: <sha>}` (oder [commitsStatusCode])
  /// - `GET /archive/<sha>.zip` → [zip] (oder [archivStatusCode])
  ///
  /// Gegebenenfalls werden die aufgerufenen Pfade in [aufrufe]
  /// festgehalten. Gibt Server samt Basis-URL zurück.
  Future<(HttpServer, String)> startUpstreamServer({
    required String sha,
    List<int>? zip,
    int commitsStatusCode = HttpStatus.ok,
    int archivStatusCode = HttpStatus.ok,
    List<String>? aufrufe,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      aufrufe?.add(request.uri.path);
      if (request.uri.path == '/commits/main') {
        request.response.statusCode = commitsStatusCode;
        if (commitsStatusCode == HttpStatus.ok) {
          request.response.write(jsonEncode(<String, String>{'sha': sha}));
        }
      } else if (request.uri.path == '/archive/$sha.zip') {
        request.response.statusCode = archivStatusCode;
        if (zip != null && archivStatusCode == HttpStatus.ok) {
          request.response.add(zip);
        }
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    addTearDown(() async {
      await server.close(force: true);
    });
    return (server, 'http://127.0.0.1:${server.port}');
  }

  /// Update-Dienst gegen den lokalen Test-Server unter [basisUrl].
  /// [isolateStarter] wird nur für die Fallback-Tests gesetzt, um
  /// einen fehlschlagenden Isolate-Start zu erzwingen.
  CatalogUpdateService updateService(
    Directory dir,
    String basisUrl, {
    Future<Map<String, Object?>> Function(Map<String, Object?> args)?
    isolateStarter,
  }) => CatalogUpdateService(
    dir,
    commitsUrl: '$basisUrl/commits/main',
    archiveUrlTemplate: '$basisUrl/archive/{sha}.zip',
    isolateStarter: isolateStarter,
  );

  test('CatalogLoader wirft ohne eingerichtete Datenbank', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_loader_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    await expectLater(
      CatalogLoader.open(supportDirectory: tempDir),
      throwsA(
        isA<CatalogNotInstalledException>().having(
          (e) => e.message,
          'message',
          'Gerätedatenbank ist nicht eingerichtet.',
        ),
      ),
    );
    expect(
      CatalogLoader.databaseFileIn(tempDir).existsSync(),
      isFalse,
      reason: 'Es wird nichts aus einem Asset kopiert',
    );
  });

  test('CatalogLoader öffnet eine vorhandene Datenbank ohne Kopie', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_loader_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final dbFile = CatalogLoader.databaseFileIn(tempDir);
    await dbFile.parent.create(recursive: true);
    await File(CatalogSchema.assetPath).copy(dbFile.path);
    final firstModified = dbFile.lastModifiedSync();

    final first = await CatalogLoader.open(supportDirectory: tempDir);
    final repo = await CatalogLoader.buildRepository(tempDir, first);
    expect(repo.getStats().signalCount, greaterThan(35000));
    repo.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final second = await CatalogLoader.open(supportDirectory: tempDir);
    second.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(
      dbFile.lastModifiedSync(),
      firstModified,
      reason: 'Vorhandene Datenbank wird unverändert geöffnet',
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'catalog_version.txt')).existsSync(),
      isFalse,
      reason: 'Eine Marker-Datei wird nicht mehr verwendet',
    );
  });

  test('CatalogRepository.catalogVersion und reopenFromFile', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_repo_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final source = File(CatalogSchema.assetPath);
    final copyA = File(p.join(tempDir.path, 'a.db'));
    final copyB = File(p.join(tempDir.path, 'b.db'));
    await source.copy(copyA.path);
    await source.copy(copyB.path);

    final repo = CatalogRepository(CatalogDatabase.openFile(copyA.path));
    expect(repo.catalogVersion, greaterThan(0));
    expect(repo.getCategories(), isNotEmpty); // Caches füllen.

    await repo.reopenFromFile(copyB.path);

    expect(repo.catalogVersion, greaterThan(0));
    expect(repo.getStats().signalCount, greaterThan(35000));
    expect(repo.getCategories(), isNotEmpty);

    repo.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService meldet upToDate bei gleichem Commit', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final aufrufe = <String>[];
    final (server, _) = await startUpstreamServer(
      sha: alterSha,
      // Das Archiv darf gar nicht erst geladen werden.
      zip: utf8.encode('darf nicht heruntergeladen werden'),
      aufrufe: aufrufe,
    );
    final basis = 'http://127.0.0.1:${server.port}';

    final repo = await ausgangsRepository(tempDir, alterSha);
    final outcome = await updateService(tempDir, basis).checkAndUpdate(repo);

    expect(outcome.status, CatalogUpdateStatus.upToDate);
    expect(outcome.version, repo.catalogVersion);
    expect(aufrufe, <String>[
      '/commits/main',
    ], reason: 'Bei gleichem SHA wird kein Archiv heruntergeladen');
    expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isFalse);
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
      isFalse,
      reason: 'Temp-Zip muss aufgeräumt sein',
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Temp-Datenbank muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test(
    'CatalogUpdateService baut bei neuem Commit die Datenbank neu auf',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ultra_remote_update_test',
      );
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      const wurzel = 'Flipper-IRDB-$neuerSha';
      final zip = zipBytes(<String, String>{
        '$wurzel/TVs/Samsung/samsung_tv.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: parsed
protocol: NEC
address: 04 00 00 00
command: 08 00 00 00
#
name: Vol_up
type: parsed
protocol: NEC
address: 04 00 00 00
command: 09 00 00 00
''',
        '$wurzel/TVs/LG/lg_tv.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: raw
frequency: 38000
duty_cycle: 0.330000
data: 9000 4500 560 560 560 1690 560 560
#
name: Kaputt
type: parsed
protocol: Unbekannt
address: 01 00 00 00
command: 02 00 00 00
''',
        '$wurzel/TVs/Samsung/samsung_tv2.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: parsed
protocol: Samsung32
address: 07 00 00 00
command: 03 00 00 00
''',
        // Wird wie im Build-Tool übersprungen (`_Converted_`-Segment).
        '$wurzel/_Converted_/TVs/Sony/sony_tv.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: parsed
protocol: NEC
address: 01 00 00 00
command: 01 00 00 00
''',
        '$wurzel/README.md': 'Keine IR-Datei.\n',
      });
      final aufrufe = <String>[];
      final (server, basis) = await startUpstreamServer(
        sha: neuerSha,
        zip: zip,
        aufrufe: aufrufe,
      );

      final repo = await ausgangsRepository(tempDir, alterSha);
      final outcome = await updateService(tempDir, basis).checkAndUpdate(repo);

      expect(outcome.status, CatalogUpdateStatus.updated);
      expect(outcome.version, int.parse(CatalogSchema.catalogVersion));
      expect(outcome.stats?.sourceCommit, neuerSha);
      expect(outcome.stats?.brandCount, 2); // Samsung (2×) und LG.
      expect(outcome.stats?.deviceCount, 3);
      // 2× Samsung-TV + 1× LG-Raw + 1× Samsung-TV2; das Signal mit dem
      // unbekannten Protokoll wird übersprungen, nicht abgebrochen.
      expect(outcome.stats?.signalCount, 4);
      expect(aufrufe, <String>['/commits/main', '/archive/$neuerSha.zip']);

      // Repository wurde auf die neue Datei umgeschaltet.
      expect(repo.catalogVersion, int.parse(CatalogSchema.catalogVersion));
      expect(repo.getStats().sourceCommit, neuerSha);
      expect(repo.getStats().signalCount, 4);
      expect(
        repo.getBrands().map((brand) => brand.name),
        containsAll(<String>['Samsung', 'LG']),
      );
      expect(
        File(p.join(tempDir.path, 'catalog', 'catalog_version.txt'))
            .existsSync(),
        isFalse,
        reason: 'Eine Marker-Datei wird nicht mehr geschrieben',
      );

      // Ziel-Datenbank direkt prüfen (Counts, source_path ohne
      // Repo-Wurzelordner, Meta mit dem neuen Commit).
      final ziel = CatalogLoader.databaseFileIn(tempDir);
      expect(ziel.existsSync(), isTrue);
      final db = sqlite3.open(ziel.path, mode: OpenMode.readOnly);
      try {
        final geraete = db
            .select('SELECT source_path FROM devices ORDER BY id')
            .map((row) => row['source_path'] as String)
            .toList();
        expect(geraete, <String>[
          'TVs/LG/lg_tv.ir',
          'TVs/Samsung/samsung_tv.ir',
          'TVs/Samsung/samsung_tv2.ir',
        ]);
        final metaRows = db.select(
          "SELECT key, value FROM meta WHERE key IN "
          "('source_commit', 'source', 'catalog_version')",
        );
        final meta = <String, String>{
          for (final row in metaRows)
            row['key'] as String: row['value'] as String,
        };
        expect(meta['source_commit'], neuerSha);
        expect(meta['source'], 'Lucaslhm/Flipper-IRDB (CC0-1.0)');
        expect(meta['catalog_version'], CatalogSchema.catalogVersion);
      } finally {
        db.close();
      }

      expect(
        File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
        isFalse,
        reason: 'Temp-Zip muss aufgeräumt sein',
      );
      expect(
        File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
        isFalse,
        reason: 'Temp-Datenbank muss aufgeräumt sein',
      );

      repo.dispose();
      await server.close(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    },
  );

  test(
    'CatalogUpdateService.downloadAndInstall richtet die Datenbank ein',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ultra_remote_update_test',
      );
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      const wurzel = 'Flipper-IRDB-$neuerSha';
      final zip = zipBytes(<String, String>{
        '$wurzel/TVs/Samsung/samsung_tv.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: parsed
protocol: NEC
address: 04 00 00 00
command: 08 00 00 00
''',
      });
      final (server, basis) = await startUpstreamServer(
        sha: neuerSha,
        zip: zip,
      );

      final stufen = <String>[];
      final repo = await updateService(
        tempDir,
        basis,
      ).downloadAndInstall(onProgress: stufen.add);

      expect(stufen, contains('Wird heruntergeladen …'));
      // Stufen aus dem Bau-Isolate (über den SendPort weitergereicht):
      expect(stufen, contains('Wird entpackt …'));
      expect(stufen, contains('Verarbeite Signale … 0/1 Dateien'));
      expect(stufen, contains('Verarbeite Signale … 1/1 Dateien'));
      expect(repo.getStats().sourceCommit, neuerSha);
      expect(repo.getStats().signalCount, 1);
      expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isTrue);
      expect(
        File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
        isFalse,
        reason: 'Temp-Zip muss aufgeräumt sein',
      );
      expect(
        File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
        isFalse,
        reason: 'Temp-Datenbank muss aufgeräumt sein',
      );

      repo.dispose();
      await server.close(force: true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    },
  );

  test('CatalogUpdateService baut im Haupt-Isolate neu auf, wenn das '
      'Isolate scheitert', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    const wurzel = 'Flipper-IRDB-$neuerSha';
    final zip = zipBytes(<String, String>{
      '$wurzel/TVs/Samsung/samsung_tv.ir': '''
Filetype: IR signals file
Version: 1
#
name: Power
type: parsed
protocol: NEC
address: 04 00 00 00
command: 08 00 00 00
''',
    });
    final (server, basis) = await startUpstreamServer(sha: neuerSha, zip: zip);

    // Isolate-Start erzwingen, der scheitert (wie auf dem Gerät, wo
    // kein Child-Isolate bzw. die native SQLite-Bibliothek fehlt).
    Future<Map<String, Object?>> kaputterStarter(
      Map<String, Object?> args,
    ) async => throw StateError('Test-Isolate startet nicht (erzwungen)');

    final stufen = <String>[];
    final repo = await updateService(
      tempDir,
      basis,
      isolateStarter: kaputterStarter,
    ).downloadAndInstall(onProgress: stufen.add);

    // Fallback-Stufe und Fortschritt aus dem Haupt-Isolate-Aufbau.
    expect(stufen, contains('Wird aufgebaut …'));
    expect(stufen, contains('Wird entpackt …'));
    expect(stufen, contains('Verarbeite Signale … 0/1 Dateien'));
    expect(stufen, contains('Verarbeite Signale … 1/1 Dateien'));
    expect(repo.getStats().sourceCommit, neuerSha);
    expect(repo.getStats().signalCount, 1);
    expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isTrue);
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
      isFalse,
      reason: 'Temp-Zip muss aufgeräumt sein',
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Temp-Datenbank muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService nennt beide Ursachen, wenn Isolate und '
      'Fallback scheitern', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    // Ungültiges Zip: Auch der Haupt-Isolate-Fallback scheitert.
    final (server, basis) = await startUpstreamServer(
      sha: neuerSha,
      zip: utf8.encode('das ist kein Zip-Archiv'),
    );

    Future<Map<String, Object?>> kaputterStarter(
      Map<String, Object?> args,
    ) async => throw StateError('Test-Isolate startet nicht (erzwungen)');

    final repo = await ausgangsRepository(tempDir, alterSha);
    await expectLater(
      updateService(
        tempDir,
        basis,
        isolateStarter: kaputterStarter,
      ).checkAndUpdate(repo),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          allOf(
            startsWith('Die heruntergeladene Datenbank ist ungültig.'),
            contains('Test-Isolate startet nicht (erzwungen)'),
          ),
        ),
      ),
    );
    expect(repo.getStats().sourceCommit, alterSha);
    expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isFalse);
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
      isFalse,
      reason: 'Temp-Zip muss aufgeräumt sein',
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Temp-Datenbank muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService lehnt ein ungültiges Zip ab', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final (server, basis) = await startUpstreamServer(
      sha: neuerSha,
      zip: utf8.encode('das ist kein Zip-Archiv'),
    );

    final repo = await ausgangsRepository(tempDir, alterSha);
    await expectLater(
      updateService(tempDir, basis).checkAndUpdate(repo),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          // Meldung nennt die Ursache nun im Detail (Zip-Fehler).
          contains('Die heruntergeladene Datenbank ist ungültig.'),
        ),
      ),
    );
    // Die bisherige Datenbank bleibt aktiv und unverändert.
    expect(repo.getStats().sourceCommit, alterSha);
    expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isFalse);
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.zip')).existsSync(),
      isFalse,
      reason: 'Temp-Zip muss aufgeräumt sein',
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Temp-Datenbank muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService meldet fehlende Commits-API (404)', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final (server, basis) = await startUpstreamServer(
      sha: neuerSha,
      commitsStatusCode: HttpStatus.notFound,
    );

    final repo = await ausgangsRepository(tempDir, alterSha);
    await expectLater(
      updateService(tempDir, basis).checkAndUpdate(repo),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          'Die Gerätedatenbank konnte nicht gefunden werden (404).',
        ),
      ),
    );
    expect(repo.getStats().sourceCommit, alterSha);

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService meldet Netzwerkfehler', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'ultra_remote_update_test',
    );
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    // Port eines bereits geschlossenen Servers verwenden (Verbindung
    // wird verweigert).
    final (server, basis) = await startUpstreamServer(sha: neuerSha);
    await server.close(force: true);

    final repo = await ausgangsRepository(tempDir, alterSha);
    await expectLater(
      updateService(tempDir, basis).checkAndUpdate(repo),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          'Download fehlgeschlagen. Bitte die Internetverbindung prüfen.',
        ),
      ),
    );

    repo.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
}
