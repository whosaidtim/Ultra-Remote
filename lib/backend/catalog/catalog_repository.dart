import 'dart:convert';

import 'package:sqlite3/common.dart' show Row;

import '../models/catalog_models.dart';
import '../models/ir_code.dart';
import '../util/button_naming.dart';
import 'catalog_database.dart';

/// Lesender Zugriff auf die gebündelte Gerätedatenbank.
class CatalogRepository {
  final CatalogDatabase _catalog;

  CatalogRepository(this._catalog);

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

  void dispose() => _catalog.dispose();

  // ---------------------------------------------------------------------
  // Kategorien, Marken, Geräte
  // ---------------------------------------------------------------------

  List<CatalogCategory> getCategories() {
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
    return categories;
  }

  /// Liefert Marken, optional gefiltert nach Kategorie und Suchbegriff.
  List<CatalogBrand> getBrands({String? category, String? search}) {
    final like = (search ?? '').trim().toLowerCase();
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
    return <CatalogBrand>[
      for (final row in rows)
        CatalogBrand(
          id: row['id'] as int,
          name: row['name'] as String,
          deviceCount: row['anzahl'] as int,
        ),
    ];
  }

  /// Geräte einer Marke, optional auf eine Kategorie eingeschränkt.
  List<CatalogDevice> getDevices({required int brandId, String? category}) {
    final rows = _catalog.db.select(
      '''
      SELECT id, brand_id, name, category
      FROM devices
      WHERE brand_id = ?1 AND (?2 IS NULL OR category = ?2)
      ORDER BY name COLLATE NOCASE ASC, id ASC
      ''',
      <Object?>[brandId, category],
    );
    return <CatalogDevice>[
      for (final row in rows)
        CatalogDevice(
          id: row['id'] as int,
          brandId: row['brand_id'] as int,
          name: row['name'] as String,
          category: row['category'] as String,
        ),
    ];
  }

  CatalogDevice? getDevice(int id) {
    final rows = _catalog.db.select(
      'SELECT id, brand_id, name, category FROM devices WHERE id = ?1',
      <Object?>[id],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return CatalogDevice(
      id: row['id'] as int,
      brandId: row['brand_id'] as int,
      name: row['name'] as String,
      category: row['category'] as String,
    );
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
    final rows = _catalog.db.select(
      '''
      SELECT id, device_id, name, canonical, code_json
      FROM signals
      WHERE device_id = ?1
      ORDER BY position ASC
      ''',
      <Object?>[deviceId],
    );
    return <CatalogSignal>[
      for (final row in rows) ?_trySignal(row),
    ];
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
    final result = <String, CatalogSignal>{};
    for (final signal in getSignals(deviceId)) {
      final canonical = signal.canonical;
      if (canonical == null) continue;
      if (!ButtonNaming.finderCanonicalKeys.contains(canonical)) continue;
      result.putIfAbsent(canonical, () => signal);
    }
    return result;
  }

  /// Ein Power-Signal je TV-Marke (aus der Kategorie Fernseher).
  List<CatalogPowerCode> getTvPowerCodes() {
    final rows = _catalog.db.select('''
      SELECT b.name AS brand, d.name AS device, s.code_json AS code_json, s.id AS signal_id
      FROM devices d
      JOIN brands b ON b.id = d.brand_id
      JOIN signals s ON s.device_id = d.id
      WHERE d.category = 'TVs' AND s.canonical = 'power'
      ORDER BY b.sort_name COLLATE NOCASE ASC, d.name COLLATE NOCASE ASC, s.position ASC
    ''');
    final seenBrands = <String>{};
    final result = <CatalogPowerCode>[];
    for (final row in rows) {
      final brand = row['brand'] as String;
      if (!seenBrands.add(brand.toLowerCase())) continue;
      try {
        final code = IrCode.fromJson(
          Map<String, dynamic>.from(
            jsonDecode(row['code_json'] as String) as Map,
          ),
        );
        result.add(
          CatalogPowerCode(
            brand: brand,
            deviceName: row['device'] as String,
            code: code,
          ),
        );
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  /// Kennzahlen aus der `meta`-Tabelle.
  CatalogStats getStats() {
    final rows = _catalog.db.select('SELECT key, value FROM meta');
    final meta = <String, String>{
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
    int number(String key) => int.tryParse(meta[key] ?? '') ?? 0;
    return CatalogStats(
      sourceCommit: meta['source_commit'] ?? 'unbekannt',
      builtAt: meta['built_at'] ?? 'unbekannt',
      brandCount: number('brand_count'),
      deviceCount: number('device_count'),
      signalCount: number('signal_count'),
    );
  }
}
