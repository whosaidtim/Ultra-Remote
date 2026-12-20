import 'dart:convert';
import 'dart:io';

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

  /// Erzeugt eine minimale, gültige Katalogdatenbank mit [version] und
  /// gibt ihre Bytes zurück (für den Update-Testserver).
  Future<List<int>> minimalCatalogBytes(Directory dir, int version) async {
    final file = File(p.join(dir.path, 'minimal_$version.db'));
    final db = sqlite3.open(file.path);
    try {
      for (final statement in CatalogSchema.createStatements) {
        db.execute(statement);
      }
      db.execute(
        "INSERT INTO meta (key, value) VALUES "
        "('catalog_version', '$version'), "
        "('brand_count', '1'), ('device_count', '1'), "
        "('signal_count', '1'), "
        "('source_commit', 'test'), ('built_at', 'test')",
      );
    } finally {
      db.close();
    }
    return file.readAsBytes();
  }

  /// Startet einen lokalen HTTP-Server, der [bytes] mit [statusCode]
  /// ausliefert, und gibt Server samt URL zurück.
  Future<(HttpServer, String)> startServer({
    List<int>? bytes,
    int statusCode = HttpStatus.ok,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.statusCode = statusCode;
      if (bytes != null) request.response.add(bytes);
      await request.response.close();
    });
    addTearDown(() async {
      await server.close(force: true);
    });
    return (server, 'http://127.0.0.1:${server.port}/flipper_irdb.db');
  }

  /// Repository auf der gebündelten Asset-Datenbank (Version 1).
  CatalogRepository assetRepository() =>
      CatalogRepository(CatalogDatabase.openFile(CatalogSchema.assetPath));

  test('CatalogLoader überschreibt eine neuere gecachte Version nicht',
      () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_loader_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final first = await CatalogLoader.open(supportDirectory: tempDir);
    final dbFile = CatalogLoader.databaseFileIn(tempDir);
    final firstModified = dbFile.lastModifiedSync();
    first.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Neuere Version vortäuschen (z. B. per Download aktualisiert).
    await CatalogLoader.markerFileIn(tempDir).writeAsString('999');

    final second = await CatalogLoader.open(supportDirectory: tempDir);
    second.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(dbFile.lastModifiedSync(), firstModified,
        reason: 'Keine erneute Kopie bei neuerer gecachter Version');
    expect(await CatalogLoader.markerFileIn(tempDir).readAsString(), '999');
  });

  test('CatalogLoader kopiert bei älterer gecachter Version neu', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_loader_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final first = await CatalogLoader.open(supportDirectory: tempDir);
    first.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final dbFile = CatalogLoader.databaseFileIn(tempDir);
    await dbFile.writeAsString('kaputt');
    await CatalogLoader.markerFileIn(tempDir).writeAsString('0');

    final second = await CatalogLoader.open(supportDirectory: tempDir);
    second.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final header = String.fromCharCodes(dbFile.readAsBytesSync().take(15));
    expect(header, 'SQLite format 3');
    expect(await CatalogLoader.markerFileIn(tempDir).readAsString(),
        CatalogSchema.catalogVersion);
  });

  test('CatalogRepository.catalogVersion und reopenFromFile', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_repo_test');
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

  test('CatalogUpdateService meldet upToDate bei gleicher Version', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_update_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final bytes = await minimalCatalogBytes(tempDir, 1);
    final (server, url) = await startServer(bytes: bytes);

    final repo = assetRepository();
    final outcome = await CatalogUpdateService(tempDir)
        .checkAndUpdate(repo, url: url);

    expect(outcome.status, CatalogUpdateStatus.upToDate);
    expect(outcome.version, repo.catalogVersion);
    expect(CatalogLoader.databaseFileIn(tempDir).existsSync(), isFalse);
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Tempdatei muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService übernimmt eine neuere Datenbank', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_update_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final bytes = await minimalCatalogBytes(tempDir, 999);
    final (server, url) = await startServer(bytes: bytes);

    final repo = assetRepository();
    final outcome = await CatalogUpdateService(tempDir)
        .checkAndUpdate(repo, url: url);

    expect(outcome.status, CatalogUpdateStatus.updated);
    expect(outcome.version, 999);
    expect(outcome.stats?.signalCount, 1);
    // Repository wurde auf die neue Datei umgeschaltet.
    expect(repo.catalogVersion, 999);
    expect(await CatalogLoader.markerFileIn(tempDir).readAsString(), '999');
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Tempdatei muss aufgeräumt sein',
    );

    repo.dispose();
    await server.close(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService lehnt eine ungültige Datei ab', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_update_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final (_, url) =
        await startServer(bytes: utf8.encode('keine echte Datenbank'));

    final repo = assetRepository();
    await expectLater(
      CatalogUpdateService(tempDir).checkAndUpdate(repo, url: url),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          'Die heruntergeladene Datenbank ist ungültig.',
        ),
      ),
    );
    expect(
      File(p.join(tempDir.path, 'catalog', 'update_tmp.db')).existsSync(),
      isFalse,
      reason: 'Tempdatei muss aufgeräumt sein',
    );

    repo.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService meldet HTTP-Fehler', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_update_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    final (_, url) = await startServer(statusCode: HttpStatus.notFound);

    final repo = assetRepository();
    await expectLater(
      CatalogUpdateService(tempDir).checkAndUpdate(repo, url: url),
      throwsA(
        isA<CatalogUpdateException>().having(
          (e) => e.message,
          'message',
          contains('HTTP 404'),
        ),
      ),
    );

    repo.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });

  test('CatalogUpdateService meldet Netzwerkfehler', () async {
    final tempDir =
        await Directory.systemTemp.createTemp('ultra_remote_update_test');
    addTearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    // Port eines bereits geschlossenen Servers verwenden (Verbindung
    // wird verweigert).
    final (server, url) = await startServer(bytes: const <int>[]);
    await server.close(force: true);

    final repo = assetRepository();
    await expectLater(
      CatalogUpdateService(tempDir).checkAndUpdate(repo, url: url),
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
