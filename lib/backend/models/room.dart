/// Raum bzw. Ordner auf dem Startbildschirm (z. B. Wohnzimmer, Küche).
class Room {
  final String id;
  final String name;

  /// Kennung für das Symbol in der Oberfläche (siehe `icon_catalog.dart`).
  final String iconKey;

  /// Optionale Akzentfarbe (ARGB), z. B. für die Raumkarte.
  final int? colorValue;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Room({
    required this.id,
    required this.name,
    required this.iconKey,
    required this.createdAt,
    required this.updatedAt,
    this.colorValue,
  });

  Room copyWith({
    String? name,
    String? iconKey,
    int? colorValue,
    bool clearColor = false,
    DateTime? updatedAt,
  }) {
    return Room(
      id: id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorValue: clearColor ? null : (colorValue ?? this.colorValue),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
