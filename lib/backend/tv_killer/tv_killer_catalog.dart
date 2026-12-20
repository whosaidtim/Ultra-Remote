import 'dart:convert';

import '../ir/ir_encoder_registry.dart';
import '../models/catalog_models.dart';
import '../models/ir_code.dart';
import 'tv_kill_data.dart';

/// Herkunft eines TV-Killer-Codes.
enum TvKillerCodeSource {
  /// Kuratiertes Power-Muster aus 42sk/tvkill.
  tvkill('tvkill', 'TV-Kill'),

  /// Power-Signal aus der gebündelten Gerätedatenbank.
  catalog('katalog', 'Datenbank');

  final String id;
  final String label;

  const TvKillerCodeSource(this.id, this.label);
}

/// Ein einzelnes Power-Signal im TV-Killer.
class TvKillerCode {
  final String brandId;
  final String brandName;
  final String label;
  final TvKillerCodeSource source;
  final IrCode code;

  /// Geräte-Modellname aus der Gerätedatenbank (z. B. `Samsung AR13TYHZC
  /// WKN`) oder `null` bei den kuratierten tvkill-Mustern, die keinem
  /// konkreten Modell zugeordnet sind.
  final String? deviceName;

  const TvKillerCode({
    required this.brandId,
    required this.brandName,
    required this.label,
    required this.source,
    required this.code,
    this.deviceName,
  });

  /// Statuszeile für die Lauf-Anzeige, z. B. `Samsung AR13TYHZC WKN ·
  /// Quelle: Datenbank`. Ohne Modellname nur `Quelle: TV-Kill`.
  ///
  /// Die Formatierung liegt bewusst hier im Backend, damit die Anzeige
  /// keine eigenen Präfixe („Power“, „Datenbank: …“) mehr zusammenbaut.
  String get statusLine {
    final device = deviceName?.trim();
    final sourceText = 'Quelle: ${source.label}';
    if (device == null || device.isEmpty) return sourceText;
    return '$device · $sourceText';
  }
}

/// Alle Power-Codes einer Marke.
class TvKillerBrand {
  final String id;
  final String name;

  /// `true`, wenn die Marke kuratierte Muster aus tvkill enthält.
  final bool curated;
  final List<TvKillerCode> codes;

  const TvKillerBrand({
    required this.id,
    required this.name,
    required this.curated,
    required this.codes,
  });
}

/// Mischt die Codes mehrerer Marken im Round-Robin-Verfahren (reine
/// Hilfsfunktion): zuerst der 1. Code jeder Marke, dann der 2. Code jeder
/// Marke usw.
///
/// Dadurch wird nicht lange dieselbe Marke hintereinander gesendet, sondern
/// möglichst schnell möglichst viele verschiedene Geräte/Fernbedienungen
/// erreicht. Die Reihenfolge der Codes innerhalb einer Marke bleibt
/// unverändert (die kuratierten Muster stehen je Marke weiterhin zuerst);
/// die Marken-Reihenfolge ist die Eingabereihenfolge. Marken mit weniger
/// Codes fallen in den späteren Runden einfach aus.
List<TvKillerCode> interleaveTvKillerBrands(Iterable<TvKillerBrand> brands) {
  final brandList = brands.toList(growable: false);
  var maxCodes = 0;
  for (final brand in brandList) {
    if (brand.codes.length > maxCodes) maxCodes = brand.codes.length;
  }
  final result = <TvKillerCode>[];
  for (var index = 0; index < maxCodes; index++) {
    for (final brand in brandList) {
      if (index < brand.codes.length) result.add(brand.codes[index]);
    }
  }
  return result;
}

/// Kombiniert die kuratierten tvkill-Muster mit den Power-Codes des
/// Gerätekatalogs.
class TvKillerCatalog {
  /// Marken in Sende-Reihenfolge: zuerst die kuratierten tvkill-Marken,
  /// danach alle weiteren Katalog-Marken alphabetisch.
  final List<TvKillerBrand> brands;

  const TvKillerCatalog(this.brands);

  /// Alle Codes in Sende-Reihenfolge (Universal-Modus): die Marken werden
  /// per Round-Robin gemischt (siehe [interleaveTvKillerBrands]), statt alle
  /// Codes einer Marke am Stück zu senden.
  List<TvKillerCode> get universalCodes => interleaveTvKillerBrands(brands);

  int get codeCount => universalCodes.length;

