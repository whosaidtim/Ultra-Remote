import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'backend/catalog/catalog_loader.dart';
import 'backend/catalog/catalog_repository.dart';
import 'backend/database/app_database.dart';
import 'backend/repositories/settings_repository.dart';
import 'frontend/providers/app_providers.dart';

/// Einstiegspunkt von Ultra Remote.
///
/// Öffnet Datenbank, Einstellungen und Gerätekatalog und startet die App.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsRepository = await SettingsRepository.create();
  final database = AppDatabase.defaults();

  CatalogRepository? catalog;
  try {
    catalog = CatalogRepository(await CatalogLoader.open());
  } catch (error, stack) {
    debugPrint('Gerätekatalog konnte nicht geladen werden: $error');
    debugPrintStack(stackTrace: stack);
  }

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        catalogRepositoryProvider.overrideWithValue(catalog),
      ],
      child: const UltraRemoteApp(),
    ),
  );
}
