import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;

import '../models/catalog_models.dart';
import '../models/ir_code.dart';
import '../tv_killer/tv_kill_data.dart';
import '../util/button_naming.dart';
import 'catalog_addon_store.dart';
import 'catalog_database.dart';

/// Lesender Zugriff auf den Gerätekatalog als Fassade über eine oder
/// mehrere Datenbanken.
///
/// Die erste Quelle ist immer die gebündelte Flipper-IRDB (Kennung
/// `flipper`, Label `Flipper-IRDB`); weitere Quellen sind optional
/// importierte Zusatzdatenbanken (siehe `CatalogAddonStore` und
/// [setAddonDatabases]). Jede Quelle wird von einer eigenen
/// [_SingleCatalogRepository] mit identischer Logik inklusive Caches
/// und Marken-Alias-Zusammenlegung pro Datenbank bedient.
///
/// Marken- und Geräte-IDs der Fassade sind global über alle Quellen
/// eindeutig und 0-basiert:
///
/// - Marken-IDs entstehen aus der zusammengeführten, ungefilterten
///   Markenliste (quellenübergreifend nach normalisiertem Anzeigenamen
///   zusammengeführt, nach Name sortiert). Gefilterte Anfragen
///   ([getBrands] mit Kategorie/Suche) verwenden dieselben IDs, damit
///   eine einmal gewählte Marke unabhängig vom Filter stabil bleibt.
///   Die interne Map ordnet jede globale Marken-ID den lokalen
///   (kanonischen) Marken-IDs je Quelle zu.
/// - Geräte-IDs werden vergeben, sobald ein Gerät erstmals in einer
///   Listenanfrage ([getDevices], [getDevicesInCategory]) auftaucht,
///   und bleiben danach stabil. Die interne Map ordnet jede globale
///   Geräte-ID dem Paar (Quelle, lokale Geräte-ID) zu, über das
///   [getDevice], [getSignals] und [getFinderButtons] routen.
///
/// Nach [setAddonDatabases] und [reopenFromFile] werden beide Indizes
/// verworfen und lazy neu aufgebaut.
class CatalogRepository {
  final List<_CatalogSource> _sources;

  CatalogRepository._withSources(this._sources);

  /// Erzeugt ein Repository mit einer einzelnen Quelle, der gebündelten
  /// Flipper-IRDB (`flipper` / `Flipper-IRDB`). Bestehende Aufrufer und
  /// Tests, die `CatalogRepository(db)` bauen, funktionieren unverändert.
  factory CatalogRepository(CatalogDatabase catalog) {
    return CatalogRepository._withSources(<_CatalogSource>[
      _CatalogSource(
        id: 'flipper',
        label: 'Flipper-IRDB',
        repository: _SingleCatalogRepository(catalog),
      ),
    ]);
  }

  bool _disposed = false;

  List<CatalogCategory>? _categoriesCache;
  CatalogStats? _statsCache;
  List<CatalogPowerCode>? _tvPowerCodesCache;
  final Map<String, List<CatalogBrand>> _brandsCache =
      <String, List<CatalogBrand>>{};
  final Map<String, List<CatalogDevice>> _devicesCache =
      <String, List<CatalogDevice>>{};

  // Globaler Marken-Index (siehe Klassen-Doku): globale ID → lokale
  // Marken-Referenzen je Quelle sowie normalisierter Name → globale ID.
  bool _brandIndexBuilt = false;
  final Map<int, List<_BrandRef>> _brandRefsByGlobalId =
      <int, List<_BrandRef>>{};
  final Map<String, int> _globalBrandIdByNormalizedName = <String, int>{};
  final List<CatalogBrand> _allGlobalBrands = <CatalogBrand>[];

  // Globaler Geräte-Index: globale ID → (Quelle, lokale Geräte-ID) und
  // umgekehrt (zur stabilen Wiederverwendung bereits vergebener IDs).
  final Map<int, _DeviceRef> _deviceRefByGlobalId = <int, _DeviceRef>{};
  final Map<String, int> _globalDeviceIdBySourceKey = <String, int>{};
  int _nextGlobalDeviceId = 0;

  /// Deutsche Bezeichnungen aller Kategorie-Slugs (siehe
  /// [_SingleCatalogRepository.categoryLabels]).
  static const Map<String, String> categoryLabels =
      _SingleCatalogRepository.categoryLabels;

  /// Deutsche Bezeichnung einer Kategorie.
  static String labelForCategory(String slug) =>
      _SingleCatalogRepository.labelForCategory(slug);

  /// Normalisiert einen Markennamen für den quellenübergreifenden
  /// Vergleich (Kleinschreibung, Leerzeichen geglättet).
  static String _normalizeBrandName(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _invalidateFacade();
    for (final source in _sources) {
      source.repository.dispose();
    }
    _sources.clear();
  }

  /// Cache leeren (z. B. nach einem Katalog-Neuaufbau in Tests):
  /// alle Quellen plus Fassaden-Indizes.
  void clearCaches() {
    for (final source in _sources) {
      source.repository.clearCaches();
    }
    _invalidateFacade();
  }

  /// Verwirft alle Fassaden-Caches und -Indizes; die Quellen selbst
  /// (deren Caches) bleiben unberührt.
  void _invalidateFacade() {
    _categoriesCache = null;
    _statsCache = null;
    _tvPowerCodesCache = null;
    _brandsCache.clear();
    _devicesCache.clear();
    _brandIndexBuilt = false;
    _brandRefsByGlobalId.clear();
    _globalBrandIdByNormalizedName.clear();
    _allGlobalBrands.clear();
    _deviceRefByGlobalId.clear();
    _globalDeviceIdBySourceKey.clear();
    _nextGlobalDeviceId = 0;
  }

  /// Version der Hauptquellen-Datenbank (siehe
  /// [_SingleCatalogRepository.catalogVersion]).
  int get catalogVersion =>
      _sources.isEmpty ? 0 : _sources.first.repository.catalogVersion;

  /// Anzeige-Label und Gerätezahl je aktiver Quelle (Hauptquelle
  /// zuerst, dann Zusatzdatenbanken in ihrer Reihenfolge) – für
  /// die dynamische Datenquellen-Anzeige in den Einstellungen.
  List<({String label, int deviceCount})> get sourceStats =>
      <({String label, int deviceCount})>[
        for (final source in _sources)
          (
            label: source.label,
            deviceCount: source.repository.getStats().deviceCount,
          ),
      ];

