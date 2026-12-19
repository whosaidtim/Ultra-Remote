import 'package:material_ui/material_ui.dart';

/// Ein auswählbares Symbol mit Schlüssel und deutscher Bezeichnung.
class IconOption {
  final String key;
  final IconData icon;
  final String label;

  const IconOption(this.key, this.icon, this.label);
}

/// Zuordnung von Symbolschlüsseln (in Datenbank und Import gespeichert) zu
/// Material-Symbolen sowie Auswahllisten für Dialoge.
class IconCatalog {
  static const Map<String, IconData> _icons = <String, IconData>{
    // Räume
    'sofa': Icons.weekend,
    'living_room': Icons.weekend,
    'bedroom': Icons.bed,
    'kitchen': Icons.kitchen,
    'bath': Icons.bathtub,
    'kids': Icons.child_care,
    'office': Icons.desk,
    'dining': Icons.dining,
    'garage': Icons.garage,
    'garden': Icons.yard,
    'basement': Icons.warehouse,
    'hallway': Icons.door_front_door,
    'balcony': Icons.balcony,
    'other': Icons.meeting_room,
    'room': Icons.meeting_room,

    // Geräte
    'tv': Icons.tv,
    'remote': Icons.settings_remote,
    'speaker': Icons.speaker,
    'receiver': Icons.surround_sound,
    'projector': Icons.videocam,
    'ac': Icons.ac_unit,
    'streaming': Icons.live_tv,
    'fan': Icons.wind_power,
    'light': Icons.lightbulb,

    // Tasten
    'power': Icons.power_settings_new,
    'vol_up': Icons.volume_up,
    'vol_dn': Icons.volume_down,
    'mute': Icons.volume_off,
    'ch_up': Icons.keyboard_double_arrow_up,
    'ch_dn': Icons.keyboard_double_arrow_down,
    'up': Icons.keyboard_arrow_up,
    'down': Icons.keyboard_arrow_down,
    'left': Icons.keyboard_arrow_left,
    'right': Icons.keyboard_arrow_right,
    'ok': Icons.check_circle_outline,
    'home': Icons.home,
    'back': Icons.arrow_back,
    'menu': Icons.menu,
    'exit': Icons.logout,
    'info': Icons.info_outline,
    'input': Icons.input,
    'settings': Icons.settings,
    'play': Icons.play_arrow,
    'pause': Icons.pause,
    'stop': Icons.stop,
    'rewind': Icons.fast_rewind,
    'forward': Icons.fast_forward,
    'record': Icons.fiber_manual_record,
    'guide': Icons.event_note,
    'text': Icons.text_fields,
    'subtitle': Icons.closed_caption,
    'key': Icons.touch_app,

    // Makros
    'movie': Icons.movie,
    'night': Icons.nightlight,
    'music': Icons.music_note,
    'game': Icons.sports_esports,
    'coffee': Icons.coffee,
    'bedtime': Icons.bedtime,
    'celebration': Icons.celebration,
    'bolt': Icons.bolt,
    'star': Icons.star,
    'favorite': Icons.favorite,
    'energy': Icons.eco,
  };

  static const List<IconOption> roomIcons = <IconOption>[
    IconOption('sofa', Icons.weekend, 'Wohnzimmer'),
    IconOption('bedroom', Icons.bed, 'Schlafzimmer'),
    IconOption('kitchen', Icons.kitchen, 'Küche'),
    IconOption('dining', Icons.dining, 'Esszimmer'),
    IconOption('bath', Icons.bathtub, 'Badezimmer'),
    IconOption('kids', Icons.child_care, 'Kinderzimmer'),
    IconOption('office', Icons.desk, 'Büro'),
    IconOption('basement', Icons.warehouse, 'Keller'),
    IconOption('garage', Icons.garage, 'Garage'),
    IconOption('balcony', Icons.balcony, 'Balkon'),
    IconOption('garden', Icons.yard, 'Garten'),
    IconOption('hallway', Icons.door_front_door, 'Flur'),
    IconOption('other', Icons.meeting_room, 'Sonstiges'),
  ];

