/// Ordnet Tastennamen (z. B. aus Flipper-Dateien oder der Gerätedatenbank)
/// deutsche Bezeichnungen, Symbolschlüssel und kanonische Funktionsnamen zu.
class ButtonNaming {
  /// Deutsche Bezeichnung für die Oberfläche.
  final String label;

  /// Symbolschlüssel (siehe `icon_catalog.dart`) oder `null`.
  final String? iconKey;

  /// Kanonische Funktion (z. B. `power`, `vol_up`, `ok`) oder `null`.
  final String? canonical;

  const ButtonNaming({required this.label, this.iconKey, this.canonical});

  /// Beschreibt eine der Pflicht-Testtasten des Signal-Finders.
  static const List<String> finderCanonicalKeys = <String>[
    'power',
    'vol_up',
    'vol_dn',
    'ch_up',
    'ch_dn',
    'up',
    'down',
    'left',
    'right',
    'ok',
    'mute',
  ];

  static const Map<String, List<String>> _aliases = <String, List<String>>{
    'power': <String>['power', 'pow', 'pwr', 'power_off', 'power_on', 'ein_aus', 'einaus'],
    'vol_up': <String>['vol_up', 'volume_up', 'volup', 'vol_plus', 'vol+', 'vup', 'lauter'],
    'vol_dn': <String>['vol_dn', 'vol_down', 'voldown', 'vol_minus', 'vol-', 'vdown', 'leiser', 'vol_down'],
    'mute': <String>['mute', 'stumm', 'mute_toggle'],
    'ch_up': <String>['ch_next', 'ch_up', 'chup', 'channel_up', 'ch_plus', 'ch+', 'next_ch', 'program_up', 'prog_up'],
    'ch_dn': <String>['ch_prev', 'ch_down', 'chdn', 'channel_down', 'ch_minus', 'ch-', 'prev_ch', 'program_down', 'prog_down'],
    'up': <String>['up', 'cursor_up', 'arrow_up', 'hoch'],
    'down': <String>['down', 'cursor_down', 'arrow_down', 'runter'],
    'left': <String>['left', 'cursor_left', 'arrow_left', 'links'],
    'right': <String>['right', 'cursor_right', 'arrow_right', 'rechts'],
    'ok': <String>['ok', 'enter', 'select', 'confirm', 'okay'],
    'home': <String>['home', 'smart_hub', 'start', 'main'],
    'back': <String>['back', 'return', 'zurück', 'previous'],
    'menu': <String>['menu', 'menue', 'settings_menu'],
    'exit': <String>['exit', 'beenden'],
    'info': <String>['info', 'display', 'osd'],
    'source': <String>['source', 'input', 'quelle', 'tv_input', 'av'],
    'settings': <String>['settings', 'setup', 'einstellungen', 'tools'],
    'play': <String>['play', 'wiedergabe'],
    'pause': <String>['pause'],
    'stop': <String>['stop', 'stopp'],
    'rewind': <String>['rewind', 'rew', 'fast_rewind', 'backward', 'skip_back'],
    'forward': <String>['forward', 'ff', 'fast_forward', 'skip_forward'],
    'record': <String>['record', 'rec', 'aufnahme'],
    'guide': <String>['guide', 'epg', 'tv_guide'],
    'text': <String>['text', 'teletext', 'ttx'],
    'subtitle': <String>['subtitle', 'subtitles', 'cc'],
    'red': <String>['red', 'f1'],
    'green': <String>['green', 'f2'],
    'yellow': <String>['yellow', 'f3'],
    'blue': <String>['blue', 'f4'],
    'color_temp_up': <String>['k+', 'k_plus', 'kelvin+', 'kelvin_up', 'ct_up', 'farbtemperatur+', 'farbtemperatur_erhoehen'],
    'color_temp_down': <String>['k-', 'k_minus', 'kelvin-', 'kelvin_down', 'ct_down', 'farbtemperatur-'],
    'warmer': <String>['warmer', 'warm_up', 'wärmer', 'waermer', 'warm'],
    'cooler': <String>['cooler', 'cold_up', 'kälter', 'kaelter', 'kalt'],
    'timer': <String>['timer', 'sleep_timer', 'sleeptimer', 'timer_on', 'timer_off'],
    'clock': <String>['clock', 'uhr', 'uhrzeit', 'time', 'zeit'],
    'brightness_up': <String>['brightness_up', 'bright_up', 'heller', 'helligkeit+', 'brightness+'],
    'brightness_down': <String>['brightness_down', 'bright_down', 'dunkler', 'helligkeit-', 'brightness-'],
    'sun_plus': <String>['sun+', 'sonne+', 'sun_plus', 'sonne_plus'],
    'sun_minus': <String>['sun-', 'sonne-', 'sun_minus', 'sonne_minus'],
    'night_light': <String>['night_light', 'nachtlicht', 'schlaflicht', 'nightlight'],
    'flashlight': <String>['flashlight', 'taschenlampe', 'torch'],
  };

