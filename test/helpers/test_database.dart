import 'package:drift/native.dart';
import 'package:ultra_remote/backend/database/app_database.dart';

/// Erzeugt eine frische In-Memory-Datenbank für Tests.
///
/// Die SQLite-Bibliothek wird über das `sqlite3`-Paket (Native Assets)
/// automatisch bereitgestellt.
AppDatabase createTestDatabase() => AppDatabase(NativeDatabase.memory());