  /// Baut den Katalog aus den Power-Codes der Gerätedatenbank.
  ///
  /// [curatedBrands] kann für Tests überschrieben werden.
  factory TvKillerCatalog.build({
    required List<CatalogPowerCode> catalogPowerCodes,
    List<TvKillBrandData> curatedBrands = tvKillBrands,
  }) {
    // Alle Katalog-Codes je Marke gruppieren (Reihenfolge bleibt erhalten).
    final catalogByBrand = <String, List<CatalogPowerCode>>{};
    for (final entry in catalogPowerCodes) {
      final key = entry.brand.trim().toLowerCase();
      (catalogByBrand[key] ??= <CatalogPowerCode>[]).add(entry);
    }

    final result = <TvKillerBrand>[];
    final usedCatalogBrands = <String>{};

    for (final curated in curatedBrands) {
      final brandId = curated.id.toLowerCase();
      final codes = <TvKillerCode>[];
      // Deduplizierung je Marke: kuratierte Muster zuerst, danach alle
      // Katalog-Codes dieser Marke, die nicht dasselbe Signal ergeben.
      final seen = <String>{};
      for (var i = 0; i < curated.powerPatterns.length; i++) {
        final pattern = curated.powerPatterns[i];
        final code = IrCode.raw(
          frequencyHz: pattern.frequencyHz,
          pattern: pattern.pattern,
        );
        if (!seen.add(_signalKey(code))) continue;
        codes.add(
          TvKillerCode(
            brandId: brandId,
            brandName: curated.name,
            label: curated.powerPatterns.length == 1
                ? 'Power-Muster'
                : 'Power-Muster ${i + 1}',
            source: TvKillerCodeSource.tvkill,
            code: code,
            // Kuratierte Muster haben kein konkretes Modell.
            deviceName: null,
          ),
        );
      }
      final catalogEntries = catalogByBrand[brandId];
      if (catalogEntries != null) {
        usedCatalogBrands.add(brandId);
        for (final entry in catalogEntries) {
          if (!seen.add(_signalKey(entry.code))) continue;
          codes.add(
            TvKillerCode(
              brandId: brandId,
              brandName: curated.name,
              // Entscheidung: `label` ist bei Katalog-Codes der reine
              // Modellname (kein „Power (Datenbank: …)“ mehr); der
              // Modellname steht zusätzlich in `deviceName`, aus dem
              // die Anzeige ihre Statuszeile (`statusLine`) bildet.
              label: entry.deviceName,
              source: TvKillerCodeSource.catalog,
              code: entry.code,
              deviceName: entry.deviceName,
            ),
          );
        }
      }
      result.add(
        TvKillerBrand(
          id: brandId,
          name: curated.name,
          curated: true,
          codes: List<TvKillerCode>.unmodifiable(codes),
        ),
      );
    }

    // Übrige Katalog-Marken alphabetisch, alle Codes je Marke dedupliziert.
    final remainingKeys = catalogByBrand.keys
        .where((key) => !usedCatalogBrands.contains(key))
        .toList()
      ..sort();
    for (final brandId in remainingKeys) {
      final entries = catalogByBrand[brandId]!;
      final brandName = entries.first.brand.trim();
      final seen = <String>{};
      final codes = <TvKillerCode>[
        for (final entry in entries)
          if (seen.add(_signalKey(entry.code)))
            TvKillerCode(
              brandId: brandId,
              brandName: brandName,
              // Wie oben: label und deviceName sind der reine Modellname.
              label: entry.deviceName,
              source: TvKillerCodeSource.catalog,
              code: entry.code,
              deviceName: entry.deviceName,
            ),
      ];
      if (codes.isEmpty) continue;
      result.add(
        TvKillerBrand(
          id: brandId,
          name: brandName,
          curated: false,
          codes: List<TvKillerCode>.unmodifiable(codes),
        ),
      );
    }

    return TvKillerCatalog(List<TvKillerBrand>.unmodifiable(result));
  }

  /// Deduplizierungs-Schlüssel für ein Signal: das tatsächlich gesendete
  /// Signal (Frequenz + kompiliertes Muster, ohne Toggle-Wechsel), damit
  /// kuratierte Raw-Muster und Katalog-Codes mit gleichem Signal nur einmal
  /// gezählt werden. Schlägt die Kompilierung fehl, dient das normalisierte
  /// JSON des Codes als Schlüssel.
  static String _signalKey(IrCode code) {
    try {
      final signal = IrEncoderRegistry.instance.compile(code, preview: true);
      return 'signal:${signal.frequencyHz}:${signal.pattern.join(',')}';
    } catch (_) {
      return 'json:${_normalizeJson(code.toJson())}';
    }
  }

  /// Normalisiert einen JSON-Wert zu einem stabilen String (Schlüssel von
  /// Objekten sortiert), damit gleiche Codes trotz anderer Schreibreihenfolge
  /// denselben Schlüssel erhalten.
  static String _normalizeJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((key) => '$key').toList()..sort();
      final parts = <String>[
        for (final key in keys) '${jsonEncode(key)}:${_normalizeJson(value[key])}',
      ];
      return '{${parts.join(',')}}';
    }
    if (value is List) {
      return '[${value.map(_normalizeJson).join(',')}]';
    }
    return jsonEncode(value);
  }
}
