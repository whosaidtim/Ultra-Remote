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

  const TvKillerCode({
    required this.brandId,
    required this.brandName,
    required this.label,
    required this.source,
    required this.code,
  });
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

/// Kombiniert die kuratierten tvkill-Muster mit den Power-Codes des
/// Gerätekatalogs.
class TvKillerCatalog {
  /// Marken in Sende-Reihenfolge: zuerst die kuratierten tvkill-Marken,
  /// danach alle weiteren Katalog-Marken alphabetisch.
  final List<TvKillerBrand> brands;

  const TvKillerCatalog(this.brands);

  /// Alle Codes in Sende-Reihenfolge (Universal-Modus).
  List<TvKillerCode> get universalCodes => <TvKillerCode>[
        for (final brand in brands) ...brand.codes,
      ];

  int get codeCount => universalCodes.length;

  /// Baut den Katalog aus den Power-Codes der Gerätedatenbank.
  ///
  /// [curatedBrands] kann für Tests überschrieben werden.
  factory TvKillerCatalog.build({
    required List<CatalogPowerCode> catalogPowerCodes,
    List<TvKillBrandData> curatedBrands = tvKillBrands,
  }) {
    final catalogByBrand = <String, CatalogPowerCode>{};
    for (final entry in catalogPowerCodes) {
      // Erster Eintrag je Marke (bereits nach Marke/Gerät sortiert).
      catalogByBrand.putIfAbsent(entry.brand.trim().toLowerCase(), () => entry);
    }

    final result = <TvKillerBrand>[];
    final usedCatalogBrands = <String>{};

    for (final curated in curatedBrands) {
      final brandId = curated.id.toLowerCase();
      final codes = <TvKillerCode>[];
      for (var i = 0; i < curated.powerPatterns.length; i++) {
        final pattern = curated.powerPatterns[i];
        codes.add(
          TvKillerCode(
            brandId: brandId,
            brandName: curated.name,
            label: curated.powerPatterns.length == 1
                ? 'Power-Muster'
                : 'Power-Muster ${i + 1}',
            source: TvKillerCodeSource.tvkill,
            code: IrCode.raw(
              frequencyHz: pattern.frequencyHz,
              pattern: pattern.pattern,
            ),
          ),
        );
      }
      final catalogEntry = catalogByBrand[brandId];
      if (catalogEntry != null) {
        usedCatalogBrands.add(brandId);
        codes.add(
          TvKillerCode(
            brandId: brandId,
            brandName: curated.name,
            label: 'Power (Datenbank: ${catalogEntry.deviceName})',
            source: TvKillerCodeSource.catalog,
            code: catalogEntry.code,
          ),
        );
      }
      result.add(
        TvKillerBrand(
          id: brandId,
          name: curated.name,
          curated: true,
          codes: codes,
        ),
      );
    }

    final remaining = catalogPowerCodes
        .where((entry) => !usedCatalogBrands.contains(entry.brand.trim().toLowerCase()))
        .toList()
      ..sort((a, b) => a.brand.toLowerCase().compareTo(b.brand.toLowerCase()));
    for (final entry in remaining) {
      final brandId = entry.brand.trim().toLowerCase();
      result.add(
        TvKillerBrand(
          id: brandId,
          name: entry.brand.trim(),
          curated: false,
          codes: <TvKillerCode>[
            TvKillerCode(
              brandId: brandId,
              brandName: entry.brand.trim(),
              label: 'Power (Datenbank: ${entry.deviceName})',
              source: TvKillerCodeSource.catalog,
              code: entry.code,
            ),
          ],
        ),
      );
    }

    return TvKillerCatalog(result);
  }
}
