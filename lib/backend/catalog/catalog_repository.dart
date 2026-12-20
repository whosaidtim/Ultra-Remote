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
  final CatalogDatabase _catalog;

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

  /// Reihenfolge und deutsche Bezeichnungen der bekannten Kategorien.
  static const Map<String, String> categoryLabels = <String, String>{
    'TVs': 'Fernseher',
    'SoundBars': 'Soundbars',
    'Audio_and_Video_Receivers': 'AV-Receiver',
    'Projectors': 'Projektoren',
    'ACs': 'Klimaanlagen',
    'Streaming_Devices': 'Streaming-Geräte',
    'LED_Lighting': 'Beleuchtung',
    'Fans': 'Ventilatoren',
    'Speakers': 'Lautsprecher',
    'Blu-Ray': 'Blu-ray-Player',
    'DVD_Players': 'DVD-Player',
    'TV_Tuner': 'TV-Receiver',
    'Universal_TV_Remotes': 'Universal-Fernbedienungen',
    'Air_Purifiers': 'Luftreiniger',
    'Heaters': 'Heizgeräte',
    'Humidifiers': 'Luftbefeuchter',
    'Monitors': 'Monitore',
    'Cameras': 'Kameras',
    'Consoles': 'Spielkonsolen',
    'Vacuum_Cleaners': 'Staubsauger',
  };

  static const List<String> _categoryOrder = <String>[
    'TVs',
    'SoundBars',
    'Audio_and_Video_Receivers',
    'Projectors',
    'ACs',
    'Streaming_Devices',
    'LED_Lighting',
    'Fans',
    'Speakers',
    'TV_Tuner',
    'Universal_TV_Remotes',
  ];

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
    int rank(String slug) {
      final index = _categoryOrder.indexOf(slug);
      if (index >= 0) return index;
      return _categoryOrder.length;
    }

    categories.sort((a, b) {
      final byRank = rank(a.slug).compareTo(rank(b.slug));
      if (byRank != 0) return byRank;
      if (a.slug == 'Miscellaneous') return 1;
      if (b.slug == 'Miscellaneous') return -1;
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return _categoriesCache = List<CatalogCategory>.unmodifiable(categories);
  }

  /// Liefert Marken, optional gefiltert nach Kategorie und Suchbegriff.
  List<CatalogBrand> getBrands({String? category, String? search}) {
    final like = (search ?? '').trim().toLowerCase();
    final cacheKey = '$category\u0000$like';
    final cached = _brandsCache[cacheKey];
    if (cached != null) return cached;
    final rows = _catalog.db.select(
      '''
      SELECT b.id AS id, b.name AS name, COUNT(d.id) AS anzahl
      FROM brands b
      JOIN devices d ON d.brand_id = b.id
      WHERE (?1 IS NULL OR d.category = ?1)
        AND (?2 = '' OR b.sort_name LIKE ?3)
      GROUP BY b.id, b.name, b.sort_name
      ORDER BY b.sort_name COLLATE NOCASE ASC
      ''',
      <Object?>[category, like, '%$like%'],
    );
    final result = List<CatalogBrand>.unmodifiable(<CatalogBrand>[
      for (final row in rows)
        CatalogBrand(
          id: row['id'] as int,
          name: row['name'] as String,
          deviceCount: row['anzahl'] as int,
        ),
    ]);
    _brandsCache[cacheKey] = result;
    return result;
  }

  /// Geräte einer Marke, optional auf eine Kategorie eingeschränkt.
  List<CatalogDevice> getDevices({required int brandId, String? category}) {
    final cacheKey = '$brandId\u0000$category';
    final cached = _devicesCache[cacheKey];
    if (cached != null) return cached;
    final rows = _catalog.db.select(
      '''
      SELECT id, brand_id, name, category
      FROM devices
      WHERE brand_id = ?1 AND (?2 IS NULL OR category = ?2)
      ORDER BY name COLLATE NOCASE ASC, id ASC
      ''',
      <Object?>[brandId, category],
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
