/// Persistente Sortierart einer Kategorie (Startbildschirm oder Raum).
enum SortMode {
  /// Alphabetisch aufsteigend (A–Z).
  az('az', 'A–Z'),

  /// Alphabetisch absteigend (Z–A).
  za('za', 'Z–A'),

  /// Benutzerdefinierte Reihenfolge (per Drag & Drop).
  custom('custom', 'Benutzerdefiniert');

  /// In der Datenbank gespeicherte Kennung.
  final String id;

  /// Deutsche Bezeichnung für die Oberfläche.
  final String label;

  const SortMode(this.id, this.label);

  static SortMode fromId(String? id) {
    for (final mode in SortMode.values) {
      if (mode.id == id) return mode;
    }
    return SortMode.az;
  }
}
