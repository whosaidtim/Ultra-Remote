/// Ein fertig kodiertes Infrarotsignal, das direkt an den IR-Blaster
/// übergeben werden kann.
class IrSignal {
  /// Trägerfrequenz in Hertz (z. B. 38000).
  final int frequencyHz;

  /// Wechselnde Puls- (gerader Index) und Pausendauern (ungerader Index)
  /// in Mikrosekunden. Das Muster beginnt immer mit einem Puls.
  final List<int> pattern;

  const IrSignal({required this.frequencyHz, required this.pattern});

  /// Gesamtdauer des Signals in Mikrosekunden.
  int get totalDurationUs => pattern.fold(0, (sum, value) => sum + value);

  /// Anzahl der Pulse/Pausen-Einträge.
  int get length => pattern.length;

  /// CSV-Darstellung des Musters (z. B. für Anzeige oder Export).
  String get patternCsv => pattern.join(' ');

  @override
  String toString() => 'IrSignal(${frequencyHz}Hz, ${pattern.length} Einträge)';
}