  /// Schließt die Hauptquellen-Datenbank, öffnet die Datei an [path]
  /// schreibgeschützt neu und verwirft alle Fassaden-Indizes. Wird nach
  /// einem Katalog-Download verwendet, damit der Rest der App ohne
  /// Neustart die neue Datenbank sieht. Die Zusatzquellen bleiben
  /// unverändert geöffnet.
  Future<void> reopenFromFile(String path) async {
    if (_sources.isEmpty) return;
    await _sources.first.repository.reopenFromFile(path);
    _invalidateFacade();
  }

  /// Alias zu [reopenFromFile]: ersetzt die Hauptquellen-Datenbank
  /// durch die Datei an [path].
  Future<void> replaceWithFile(String path) => reopenFromFile(path);

  /// Ersetzt alle Zusatzquellen durch [addons] in der gegebenen
  /// Reihenfolge. Die Hauptquelle (Flipper-IRDB) bleibt immer die
  /// erste Quelle; die bisher geöffneten Zusatzdatenbanken werden
  /// geschlossen. Fassaden-Indizes werden verworfen und lazy neu
  /// aufgebaut.
  void setAddonDatabases(List<AddonOpenedDatabase> addons) {
    if (_sources.isEmpty) return;
    for (final old in _sources.skip(1)) {
      old.repository.dispose();
    }
    _sources.removeRange(1, _sources.length);
    for (final addon in addons) {
      _sources.add(
        _CatalogSource(
          id: addon.id,
          label: addon.label,
          repository: _SingleCatalogRepository(addon.database),
        ),
      );
    }
    _invalidateFacade();
  }

  // ---------------------------------------------------------------------
  // Globaler Marken-Index
  // ---------------------------------------------------------------------

  /// Baut den globalen Marken-Index aus den ungefilterten Marken aller
  /// Quellen: quellenübergreifend nach normalisiertem Anzeigenamen
  /// zusammengeführt (Counts summiert, erste Quelle bestimmt
  /// Label-Schreibweise und `sourceId`/`sourceLabel`), nach Name
  /// sortiert, mit fortlaufenden globalen IDs ab 0.
  void _ensureBrandIndex() {
    if (_brandIndexBuilt) return;
    final mergedByKey = <String, _MergedBrand>{};
    for (var sourceIndex = 0; sourceIndex < _sources.length; sourceIndex++) {
      final source = _sources[sourceIndex];
      for (final brand in source.repository.getBrands()) {
        final key = _normalizeBrandName(brand.name);
        final existing = mergedByKey[key];
        if (existing == null) {
          mergedByKey[key] = _MergedBrand(
            normalizedName: key,
            name: brand.name,
            deviceCount: brand.deviceCount,
            sourceId: source.id,
            sourceLabel: source.label,
            firstOrder: mergedByKey.length,
            refs: <_BrandRef>[_BrandRef(sourceIndex, brand.id)],
          );
        } else {
          existing.deviceCount += brand.deviceCount;
          existing.refs.add(_BrandRef(sourceIndex, brand.id));
        }
      }
    }
    final mergedList = mergedByKey.values.toList()
      ..sort((a, b) {
        final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        if (byName != 0) return byName;
        return a.firstOrder.compareTo(b.firstOrder);
      });
    for (var globalId = 0; globalId < mergedList.length; globalId++) {
      final merged = mergedList[globalId];
      _globalBrandIdByNormalizedName[merged.normalizedName] = globalId;
      _brandRefsByGlobalId[globalId] = List<_BrandRef>.unmodifiable(
        merged.refs,
      );
      _allGlobalBrands.add(
        CatalogBrand(
          id: globalId,
          name: merged.name,
          deviceCount: merged.deviceCount,
          sourceId: merged.sourceId,
          sourceLabel: merged.sourceLabel,
        ),
      );
    }
    _brandIndexBuilt = true;
  }

  /// Globale Marken-ID zu einem zusammengeführten Eintrag; registriert
  /// die Marke notfalls neu im Index (Sicherheitsnetz, falls eine
  /// gefilterte Anfrage eine Marke liefert, die der ungefilterten
  /// Liste entgangen ist).
  int _globalBrandIdFor(_MergedBrand merged) {
    final existing = _globalBrandIdByNormalizedName[merged.normalizedName];
    if (existing != null) return existing;
    final globalId = _allGlobalBrands.length;
    _globalBrandIdByNormalizedName[merged.normalizedName] = globalId;
    _brandRefsByGlobalId[globalId] = List<_BrandRef>.unmodifiable(merged.refs);
    _allGlobalBrands.add(
      CatalogBrand(
        id: globalId,
        name: merged.name,
        deviceCount: merged.deviceCount,
        sourceId: merged.sourceId,
        sourceLabel: merged.sourceLabel,
      ),
    );
    return globalId;
  }

  // ---------------------------------------------------------------------
  // Kategorien, Marken, Geräte
  // ---------------------------------------------------------------------

  /// Alle Kategorien mit über die Quellen summierten Gerätezahlen;
  /// die Reihenfolge-Regel (Favoriten vorn, `Sonstiges` zuletzt) wird
  /// auf der zusammengeführten Liste angewendet.
  List<CatalogCategory> getCategories() {
    final cached = _categoriesCache;
    if (cached != null) return cached;
    final mergedBySlug = <String, CatalogCategory>{};
    for (final source in _sources) {
      for (final category in source.repository.getCategories()) {
        final existing = mergedBySlug[category.slug];
        mergedBySlug[category.slug] = existing == null
            ? category
            : CatalogCategory(
                slug: category.slug,
                label: category.label,
                deviceCount: existing.deviceCount + category.deviceCount,
              );
      }
    }
    final categories = mergedBySlug.values.toList();
    _SingleCatalogRepository.sortCategories(categories);
    return _categoriesCache = List<CatalogCategory>.unmodifiable(categories);
  }

