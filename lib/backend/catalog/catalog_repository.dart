import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;

import '../models/catalog_models.dart';
import '../models/ir_code.dart';
import '../tv_killer/tv_kill_data.dart';
import '../util/button_naming.dart';
import 'catalog_database.dart';

/// Lesender Zugriff auf die gebündelte Gerätedatenbank.
///
/// Die Datenbank ist schreibgeschützt und ändert sich zur Laufzeit nicht.
/// Deshalb werden alle Ergebnisse gecacht (Signale/Finder-Tasten begrenzt
/// als LRU, damit der Speicher bei vielen Geräten klein bleibt), sodass
/// identische Anfragen – etwa bei Tab-Wechseln – keine neue SQLite-Abfrage
/// und kein erneutes JSON-Dekodieren auslösen.
class CatalogRepository {
  CatalogDatabase _catalog;

  CatalogRepository(this._catalog);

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
    // Favoriten in [_categoryOrder]-Reihenfolge voran, danach übrige
    // Kategorien alphabetisch nach deutschem Label, `Miscellaneous`
    // („Sonstiges“) immer zuletzt.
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
          Map<String, dynamic>.from(
            jsonDecode(row['code_json'] as String) as Map,
          ),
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
    final tvBrandIds = <int>{
      for (final row in tvRows) row['id'] as int,
    };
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
    return _tvPowerCodesCache =
        List<CatalogPowerCode>.unmodifiable(result);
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