  static const Map<String, ButtonNaming> _canonicalNaming = <String, ButtonNaming>{
    'power': ButtonNaming(label: 'Ein/Aus', iconKey: 'power', canonical: 'power'),
    'vol_up': ButtonNaming(label: 'Lauter', iconKey: 'vol_up', canonical: 'vol_up'),
    'vol_dn': ButtonNaming(label: 'Leiser', iconKey: 'vol_dn', canonical: 'vol_dn'),
    'mute': ButtonNaming(label: 'Stumm', iconKey: 'mute', canonical: 'mute'),
    'ch_up': ButtonNaming(label: 'Sender +', iconKey: 'ch_up', canonical: 'ch_up'),
    'ch_dn': ButtonNaming(label: 'Sender −', iconKey: 'ch_dn', canonical: 'ch_dn'),
    'up': ButtonNaming(label: 'Hoch', iconKey: 'up', canonical: 'up'),
    'down': ButtonNaming(label: 'Runter', iconKey: 'down', canonical: 'down'),
    'left': ButtonNaming(label: 'Links', iconKey: 'left', canonical: 'left'),
    'right': ButtonNaming(label: 'Rechts', iconKey: 'right', canonical: 'right'),
    'ok': ButtonNaming(label: 'OK', iconKey: 'ok', canonical: 'ok'),
    'home': ButtonNaming(label: 'Start', iconKey: 'home', canonical: 'home'),
    'back': ButtonNaming(label: 'Zurück', iconKey: 'back', canonical: 'back'),
    'menu': ButtonNaming(label: 'Menü', iconKey: 'menu', canonical: 'menu'),
    'exit': ButtonNaming(label: 'Beenden', iconKey: 'exit', canonical: 'exit'),
    'info': ButtonNaming(label: 'Info', iconKey: 'info', canonical: 'info'),
    'source': ButtonNaming(label: 'Quelle', iconKey: 'input', canonical: 'source'),
    'settings': ButtonNaming(label: 'Einstellungen', iconKey: 'settings', canonical: 'settings'),
    'play': ButtonNaming(label: 'Wiedergabe', iconKey: 'play', canonical: 'play'),
    'pause': ButtonNaming(label: 'Pause', iconKey: 'pause', canonical: 'pause'),
    'stop': ButtonNaming(label: 'Stopp', iconKey: 'stop', canonical: 'stop'),
    'rewind': ButtonNaming(label: 'Zurückspulen', iconKey: 'rewind', canonical: 'rewind'),
    'forward': ButtonNaming(label: 'Vorspulen', iconKey: 'forward', canonical: 'forward'),
    'record': ButtonNaming(label: 'Aufnahme', iconKey: 'record', canonical: 'record'),
    'guide': ButtonNaming(label: 'Programmführer', iconKey: 'guide', canonical: 'guide'),
    'text': ButtonNaming(label: 'Teletext', iconKey: 'text', canonical: 'text'),
    'subtitle': ButtonNaming(label: 'Untertitel', iconKey: 'subtitle', canonical: 'subtitle'),
    'red': ButtonNaming(label: 'Rot', canonical: 'red'),
    'green': ButtonNaming(label: 'Grün', canonical: 'green'),
    'yellow': ButtonNaming(label: 'Gelb', canonical: 'yellow'),
    'blue': ButtonNaming(label: 'Blau', canonical: 'blue'),
    'color_temp_up': ButtonNaming(label: 'Farbtemperatur wärmer (K+)', iconKey: 'kelvin_plus', canonical: 'color_temp_up'),
    'color_temp_down': ButtonNaming(label: 'Farbtemperatur kälter (K−)', iconKey: 'kelvin_minus', canonical: 'color_temp_down'),
    'warmer': ButtonNaming(label: 'Wärmer', iconKey: 'warmer', canonical: 'warmer'),
    'cooler': ButtonNaming(label: 'Kälter', iconKey: 'cooler', canonical: 'cooler'),
    'timer': ButtonNaming(label: 'Timer', iconKey: 'timer', canonical: 'timer'),
    'clock': ButtonNaming(label: 'Uhr', iconKey: 'clock', canonical: 'clock'),
    'brightness_up': ButtonNaming(label: 'Heller', iconKey: 'brightness_up', canonical: 'brightness_up'),
    'brightness_down': ButtonNaming(label: 'Dunkler', iconKey: 'brightness_down', canonical: 'brightness_down'),
    'sun_plus': ButtonNaming(label: 'Sonne +', iconKey: 'sun_plus', canonical: 'sun_plus'),
    'sun_minus': ButtonNaming(label: 'Sonne −', iconKey: 'sun_minus', canonical: 'sun_minus'),
    'night_light': ButtonNaming(label: 'Schlaflicht', iconKey: 'sleep_light', canonical: 'night_light'),
    'flashlight': ButtonNaming(label: 'Taschenlampe', iconKey: 'flashlight', canonical: 'flashlight'),
  };

  static final Map<String, String> _aliasToCanonical = () {
    final map = <String, String>{};
    _aliases.forEach((canonical, aliases) {
      for (final alias in aliases) {
        map.putIfAbsent(alias, () => canonical);
      }
    });
    return map;
  }();

  /// Liefert die Zuordnung für einen Roh-Tastennamen (z. B. `Vol_up`).
  static ButtonNaming describe(String rawName) {
    final normalized = rawName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[\s\-/]+'), '_');
    final canonical = _aliasToCanonical[normalized];
    if (canonical != null) {
      final naming = _canonicalNaming[canonical];
      if (naming != null) return naming;
    }
    if (RegExp(r'^[0-9]$').hasMatch(normalized)) {
      return ButtonNaming(label: normalized, canonical: 'digit_$normalized');
    }
    return ButtonNaming(label: _prettify(rawName), canonical: null);
  }

  /// Kanonischer Schlüssel für einen Funktionsnamen (z. B. `vol_up`).
  static String? canonicalFor(String rawName) => describe(rawName).canonical;

  static String _prettify(String raw) {
    final text = raw.trim().replaceAll(RegExp(r'[_\s]+'), ' ');
    if (text.isEmpty) return 'Taste';
    return text[0].toUpperCase() + text.substring(1);
  }
}