  /// Marken, optional gefiltert nach Kategorie und Suchbegriff.
  ///
  /// Der Filter wird pro Quelle angewendet (inklusive deren
  /// Alias-Zusammenlegung), danach werden die Marken
  /// quellenübergreifend nach normalisiertem Anzeigenamen
  /// zusammengeführt: Gerätezahlen summiert, Label-Schreibweise und
  /// `sourceId`/`sourceLabel` von der ersten Quelle, in der die Marke
  /// (im Filter) vorkommt. Die `id` ist die stabile globale Marken-ID
  /// aus dem Marken-Index und damit auch für [getDevices] gültig.
  List<CatalogBrand> getBrands({String? category, String? search}) {
    final like = (search ?? '').trim().toLowerCase();
    final cacheKey = '$category\u0000$like';
    final cached = _brandsCache[cacheKey];
    if (cached != null) return cached;
    _ensureBrandIndex();
    final mergedByKey = <String, _MergedBrand>{};
    for (var sourceIndex = 0; sourceIndex < _sources.length; sourceIndex++) {
      final source = _sources[sourceIndex];
      for (final brand in source.repository.getBrands(
        category: category,
        search: search,
      )) {
        final key = _normalizeBrandName(brand.name);
        final existing = mergedByKey[key];
        if (existing == null) {
          mergedByKey[key] = _MergedBrand(
            normalizedName: key,
            name: brand.name,
            deviceCount: brand.deviceCount,
            sourceId: source.id,
            sourceLabel: source.label,
            firstOrder: mergedByKey.length,
            refs: <_BrandRef>[_BrandRef(sourceIndex, brand.id)],
          );
        } else {
          existing.deviceCount += brand.deviceCount;
          existing.refs.add(_BrandRef(sourceIndex, brand.id));
        }
      }
    }
    final brands =
        <CatalogBrand>[
          for (final merged in mergedByKey.values)
            CatalogBrand(
              id: _globalBrandIdFor(merged),
              name: merged.name,
              deviceCount: merged.deviceCount,
              sourceId: merged.sourceId,
              sourceLabel: merged.sourceLabel,
            ),
        ]..sort((a, b) {
          final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          if (byName != 0) return byName;
          return a.id.compareTo(b.id);
        });
    final result = List<CatalogBrand>.unmodifiable(brands);
    _brandsCache[cacheKey] = result;
    return result;
  }

  /// Geräte einer Marke (globale Marken-ID aus [getBrands]), optional
  /// auf eine Kategorie eingeschränkt.
  ///
  /// Die globalen Marken-Referenzen werden in die lokalen Marken-IDs
  /// je Quelle aufgelöst; die Geräte aller Quellen werden geladen,
  /// nach Name sortiert (Stabilität: Name, Quellenreihenfolge, lokale
  /// ID) und mit stabilen globalen Geräte-IDs versehen. `brandId` der
  /// Geräte bleibt die lokale Marken-ID der jeweiligen Quelle (wie
  /// bisher), die Herkunft liefert `sourceId`/`sourceLabel` mit.
  /// Unbekannte globale IDs liefern eine leere Liste.
  List<CatalogDevice> getDevices({required int brandId, String? category}) {
    final cacheKey = 'brand:$brandId\u0000$category';
    final cached = _devicesCache[cacheKey];
    if (cached != null) return cached;
    _ensureBrandIndex();
    final refs = _brandRefsByGlobalId[brandId];
    if (refs == null || refs.isEmpty) {
      final empty = List<CatalogDevice>.unmodifiable(const <CatalogDevice>[]);
      _devicesCache[cacheKey] = empty;
      return empty;
    }
    final collected = <_CollectedDevice>[];
    for (final ref in refs) {
      final source = _sources[ref.sourceIndex];
      for (final device in source.repository.getDevices(
        brandId: ref.localBrandId,
        category: category,
      )) {
        collected.add(_CollectedDevice(ref.sourceIndex, device));
      }
    }
    final result = _wrapCollectedDevices(collected);
    _devicesCache[cacheKey] = result;
    return result;
  }

  /// Geräte einer Kategorie (alle Marken, alle Quellen), nach Name
  /// zusammengeführt (Stabilität: Name, Quellenreihenfolge, lokale ID)
  /// mit stabilen globalen Geräte-IDs.
  List<CatalogDevice> getDevicesInCategory(String category) {
    final cacheKey = 'category:$category';
    final cached = _devicesCache[cacheKey];
    if (cached != null) return cached;
    final collected = <_CollectedDevice>[];
    for (var sourceIndex = 0; sourceIndex < _sources.length; sourceIndex++) {
      for (final device
          in _sources[sourceIndex].repository.getDevicesInCategory(category)) {
        collected.add(_CollectedDevice(sourceIndex, device));
      }
    }
    final result = _wrapCollectedDevices(collected);
    _devicesCache[cacheKey] = result;
    return result;
  }

  /// Sortiert gesammelte Geräte wie bisher (Name, dann Quelle, dann
  /// lokale ID), registriert sie im globalen Geräte-Index und baut
  /// die Fassaden-Modelle mit `sourceId`/`sourceLabel`.
  List<CatalogDevice> _wrapCollectedDevices(List<_CollectedDevice> collected) {
    collected.sort((a, b) {
      final byName = a.device.name.toLowerCase().compareTo(
        b.device.name.toLowerCase(),
      );
      if (byName != 0) return byName;
      final bySource = a.sourceIndex.compareTo(b.sourceIndex);
      if (bySource != 0) return bySource;
      return a.device.id.compareTo(b.device.id);
    });
    return List<CatalogDevice>.unmodifiable(<CatalogDevice>[
      for (final entry in collected)
        _wrapDevice(
          _sources[entry.sourceIndex],
          entry.device,
          _registerDevice(entry.sourceIndex, entry.device.id),
        ),
    ]);
  }

  CatalogDevice _wrapDevice(
    _CatalogSource source,
    CatalogDevice local,
    int globalId,
  ) {
    return CatalogDevice(
      id: globalId,
      brandId: local.brandId,
      name: local.name,
      category: local.category,
      sourceId: source.id,
      sourceLabel: source.label,
    );
  }

  /// Vergibt (oder findet) die stabile globale Geräte-ID für eine
  /// lokale Geräte-ID einer Quelle. Neue IDs zählen ab der zuletzt
  /// vergebenen weiter, sodass IDs über alle Quellen disjunkt sind.
  int _registerDevice(int sourceIndex, int localDeviceId) {
    final key = '$sourceIndex:$localDeviceId';
    final existing = _globalDeviceIdBySourceKey[key];
    if (existing != null) return existing;
    final globalId = _nextGlobalDeviceId++;
    _globalDeviceIdBySourceKey[key] = globalId;
    _deviceRefByGlobalId[globalId] = _DeviceRef(sourceIndex, localDeviceId);
    return globalId;
  }

  /// Kanonischer Anzeigename einer Marke zu einer *lokalen* Marken-ID.
  ///
  /// Anders als [getDevices] erwartet diese Methode weiterhin eine
  /// lokale DB-Marken-ID einer konkreten Quelle (z. B. aus
  /// `CatalogDevice.brandId`): Sie wird der Reihe nach in allen
  /// Quellen versucht (Hauptquelle zuerst, erste Antwort gewinnt).
  /// Bei mehreren Quellen mit gleicher lokaler ID ist das Ergebnis
  /// daher best-effort – die Herkunft eines Geräts steht in dessen
  /// `sourceId`. `null` bei unbekannter ID in allen Quellen.
  String? brandNameForId(int brandId) {
    for (final source in _sources) {
      final name = source.repository.brandNameForId(brandId);
      if (name != null) return name;
    }
    return null;
  }

