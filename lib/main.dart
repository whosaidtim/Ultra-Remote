import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'backend/catalog/catalog_addon_store.dart';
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
    final supportDirectory = await getApplicationSupportDirectory();
    catalog = CatalogRepository(
      await CatalogLoader.open(supportDirectory: supportDirectory),
    );
    // Optionale Zusatzdatenbanken (.ultradb) zusätzlich zur gebündelten
    // Flipper-IRDB laden. Fehler bei einzelnen Addon-Datenbanken dürfen
    // den Start nicht verhindern.
    try {
      final addons = await CatalogAddonStore(supportDirectory).openEnabled();
      if (addons.isNotEmpty) catalog.setAddonDatabases(addons);
    } catch (error, stack) {
      debugPrint('Zusatzdatenbanken konnten nicht geladen werden: $error');
      debugPrintStack(stackTrace: stack);
    }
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