  static const List<IconOption> deviceIcons = <IconOption>[
    IconOption('tv', Icons.tv, 'Fernseher'),
    IconOption('speaker', Icons.speaker, 'Lautsprecher'),
    IconOption('receiver', Icons.surround_sound, 'Receiver'),
    IconOption('projector', Icons.videocam, 'Projektor'),
    IconOption('ac', Icons.ac_unit, 'Klimagerät'),
    IconOption('streaming', Icons.live_tv, 'Streaming'),
    IconOption('fan', Icons.wind_power, 'Ventilator'),
    IconOption('light', Icons.lightbulb, 'Licht'),
    IconOption('remote', Icons.settings_remote, 'Fernbedienung'),
  ];

  static const List<IconOption> keyIcons = <IconOption>[
    IconOption('power', Icons.power_settings_new, 'Ein/Aus'),
    IconOption('vol_up', Icons.volume_up, 'Lauter'),
    IconOption('vol_dn', Icons.volume_down, 'Leiser'),
    IconOption('mute', Icons.volume_off, 'Stumm'),
    IconOption('ch_up', Icons.keyboard_double_arrow_up, 'Sender +'),
    IconOption('ch_dn', Icons.keyboard_double_arrow_down, 'Sender −'),
    IconOption('up', Icons.keyboard_arrow_up, 'Hoch'),
    IconOption('down', Icons.keyboard_arrow_down, 'Runter'),
    IconOption('left', Icons.keyboard_arrow_left, 'Links'),
    IconOption('right', Icons.keyboard_arrow_right, 'Rechts'),
    IconOption('ok', Icons.check_circle_outline, 'OK'),
    IconOption('home', Icons.home, 'Start'),
    IconOption('back', Icons.arrow_back, 'Zurück'),
    IconOption('menu', Icons.menu, 'Menü'),
    IconOption('exit', Icons.logout, 'Beenden'),
    IconOption('info', Icons.info_outline, 'Info'),
    IconOption('input', Icons.input, 'Quelle'),
    IconOption('settings', Icons.settings, 'Einstellungen'),
    IconOption('play', Icons.play_arrow, 'Wiedergabe'),
    IconOption('pause', Icons.pause, 'Pause'),
    IconOption('stop', Icons.stop, 'Stopp'),
    IconOption('rewind', Icons.fast_rewind, 'Zurückspulen'),
    IconOption('forward', Icons.fast_forward, 'Vorspulen'),
    IconOption('record', Icons.fiber_manual_record, 'Aufnahme'),
    IconOption('guide', Icons.event_note, 'Programmführer'),
    IconOption('text', Icons.text_fields, 'Teletext'),
    IconOption('subtitle', Icons.closed_caption, 'Untertitel'),
    IconOption('key', Icons.touch_app, 'Taste'),
  ];

  static const List<IconOption> macroIcons = <IconOption>[
    IconOption('movie', Icons.movie, 'Filmabend'),
    IconOption('night', Icons.nightlight, 'Gute Nacht'),
    IconOption('music', Icons.music_note, 'Musik'),
    IconOption('game', Icons.sports_esports, 'Spielen'),
    IconOption('coffee', Icons.coffee, 'Morgen'),
    IconOption('bedtime', Icons.bedtime, 'Schlafen'),
    IconOption('celebration', Icons.celebration, 'Party'),
    IconOption('bolt', Icons.bolt, 'Schnellstart'),
    IconOption('star', Icons.star, 'Favorit'),
    IconOption('energy', Icons.eco, 'Energie sparen'),
  ];

  /// Liefert das Symbol zu einem Schlüssel oder [fallback].
  static IconData? iconFor(String? key, {IconData? fallback}) {
    if (key == null) return fallback;
    return _icons[key] ?? fallback;
  }

  /// Symbol für eine Gerätekategorie (Fallback: Fernbedienung).
  static IconData deviceIcon(String? key) =>
      iconFor(key, fallback: Icons.settings_remote)!;

  /// Symbol für einen Raum (Fallback: Raum-Symbol).
  static IconData roomIcon(String? key) =>
      iconFor(key, fallback: Icons.meeting_room)!;

  /// Symbol für ein Makro (Fallback: Filmklappe).
  static IconData macroIcon(String? key) =>
      iconFor(key, fallback: Icons.movie)!;

  /// Symbol für eine Taste; `null`, wenn bewusst kein Symbol gewählt wurde.
  static IconData? keyIcon(String? key) => iconFor(key);
}