  /// Einzelnes Gerät per globaler ID (siehe [getDevices]); `null` bei
  /// unbekannter ID.
  CatalogDevice? getDevice(int id) {
    final ref = _deviceRefByGlobalId[id];
    if (ref == null) return null;
    final source = _sources[ref.sourceIndex];
    final local = source.repository.getDevice(ref.localDeviceId);
    if (local == null) return null;
    return _wrapDevice(source, local, id);
  }

  // ---------------------------------------------------------------------
  // Signale
  // ---------------------------------------------------------------------

  /// Signale eines Geräts per globaler Geräte-ID; leer bei
  /// unbekannter ID. Die Signale selbst behalten ihre lokalen IDs
  /// (`CatalogSignal` bleibt unverändert).
  List<CatalogSignal> getSignals(int deviceId) {
    final ref = _deviceRefByGlobalId[deviceId];
    if (ref == null) return const <CatalogSignal>[];
    return _sources[ref.sourceIndex].repository.getSignals(ref.localDeviceId);
  }

  /// Pflicht-Testtasten eines Geräts per globaler Geräte-ID; leer bei
  /// unbekannter ID.
  Map<String, CatalogSignal> getFinderButtons(int deviceId) {
    final ref = _deviceRefByGlobalId[deviceId];
    if (ref == null) return const <String, CatalogSignal>{};
    return _sources[ref.sourceIndex].repository.getFinderButtons(
      ref.localDeviceId,
    );
  }

  /// Alle Power-Signale aller Quellen (Vereinigung in Quellenreihenfolge).
  ///
  /// Die Deduplizierung gleicher Signale übernimmt – wie bisher – der
  /// Konsument (TV-Killer-Katalog) anhand des kompilierten Signals.
  List<CatalogPowerCode> getTvPowerCodes() {
    final cached = _tvPowerCodesCache;
    if (cached != null) return cached;
    final result = <CatalogPowerCode>[];
    for (final source in _sources) {
      result.addAll(source.repository.getTvPowerCodes());
    }
    return _tvPowerCodesCache = List<CatalogPowerCode>.unmodifiable(result);
  }

  /// Kennzahlen über alle Quellen summiert; `sourceCommit` und
  /// `builtAt` stammen aus der Hauptquelle.
  CatalogStats getStats() {
    final cached = _statsCache;
    if (cached != null) return cached;
    if (_sources.isEmpty) {
      return _statsCache = const CatalogStats(
        sourceCommit: 'unbekannt',
        builtAt: 'unbekannt',
        brandCount: 0,
        deviceCount: 0,
        signalCount: 0,
      );
    }
    var brandCount = 0;
    var deviceCount = 0;
    var signalCount = 0;
    CatalogStats? mainStats;
    for (final source in _sources) {
      final stats = source.repository.getStats();
      mainStats ??= stats;
      brandCount += stats.brandCount;
      deviceCount += stats.deviceCount;
      signalCount += stats.signalCount;
    }
    final main = mainStats!;
    return _statsCache = CatalogStats(
      sourceCommit: main.sourceCommit,
      builtAt: main.builtAt,
      brandCount: brandCount,
      deviceCount: deviceCount,
      signalCount: signalCount,
    );
  }
}

/// Eine Quelle der Fassade: Kennung, Label und Einzelquellen-Repository.
class _CatalogSource {
  final String id;
  final String label;
  final _SingleCatalogRepository repository;

  const _CatalogSource({
    required this.id,
    required this.label,
    required this.repository,
  });
}

/// Verweis von einer globalen Marken-ID auf die lokale (kanonische)
/// Marken-ID einer Quelle.
class _BrandRef {
  final int sourceIndex;
  final int localBrandId;

  const _BrandRef(this.sourceIndex, this.localBrandId);
}

/// Verweis von einer globalen Geräte-ID auf die lokale Geräte-ID
/// einer Quelle.
class _DeviceRef {
  final int sourceIndex;
  final int localDeviceId;

  const _DeviceRef(this.sourceIndex, this.localDeviceId);
}

/// Zwischeneintrag beim Zusammenführen von Marken über Quellen.
class _MergedBrand {
  final String normalizedName;
  final String name;
  int deviceCount;
  final String sourceId;
  final String sourceLabel;
  final int firstOrder;
  final List<_BrandRef> refs;

  _MergedBrand({
    required this.normalizedName,
    required this.name,
    required this.deviceCount,
    required this.sourceId,
    required this.sourceLabel,
    required this.firstOrder,
    required this.refs,
  });
}

/// Ein Gerät einer Quelle vor der Vergabe der globalen ID.
class _CollectedDevice {
  final int sourceIndex;
  final CatalogDevice device;

  const _CollectedDevice(this.sourceIndex, this.device);
}

/// Lesender Zugriff auf eine einzelne Gerätedatenbank (eine Quelle).
///
/// Die Datenbank ist schreibgeschützt und ändert sich zur Laufzeit nicht.
/// Deshalb werden alle Ergebnisse gecacht (Signale/Finder-Tasten begrenzt
/// als LRU, damit der Speicher bei vielen Geräten klein bleibt), sodass
/// identische Anfragen – etwa bei Tab-Wechseln – keine neue SQLite-Abfrage
/// und kein erneutes JSON-Dekodieren auslösen.
class _SingleCatalogRepository {
  CatalogDatabase _catalog;

  _SingleCatalogRepository(this._catalog);

  static const int _maxSignalEntries = 32;

  List<CatalogCategory>? _categoriesCache;
  CatalogStats? _statsCache;
  List<CatalogPowerCode>? _tvPowerCodesCache;
  final Map<String, List<CatalogBrand>> _brandsCache =
      <String, List<CatalogBrand>>{};
  final Map<String, List<CatalogDevice>> _devicesCache =
      <String, List<CatalogDevice>>{};
  final Map<int, CatalogDevice> _deviceByIdCache = <int, CatalogDevice>{};
  final Map<int, List<CatalogSignal>> _signalsCache =
      <int, List<CatalogSignal>>{};
  final Map<int, Map<String, CatalogSignal>> _finderButtonsCache =
      <int, Map<String, CatalogSignal>>{};
  // Aufgelöste Marken-Aliase (siehe [_brandAliasGroups]): Jede DB-Marken-ID
  // einer Gruppe zeigt auf die kanonische ID (kleinste ID der Gruppe) und
  // auf die vollständige Liste aller Alias-IDs. Wird lazy aus der DB
  // aufgebaut und in `clearCaches`/`dispose` mit zurückgesetzt.
  Map<int, List<int>>? _aliasBrandIdsByBrandIdCache;
  Map<int, int>? _canonicalBrandIdByBrandIdCache;
  Map<String, String>? _canonicalBrandNameByDbNameCache;

