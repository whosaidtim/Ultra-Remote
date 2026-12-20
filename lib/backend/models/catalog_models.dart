import 'ir_code.dart';

/// Gerätekategorie im Katalog (z. B. `TVs`).
class CatalogCategory {
  final String slug;
  final String label;
  final int deviceCount;

  const CatalogCategory({
    required this.slug,
    required this.label,
    required this.deviceCount,
  });
}

/// Marke (Hersteller) im Katalog.
class CatalogBrand {
  final int id;
  final String name;
  final int deviceCount;

  /// Kennung der Quelldatenbank, aus der diese Marke stammt
  /// (z. B. `flipper` für die gebündelte Datenbank); leer bei
  /// Einzelquellen-Ergebnissen ohne Fassaden-Zuordnung.
  final String sourceId;

  /// Anzeige-Label der Quelldatenbank (z. B. `Flipper-IRDB`).
  final String sourceLabel;

  const CatalogBrand({
    required this.id,
    required this.name,
    required this.deviceCount,
    this.sourceId = '',
    this.sourceLabel = '',
  });
}

/// Ein Gerät (eine Fernbedienung) im Katalog.
class CatalogDevice {
  final int id;
  final int brandId;
  final String name;
  final String category;

  /// Kennung der Quelldatenbank, aus der dieses Gerät stammt
  /// (z. B. `flipper` für die gebündelte Datenbank); leer bei
  /// Einzelquellen-Ergebnissen ohne Fassaden-Zuordnung.
  final String sourceId;

  /// Anzeige-Label der Quelldatenbank (z. B. `Flipper-IRDB`).
  final String sourceLabel;

  const CatalogDevice({
    required this.id,
    required this.brandId,
    required this.name,
    required this.category,
    this.sourceId = '',
    this.sourceLabel = '',
  });
}

/// Ein einzelnes Signal eines Katalog-Geräts.
class CatalogSignal {
  final int id;
  final int deviceId;
  final String name;

  /// Kanonische Funktion (z. B. `power`, `vol_up`) oder `null`.
  final String? canonical;
  final IrCode code;

  const CatalogSignal({
    required this.id,
    required this.deviceId,
    required this.name,
    required this.canonical,
    required this.code,
  });
}

/// Power-Signal einer TV-Marke (für den TV-Killer-Modus).
class CatalogPowerCode {
  final String brand;
  final String deviceName;
  final IrCode code;

  const CatalogPowerCode({
    required this.brand,
    required this.deviceName,
    required this.code,
  });
}

/// Kennzahlen des Katalogs (aus der `meta`-Tabelle).
class CatalogStats {
  final String sourceCommit;
  final String builtAt;
  final int brandCount;
  final int deviceCount;
  final int signalCount;

  const CatalogStats({
    required this.sourceCommit,
    required this.builtAt,
    required this.brandCount,
    required this.deviceCount,
    required this.signalCount,
  });
}
