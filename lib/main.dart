import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'backend/catalog/catalog_loader.dart';
import 'backend/catalog/catalog_repository.dart';
import 'backend/database/app_database.dart';
import 'backend/repositories/settings_repository.dart';
import 'frontend/providers/app_providers.dart';

/// Einstiegspunkt von Ultra Remote.
///
/// Öffnet Datenbank, Einstellungen und – falls die Gerätedatenbank per
/// Download bereits eingerichtet wurde – den Gerätekatalog und startet
/// die App. Ohne eingerichtete Datenbank bleibt das Katalog-Repository
/// `null` (StateProvider-Standard); die Einrichtung erfolgt dann per
/// Download über die Oberfläche.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settingsRepository = await SettingsRepository.create();
  final database = AppDatabase.defaults();

  CatalogRepository? catalog;
  try {
    final supportDirectory = await getApplicationSupportDirectory();
    final mainDb = await CatalogLoader.open(
      supportDirectory: supportDirectory,
    );
    // Zusatzdatenbanken werden in buildRepository best-effort geladen;
    // Fehler einzelner Addons verhindern den Start nicht.
    catalog = await CatalogLoader.buildRepository(supportDirectory, mainDb);
  } catch (error, stack) {
    debugPrint('Gerätekatalog konnte nicht geladen werden: $error');
    debugPrintStack(stackTrace: stack);
    catalog = null;
  }

  final initialCatalog = catalog;
  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(database),
        settingsRepositoryProvider.overrideWithValue(settingsRepository),
        if (initialCatalog != null)
          catalogRepositoryProvider.overrideWith((ref) => initialCatalog),
      ],
      child: const UltraRemoteApp(),
    ),
  );
}