  /// Fügt einen Eintrag ein und wirft bei Bedarf den ältesten Eintrag heraus.
  void _putBounded<K, V>(Map<K, V> cache, K key, V value, int maxEntries) {
    cache.remove(key);
    cache[key] = value;
    while (cache.length > maxEntries) {
      cache.remove(cache.keys.first);
    }
  }

  V? _getBounded<K, V>(Map<K, V> cache, K key) {
    final value = cache.remove(key);
    if (value != null) cache[key] = value; // Zuletzt genutzt ans Ende.
    return value;
  }

  /// Deutsche Bezeichnungen aller Kategorie-Slugs der Katalogdatenbank.
  ///
  /// Die Map ist vollständig: Sie deckt alle 44 Kategorie-Slugs ab, die in
  /// `devices.category` der gebündelten DB vorkommen (Stand: 843 Marken,
  /// 2.043 Geräte). `labelForCategory` fällt daher für keinen DB-Slug auf
  /// den englischen Ersatztext (`slug.replaceAll('_', ' ')`) zurück; dieser
  /// Fallback greift nur noch für künftige, noch unbekannte Slugs.
  /// Fachbegriffe (`DVB-T`, `KVM`) bleiben unverändert.
  static const Map<String, String> categoryLabels = <String, String>{
    // Favoriten zuerst (Reihenfolge wie in [_categoryOrder]).
    'TVs': 'Fernseher',
    'SoundBars': 'Soundbars',
    'Speakers': 'Lautsprecher',
    'Projectors': 'Projektoren',
    'Blu-Ray': 'Blu-ray-Player',
    'Streaming_Devices': 'Streaming-Geräte',
    'Audio_and_Video_Receivers': 'AV-Receiver',
    'DVD_Players': 'DVD-Player',
    'Monitors': 'Monitore',
    'ACs': 'Klimaanlagen',
    'Fans': 'Ventilatoren',
    'LED_Lighting': 'Beleuchtung',
    'CD_Players': 'CD-Player',
    'TV_Tuner': 'TV-Receiver',
    'Universal_TV_Remotes': 'Universal-Fernbedienungen',
    'Cable_Boxes': 'Kabelreceiver',
    // Übrige DB-Kategorien.
    'Air_Purifiers': 'Luftreiniger',
    'Bidet': 'Bidets',
    'CCTV': 'Überwachungskameras',
    'Cameras': 'Kameras',
    'Car_Multimedia': 'Auto-Multimedia',
    'Clocks': 'Uhren',
    'Computers': 'Computer',
    'Consoles': 'Spielkonsolen',
    'Converters': 'Konverter',
    'DVB-T': 'DVB-T',
    'Digital_Signs': 'Digitale Anzeigetafeln',
    'Dust_Collectors': 'Staubabscheider',
    'Fireplaces': 'Kamine/Elektrokamine',
    'Head_Units': 'Autoradios',
    'Heaters': 'Heizgeräte',
    'Humidifiers': 'Luftbefeuchter',
    'KVM': 'KVM',
    'Laserdisc': 'Laserdisc-Player',
    'Miscellaneous': 'Sonstiges',
    'Multimedia': 'Multimedia-Geräte',
    'Picture_Frames': 'Digitale Bilderrahmen',
    'Toys': 'Spielzeug',
    'Touchscreen_Displays': 'Touchscreen-Displays',
    'VCR': 'Videorekorder',
    'Vacuum_Cleaners': 'Staubsauger',
    'Videoconferencing': 'Videokonferenzsysteme',
    'Whiteboards': 'Whiteboards',
    'Window_cleaners': 'Fensterputzgeräte',
  };

  /// Favoriten-Kategorien in Anzeige-Reihenfolge (nützlichste zuerst).
  ///
  /// Alle übrigen Kategorien folgen alphabetisch nach deutschem Label;
  /// `Miscellaneous` (`Sonstiges`) steht dabei immer zuletzt.
  static const List<String> _categoryOrder = <String>[
    'TVs',
    'SoundBars',
    'Speakers',
    'Projectors',
    'Blu-Ray',
    'Streaming_Devices',
    'Audio_and_Video_Receivers',
    'DVD_Players',
    'Monitors',
    'ACs',
    'Fans',
    'LED_Lighting',
    'CD_Players',
    'TV_Tuner',
    'Universal_TV_Remotes',
    'Cable_Boxes',
  ];

  /// Sortiert Kategorien wie in [getCategories] beschrieben (Favoriten
  /// in [_categoryOrder]-Reihenfolge voran, danach übrige Kategorien
  /// alphabetisch nach deutschem Label, `Miscellaneous` immer zuletzt).
  /// Wird auch von der Fassade für die zusammengeführte Liste genutzt.
  static void sortCategories(List<CatalogCategory> categories) {
    categories.sort((a, b) {
      final rankA = _categoryOrder.indexOf(a.slug);
      final rankB = _categoryOrder.indexOf(b.slug);
      if (rankA >= 0 && rankB >= 0) return rankA.compareTo(rankB);
      if (rankA >= 0) return -1;
      if (rankB >= 0) return 1;
      if (a.slug == 'Miscellaneous') return 1;
      if (b.slug == 'Miscellaneous') return -1;
      final byLabel = a.label.toLowerCase().compareTo(b.label.toLowerCase());
      if (byLabel != 0) return byLabel;
      return a.slug.compareTo(b.slug);
    });
  }

  /// Feste Marken-Zusammenlegungen: kanonischer Anzeigename → DB-Namen.
  ///
  /// `AmazonBasics` ist die Eigenmarke von Amazon und wird direkt unter
  /// `Amazon` mitgezählt; `COTech`/`Co Tech` und `Silver Crest`/
  /// `SilverCrest` sind jeweils dieselbe Marke in zwei Schreibweisen.
  /// Alle vier Unknown-Schreibweisen (`Brand Unknown`, `BrandUnknown`,
  /// `Unknown Brand`, `Unknown-brand`) bedeuten dasselbe – „Marke
  /// unbekannt“ – und werden deshalb zu einer Marke `Unbekannte Marke`
  /// zusammengefasst, statt vier fast gleichlautende Einträge zu zeigen.
  /// Die IDs werden zur Laufzeit aus der DB aufgelöst (kanonisch ist die
  /// kleinste `brand_id` der Gruppe), damit ein Neuaufbau des Katalogs
  /// die Zuordnung nicht bricht.
  static const Map<String, List<String>> _brandAliasGroups =
      <String, List<String>>{
        'Amazon': <String>['Amazon', 'AmazonBasics'],
        'Unbekannte Marke': <String>[
          'Brand Unknown',
          'BrandUnknown',
          'Unknown Brand',
          'Unknown-brand',
        ],
        'COTech': <String>['COTech', 'Co Tech'],
        'SilverCrest': <String>['Silver Crest', 'SilverCrest'],
      };

