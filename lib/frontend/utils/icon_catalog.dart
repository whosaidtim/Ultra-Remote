import 'package:material_ui/material_ui.dart';

import 'all_material_icons.dart';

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
    'wc': Icons.wc,
    'attic': Icons.roofing,
    'workshop': Icons.handyman,
    'terrace': Icons.deck,
    'sauna': Icons.hot_tub,
    'fitness_room': Icons.fitness_center,
    'playroom': Icons.toys,
    'guest_room': Icons.single_bed,
    'wardrobe': Icons.checkroom,
    'laundry_room': Icons.local_laundry_service,
    'study': Icons.business_center,
    'stairwell': Icons.stairs,
    'party_room': Icons.nightlife,
    'bar': Icons.local_bar,
    'library': Icons.local_library,
    'studio': Icons.palette,
    'music_room': Icons.library_music,
    'tech_room': Icons.electrical_services,
    'storage_room': Icons.inventory_2,
    'entrance': Icons.door_sliding,
    'pool': Icons.pool,
    'holiday_home': Icons.cottage,
    'hut': Icons.cabin,
    'apartment': Icons.apartment,
    'house': Icons.house,
    'fireplace_room': Icons.fireplace,
    'pantry': Icons.inventory,
    'hobby_room': Icons.brush,
    'baby_room': Icons.baby_changing_station,
    'bike_room': Icons.directions_bike,
    'wine_cellar': Icons.wine_bar,
    'courtyard': Icons.park,
    'parents_bedroom': Icons.king_bed,
    'winter_garden': Icons.sunny,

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
    'soundbar': Icons.speaker_group,
    'cd_player': Icons.album,
    'dvd_player': Icons.disc_full,
    'headphones': Icons.headphones,
    'radio': Icons.radio,
    'camera': Icons.photo_camera,
    'console': Icons.videogame_asset,
    'monitor': Icons.monitor,
    'computer': Icons.computer,
    'printer': Icons.print,
    'smart_hub': Icons.hub,
    'thermostat': Icons.thermostat,
    'heater': Icons.heat_pump,
    'air_purifier': Icons.air,
    'humidifier': Icons.water_drop,
    'vacuum': Icons.cleaning_services,
    'washing_machine': Icons.wash,
    'dryer': Icons.dry,
    'stove': Icons.countertops,
    'microwave': Icons.microwave,
    'doorbell': Icons.doorbell,
    'smart_lock': Icons.fingerprint,
    'blinds': Icons.blinds_closed,
    'headset': Icons.headset,
    'microphone': Icons.mic,
    'smartphone': Icons.smartphone,
    'tablet': Icons.tablet,
    'smartwatch': Icons.watch,
    'charger': Icons.battery_charging_full,
    'antenna': Icons.cell_tower,
    'satellite_receiver': Icons.satellite_alt,
    'router': Icons.router,
    'coffee_machine': Icons.coffee_maker,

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
    'num_1': Icons.looks_one,
    'num_2': Icons.looks_two,
    'num_3': Icons.looks_3,
    'num_4': Icons.looks_4,
    'num_5': Icons.looks_5,
    'num_6': Icons.looks_6,
    'num_7': Icons.filter_7,
    'num_8': Icons.filter_8,
    'num_9': Icons.filter_9,
    'numpad': Icons.numbers,
    'voice_control': Icons.mic_none,
    'mic_off': Icons.mic_off,
    'audiotrack': Icons.audiotrack,
    'language': Icons.language,
    'zoom_in': Icons.zoom_in,
    'zoom_out': Icons.zoom_out,
    'page_up': Icons.expand_less,
    'page_down': Icons.expand_more,
    'skip_next': Icons.skip_next,
    'skip_prev': Icons.skip_previous,
    'next': Icons.arrow_forward,
    'search': Icons.search,
    'adjust': Icons.tune,
    'epg': Icons.list,
    'article': Icons.article,
    'bookmark': Icons.bookmark,
    'timer': Icons.timer,
    'clock': Icons.access_time,
    'brightness_up': Icons.brightness_high,
    'brightness_down': Icons.brightness_low,
    'contrast': Icons.contrast,
    'dark_mode': Icons.dark_mode,
    'light_mode': Icons.light_mode,
    'fullscreen': Icons.fullscreen,
    'screenshot': Icons.screenshot,
    'red': Icons.circle,
    'green': Icons.circle,
    'yellow': Icons.circle,
    'blue': Icons.circle,
    'help': Icons.help,
    'bluetooth': Icons.bluetooth,
    'wifi': Icons.wifi,
    'battery': Icons.battery_full,
    'lock_closed': Icons.lock_outline,
    'lock_open': Icons.lock_open,
    'repeat': Icons.repeat,
    'more': Icons.more_horiz,
    'subtitle_off': Icons.closed_caption_off,
    'play_pause': Icons.play_circle_outline,
    'quiet': Icons.volume_mute,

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
    'heart': Icons.favorite_border,
    'reading': Icons.menu_book,
    'work': Icons.work,
    'relax': Icons.spa,
    'travel': Icons.flight,
    'car': Icons.directions_car,
    'meditation': Icons.self_improvement,
    'alarm_clock': Icons.alarm,
    'rocket': Icons.rocket_launch,
    'podcast': Icons.podcasts,
    'photo': Icons.image,
    'cooking': Icons.restaurant,
    'shower': Icons.shower,
    'sport': Icons.sports,
    'weather': Icons.cloud,
    'focus': Icons.gps_fixed,
    'shopping': Icons.shopping_cart,
    'learn': Icons.school,
    'pets': Icons.pets,
    'health': Icons.healing,
    'sunrise': Icons.wb_sunny,
    'laptop': Icons.laptop,
    'friends': Icons.people,
    'ambience': Icons.auto_awesome,
    'call': Icons.call,
    'welcome_home': Icons.home_work,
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
    IconOption('wc', Icons.wc, 'WC'),
    IconOption('attic', Icons.roofing, 'Dachboden'),
    IconOption('workshop', Icons.handyman, 'Werkstatt'),
    IconOption('terrace', Icons.deck, 'Terrasse'),
    IconOption('sauna', Icons.hot_tub, 'Sauna'),
    IconOption('fitness_room', Icons.fitness_center, 'Fitnessraum'),
    IconOption('playroom', Icons.toys, 'Spielzimmer'),
    IconOption('guest_room', Icons.single_bed, 'Gästezimmer'),
    IconOption('wardrobe', Icons.checkroom, 'Ankleide'),
    IconOption('laundry_room', Icons.local_laundry_service, 'Waschküche'),
    IconOption('study', Icons.business_center, 'Arbeitszimmer'),
    IconOption('stairwell', Icons.stairs, 'Treppenhaus'),
    IconOption('party_room', Icons.nightlife, 'Partyraum'),
    IconOption('bar', Icons.local_bar, 'Bar'),
    IconOption('library', Icons.local_library, 'Bibliothek'),
    IconOption('studio', Icons.palette, 'Atelier'),
    IconOption('music_room', Icons.library_music, 'Musikzimmer'),
    IconOption('tech_room', Icons.electrical_services, 'Technikraum'),
    IconOption('storage_room', Icons.inventory_2, 'Abstellraum'),
    IconOption('entrance', Icons.door_sliding, 'Eingang'),
    IconOption('pool', Icons.pool, 'Poolhaus'),
    IconOption('holiday_home', Icons.cottage, 'Ferienhaus'),
    IconOption('hut', Icons.cabin, 'Hütte'),
    IconOption('apartment', Icons.apartment, 'Wohnung'),
    IconOption('house', Icons.house, 'Haus'),
    IconOption('fireplace_room', Icons.fireplace, 'Kaminzimmer'),
    IconOption('pantry', Icons.inventory, 'Vorratskammer'),
    IconOption('hobby_room', Icons.brush, 'Hobbyraum'),
    IconOption('baby_room', Icons.baby_changing_station, 'Babyzimmer'),
    IconOption('bike_room', Icons.directions_bike, 'Fahrradraum'),
    IconOption('wine_cellar', Icons.wine_bar, 'Weinkeller'),
    IconOption('courtyard', Icons.park, 'Innenhof'),
    IconOption('parents_bedroom', Icons.king_bed, 'Elternschlafzimmer'),
    IconOption('winter_garden', Icons.sunny, 'Wintergarten'),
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
    IconOption('soundbar', Icons.speaker_group, 'Soundbar'),
    IconOption('cd_player', Icons.album, 'CD-Player'),
    IconOption('dvd_player', Icons.disc_full, 'Blu-ray-/DVD-Player'),
    IconOption('headphones', Icons.headphones, 'Kopfhörer'),
    IconOption('radio', Icons.radio, 'Radio'),
    IconOption('camera', Icons.photo_camera, 'Kamera'),
    IconOption('console', Icons.videogame_asset, 'Spielkonsole'),
    IconOption('monitor', Icons.monitor, 'Monitor'),
    IconOption('computer', Icons.computer, 'Computer'),
    IconOption('printer', Icons.print, 'Drucker'),
    IconOption('smart_hub', Icons.hub, 'Smart-Home-Hub'),
    IconOption('thermostat', Icons.thermostat, 'Thermostat'),
    IconOption('heater', Icons.heat_pump, 'Heizung'),
    IconOption('air_purifier', Icons.air, 'Luftreiniger'),
    IconOption('humidifier', Icons.water_drop, 'Luftbefeuchter'),
    IconOption('vacuum', Icons.cleaning_services, 'Staubsauger'),
    IconOption('washing_machine', Icons.wash, 'Waschmaschine'),
    IconOption('dryer', Icons.dry, 'Trockner'),
    IconOption('stove', Icons.countertops, 'Herd'),
    IconOption('microwave', Icons.microwave, 'Mikrowelle'),
    IconOption('doorbell', Icons.doorbell, 'Türklingel'),
    IconOption('smart_lock', Icons.fingerprint, 'Türschloss'),
    IconOption('blinds', Icons.blinds_closed, 'Jalousie'),
    IconOption('headset', Icons.headset, 'Headset'),
    IconOption('microphone', Icons.mic, 'Mikrofon'),
    IconOption('smartphone', Icons.smartphone, 'Handy'),
    IconOption('tablet', Icons.tablet, 'Tablet'),
    IconOption('smartwatch', Icons.watch, 'Smartwatch'),
    IconOption('charger', Icons.battery_charging_full, 'Ladegerät'),
    IconOption('antenna', Icons.cell_tower, 'Antenne'),
    IconOption('satellite_receiver', Icons.satellite_alt, 'Sat-Empfänger'),
    IconOption('router', Icons.router, 'Router'),
    IconOption('coffee_machine', Icons.coffee_maker, 'Kaffeemaschine'),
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
    // Ziffern: Tasten funktionieren auch ohne Symbol nur mit der Beschriftung.
    IconOption('num_1', Icons.looks_one, 'Ziffer 1'),
    IconOption('num_2', Icons.looks_two, 'Ziffer 2'),
    IconOption('num_3', Icons.looks_3, 'Ziffer 3'),
    IconOption('num_4', Icons.looks_4, 'Ziffer 4'),
    IconOption('num_5', Icons.looks_5, 'Ziffer 5'),
    IconOption('num_6', Icons.looks_6, 'Ziffer 6'),
    IconOption('num_7', Icons.filter_7, 'Ziffer 7'),
    IconOption('num_8', Icons.filter_8, 'Ziffer 8'),
    IconOption('num_9', Icons.filter_9, 'Ziffer 9'),
    IconOption('numpad', Icons.numbers, 'Ziffernblock'),
    IconOption('voice_control', Icons.mic_none, 'Sprachsteuerung'),
    IconOption('mic_off', Icons.mic_off, 'Mikrofon aus'),
    IconOption('audiotrack', Icons.audiotrack, 'Audiospur'),
    IconOption('language', Icons.language, 'Sprache'),
    IconOption('zoom_in', Icons.zoom_in, 'Vergrößern'),
    IconOption('zoom_out', Icons.zoom_out, 'Verkleinern'),
    IconOption('page_up', Icons.expand_less, 'Seite hoch'),
    IconOption('page_down', Icons.expand_more, 'Seite runter'),
    IconOption('skip_next', Icons.skip_next, 'Nächster Titel'),
    IconOption('skip_prev', Icons.skip_previous, 'Vorheriger Titel'),
    IconOption('next', Icons.arrow_forward, 'Weiter'),
    IconOption('search', Icons.search, 'Suchen'),
    IconOption('adjust', Icons.tune, 'Anpassen'),
    IconOption('epg', Icons.list, 'Senderliste'),
    IconOption('article', Icons.article, 'Textanzeige'),
    IconOption('favorite', Icons.favorite, 'Favorit'),
    IconOption('bookmark', Icons.bookmark, 'Merkliste'),
    IconOption('timer', Icons.timer, 'Timer'),
    IconOption('clock', Icons.access_time, 'Uhrzeit'),
    IconOption('brightness_up', Icons.brightness_high, 'Heller'),
    IconOption('brightness_down', Icons.brightness_low, 'Dunkler'),
    IconOption('contrast', Icons.contrast, 'Kontrast'),
    IconOption('dark_mode', Icons.dark_mode, 'Nachtmodus'),
    IconOption('light_mode', Icons.light_mode, 'Tagmodus'),
    IconOption('fullscreen', Icons.fullscreen, 'Vollbild'),
    IconOption('screenshot', Icons.screenshot, 'Bildschirmfoto'),
    // Farbkreise: gleiches Symbol, die Bezeichnung unterscheidet die Taste.
    IconOption('red', Icons.circle, 'Rot'),
    IconOption('green', Icons.circle, 'Grün'),
    IconOption('yellow', Icons.circle, 'Gelb'),
    IconOption('blue', Icons.circle, 'Blau'),
    IconOption('help', Icons.help, 'Hilfe'),
    IconOption('bluetooth', Icons.bluetooth, 'Bluetooth'),
    IconOption('wifi', Icons.wifi, 'WLAN'),
    IconOption('battery', Icons.battery_full, 'Akku'),
    IconOption('lock_closed', Icons.lock_outline, 'Sperren'),
    IconOption('lock_open', Icons.lock_open, 'Entsperren'),
    IconOption('repeat', Icons.repeat, 'Wiederholen'),
    IconOption('more', Icons.more_horiz, 'Weitere Optionen'),
    IconOption('subtitle_off', Icons.closed_caption_off, 'Untertitel aus'),
    IconOption('play_pause', Icons.play_circle_outline, 'Wiedergabe/Pause'),
    IconOption('quiet', Icons.volume_mute, 'Leise'),
    // Beleuchtung: Farbtemperatur, Warm-/Kaltweiß und Schlaflicht.
    IconOption('color_temp_warmer', Icons.wb_sunny, 'Farbtemperatur wärmer (K+)'),
    IconOption('color_temp_colder', Icons.ac_unit_outlined, 'Farbtemperatur kälter (K−)'),
    IconOption('warmer', Icons.device_thermostat_outlined, 'Wärmer'),
    IconOption('cooler', Icons.snowing, 'Kälter'),
    IconOption('warm_white', Icons.wb_incandescent_outlined, 'Warmweiß'),
    IconOption('cold_white', Icons.sunny_snowing, 'Kaltweiß'),
    IconOption('night_light', Icons.nightlight_round_outlined, 'Nachtlicht'),
    IconOption('sleep_light', Icons.bedtime_outlined, 'Schlaflicht'),
    IconOption('flashlight', Icons.flashlight_on_outlined, 'Taschenlampe'),
    IconOption('bulb', Icons.lightbulb_outline, 'Glühbirne'),
    IconOption('color_tone', Icons.color_lens_outlined, 'Farbton'),
    IconOption('color_gradient', Icons.gradient_outlined, 'Farbverlauf'),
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
    IconOption('heart', Icons.favorite_border, 'Herz'),
    IconOption('reading', Icons.menu_book, 'Lesen'),
    IconOption('work', Icons.work, 'Arbeiten'),
    IconOption('relax', Icons.spa, 'Entspannen'),
    IconOption('travel', Icons.flight, 'Reisen'),
    IconOption('car', Icons.directions_car, 'Auto'),
    IconOption('meditation', Icons.self_improvement, 'Meditation'),
    IconOption('alarm_clock', Icons.alarm, 'Wecker'),
    IconOption('rocket', Icons.rocket_launch, 'Rakete'),
    IconOption('podcast', Icons.podcasts, 'Podcast'),
    IconOption('photo', Icons.image, 'Foto'),
    IconOption('cooking', Icons.restaurant, 'Kochen'),
    IconOption('shower', Icons.shower, 'Duschen'),
    IconOption('sport', Icons.sports, 'Sport'),
    IconOption('weather', Icons.cloud, 'Wetter'),
    IconOption('focus', Icons.gps_fixed, 'Fokus'),
    IconOption('shopping', Icons.shopping_cart, 'Einkaufen'),
    IconOption('learn', Icons.school, 'Lernen'),
    IconOption('pets', Icons.pets, 'Haustiere'),
    IconOption('health', Icons.healing, 'Gesundheit'),
    IconOption('sunrise', Icons.wb_sunny, 'Aufwachen'),
    IconOption('laptop', Icons.laptop, 'Computerarbeit'),
    IconOption('friends', Icons.people, 'Freunde'),
    IconOption('ambience', Icons.auto_awesome, 'Lichtstimmung'),
    IconOption('call', Icons.call, 'Telefonieren'),
    IconOption('welcome_home', Icons.home_work, 'Zuhause'),
  ];

  /// Alle auswählbaren Symbole: zuerst die kuratierten Listen oben
  /// ([roomIcons], [deviceIcons], [keyIcons], [macroIcons]), danach die
  /// vollständige Material-Liste ([kAllMaterialIcons] aus
  /// `all_material_icons.dart`).
  ///
  /// Dedupliziert nach Schlüssel mit Vorrang für die kuratierten Einträge:
  /// Ein Schlüssel, der in einer kuratierten Liste (oder bereits in einer
  /// früheren kuratierten Liste) vorkommt, wird aus der Gesamtliste nicht
  /// noch einmal aufgenommen. So bleiben bestehende Schlüssel, Symbole und
  /// Bezeichnungen unverändert gültig und die Gesamtliste ist rein additiv.
  static final List<IconOption> _allIcons = _buildAllIcons();

  /// Die Gesamtliste aller Symbole (kuratiert + alle Material-Symbole),
  /// dedupliziert nach Schlüssel; kuratierte Einträge haben Vorrang.
  static List<IconOption> get allIcons => _allIcons;

  static List<IconOption> _buildAllIcons() {
    final seenKeys = <String>{};
    final result = <IconOption>[];
    void addAll(Iterable<IconOption> options) {
      for (final option in options) {
        if (seenKeys.add(option.key)) result.add(option);
      }
    }

    addAll(roomIcons);
    addAll(deviceIcons);
    addAll(keyIcons);
    addAll(macroIcons);
    addAll(kAllMaterialIcons);
    return List<IconOption>.unmodifiable(result);
  }

  /// Nachschlagetabelle für [iconFor]: die Gesamtliste ([allIcons]),
  /// darübergelegt die historischen [_icons] (gewinnen bei gleichen
  /// Schlüsseln, damit gespeicherte Schlüssel ihr bisheriges Symbol
  /// behalten). Enthält dadurch auch Schlüssel, die nur in [_icons]
  /// vorkommen (z. B. 'living_room').
  static final Map<String, IconData> _allIconsByKey =
      <String, IconData>{
        for (final option in _allIcons) option.key: option.icon,
        ..._icons,
      };

  /// Liefert das Symbol zu einem Schlüssel oder [fallback].
  ///
  /// Findet neben den kuratierten Schlüsseln auch jeden Schlüssel der
  /// Gesamtliste ([allIcons] / [kAllMaterialIcons]).
  static IconData? iconFor(String? key, {IconData? fallback}) {
    if (key == null) return fallback;
    return _allIconsByKey[key] ?? fallback;
  }

  /// Lesbare Bezeichnung zu einem Schlüssel aus der Gesamtliste
  /// (kuratierte Einträge haben Vorrang); `null`, wenn unbekannt.
  static String? labelForKey(String? key) {
    if (key == null) return null;
    for (final option in _allIcons) {
      if (option.key == key) return option.label;
    }
    return null;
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
