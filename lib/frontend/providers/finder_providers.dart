import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/models/catalog_models.dart';
import 'app_providers.dart';

/// Zustand des Signal-Finders: gewählte Kategorie, Marke, Modell und Suche.
class SignalFinderState {
  /// Kategorie-Slug (z. B. `TVs`); `null` = alle Kategorien.
  final String? category;
  final int? brandId;
  final String? brandName;

  /// Gewähltes Gerät; `null` = erstes Gerät der Marke.
  final int? deviceId;

  /// Suchbegriff für die Markenliste.
  final String search;

  // Standard ist `null` = alle Kategorien; eine Kategorie wird erst
  // nach ausdrücklicher Auswahl gesetzt.
  const SignalFinderState({
    this.category,
    this.brandId,
    this.brandName,
    this.deviceId,
    this.search = '',
  });

  SignalFinderState copyWith({
    String? category,
    bool clearCategory = false,
    int? brandId,
    String? brandName,
    bool clearBrand = false,
    int? deviceId,
    bool clearDevice = false,
    String? search,
  }) {
    return SignalFinderState(
      category: clearCategory ? null : (category ?? this.category),
      brandId: clearBrand ? null : (brandId ?? this.brandId),
      brandName: clearBrand ? null : (brandName ?? this.brandName),
      deviceId: clearDevice ? null : (deviceId ?? this.deviceId),
      search: search ?? this.search,
    );
  }
}

/// Steuert die Auswahl im Signal-Finder.
class SignalFinderController extends Notifier<SignalFinderState> {
  @override
  SignalFinderState build() => const SignalFinderState();

  /// Wechselt die Kategorie und setzt Marke/Gerät zurück.
  void setCategory(String? category) {
    state = SignalFinderState(category: category);
  }

  void setSearch(String query) {
    state = state.copyWith(search: query);
  }

  /// Wählt eine Marke aus (Gerät startet beim ersten Modell).
  void selectBrand(CatalogBrand brand) {
    state = state.copyWith(
      brandId: brand.id,
      brandName: brand.name,
      clearDevice: true,
    );
  }

  /// Zurück zur Markenauswahl.
  void clearBrand() {
    state = state.copyWith(clearBrand: true, clearDevice: true);
  }

  void selectDevice(int deviceId) {
    state = state.copyWith(deviceId: deviceId);
  }
}

final signalFinderProvider =
    NotifierProvider<SignalFinderController, SignalFinderState>(
  SignalFinderController.new,
);

/// Verfügbare Kategorien im Katalog (deutsch beschriftet).
final finderCategoriesProvider = Provider<List<CatalogCategory>>((ref) {
  final catalog = ref.watch(catalogRepositoryProvider);
  if (catalog == null) return const <CatalogCategory>[];
  try {
    return catalog.getCategories();
  } catch (_) {
    return const <CatalogCategory>[];
  }
});

/// Marken der gewählten Kategorie (gefiltert nach Suchbegriff).
/// Nur Kategorie/Suche werden beobachtet, damit ein Gerätewechsel die
/// Markenliste nicht neu berechnet; [CatalogRepository] cached zusätzlich.
final finderBrandsProvider = Provider<List<CatalogBrand>>((ref) {
  final catalog = ref.watch(catalogRepositoryProvider);
  final (category, search) = ref.watch(
    signalFinderProvider.select((s) => (s.category, s.search)),
  );
  if (catalog == null) return const <CatalogBrand>[];
  try {
    return catalog.getBrands(category: category, search: search);
  } catch (_) {
    return const <CatalogBrand>[];
  }
});

/// Alle Geräte der gewählten Marke (in der Kategorie).
final finderDevicesProvider = Provider<List<CatalogDevice>>((ref) {
  final catalog = ref.watch(catalogRepositoryProvider);
  final (category, brandId) = ref.watch(
    signalFinderProvider.select((s) => (s.category, s.brandId)),
  );
  if (catalog == null || brandId == null) return const <CatalogDevice>[];
  try {
    return catalog.getDevices(brandId: brandId, category: category);
  } catch (_) {
    return const <CatalogDevice>[];
  }
});

/// Aktuell angezeigtes Gerät inklusive Position in der Modellliste.
class FinderDeviceSelection {
  final CatalogDevice device;
  final int index;
  final int total;

  const FinderDeviceSelection({
    required this.device,
    required this.index,
    required this.total,
  });

  FinderDeviceSelection? next(List<CatalogDevice> devices) {
    if (devices.length <= 1) return null;
    final nextIndex = (index + 1) % total;
    return FinderDeviceSelection(device: devices[nextIndex], index: nextIndex, total: total);
  }

  FinderDeviceSelection? previous(List<CatalogDevice> devices) {
    if (devices.length <= 1) return null;
    final prevIndex = (index - 1 + total) % total;
    return FinderDeviceSelection(device: devices[prevIndex], index: prevIndex, total: total);
  }
}

final finderCurrentDeviceProvider = Provider<FinderDeviceSelection?>((ref) {
  final devices = ref.watch(finderDevicesProvider);
  if (devices.isEmpty) return null;
  final wanted =
      ref.watch(signalFinderProvider.select((s) => s.deviceId));
  var index = 0;
  if (wanted != null) {
    final found = devices.indexWhere((device) => device.id == wanted);
    if (found >= 0) index = found;
  }
  return FinderDeviceSelection(device: devices[index], index: index, total: devices.length);
});