  /// Deutsche Bezeichnung einer Kategorie.
  static String labelForCategory(String slug) =>
      categoryLabels[slug] ?? slug.replaceAll('_', ' ');

  void dispose() {
    _categoriesCache = null;
    _statsCache = null;
    _tvPowerCodesCache = null;
    _brandsCache.clear();
    _devicesCache.clear();
    _deviceByIdCache.clear();
    _signalsCache.clear();
    _finderButtonsCache.clear();
    _aliasBrandIdsByBrandIdCache = null;
    _canonicalBrandIdByBrandIdCache = null;
    _canonicalBrandNameByDbNameCache = null;
    _catalog.dispose();
  }

  /// Cache leeren (z. B. nach einem Katalog-Neuaufbau in Tests).
  void clearCaches() {
    _categoriesCache = null;
    _statsCache = null;
    _tvPowerCodesCache = null;
    _brandsCache.clear();
    _devicesCache.clear();
    _deviceByIdCache.clear();
    _signalsCache.clear();
    _finderButtonsCache.clear();
    _aliasBrandIdsByBrandIdCache = null;
    _canonicalBrandIdByBrandIdCache = null;
    _canonicalBrandNameByDbNameCache = null;
  }

  /// Version der geöffneten Katalogdatenbank (Meta-Schlüssel
  /// `catalog_version`, geschrieben vom Build-Tool); `0`, wenn der
  /// Schlüssel fehlt oder sein Wert keine Zahl ist.
  int get catalogVersion {
    final rows = _catalog.db.select(
      "SELECT value FROM meta WHERE key = 'catalog_version'",
    );
    if (rows.isEmpty) return 0;
    return int.tryParse(rows.first['value'] as String? ?? '') ?? 0;
  }

  /// Schließt die aktuell geöffnete Datenbank, öffnet die Datei an [path]
  /// schreibgeschützt neu und leert alle Caches. Wird nach einem
  /// Katalog-Download verwendet, damit der Rest der App ohne Neustart die
  /// neue Datenbank sieht.
  Future<void> reopenFromFile(String path) async {
    _catalog.dispose();
    _catalog = CatalogDatabase.openFile(path);
    clearCaches();
  }

  // ---------------------------------------------------------------------
  // Kategorien, Marken, Geräte
  // ---------------------------------------------------------------------

  List<CatalogCategory> getCategories() {
    final cached = _categoriesCache;
    if (cached != null) return cached;
    final rows = _catalog.db.select(
      'SELECT category, COUNT(*) AS anzahl FROM devices GROUP BY category',
    );
    final categories = <CatalogCategory>[
      for (final row in rows)
        CatalogCategory(
          slug: row['category'] as String,
          label: labelForCategory(row['category'] as String),
          deviceCount: row['anzahl'] as int,
        ),
    ];
    sortCategories(categories);
    return _categoriesCache = List<CatalogCategory>.unmodifiable(categories);
  }

  /// Löst die festen Marken-Aliase ([_brandAliasGroups]) gegen die DB auf
  /// und cached das Ergebnis: kanonische ID (kleinste `brand_id` der
  /// Gruppe), alle Alias-IDs je Mitglieds-ID und kanonischer Anzeigename
  /// je DB-Name. Wird beim ersten Zugriff aufgebaut; `clearCaches` und
  /// `dispose` setzen die Caches zurück.
  void _ensureBrandAliases() {
    if (_aliasBrandIdsByBrandIdCache != null) return;
    final aliasIdsByBrandId = <int, List<int>>{};
    final canonicalByBrandId = <int, int>{};
    final canonicalNameByDbName = <String, String>{};
    for (final entry in _brandAliasGroups.entries) {
      final placeholders = entry.value.map((_) => '?').join(', ');
      final rows = _catalog.db.select(
        'SELECT id, name FROM brands WHERE name IN ($placeholders)',
        entry.value,
      );
      if (rows.isEmpty) continue;
      final ids = <int>[for (final row in rows) row['id'] as int]..sort();
      final frozenIds = List<int>.unmodifiable(ids);
      final canonicalId = ids.first;
      for (final row in rows) {
        final id = row['id'] as int;
        aliasIdsByBrandId[id] = frozenIds;
        canonicalByBrandId[id] = canonicalId;
        canonicalNameByDbName[row['name'] as String] = entry.key;
      }
    }
    _aliasBrandIdsByBrandIdCache = aliasIdsByBrandId;
    _canonicalBrandIdByBrandIdCache = canonicalByBrandId;
    _canonicalBrandNameByDbNameCache = canonicalNameByDbName;
  }

  /// Alle DB-Marken-IDs zu einer (kanonischen oder Alias-)Marke.
  ///
  /// Für Marken ohne Alias ist das nur die übergebene ID selbst.
  List<int> _resolveBrandIds(int brandId) {
    _ensureBrandAliases();
    return _aliasBrandIdsByBrandIdCache?[brandId] ?? <int>[brandId];
  }

