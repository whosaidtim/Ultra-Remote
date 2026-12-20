import 'ir_key.dart';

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

  final DateTime createdAt;
  final DateTime updatedAt;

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
    DateTime? updatedAt,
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
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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
