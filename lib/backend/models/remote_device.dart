import 'ir_key.dart';
import 'popup_code.dart';

/// Gerätekategorie einer Fernbedienung (beeinflusst Symbol und Filter).
enum DeviceCategory {
  tv('tv', 'Fernseher', 'tv'),
  soundbar('soundbar', 'Soundbar', 'speaker'),
  receiver('receiver', 'AV-Receiver', 'receiver'),
  projector('projector', 'Projektor', 'projector'),
  airConditioner('air_conditioner', 'Klimaanlage', 'ac'),
  streaming('streaming', 'Streaming-Box', 'streaming'),
  fan('fan', 'Ventilator', 'fan'),
  light('light', 'Beleuchtung', 'light'),
  other('other', 'Sonstiges', 'remote');

  /// In der Datenbank gespeicherte Kennung.
  final String id;

  /// Deutsche Bezeichnung.
  final String label;

  /// Standard-Symbolschlüssel (siehe `icon_catalog.dart`).
  final String iconKey;

  const DeviceCategory(this.id, this.label, this.iconKey);

  static DeviceCategory fromId(String? id) {
    for (final category in DeviceCategory.values) {
      if (category.id == id) return category;
    }
    return DeviceCategory.other;
  }
}

/// Eine Fernbedienung. Gehört optional zu einem Raum ([roomId] = null
/// bedeutet: direkt auf dem Startbildschirm) und kann oben angeheftet werden.
class RemoteDevice {
  final String id;
  final String name;
  final String? roomId;
  final DeviceCategory category;
  final String? brand;
  final String? model;
  final String iconKey;
  final bool isFavorite;

  /// Anzahl der Spalten im Tastenraster des WYSIWYG-Editors (2–6).
  final int gridColumns;

  /// Abstand zwischen den Tasten (Kacheln) in dp (0–24, Standard 10).
  /// Gilt im Editor und in der Remote-Ansicht gleichmäßig zwischen den
  /// Kacheln und als Außenrand.
  final double keySpacing;

  /// Standard-Kachel-Abstand in dp, wenn keiner gesetzt ist.
  static const double defaultKeySpacing = 10;

  /// Kleinster zulässiger Kachel-Abstand in dp.
  static const double minKeySpacing = 0;

  /// Größter zulässiger Kachel-Abstand in dp.
  static const double maxKeySpacing = 24;

  /// Klemmt einen Kachel-Abstand auf 0–24 dp; nicht endliche Werte
  /// (NaN/Unendlich) fallen auf den Standard (10 dp) zurück. Die
  /// Normalisierung erfolgt an den Lese-/Schreibgrenzen (Repository,
  /// Codec), da der Konstruktor `const` bleibt.
  static double normalizeKeySpacing(double value) {
    if (!value.isFinite) return defaultKeySpacing;
    return value.clamp(minKeySpacing, maxKeySpacing);
  }

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Zeitpunkt des Papierkorb-Löschens (Soft-Delete); `null` = aktiv.
  /// Gelöschte Fernbedienungen erscheinen in den normalen Lese-Queries
  /// des Repository nicht mehr, sind aber wiederherstellbar.
  final DateTime? deletedAt;

  /// Popup-Tasten dieser Fernbedienung (frei belegbarer
  /// Ziffernblock/Allgemein-Popup, geöffnet über den
  /// schwebenden Button in der Remote-Ansicht). Leer = kein
  /// Popup; die Einträge sind keine Raster-Tasten.
  final List<PopupEntry> popupEntries;

  /// Sentinel für [RemoteDevice.copyWith]: „Parameter nicht übergeben“
  /// von „explizit `null` übergeben“ unterscheiden zu können.
  static const Object _deletedAtUnchanged = Object();

  const RemoteDevice({
    required this.id,
    required this.name,
    required this.category,
    required this.iconKey,
    required this.isFavorite,
    required this.createdAt,
    required this.updatedAt,
    this.roomId,
    this.brand,
    this.model,
    this.gridColumns = 4,
    this.keySpacing = defaultKeySpacing,
    this.deletedAt,
    this.popupEntries = const <PopupEntry>[],
  });

  RemoteDevice copyWith({
    String? name,
    String? roomId,
    bool clearRoom = false,
    DeviceCategory? category,
    String? brand,
    String? model,
    bool clearBrand = false,
    bool clearModel = false,
    String? iconKey,
    bool? isFavorite,
    int? gridColumns,
    double? keySpacing,
    List<PopupEntry>? popupEntries,
    DateTime? updatedAt,
    // `deletedAt` explizit auf `null` setzen ist möglich: Aufruf mit
    // `clearDeletedAt: true` (Muster wie `clearRoom`) ODER mit
    // `deletedAt: null` (Sentinel unterscheidet „nicht übergeben“).
    Object? deletedAt = _deletedAtUnchanged,
    bool clearDeletedAt = false,
  }) {
    return RemoteDevice(
      id: id,
      name: name ?? this.name,
      roomId: clearRoom ? null : (roomId ?? this.roomId),
      category: category ?? this.category,
      brand: clearBrand ? null : (brand ?? this.brand),
      model: clearModel ? null : (model ?? this.model),
      iconKey: iconKey ?? this.iconKey,
      isFavorite: isFavorite ?? this.isFavorite,
      gridColumns: gridColumns ?? this.gridColumns,
      keySpacing: keySpacing ?? this.keySpacing,
      popupEntries: popupEntries ?? this.popupEntries,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt
          ? null
          : identical(deletedAt, _deletedAtUnchanged)
              ? this.deletedAt
              : deletedAt as DateTime?,
    );
  }
}

/// Fernbedienung samt ihrer Tasten (für Detailansicht, Editor und Export).
class RemoteWithKeys {
  final RemoteDevice device;
  final List<IrKey> keys;

  const RemoteWithKeys({required this.device, required this.keys});

  RemoteWithKeys copyWith({RemoteDevice? device, List<IrKey>? keys}) {
    return RemoteWithKeys(
      device: device ?? this.device,
      keys: keys ?? this.keys,
    );
  }
}