  /// Liefert Marken, optional gefiltert nach Kategorie und Suchbegriff.
  ///
  /// Marken mit Alias-Zusammenlegung ([_brandAliasGroups]) werden als
  /// eine Marke mit kanonischem Namen, kanonischer ID (kleinste
  /// `brand_id` der Gruppe) und summierter Gerätezahl geliefert; die
  /// Gerätezahl zählt nur Geräte der gefilterten Kategorie. Die Suche
  /// trifft den kanonischen Namen ebenso wie jeden Alias-Namen (z. B.
  /// findet `AmazonBasics` die Marke `Amazon`, `Co Tech` die Marke
  /// `COTech`). Sortiert wird nach dem kanonischen `sort_name`
  /// (Kleinbuchstaben des Anzeigenamens bzw. der DB-`sort_name`).
  List<CatalogBrand> getBrands({String? category, String? search}) {
    final like = (search ?? '').trim().toLowerCase();
    final cacheKey = '$category\u0000$like';
    final cached = _brandsCache[cacheKey];
    if (cached != null) return cached;
    _ensureBrandAliases();
    // Suche wird nach dem Zusammenlegen in Dart angewendet, damit ein
    // Treffer auf irgendeinen Alias-Namen die zusammengeführte Marke
    // findet; die Kategorie filtert weiterhin in SQL (`?1 IS NULL`
    // liefert bei `category == null` alle Marken).
    final rows = _catalog.db.select(
      '''
      SELECT b.id AS id, b.name AS name, b.sort_name AS sort_name,
             COUNT(d.id) AS anzahl
      FROM brands b
      JOIN devices d ON d.brand_id = b.id
      WHERE (?1 IS NULL OR d.category = ?1)
      GROUP BY b.id, b.name, b.sort_name
      ''',
      <Object?>[category],
    );
    final merged = <int, CatalogBrand>{};
    final sortNameById = <int, String>{};
    final searchNamesById = <int, Set<String>>{};
    for (final row in rows) {
      final dbId = row['id'] as int;
      final dbName = row['name'] as String;
      final canonicalName = _canonicalBrandNameByDbNameCache?[dbName];
      final canonicalId = canonicalName == null
          ? dbId
          : (_canonicalBrandIdByBrandIdCache?[dbId] ?? dbId);
      final displayName = canonicalName ?? dbName;
      final count = row['anzahl'] as int;
      final existing = merged[canonicalId];
      merged[canonicalId] = CatalogBrand(
        id: canonicalId,
        name: displayName,
        deviceCount: (existing?.deviceCount ?? 0) + count,
      );
      sortNameById[canonicalId] = canonicalName != null
          ? canonicalName.toLowerCase()
          : (row['sort_name'] as String).toLowerCase();
      final searchNames =
          searchNamesById.putIfAbsent(canonicalId, () => <String>{})
            ..add(dbName.toLowerCase())
            ..add((row['sort_name'] as String).toLowerCase())
            ..add(displayName.toLowerCase());
      if (canonicalName != null) {
        for (final aliasName in _brandAliasGroups[canonicalName] ?? const []) {
          searchNames.add(aliasName.toLowerCase());
        }
      }
    }
    if (like.isNotEmpty) {
      merged.removeWhere(
        (id, _) => !(searchNamesById[id] ?? const <String>{}).any(
          (name) => name.contains(like),
        ),
      );
    }
    final brands = merged.values.toList()
      ..sort((a, b) {
        final bySortName = (sortNameById[a.id] ?? a.name.toLowerCase())
            .compareTo(sortNameById[b.id] ?? b.name.toLowerCase());
        if (bySortName != 0) return bySortName;
        return a.id.compareTo(b.id);
      });
    final result = List<CatalogBrand>.unmodifiable(brands);
    _brandsCache[cacheKey] = result;
    return result;
  }

  /// Geräte einer Marke, optional auf eine Kategorie eingeschränkt.
  ///
  /// Bei Marken mit Alias-Zusammenlegung liefert die kanonische ID (und
  /// ebenso jede einzelne Alias-ID) die Geräte aller Marken der Gruppe;
  /// die `brandId` der zurückgegebenen Geräte bleibt dabei die originale
  /// DB-`brand_id` des jeweiligen Geräts. `category == null` bedeutet
  /// alle Kategorien.
  List<CatalogDevice> getDevices({required int brandId, String? category}) {
    final brandIds = _resolveBrandIds(brandId);
    final cacheKey = '${brandIds.join(',')}\u0000$category';
    final cached = _devicesCache[cacheKey];
    if (cached != null) return cached;
    final placeholders = brandIds.map((_) => '?').join(', ');
    final categoryIndex = brandIds.length + 1;
    final rows = _catalog.db.select(
      '''
      SELECT id, brand_id, name, category
      FROM devices
      WHERE brand_id IN ($placeholders)
        AND (?$categoryIndex IS NULL OR category = ?$categoryIndex)
      ORDER BY name COLLATE NOCASE ASC, id ASC
      ''',
      <Object?>[...brandIds, category],
    );
    final result = List<CatalogDevice>.unmodifiable(<CatalogDevice>[
      for (final row in rows)
        CatalogDevice(
          id: row['id'] as int,
          brandId: row['brand_id'] as int,
          name: row['name'] as String,
          category: row['category'] as String,
        ),
    ]);
    _devicesCache[cacheKey] = result;
    for (final device in result) {
      _deviceByIdCache[device.id] = device;
    }
    return result;
  }

  /// Geräte einer Kategorie (alle Marken). [category] ist der
  /// Slug aus `getCategories()` / der `devices.category`-Spalte.
  /// Reihenfolge wie bei [getDevices] (Name, dann ID).
  List<CatalogDevice> getDevicesInCategory(String category) {
    final cacheKey = 'category:$category';
    final cached = _devicesCache[cacheKey];
    if (cached != null) return cached;
    final rows = _catalog.db.select(
      '''
      SELECT id, brand_id, name, category
      FROM devices
      WHERE category = ?1
      ORDER BY name COLLATE NOCASE ASC, id ASC
      ''',
      <Object?>[category],
    );
    final result = List<CatalogDevice>.unmodifiable(<CatalogDevice>[
      for (final row in rows)
        CatalogDevice(
          id: row['id'] as int,
          brandId: row['brand_id'] as int,
          name: row['name'] as String,
          category: row['category'] as String,
        ),
    ]);
    _devicesCache[cacheKey] = result;
    for (final device in result) {
      _deviceByIdCache[device.id] = device;
    }
    return result;
  }

  /// Kanonischer Anzeigename der Marke zu einer Geräte-Marken-ID
  /// (Alias-Zusammenlegung wie in [getBrands]); `null` bei
  /// unbekannter ID. Für Gerätezeilen im Kategorie-Modus.
  String? brandNameForId(int brandId) {
    _ensureBrandAliases();
    final rows = _catalog.db.select(
      'SELECT name FROM brands WHERE id = ?1',
      <Object?>[brandId],
    );
    if (rows.isEmpty) return null;
    final dbName = rows.first['name'] as String;
    return _canonicalBrandNameByDbNameCache?[dbName] ?? dbName;
  }

