import 'macro.dart';
import 'remote_device.dart';
import 'room.dart';

/// Umfang eines `.ultraremote`-Pakets.
enum UltraRemoteScope {
  /// Vollständige Sicherung (Räume, Fernbedienungen, Makros).
  full('full'),

  /// Gezielte Auswahl einzelner Fernbedienungen (plus benötigte Räume).
  selection('selection');

  final String id;

  const UltraRemoteScope(this.id);

  static UltraRemoteScope fromId(String? id) =>
      id == 'full' ? UltraRemoteScope.full : UltraRemoteScope.selection;
}

/// Inhalt einer `.ultraremote`-Datei.
class UltraRemotePackage {
  final UltraRemoteScope scope;
  final DateTime exportedAt;
  final List<Room> rooms;
  final List<RemoteWithKeys> remotes;
  final List<MacroWithSteps> macros;

  /// Ob die Rasterlayouts (Position, Größe, Farbe, Button-Form) mit
  /// exportiert werden.
  ///
  /// `false` erzeugt eine layoutfreie, abwärtskompatible Sicherung:
  /// Der Codec schreibt dann keine Layoutfelder; die Tasten bleiben in
  /// ihrer Listenreihenfolge mit ihrer `position` erhalten.
  final bool includeLayout;

  const UltraRemotePackage({
    required this.scope,
    required this.exportedAt,
    this.rooms = const <Room>[],
    this.remotes = const <RemoteWithKeys>[],
    this.macros = const <MacroWithSteps>[],
    this.includeLayout = true,
  });
}
