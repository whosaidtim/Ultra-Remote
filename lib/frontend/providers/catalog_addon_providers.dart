import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../backend/catalog/catalog_addon_store.dart';
import 'app_providers.dart';
import 'finder_providers.dart';
import 'tv_killer_providers.dart';

/// Speicher für optionale Zusatzdatenbanken (`.ultradb`).
///
/// Bewusst ein [FutureProvider]: Der Store braucht das App-Support-Verzeichnis
/// bereits im Konstruktor, `getApplicationSupportDirectory()` ist aber async.
/// Riverpod cached das Ergebnis, sodass der Store pro App-Start nur einmal
/// erzeugt wird; alle Zugriffe danach laufen synchron über diese Instanz.
final catalogAddonStoreProvider =
    FutureProvider<CatalogAddonStore>((ref) async {
  final directory = await getApplicationSupportDirectory();
  return CatalogAddonStore(directory);
});

/// Liste der importierten Zusatzdatenbanken (aus den Metadaten des Stores).
final catalogAddonsProvider =
    FutureProvider<List<AddonDatabaseInfo>>((ref) async {
  final store = await ref.watch(catalogAddonStoreProvider.future);
  return store.list();
});

/// Bringt die Fassaden-Katalog-Repository und alle katalogabhängigen Provider
/// nach einer Änderung an den Zusatzdatenbanken (Import, Aktivieren/
/// Deaktivieren, Entfernen) auf den neuesten Stand.
///
/// Reihenfolge: Der Aufrufer hat die Änderung bereits im Store gespeichert
/// (z. B. erst `remove`, dann dieser Refresh). Hier werden die jetzt aktiven
/// Datenbanken neu geöffnet und per `setAddonDatabases` in die Fassaden-
/// Repository eingehängt, sodass die entfernte/deaktivierte Datenbank dort
/// ersetzt wird. Danach werden die Addon-Liste sowie die Finder- und
/// TV-Killer-Provider invalidiert, damit sie aus der aktualisierten
/// Repository neu lesen. Bereits hinzugefügte Fernbedienungen liegen in der
/// eigenen App-Datenbank und bleiben davon unberührt.
Future<void> refreshCatalogAddons(WidgetRef ref) async {
  try {
    final store = await ref.read(catalogAddonStoreProvider.future);
    final opened = await store.openEnabled();
    ref.read(catalogRepositoryProvider)?.setAddonDatabases(opened);
  } catch (_) {
    // Die Änderung selbst ist bereits im Store gespeichert; ein Fehler beim
    // Neu-Öffnen soll sie nicht als Fehlschlag erscheinen lassen. Die
    // Fassaden-Repository wird dann ohne Zusatzdatenbanken weiterlaufen
    // (die gebündelte Datenbank bleibt nutzbar), bis zum nächsten
    // erfolgreichen Öffnen – spätestens beim nächsten App-Start.
    try {
      ref.read(catalogRepositoryProvider)?.setAddonDatabases(const []);
    } catch (_) {
      // Ohne verfügbare Katalog-Repository gibt es nichts einzuhängen.
    }
  }
  ref.invalidate(catalogAddonsProvider);
  ref.invalidate(finderCategoriesProvider);
  ref.invalidate(finderBrandsProvider);
  ref.invalidate(finderDevicesProvider);
  ref.invalidate(finderCurrentDeviceProvider);
  ref.invalidate(tvKillerCatalogProvider);
  ref.invalidate(popularTvBrandsProvider);
}