  /// Einzelnes Gerät per ID; funktioniert auch für Geräte von
  /// Alias-Marken, da die Abfrage direkt über die Geräte-ID läuft.
  CatalogDevice? getDevice(int id) {
    final cachedDevice = _deviceByIdCache[id];
    if (cachedDevice != null) return cachedDevice;
    final rows = _catalog.db.select(
      'SELECT id, brand_id, name, category FROM devices WHERE id = ?1',
      <Object?>[id],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final device = CatalogDevice(
      id: row['id'] as int,
      brandId: row['brand_id'] as int,
      name: row['name'] as String,
      category: row['category'] as String,
    );
    _deviceByIdCache[id] = device;
    return device;
  }

  // ---------------------------------------------------------------------
  // Signale
  // ---------------------------------------------------------------------

  static CatalogSignal _signalFromRow(Row row) => CatalogSignal(
    id: row['id'] as int,
    deviceId: row['device_id'] as int,
    name: row['name'] as String,
    canonical: row['canonical'] as String?,
    code: IrCode.fromJson(
      Map<String, dynamic>.from(jsonDecode(row['code_json'] as String) as Map),
    ),
  );

  List<CatalogSignal> getSignals(int deviceId) {
    final cached = _getBounded(_signalsCache, deviceId);
    if (cached != null) return cached;
    final rows = _catalog.db.select(
      '''
      SELECT id, device_id, name, canonical, code_json
      FROM signals
      WHERE device_id = ?1
      ORDER BY position ASC
      ''',
      <Object?>[deviceId],
    );
    final result = List<CatalogSignal>.unmodifiable(<CatalogSignal>[
      for (final row in rows) ?_trySignal(row),
    ]);
    _putBounded(_signalsCache, deviceId, result, _maxSignalEntries);
    return result;
  }

  CatalogSignal? _trySignal(Row row) {
    try {
      return _signalFromRow(row);
    } on FormatException {
      return null;
    }
  }

  /// Liefert die Pflicht-Testtasten für den Signal-Finder: pro kanonischer
  /// Funktion das erste passende Signal des Geräts.
  Map<String, CatalogSignal> getFinderButtons(int deviceId) {
    final cached = _getBounded(_finderButtonsCache, deviceId);
    if (cached != null) return cached;
    final result = <String, CatalogSignal>{};
    for (final signal in getSignals(deviceId)) {
      final canonical = signal.canonical;
      if (canonical == null) continue;
      if (!ButtonNaming.finderCanonicalKeys.contains(canonical)) continue;
      result.putIfAbsent(canonical, () => signal);
    }
    final frozen = Map<String, CatalogSignal>.unmodifiable(result);
    _putBounded(_finderButtonsCache, deviceId, frozen, _maxSignalEntries);
    return frozen;
  }

  /// Alle Power-Signale der TV-Marken aus allen Geräte-Kategorien.
  ///
  /// Zusammengeführt werden: Marken mit mindestens einem Gerät in der
  /// Kategorie `TVs` sowie die kuratierten tvkill-Marken. Für diese Marken
  /// kommen Power-Signale aus sämtlichen Kategorien in Frage (z. B. auch
  /// Soundbars oder Streaming-Geräte), nicht nur aus `TVs`. Neben
  /// `canonical = 'power'` werden auch Namensvarianten ohne kanonische
  /// Funktion erfasst (siehe [_isPowerSignalName]). Mehrere Einträge je
  /// Marke sind gewollt; die konkrete Deduplizierung gleicher Signale
  /// übernimmt der TV-Killer-Katalog.
  List<CatalogPowerCode> getTvPowerCodes() {
    final cached = _tvPowerCodesCache;
    if (cached != null) return cached;
    final curatedNames = <String>{
      for (final brand in tvKillBrands) brand.name.trim().toLowerCase(),
    };
    // Zunächst alle Marken ermitteln, die als TV-Marke gelten.
    final tvRows = _catalog.db.select('''
      SELECT DISTINCT b.id AS id, b.name AS name
      FROM brands b
      JOIN devices d ON d.brand_id = b.id
      WHERE d.category = 'TVs' OR lower(b.name) IN (${curatedNames.map((_) => '?').join(', ')})
    ''', curatedNames.toList());
    final tvBrandIds = <int>{for (final row in tvRows) row['id'] as int};
    if (tvBrandIds.isEmpty) {
      return _tvPowerCodesCache = const <CatalogPowerCode>[];
    }
    final placeholders = tvBrandIds.map((_) => '?').join(', ');
    final rows = _catalog.db.select('''
      SELECT b.name AS brand, d.name AS device, d.category AS category,
             s.name AS signal_name, s.canonical AS canonical,
             s.code_json AS code_json
      FROM devices d
      JOIN brands b ON b.id = d.brand_id
      JOIN signals s ON s.device_id = d.id
      WHERE d.brand_id IN ($placeholders)
        AND (s.canonical = 'power' OR s.canonical IS NULL)
      ORDER BY b.sort_name COLLATE NOCASE ASC,
               d.category COLLATE NOCASE ASC,
               d.name COLLATE NOCASE ASC,
               s.position ASC
    ''', tvBrandIds.toList());
    final result = <CatalogPowerCode>[];
    for (final row in rows) {
      final canonical = row['canonical'] as String?;
      final signalName = row['signal_name'] as String;
      // Kanonische Power-Signale immer übernehmen; Namensvarianten nur,
      // wenn keine kanonische Funktion gesetzt ist.
      if (canonical != 'power' && !_isPowerSignalName(signalName)) continue;
      try {
        final code = IrCode.fromJson(
          Map<String, dynamic>.from(
            jsonDecode(row['code_json'] as String) as Map,
          ),
        );
        result.add(
          CatalogPowerCode(
            brand: row['brand'] as String,
            deviceName: row['device'] as String,
            code: code,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return _tvPowerCodesCache = List<CatalogPowerCode>.unmodifiable(result);
  }

  /// Ob ein Signalname ohne kanonische Funktion ein Power-Signal ist.
  ///
  /// Erfasst werden Namen, in denen `power` oder `pwr` als eigenes Wort
  /// vorkommt (z. B. `power`, `tv_power`, `power_on`, `Power Off`), die
  /// zusammengeschriebenen Formen `poweron`/`poweroff` sowie die exakten
  /// Namen `on`, `off`, `pwr` und `standby` (auch mit Unterstrich getrennt,
  /// z. B. `on_off`). Dadurch werden Fehlgriffe wie `powerful`
  /// ausgeschlossen, weil dort `power` kein eigenes Wort ist.
  static bool _isPowerSignalName(String name) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    final words = normalized
        .split(RegExp(r'[^a-z0-9]+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.contains('power') || words.contains('pwr')) return true;
    const exact = <String>{'on', 'off', 'pwr', 'standby'};
    if (exact.contains(normalized)) return true;
    // Zusammengeschriebene Varianten wie `poweron`/`poweroff`/`onoff`.
    final compact = words.join();
    if (compact == 'poweron' || compact == 'poweroff' || compact == 'onoff') {
      return true;
    }
    return words.length > 1 && words.every((word) => exact.contains(word));
  }

  /// Kennzahlen aus der `meta`-Tabelle.
  CatalogStats getStats() {
    final cached = _statsCache;
    if (cached != null) return cached;
    final rows = _catalog.db.select('SELECT key, value FROM meta');
    final meta = <String, String>{
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
    int number(String key) => int.tryParse(meta[key] ?? '') ?? 0;
    return _statsCache = CatalogStats(
      sourceCommit: meta['source_commit'] ?? 'unbekannt',
      builtAt: meta['built_at'] ?? 'unbekannt',
      brandCount: number('brand_count'),
      deviceCount: number('device_count'),
      signalCount: number('signal_count'),
    );
  }
}
